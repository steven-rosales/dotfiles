-- Colors code the way this Neovim does: the user's own config, theme and parsers.
-- stdin: a JSON list of { code, lang } or { old, new, hunks, path }. stdout: a JSON list, one answer each:
--   code: { lines = { { {text, color, style}, ... }, ... } }
--   diff: { rows = { { mark, number, spans = { {text, color, style, changed}, ... } }, ... } per hunk }
--   {} when there is no parser for the language, so the caller keeps Claude's own drawing.
local aliases = {
	ts = "typescript", js = "javascript", jsx = "javascript", javascriptreact = "javascript", typescriptreact = "tsx",
	mjs = "javascript", cjs = "javascript", mts = "typescript", cts = "typescript", py = "python", python3 = "python",
	rs = "rust", sh = "bash", shell = "bash", zsh = "bash", console = "bash", yml = "yaml", ["c++"] = "cpp", h = "c",
	hpp = "cpp", cc = "cpp", md = "markdown", makefile = "make", jsonc = "json", json5 = "json", postgres = "sql",
	postgresql = "sql", psql = "sql", viml = "vim",
}

local function parser_for(name)
	if not name or name == "" then return nil end
	name = name:lower()
	local lang = aliases[name] or vim.treesitter.language.get_lang(name) or name
	local ok, added = pcall(vim.treesitter.language.add, lang)
	if ok and added and vim.treesitter.query.get(lang, "highlights") then return lang end
end

local looks = {}
local function look(capture, lang)
	local id = capture .. "." .. lang
	if looks[id] == nil then
		-- the most specific group the theme gives a color: @function.call.rust, @function.call, @function
		local name, found = "@" .. id, false
		while name do
			local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
			if hl.fg or hl.italic or hl.bold then found = hl break end
			name = name:match("^(@.+)%.[^.]+$")
		end
		looks[id] = found and {
			color = found.fg and ("#%06x"):format(found.fg) or nil,
			style = (found.bold and "b" or "") .. (found.italic and "i" or ""),
			capture = capture,
		} or false
	end
	return looks[id]
end

local function is_function(node)
	local t = node:type()
	return t:find("function") or t:find("method") or t:find("closure") or t:find("lambda") or t:find("constructor")
end

-- The function a parameter belongs to, or nil for other things captured as one (Python's f(name=1))
local function owner(node)
	local through = false
	local n = node:parent()
	while n do
		if is_function(n) and not n:type():find("declarator") and not n:type():find("param") then
			local direct = n:field("parameter")[1]
			return (through or (direct and direct:equal(node))) and n or nil
		end
		through = through or n:type():find("param") ~= nil
		n = n:parent()
	end
end

-- Each line of the text as a map from byte to look
local function paint(text, lang)
	local lines = vim.split(text, "\n", { plain = true })
	local cells = {}
	for i = 1, #lines do cells[i] = {} end
	local function set(node, value, range)
		local r1, c1, r2, c2 = node:range()
		if range then r1, c1, r2, c2 = range[1], range[2], range[4], range[5] end
		for r = r1, math.min(r2, #lines - 1) do
			for c = (r == r1 and c1 or 0), (r == r2 and c2 or #lines[r + 1]) - 1 do cells[r + 1][c + 1] = value end
		end
	end

	local parser = vim.treesitter.get_string_parser(text, lang)
	parser:parse(true)
	parser:for_each_tree(function(tree, sub)
		local query = vim.treesitter.query.get(sub:lang(), "highlights")
		if not query then return end
		local marks, order = {}, 0
		for id, node, meta in query:iter_captures(tree:root(), text) do
			local name = query.captures[id]
			local l = name:sub(1, 1) ~= "_" and look(name, sub:lang())
			if l then
				order = order + 1
				local own = meta[id] or {}
				marks[#marks + 1] = { node, l, tonumber(own.priority or meta.priority) or 100, order, own.range }
			end
		end
		table.sort(marks, function(a, b) return a[3] ~= b[3] and a[3] < b[3] or a[3] == b[3] and a[4] < b[4] end)
		for _, m in ipairs(marks) do set(m[1], m[2], m[5]) end

		-- The editor's language server also colors a parameter where the function uses it
		local red = look("variable.parameter", sub:lang())
		local scopes = {}
		for _, m in ipairs(marks) do
			if m[2].capture == "variable.parameter" then
				local fn = owner(m[1])
				if fn then
					scopes[fn:id()] = scopes[fn:id()] or { fn, {} }
					scopes[fn:id()][2][vim.treesitter.get_node_text(m[1], text)] = true
				end
			end
		end
		for _, scope in pairs(scopes) do
			local function walk(node)
				if node:child_count() == 0 then
					local r, c = node:range()
					local now = cells[r + 1] and cells[r + 1][c + 1]
					if now and now.capture == "variable" and scope[2][vim.treesitter.get_node_text(node, text)] then
						set(node, red)
					end
				end
				for child in node:iter_children() do walk(child) end
			end
			walk(scope[1])
		end
	end)
	return lines, cells
end

-- One line as runs of one look; `changed` marks the bytes that differ from the other side of a diff
local function spans(line, cells, changed)
	local out, from = {}, 1
	changed = changed or {}
	-- a space has no color of its own: let it join the word before it, for fewer runs
	for i = 2, #line do
		if not cells[i] and line:sub(i, i) == " " then cells[i] = cells[i - 1] end
	end
	local function same(a, b)
		local x, y = cells[a] or {}, cells[b] or {}
		return x.color == y.color and x.style == y.style and changed[a] == changed[b]
	end
	for i = 2, #line + 1 do
		-- never cut inside a UTF-8 character
		local byte = line:byte(i)
		if i > #line or (not (byte >= 0x80 and byte < 0xC0) and not same(from, i)) then
			local l = cells[from] or {}
			out[#out + 1] = { line:sub(from, i - 1), l.color or "", l.style or "", changed[from] or false }
			from = i
		end
	end
	return out
end

local function words(line)
	local out, i = {}, 1
	while i <= #line do
		local w = line:match("^[%w_\128-\255]+", i) or line:match("^%s+", i) or line:sub(i, i)
		out[#out + 1] = w
		i = i + #w
	end
	return out
end

-- The bytes that differ between a removed line and the one that replaced it; nothing when most of it changed
local function compare(old, new)
	local a, b = words(old), words(new)
	local hunks = vim.diff(table.concat(a, "\n") .. "\n", table.concat(b, "\n") .. "\n", { result_type = "indices" })
	local function mark(list, first, count)
		local bytes, total, at = {}, 0, 1
		local on = {}
		for _, h in ipairs(hunks) do
			for i = h[first], h[first] + h[count] - 1 do on[i] = true end
		end
		for i, w in ipairs(list) do
			if on[i] then
				total = total + #w
				for k = at, at + #w - 1 do bytes[k] = true end
			end
			at = at + #w
		end
		return bytes, total
	end
	local x, xn = mark(a, 1, 2)
	local y, yn = mark(b, 3, 4)
	if xn + yn > 0.4 * (#old + #new) then return {}, {} end
	return x, y
end

local function diff(item, lang)
	local old_lines, old_cells, new_lines, new_cells
	if item.old then
		old_lines, old_cells = paint(item.old, lang)
		new_lines, new_cells = paint(item.new, lang)
	end
	local out = {}
	for _, hunk in ipairs(item.hunks) do
		local rows, o, n = {}, hunk.oldStart, hunk.newStart
		local ol, oc, nl, nc, oshift, nshift = old_lines, old_cells, new_lines, new_cells, 0, 0
		if not item.old then
			-- the whole file isn't known: color the hunk by itself
			local a, b = {}, {}
			for _, l in ipairs(hunk.lines) do
				local m = l:sub(1, 1)
				if m == " " or m == "-" then a[#a + 1] = l:sub(2) end
				if m == " " or m == "+" then b[#b + 1] = l:sub(2) end
			end
			ol, oc = paint(table.concat(a, "\n"), lang)
			nl, nc = paint(table.concat(b, "\n"), lang)
			oshift, nshift = hunk.oldStart - 1, hunk.newStart - 1
		end
		for _, l in ipairs(hunk.lines) do
			local m, text = l:sub(1, 1), l:sub(2)
			if m == "-" then
				rows[#rows + 1] = { mark = m, number = o, text = text, cells = oc[o - oshift] or {} }
				o = o + 1
			elseif m == "+" or m == " " then
				rows[#rows + 1] = { mark = m, number = n, text = text, cells = nc[n - nshift] or {} }
				n = n + 1
				if m == " " then o = o + 1 end
			end
		end
		-- a run of removed lines followed by as many added ones: compare them pair by pair
		local i = 1
		while i <= #rows do
			local a = i
			while rows[i] and rows[i].mark == "-" do i = i + 1 end
			local b = i
			while rows[i] and rows[i].mark == "+" do i = i + 1 end
			if b > a and b - a == i - b then
				for k = 0, b - a - 1 do
					rows[a + k].changed, rows[b + k].changed = compare(rows[a + k].text, rows[b + k].text)
				end
			end
			if i == a then i = i + 1 end
		end
		for _, r in ipairs(rows) do
			r.spans = spans(r.text, r.cells, r.changed)
			r.text, r.cells, r.changed = nil, nil, nil
		end
		out[#out + 1] = rows
	end
	return { rows = out }
end

local answers = {}
for i, item in ipairs(vim.json.decode(io.read("*a"), { luanil = { object = true } })) do
	local ok, answer = pcall(function()
		if item.hunks then
			local lang = parser_for(vim.filetype.match({ filename = item.path }))
			return lang and diff(item, lang)
		end
		local lang = parser_for(item.lang) or parser_for(vim.filetype.match({ filename = "x." .. (item.lang or "") }))
		if item.path then lang = parser_for(vim.filetype.match({ filename = item.path })) end
		if not lang then return nil end
		local lines, cells = paint(item.code, lang)
		local out = {}
		for k, line in ipairs(lines) do out[k] = spans(line, cells[k]) end
		return { lines = out }
	end)
	answers[i] = ok and answer or { error = not ok and tostring(answer) or nil, none = true }
end
io.write(vim.json.encode(answers))
