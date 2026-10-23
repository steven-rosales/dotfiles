-- Set leader key to Space
vim.g.mapleader = " "

-- Line numbers count up/down from the cursor (for jumps like 5j), the cursor line shows its real number
vim.opt.number = true
vim.opt.relativenumber = true

-- Keep the cursor line in the middle of the screen while moving and scrolling
vim.opt.scrolloff = 999

-- Always leave room on the left for git and error signs, so the text doesn't shift when one appears
vim.opt.signcolumn = "yes"

-- Ctrl+Backspace deletes the word before the cursor (terminals send it as <C-BS> or as Ctrl+H)
vim.keymap.set({ "i", "c" }, "<C-BS>", "<C-w>")
vim.keymap.set({ "i", "c" }, "<C-h>", "<C-w>")

-- install lazy.nvim automatically

local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"

if not (vim.uv or vim.loop).fs_stat(lazypath) then
	vim.fn.system({
		"git", "clone", "--filter=blob:none",
		"--branch=stable",
		"https://github.com/folke/lazy.nvim.git",
		lazypath,
	})
end

vim.opt.rtp:prepend(lazypath)

-- nvim-treesitter's master branch registers its query predicates with all = false, which
-- newer Neovim ignores: handlers get a list of nodes per capture instead of one node, and
-- highlighting crashes (markdown loses all its colors). Hand those handlers one node again.
local ts_query = require("vim.treesitter.query")
for _, name in ipairs({ "add_predicate", "add_directive" }) do
	local add = ts_query[name]
	ts_query[name] = function(pred_name, handler, opts)
		if type(opts) == "table" and opts.all == false then
			local single = handler
			handler = function(match, ...)
				local nodes = {}
				for id, value in pairs(match) do
					nodes[id] = type(value) == "table" and value[#value] or value
				end
				return single(nodes, ...)
			end
			opts = vim.tbl_extend("force", opts, { all = true })
		end
		return add(pred_name, handler, opts)
	end
end

-- Install plugins
require('lazy').setup({
	-- LSP management
	{ "mason-org/mason.nvim", opts = {} },
	{ "neovim/nvim-lspconfig" },
	{
		"mason-org/mason-lspconfig.nvim",
		dependencies = {
			"mason-org/mason.nvim",
			"neovim/nvim-lspconfig",
		},
		-- installed on first start, then started for .rs and .ts/.tsx/.js files
		opts = { ensure_installed = { "rust_analyzer", "ts_ls" } },
	},

	-- Autocompletion
	{
		"saghen/blink.cmp",
		version = "1.*",
		dependencies = { "rafamadriz/friendly-snippets" },
		opts = {
			-- suggestions come from the language server, file paths and snippets, not every word in the file
			sources = { default = { "lsp", "path", "snippets" } },
			-- the selected suggestion's signature and docs show beside the menu
			completion = { documentation = { auto_show = true, auto_show_delay_ms = 200 } },
			-- while typing a call's arguments, its parameters pop up with the current one marked
			signature = { enabled = true },
		},
	},

	-- Syntax highlighting
	{
		"nvim-treesitter/nvim-treesitter",
		branch = "master",
		lazy = false,
		build = ":TSUpdate",
		main = "nvim-treesitter.configs",
		opts = {
			-- markdown + markdown_inline color .md files, html their <details> tags; the rest color code blocks
			ensure_installed = {
				"markdown", "markdown_inline", "html", "lua", "vim", "vimdoc",
				"rust", "typescript", "tsx", "javascript", "python", "bash", "toml", "json", "yaml",
			},
			highlight = { enable = true },
		},
	},

	-- Theme
	{
		"catppuccin/nvim",
		name = "catppuccin",
		lazy = false,
		priority = 1000,
		opts = {
			flavour = "macchiato",
			-- let the terminal's see-through background show behind nvim
			transparent_background = true,
			-- bold and italic read as emphasis, not as errors
			custom_highlights = function(c)
				return {
					["@markup.strong"] = { fg = c.text, style = { "bold" } },
					["@markup.italic"] = { fg = c.text, style = { "italic" } },
					["@markup.quote"] = { fg = c.subtext0, style = { "italic" } },
					-- line numbers on the left bright enough to read on the see-through background
					LineNr = { fg = c.overlay2 },
					CursorLineNr = { fg = c.lavender, style = { "bold" } },
					-- markdown table borders and --- rules drawn in white
					RenderMarkdownTableHead = { fg = c.text },
					RenderMarkdownTableRow = { fg = c.text },
					RenderMarkdownDash = { fg = c.text },
				}
			end,
		},
	},

	-- Fuzzy finder
	{
		"nvim-telescope/telescope.nvim",
		tag = "0.1.8",
		dependencies = { "nvim-lua/plenary.nvim" },
	},

	-- File explorer
	{
		"nvim-neo-tree/neo-tree.nvim",
		branch = "v3.x",
		lazy = false,
		dependencies = {
			"nvim-lua/plenary.nvim",
			"MunifTanjim/nui.nvim",
			"nvim-tree/nvim-web-devicons",
		},
		opts = {},
	},

	-- Formatter: markdown is formatted on save by prettier (aligns tables), which Mason installs if missing
	{
		"stevearc/conform.nvim",
		dependencies = { "mason-org/mason.nvim" },
		opts = {
			formatters_by_ft = { markdown = { "prettier" } },
			format_on_save = { timeout_ms = 2000 },
		},
		config = function(_, opts)
			require("conform").setup(opts)
			local registry = require("mason-registry")
			registry.refresh(function()
				local prettier = registry.get_package("prettier")
				if not prettier:is_installed() then
					prettier:install()
				end
			end)
		end,
	},
	
	-- Markdown rendered in place; $...$ math shows as Unicode (needs latex2text: uv tool install pylatexenc)
	{
		"MeanderingProgrammer/render-markdown.nvim",
		ft = "markdown",
		dependencies = { "nvim-treesitter/nvim-treesitter", "nvim-tree/nvim-web-devicons" },
		-- kept light: no background fills, icons or gutter signs, only colored text
		opts = {
			sign = { enabled = false },
			heading = { icons = {}, backgrounds = {} },
			code = { disable_background = true, inline = false, language_icon = false, highlight_border = false },
			inline_highlight = { enabled = false },
			-- latex2text plus x² / xᵢ (~/dotfiles/bin/latex-unicode)
			latex = { converter = { "latex-unicode", "latex2text" } },
			on = {
				render = function(ctx) _G.markdown_table_rows(ctx.buf) end,
				clear = function(ctx) _G.markdown_table_rows(ctx.buf, true) end,
			},
		},
	},

	-- File type icons beside each file in :Ex
	{
		"prichrd/netrw.nvim",
		dependencies = { "nvim-tree/nvim-web-devicons" },
		opts = { use_devicons = true },
	},

	-- Git indicators: colored bars in the gutter for added, changed and deleted lines
	{ "lewis6991/gitsigns.nvim", opts = {} },

	-- Status line: mode, git branch with +added ~changed -removed line counts, errors, file type icon
	{
		"nvim-lualine/lualine.nvim",
		dependencies = { "nvim-tree/nvim-web-devicons" },
		opts = {},
	},

	-- Keybinding hints
	{
		"folke/which-key.nvim",
		event = "VeryLazy",
		opts = {},
	},
})

-- Enable the theme
vim.cmd.colorscheme("catppuccin")

-- <Space>ff finds a file by name, <Space>fg searches the project's text
vim.keymap.set("n", "<leader>ff", "<cmd>Telescope find_files<cr>", { desc = "Find file" })
vim.keymap.set("n", "<leader>fg", "<cmd>Telescope live_grep<cr>", { desc = "Search text" })

-- Language servers (rust-analyzer, ts_ls) come from Mason.
-- errors and warnings show at the end of their line
vim.diagnostic.config({ virtual_text = true })

-- K shows a function's full signature and docs, gd jumps to its definition
vim.api.nvim_create_autocmd("LspAttach", {
	callback = function(args)
		vim.keymap.set("n", "gd", vim.lsp.buf.definition, { buffer = args.buf, desc = "Go to definition" })
	end,
})

-- Inside WSL, Windows apps (wezterm.exe, explorer.exe) do the work; on plain Linux, the Linux ones
local is_wsl = vim.fn.has("wsl") == 1

-- Open PDFs as readable text instead of raw bytes (needs pdftotext from poppler),
-- and show the real pages in a new WezTerm tab (pdfview in ~/.local/bin; q closes it)
local function view_pdf(file)
	local pdfview = vim.fn.expand("~/.local/bin/pdfview")
	local dir = vim.fn.fnamemodify(file, ":h")
	local cmd
	if is_wsl and vim.fn.executable("wezterm.exe") == 1 then
		local domain = "WSL:" .. (vim.env.WSL_DISTRO_NAME or "Ubuntu")
		cmd = { "wezterm.exe", "cli", "spawn", "--domain-name", domain, "--cwd", dir, "--", pdfview, file }
	elseif not is_wsl and vim.fn.executable("wezterm") == 1 then
		cmd = { "wezterm", "cli", "spawn", "--cwd", dir, "--", pdfview, file }
	else
		return
	end
	vim.fn.jobstart(cmd, { detach = true })
end

vim.api.nvim_create_autocmd("BufReadCmd", {
	pattern = "*.pdf",
	callback = function(args)
		local file = vim.fn.fnamemodify(args.file, ":p")
		local lines = { "pdftotext is missing: install poppler (./install.sh in ~/dotfiles does it)" }
		if vim.fn.executable("pdftotext") == 1 then
			lines = vim.fn.systemlist({ "pdftotext", "-layout", file, "-" })
		end
		vim.api.nvim_buf_set_lines(args.buf, 0, -1, false, lines)
		vim.bo[args.buf].buftype = "nowrite"
		vim.bo[args.buf].modifiable = false
		vim.bo[args.buf].readonly = true
		vim.bo[args.buf].swapfile = false
		view_pdf(file)
		-- <Space>p opens the pages again after you close them
		vim.keymap.set("n", "<leader>p", function()
			view_pdf(file)
		end, { buffer = args.buf, desc = "View PDF pages" })
	end,
})

-- <Space>o opens the current file in its usual app (a PDF opens in your PDF viewer)
vim.keymap.set("n", "<leader>o", function()
	local file = vim.fn.expand("%:p")
	if is_wsl then
		local path = vim.fn.system({ "wslpath", "-w", file }):gsub("\n", "")
		vim.fn.jobstart({ "explorer.exe", path }, { detach = true })
	else
		vim.ui.open(file)
	end
end, { desc = "Open file in its app" })

-- In markdown, each <details> block (like a lab's solutions) starts folded.
-- za opens or closes the one under the cursor, zR opens them all, zM closes them all.
function _G.markdown_fold(lnum)
	if vim.fn.getline(lnum):match("^%s*<details") then
		return ">1"
	end
	if vim.fn.getline(lnum - 1):match("^%s*</details>") then
		return "0"
	end
	return "="
end

-- A folded block reads "▸ Solution  77 lines"
function _G.markdown_foldtext()
	local summary = vim.fn.getline(vim.v.foldstart):match("<summary>(.-)</summary>") or "details"
	return {
		{ "▸ " .. summary, "Function" },
		{ ("  %d lines"):format(vim.v.foldend - vim.v.foldstart + 1), "Comment" },
	}
end

-- render-markdown draws a table's outline but no lines between its rows, so after each render
-- this copies the ├──┼──┤ line under the header to below every row but the last
local table_rows_ns = vim.api.nvim_create_namespace("markdown_table_rows")
local table_query = vim.treesitter.query.parse("markdown", "(pipe_table) @table")

function _G.markdown_table_rows(buf, clear)
	vim.api.nvim_buf_clear_namespace(buf, table_rows_ns, 0, -1)
	local ok, parser = pcall(vim.treesitter.get_parser, buf, "markdown")
	if clear or not ok or not parser then
		return
	end
	local render_ns = vim.api.nvim_create_namespace("render-markdown.nvim")
	for _, tree in ipairs(parser:parse()) do
		for _, node in table_query:iter_captures(tree:root(), buf) do
			local delim, rows = nil, {}
			for child in node:iter_children() do
				if child:type() == "pipe_table_delimiter_row" then
					delim = child
				elseif child:type() == "pipe_table_row" then
					table.insert(rows, child)
				end
			end
			local line
			local delim_row = delim and delim:start()
			for _, mark in ipairs(delim_row and vim.api.nvim_buf_get_extmarks(buf, render_ns,
				{ delim_row, 0 }, { delim_row, -1 }, { details = true }) or {}) do
				local text = table.concat(vim.tbl_map(function(chunk) return chunk[1] end, mark[4].virt_text or {}))
				if text:find("┼") or text:find("├") then
					-- the header line marks column alignment with ━, row lines don't
					line = { { (" "):rep(mark[3]) .. text:gsub("━", "─"), "RenderMarkdownTableRow" } }
				end
			end
			for i = 1, line and #rows - 1 or 0 do
				vim.api.nvim_buf_set_extmark(buf, table_rows_ns, rows[i]:start(), 0, { virt_lines = { line } })
			end
		end
	end
end

vim.api.nvim_create_autocmd("FileType", {
	pattern = "markdown",
	callback = function()
		vim.opt_local.foldmethod = "expr"
		vim.opt_local.foldexpr = "v:lua.markdown_fold(v:lnum)"
		vim.opt_local.foldtext = "v:lua.markdown_foldtext()"
		vim.opt_local.foldlevel = 0
		vim.opt_local.fillchars:append({ fold = " ", lastline = " " })
		-- wrap long lines at word boundaries, keeping list indentation
		vim.opt_local.wrap = true
		vim.opt_local.linebreak = true
		vim.opt_local.breakindent = true
		vim.opt_local.breakindentopt = "list:-1"
		vim.opt_local.smoothscroll = true
		-- hide the markup (**, `, ```, link URLs) except on the cursor line;
		-- <Space>m switches to the raw text and back
		vim.opt_local.conceallevel = 2
		vim.keymap.set("n", "<leader>m", function()
			vim.opt_local.conceallevel = vim.wo.conceallevel == 0 and 2 or 0
		end, { buffer = true, desc = "Toggle raw markdown" })
	end,
})

-- gf on a package import ("@pressly/domain/registry") opens the file the package's
-- package.json exports for it, found through the nearest node_modules; a relative
-- import ("./work") finds its .ts/.tsx file. @ counts as part of a file name for this.
vim.opt.isfname:append("@-@")

local function export_target(value)
	if type(value) == "table" then
		return value.types or value.import or value.default
	end
	return value
end

function _G.import_path(name)
	local pkg, sub = name:match("^(@[^/]+/[^/]+)(.*)$")
	if not pkg then
		pkg, sub = name:match("^([^./][^/]*)(.*)$")
	end
	if not pkg then
		return name
	end
	for dir in vim.fs.parents(vim.api.nvim_buf_get_name(0)) do
		local root = dir .. "/node_modules/" .. pkg
		local ok, lines = pcall(vim.fn.readfile, root .. "/package.json")
		if ok then
			local manifest = vim.json.decode(table.concat(lines, "\n"))
			local exports = manifest.exports
			local key = "." .. sub
			local target
			if type(exports) == "table" then
				target = export_target(exports[key])
				-- patterns like "./components/*": "./src/components/*.tsx"
				for pattern, value in pairs(exports) do
					local prefix, suffix = pattern:match("^(.-)%*(.*)$")
					if not target and prefix and key:sub(1, #prefix) == prefix
						and (suffix == "" or key:sub(-#suffix) == suffix) and #key > #prefix + #suffix then
						local star = key:sub(#prefix + 1, #key - #suffix)
						target = (export_target(value) or ""):gsub("%*", function() return star end)
					end
				end
			elseif sub == "" then
				target = export_target(exports) or manifest.module or manifest.main
			end
			local file = target and root .. "/" .. target or root .. sub
			-- open packages/domain/src/... rather than the node_modules link to it
			return vim.uv.fs_realpath(file) or file
		end
	end
	return name
end

vim.api.nvim_create_autocmd("FileType", {
	pattern = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
	callback = function()
		vim.opt_local.includeexpr = "v:lua.import_path(v:fname)"
		vim.opt_local.suffixesadd = { ".ts", ".tsx", ".js", ".jsx", "/index.ts", "/index.tsx" }
	end,
})
