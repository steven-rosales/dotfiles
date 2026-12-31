-- Set leader key to Space
vim.g.mapleader = " "

-- Line numbers count up/down from the cursor (for jumps like 5j), the cursor line shows its real number
vim.opt.number = true
vim.opt.relativenumber = true
-- new panels open to the right of the current file, or below it
vim.opt.splitright = true
vim.opt.splitbelow = true

-- Keep the cursor line in the middle of the screen while moving and scrolling
vim.opt.scrolloff = 999

-- Always leave room on the left for git and error signs, so the text doesn't shift when one appears
vim.opt.signcolumn = "yes"

-- Ctrl+Backspace deletes the word before the cursor (terminals send it as <C-BS> or as Ctrl+H)
vim.keymap.set({ "i", "c" }, "<C-BS>", "<C-w>")
vim.keymap.set({ "i", "c" }, "<C-h>", "<C-w>")

-- Typing a closing ) ] } > right before the same character steps over it instead of adding
-- another, so accepting foo() or Vec<> and then typing ) or > gives foo() / Vec<T>, not foo()) / Vec<T>>
for _, close in ipairs({ ")", "]", "}", ">" }) do
	vim.keymap.set("i", close, function()
		local col = vim.fn.col(".")
		return vim.fn.getline("."):sub(col, col) == close and "<C-g>U<Right>" or close
	end, { expr = true, desc = "Step over " .. close })
end

-- Saving creates any missing folders in the file's path, so :w on a new src/docs/finish.md
-- just works (a save into a folder that didn't exist once failed and a draft was lost).
-- Paths like oil:// or scp:// aren't real folders and are left alone.
vim.api.nvim_create_autocmd("BufWritePre", {
	callback = function(args)
		if args.match:match("^%w%w+:[\\/][\\/]") then
			return
		end
		local file = vim.uv.fs_realpath(args.match) or args.match
		vim.fn.mkdir(vim.fn.fnamemodify(file, ":p:h"), "p")
	end,
})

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
		-- installed on first start, then started for .rs, .ts/.tsx/.js, .py, .c/.h and .sql files.
		-- postgres_lsp (Postgres SQL) only starts in a project with a postgres-language-server.jsonc
		-- that points it at a database; it reads the tables from there to complete and check names
		opts = { ensure_installed = { "rust_analyzer", "ts_ls", "pyright", "clangd", "postgres_lsp" } },
	},

	-- Autocompletion
	-- KEEP THIS LOOK (I really like it): a short menu of only real functions from my code, and
	-- beside it a bordered popup with the full type and doc comment of the highlighted one.
	-- It comes from three settings together: no snippets (sources below), docs auto_show
	-- (completion below), and vim.o.winborder = "rounded" (further down, near the keymaps).
	{
		"saghen/blink.cmp",
		version = "1.*",
		opts = {
			-- suggestions come from the language server and file paths, not every word in the file
			sources = {
				-- no snippets: they filled the menu with templates (iface, switch, todo2) whenever
				-- the language server had nothing to offer, like while naming a new variable
				default = { "lsp", "path" },
				-- in markdown only file paths are suggested (for links)
				-- in SQL, dadbod adds table and column names in query buffers opened from <leader>d,
				-- where the Postgres language server doesn't run
				per_filetype = { markdown = { "path" }, sql = { "lsp", "dadbod", "path" } },
				providers = { dadbod = { name = "Dadbod", module = "vim_dadbod_completion.blink" } },
			},
			-- Tab accepts the highlighted suggestion; Ctrl-n/Ctrl-p (or arrows) move through the list,
			-- Ctrl-Space opens the menu, Ctrl-e closes it
			keymap = { preset = "super-tab" },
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
				"rust", "typescript", "tsx", "javascript", "python", "bash", "toml", "json", "yaml", "sql",
				"c", "cpp", "make",
			},
			highlight = { enable = true },
		},
	},

	-- Theme: Catppuccin Mocha. Types are gold, functions blue, keywords purple, a function's
	-- parameters soft red, and other names I make up (variables, fields) white. The background,
	-- white, greys and peach highlights are the terminal's (~/dotfiles/wezterm/wezterm.lua).
	{
		"catppuccin/nvim",
		name = "catppuccin",
		lazy = false,
		priority = 1000,
		opts = {
			flavour = "mocha",
			styles = { conditionals = {}, miscs = {} }, -- upright code; only comments are italic
			-- let the terminal's background show behind nvim
			transparent_background = true,
			color_overrides = {
				mocha = {
					-- mocha's own hues, each a touch lighter for contrast (yellow starts from macchiato's deeper gold)
					rosewater = "#ffeeeb",
					flamingo = "#ffdada",
					pink = "#ffd1f2",
					mauve = "#d6b5ff",
					red = "#ff99b5",
					maroon = "#f9adb9",
					peach = "#ffc4a0",
					yellow = "#fbe1ac",
					green = "#b3f0ae",
					teal = "#a1efe2",
					sky = "#96e9f8",
					sapphire = "#81d4f9",
					blue = "#9bc1ff",
					lavender = "#c4ccff",
					text = "#ffffff",
					-- neutral greys instead of mocha's blue-tinted ones
					subtext1 = "#d6d6d6",
					subtext0 = "#c4c4c4",
					overlay2 = "#c0c0c0",
					overlay1 = "#adadad",
					overlay0 = "#808080",
					surface2 = "#5f5f5f",
					surface1 = "#484848",
					surface0 = "#323232",
					base = "#1a1a1a",
					mantle = "#242424",
					crust = "#0a0a0a",
				},
			},
			custom_highlights = function(c)
				local peach = c.peach
				local soft_red = "#f38ba8" -- mocha's own red, not the lighter one above
				return {
					-- names I make up stay white; color is for the language's own words, types and functions
					["@variable.member"] = { fg = c.text },
					["@property"] = { fg = c.text },
					["@lsp.type.variable"] = { fg = c.text },
					["@lsp.type.property"] = { fg = c.text },
					["@module"] = { fg = c.text },
					["@lsp.type.namespace"] = { fg = c.text },
					-- parameters are red, also where the function uses them, to tell them from its own variables
					["@variable.parameter"] = { fg = soft_red },
					["@lsp.type.parameter"] = { fg = soft_red },
					Operator = { fg = c.text },
					["@operator"] = { fg = c.text },
					-- every function is blue, built-in ones and macros too
					["@function.builtin"] = { fg = c.blue },
					["@function.macro"] = { fg = c.blue },
					["@lsp.type.macro"] = { fg = c.blue },
					-- enum variants (Command::Publish) are gold like the types they belong to
					["@lsp.type.enumMember"] = { fg = c.yellow },
					Comment = { fg = c.overlay1, style = { "italic" } },
					["@comment"] = { link = "Comment" },
					-- bold and italic read as emphasis, not as errors
					["@markup.strong"] = { fg = c.text, style = { "bold" } },
					["@markup.italic"] = { fg = c.text, style = { "italic" } },
					["@markup.quote"] = { fg = c.subtext0, style = { "italic" } },
					LineNr = { fg = c.overlay1 },
					CursorLineNr = { fg = peach, style = { "bold" } },
					NeoTreeGitIgnored = { fg = c.surface2 }, -- faded in the file tree
					FloatBorder = { fg = c.overlay0 },
					FloatTitle = { fg = peach, style = { "bold" } },
					TelescopeBorder = { fg = c.overlay0 },
					TelescopeMatching = { fg = peach, style = { "bold" } },
					BlinkCmpLabelMatch = { fg = peach, style = { "bold" } },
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
		opts = {
			-- fixed sidebar width, no resizing every time
			window = { width = 32 },
			-- the tree highlights the file you're editing, expanding folders to it
			filesystem = {
				follow_current_file = { enabled = true },
				-- things git ignores (node_modules, target, ...) are listed, but faded: name and icon
				filtered_items = { hide_gitignored = false },
				components = {
					icon = function(config, node, state)
						local common = require("neo-tree.sources.common.components")
						local icon = common.icon(config, node, state)
						if icon.text and common.git_status({}, node, state).highlight == "NeoTreeGitIgnored" then
							icon.highlight = "NeoTreeGitIgnored"
						end
						return icon
					end,
				},
			},
		},
	},

	-- Formatter: on save, markdown goes through prettier (aligns tables) and SQL through
	-- sql-formatter (Postgres, UPPERCASE keywords). Mason installs the formatters if missing.
	-- Python goes through ruff, TOML through taplo, JSON and YAML through prettier.
	-- TS/JS: oxlint --fix applies lint fixes, then prettier formats (adds missing semicolons, and
	-- formats /* sql */ `...` templates when the project's .prettierrc loads prettier-plugin-embed).
	-- Both use the project's own node_modules copy first, so its plugins and config apply.
	{
		"stevearc/conform.nvim",
		dependencies = { "mason-org/mason.nvim" },
		opts = {
			formatters_by_ft = {
				markdown = { "prettier" },
				-- sql-formatter leaves anything between $$ ... $$ as written (to it that's a string), so
				-- files with DO blocks or function bodies go through pg_format, which knows PL/pgSQL
				sql = function(buf)
					local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
					if text:find("%$[%w_]*%$") then
						return { "pg_format" }
					end
					return { "sql_formatter" }
				end,
				typescript = { "oxlint", "prettier" },
				typescriptreact = { "oxlint", "prettier" },
				javascript = { "oxlint", "prettier" },
				javascriptreact = { "oxlint", "prettier" },
				json = { "prettier" },
				jsonc = { "prettier" },
				yaml = { "prettier" },
				-- taplo follows a project's taplo.toml if there is one
				toml = { "taplo" },
				-- ruff sorts the imports, then formats (like black); it follows [tool.ruff] in
				-- pyproject.toml or a ruff.toml
				python = { "ruff_organize_imports", "ruff_format" },
				-- rustfmt from the Rust toolchain (~/.cargo/bin); it follows the crate's edition
				-- in Cargo.toml and any rustfmt.toml
				rust = { "rustfmt" },
				-- clang-format follows the project's .clang-format; without one it uses LLVM style
				-- (braces on the same line, `int *p`) and keeps the file's own indent: 2 spaces,
				-- or one tab per level in a file already indented with tabs (like the relay lab)
				c = { "clang_format" },
				cpp = { "clang_format" },
			},
			formatters = {
				clang_format = {
					prepend_args = function(_, ctx)
						local config = vim.fs.find({ ".clang-format", "_clang-format" }, { path = ctx.dirname, upward = true })[1]
						if config or not _G.c_indents_with_tabs(ctx.buf) then
							return {}
						end
						return { "--style={BasedOnStyle: LLVM, UseTab: ForIndentation, IndentWidth: 4, TabWidth: 4}" }
					end,
				},
				-- only in projects that set oxlint up (have an .oxlintrc.json)
				oxlint = {
					condition = function(_, ctx)
						return vim.fs.find({ ".oxlintrc.json", ".oxlintrc.jsonc" }, { path = ctx.dirname, upward = true })[1] ~= nil
					end,
				},
				-- 2-space indent, UPPERCASE keywords/types/functions, blank lines inside blocks kept
				pg_format = {
					prepend_args = { "--spaces", "2", "--keyword-case", "2", "--type-case", "2", "--function-case", "2", "--keep-newline" },
				},
				sql_formatter = {
					prepend_args = { "--language", "postgresql", "--config", '{"keywordCase":"upper","dataTypeCase":"upper"}' },
				},
			},
			format_on_save = function(buf)
				-- a migration already committed to git is frozen, so saving it leaves it as written
				local file = vim.api.nvim_buf_get_name(buf)
				if vim.bo[buf].filetype == "sql" and file:match("/migrations/") then
					vim.fn.system({ "git", "-C", vim.fs.dirname(file), "ls-files", "--error-unmatch", file })
					if vim.v.shell_error == 0 then return end
				end
				return { timeout_ms = 2000 }
			end,
		},
		config = function(_, opts)
			require("conform").setup(opts)
			local registry = require("mason-registry")
			registry.refresh(function()
				for _, name in ipairs({ "prettier", "sql-formatter", "pgformatter", "ruff", "taplo" }) do
					local package = registry.get_package(name)
					if not package:is_installed() then
						package:install()
					end
				end
			end)
		end,
	},

	-- Database browser: <leader>d opens a sidebar of saved databases and their tables.
	-- Write a query in its buffer and save (:w) to run it; results open in a split below.
	-- Connections live in ~/.local/share/db_ui/connections.json (add more with A in the sidebar).
	{
		"kristijanhusak/vim-dadbod-ui",
		dependencies = {
			{ "tpope/vim-dadbod", lazy = true },
			{ "kristijanhusak/vim-dadbod-completion", ft = "sql", lazy = true },
		},
		cmd = { "DBUI", "DBUIToggle" },
		keys = { { "<leader>d", "<cmd>DBUIToggle<cr>", desc = "Database" } },
		init = function()
			vim.g.db_ui_use_nerd_fonts = 1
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

	-- File icons (used by :Ex, neo-tree, telescope, lualine). Test files (*.test.ts, *.spec.tsx, ...)
	-- get an orange flask (the theme's peach) instead of their language's blue/yellow, so
	-- they stand out from the code they test at a glance.
	{
		"nvim-tree/nvim-web-devicons",
		config = function()
			local devicons = require("nvim-web-devicons")
			devicons.setup()
			local all, orange = devicons.get_icons(), "#ffc4a0"
			local tests = {}
			for _, kind in ipairs({ "test", "spec" }) do
				for _, ext in ipairs({ "ts", "tsx", "js", "jsx" }) do
					local name = kind .. "." .. ext
					if all[name] then
						tests[name] = vim.tbl_extend("force", all[name], { color = orange })
					end
				end
			end
			-- React files (.tsx, .jsx) get React's own light blue (#61dafb) instead of a dark blue
			for _, ext in ipairs({ "tsx", "jsx" }) do
				if all[ext] then
					tests[ext] = vim.tbl_extend("force", all[ext], { color = "#61dafb" })
				end
			end
			devicons.set_icon(tests)
		end,
	},

	-- File type icons beside each file in :Ex. Things git ignores (node_modules, dist, ...) are faded,
	-- name and icon, in the same grey as in the file tree sidebar.
	{
		"prichrd/netrw.nvim",
		dependencies = { "nvim-tree/nvim-web-devicons" },
		opts = { use_devicons = true },
		config = function(_, opts)
			require("netrw").setup(opts)
			local ui, parse = require("netrw.ui"), require("netrw.parse")
			local draw_icons = ui.embelish
			local faded = vim.api.nvim_create_namespace("netrw_git_ignored")

			-- The full path on each line. In the tree view a line only has its own name, so its folder is
			-- the last line above it that is indented one level less.
			local function paths(buf)
				local found, folders = {}, {}
				local tree = vim.b[buf].netrw_liststyle == 3
				local top = (tree and vim.w.netrw_treetop or vim.b[buf].netrw_curdir or ""):gsub("(.)/+$", "%1")
				for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
					local node = parse.get_node(line)
					if node and node.node and node.node ~= ".." and node.node ~= "." then
						if tree and node.col == 0 then
							folders = { [0] = top }
						else
							local folder = tree and folders[node.col - 2] or not tree and top
							if folder then
								found[i] = vim.fs.joinpath(folder, node.node)
								folders[node.col] = found[i]
							end
						end
					end
				end
				return found, top
			end

			ui.embelish = function(buf)
				draw_icons(buf)
				vim.api.nvim_buf_clear_namespace(buf, faded, 0, -1)
				local found, top = paths(buf)
				if not next(found) or vim.fn.isdirectory(top) == 0 then
					return
				end
				local git = { "git", "-C", top, "check-ignore", "--stdin", "-z" }
				local ok, job = pcall(vim.system, git, { stdin = table.concat(vim.tbl_values(found), "\0") .. "\0" })
				if not ok then
					return -- git isn't installed
				end
				local ignored = {}
				for path in (job:wait(1000).stdout or ""):gmatch("%Z+") do
					ignored[path] = true
				end
				local icons = vim.api.nvim_create_namespace("netrw")
				for i, path in pairs(found) do
					if ignored[path] then
						local line = vim.api.nvim_buf_get_lines(buf, i - 1, i, false)[1]
						vim.api.nvim_buf_set_extmark(buf, faded, i - 1, 0, { end_col = #line, hl_group = "NeoTreeGitIgnored", priority = 200 })
						local mark = vim.api.nvim_buf_get_extmark_by_id(buf, icons, i, { details = true })
						if mark[3] and mark[3].virt_text then
							local icon = { { mark[3].virt_text[1][1], "NeoTreeGitIgnored" } }
							vim.api.nvim_buf_set_extmark(buf, icons, mark[1], mark[2], { id = i, virt_text = icon, virt_text_pos = "overlay" })
						elseif mark[3] and mark[3].sign_text then
							vim.api.nvim_buf_set_extmark(buf, icons, mark[1], mark[2], { id = i, sign_text = mark[3].sign_text, sign_hl_group = "NeoTreeGitIgnored" })
						end
					end
				end
			end
		end,
	},

	-- Git indicators: colored bars in the gutter for added, changed and deleted lines
	{ "lewis6991/gitsigns.nvim", opts = {} },

	-- Status line: mode, git branch with +added ~changed -removed line counts, errors, file type icon
	{
		"nvim-lualine/lualine.nvim",
		dependencies = { "nvim-tree/nvim-web-devicons" },
		opts = function()
			-- The folders the file is in, in grey before its name: relay/src/runtime.rs.
			-- Two of them, or three when the panel is wide enough, but never above the repo's own folder.
			local function wide()
				return vim.api.nvim_win_get_width(0) >= 90
			end
			local folders = {
				function()
					local dir = vim.fn.expand("%:p:~:h")
					if vim.bo.buftype ~= "" or vim.fn.expand("%") == "" or dir == "/" then
						return ""
					end
					local parts = vim.split(dir, "/")
					-- looked up once per file, since the status line redraws all the time
					if vim.b.repo_root == nil then
						vim.b.repo_root = vim.fs.root(0, ".git") or ""
					end
					if vim.b.repo_root ~= "" then
						local above = vim.fn.fnamemodify(vim.b.repo_root, ":~:h")
						dir = vim.startswith(dir, above .. "/") and dir:sub(#above + 2) or dir
						parts = vim.split(dir, "/")
					end
					local keep = wide() and 3 or 2
					local shown = table.concat(vim.list_slice(parts, math.max(#parts - keep + 1, 1)), "/") .. "/"
					return (shown:gsub("%%", "%%%%"))
				end,
				color = { fg = "#adadad" },
				separator = "",
				padding = { left = 1, right = 0 },
			}
			local name = {
				"filename",
				padding = { left = 0, right = 1 },
				-- without folders in front (a new file, the sidebar), keep the usual space
				fmt = function(text)
					return folders[1]() == "" and " " .. text or text
				end,
			}
			return {
				options = { theme = "terminal" }, -- lua/lualine/themes/terminal.lua
				sections = {
					lualine_c = { folders, name },
					-- left out of narrow panels, so the path fits
					lualine_x = {
						{ "encoding", cond = wide },
						{ "fileformat", cond = wide },
						{ "filetype", cond = wide },
					},
				},
				-- the panels you're not in: the same, dimmer
				inactive_sections = {
					lualine_c = {
						vim.tbl_extend("force", folders, { color = { fg = "#808080" } }),
						vim.tbl_extend("force", name, { color = { fg = "#adadad" } }),
					},
				},
			}
		end,
	},

	-- Debugger (C, through gdb's built-in debug adapter; set up further down, near the C section).
	-- While stopped, panels show the variables, call stack and breakpoints, and each variable's
	-- value is written in gray at the end of the line where it's set.
	{ "mfussenegger/nvim-dap", lazy = true },
	{
		"rcarriga/nvim-dap-ui",
		lazy = true,
		dependencies = { "mfussenegger/nvim-dap", "nvim-neotest/nvim-nio" },
		opts = {},
	},
	{
		"theHamsta/nvim-dap-virtual-text",
		lazy = true,
		dependencies = { "mfussenegger/nvim-dap", "nvim-treesitter/nvim-treesitter" },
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
-- <Space>fb switches between open files, <Space>fr reopens recent ones, <Space>fs jumps to a function in this file
vim.keymap.set("n", "<leader>fb", "<cmd>Telescope buffers<cr>", { desc = "Open buffers" })
vim.keymap.set("n", "<leader>fr", "<cmd>Telescope oldfiles<cr>", { desc = "Recent files" })
vim.keymap.set("n", "<leader>fs", "<cmd>Telescope lsp_document_symbols<cr>", { desc = "Symbols in file" })

-- <Space>e opens/closes the file tree sidebar
vim.keymap.set("n", "<leader>e", "<cmd>Neotree toggle<cr>", { desc = "File tree" })

-- hover and signature popups get a border so they stand out on the see-through background.
-- KEEP THIS (I really like it): it makes the completion menu, its docs popup and K's popup
-- read as clean framed boxes. Part of the look described above the Autocompletion plugin.
vim.o.winborder = "rounded"

-- Language servers (rust-analyzer, ts_ls, pyright) come from Mason.
-- errors and warnings show at the end of their line
vim.diagnostic.config({ virtual_text = true })

-- ts_ls only sends inlay hints (the gray parameter names and types) when asked for them
local ts_inlay_hints = {
	includeInlayParameterNameHints = "literals",
	includeInlayFunctionParameterTypeHints = true,
	includeInlayVariableTypeHints = false,
	includeInlayPropertyDeclarationTypeHints = true,
	includeInlayFunctionLikeReturnTypeHints = true,
	includeInlayEnumMemberValueHints = true,
}
vim.lsp.config("ts_ls", {
	settings = {
		typescript = { inlayHints = ts_inlay_hints, preferences = { preferTypeOnlyAutoImports = true } },
		javascript = { inlayHints = ts_inlay_hints },
	},
})

-- pyright uses the project's own .venv (what uv creates) when there is one, so imports of
-- installed packages resolve; otherwise it falls back to the python on PATH
vim.lsp.config("pyright", {
	before_init = function(_, config)
		local python = config.root_dir and vim.fs.joinpath(config.root_dir, ".venv/bin/python")
		if python and vim.fn.executable(python) == 1 then
			config.settings = vim.tbl_deep_extend("force", config.settings or {}, { python = { pythonPath = python } })
		end
	end,
})

-- oxlint's lint warnings show live while typing, in projects with an .oxlintrc.json
-- (it runs the project's node_modules/.bin/oxlint). Elsewhere it stays off, instead of
-- warning that oxlint isn't installed.
vim.lsp.config("oxlint", {
	root_dir = function(bufnr, on_dir)
		local rc = vim.fs.find({ ".oxlintrc.json", ".oxlintrc.jsonc" }, { path = vim.api.nvim_buf_get_name(bufnr), upward = true })[1]
		if not rc then
			return
		end
		local root = vim.fs.dirname(rc)
		if vim.fn.executable(vim.fs.joinpath(root, "node_modules/.bin/oxlint")) == 1 or vim.fn.executable("oxlint") == 1 then
			on_dir(root)
		end
	end,
})
vim.lsp.enable("oxlint")

-- ── C ────────────────────────────────────────────────────────────────────────
-- .h files open as C (Neovim's default treats them as C++)
vim.g.c_syntax_for_h = 1

-- true when the file's indented lines (among its first 500) mostly start with a tab
function _G.c_indents_with_tabs(buf)
	local tabs, spaces = 0, 0
	for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, 500, false)) do
		if line:match("^\t") then
			tabs = tabs + 1
		elseif line:match("^  +%S") then
			spaces = spaces + 1
		end
	end
	return tabs > spaces
end

-- clangd (C language server, from Mason): completions, K docs, gd, errors while typing,
-- clang-tidy lint warnings, and #include lines added for you when you pick a function from
-- a header you haven't included. Completing a function inserts foo() with the cursor inside,
-- not a template of every parameter.
vim.lsp.config("clangd", {
	cmd = {
		"clangd",
		"--background-index",
		"--clang-tidy",
		"--header-insertion=iwyu",
		"--completion-style=detailed",
		"--function-arg-placeholders=0",
	},
	-- A project is the nearest folder with a compile_commands.json / compile_flags.txt / .clangd,
	-- else the nearest with a Makefile or CMakeLists.txt (so sandbox/c and each lab are their
	-- own project, not the whole git repo), else the git repo, else the file's folder.
	root_dir = function(bufnr, on_dir)
		local file = vim.api.nvim_buf_get_name(bufnr)
		on_dir(vim.fs.root(file, { "compile_commands.json", "compile_flags.txt", ".clangd" })
			or vim.fs.root(file, { "Makefile", "makefile", "GNUmakefile", "CMakeLists.txt", "meson.build" })
			or vim.fs.root(file, ".git")
			or vim.fs.dirname(file))
	end,
	-- Projects without a compile_commands.json or compile_flags.txt (most small ones) are checked
	-- with the warnings gcc -Wall -Wextra gives, the project's include/ and src/ folders are
	-- searched for "header.h", and headers are read as C rather than C++.
	before_init = function(params, config)
		local flags = { "-Wall", "-Wextra" }
		if vim.bo.filetype == "c" then
			table.insert(flags, 1, "-xc")
		end
		for _, dir in ipairs({ "include", "src" }) do
			local path = vim.fs.joinpath(config.root_dir, dir)
			if vim.fn.isdirectory(path) == 1 then
				table.insert(flags, "-I" .. path)
			end
		end
		params.initializationOptions = vim.tbl_extend("force", params.initializationOptions or {}, { fallbackFlags = flags })
	end,
})

-- Builds the current C file with debug info and returns the command to run and the program.
-- With a Makefile beside the file it runs `make <name>` (your targets and CFLAGS, or make's
-- built-in rule); otherwise gcc with warnings plus AddressSanitizer and UBSan, which stop the
-- program with a report at the exact line of an out-of-bounds access, use-after-free, leak or
-- signed overflow. Those builds go in ~/.cache/nvim/c-build, not next to your code.
local function c_build_command()
	local file = vim.api.nvim_buf_get_name(0)
	local dir, name = vim.fs.dirname(file), vim.fn.fnamemodify(file, ":t:r")
	if vim.fn.filereadable(vim.fs.joinpath(dir, "Makefile")) == 1 or vim.fn.filereadable(vim.fs.joinpath(dir, "makefile")) == 1 then
		return { "make", "-C", dir, name }, vim.fs.joinpath(dir, name), dir
	end
	local out_dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "c-build")
	vim.fn.mkdir(out_dir, "p")
	local program = vim.fs.joinpath(out_dir, name)
	local cmd = { "gcc", "-std=c17", "-Wall", "-Wextra", "-g", "-O0", "-fsanitize=address,undefined", "-fno-omit-frame-pointer" }
	local root = vim.fs.root(file, { "Makefile", "makefile", "CMakeLists.txt" })
	for _, sub in ipairs({ "include", "src" }) do
		local path = root and vim.fs.joinpath(root, sub)
		if path and vim.fn.isdirectory(path) == 1 then
			table.insert(cmd, "-I" .. path)
		end
	end
	vim.list_extend(cmd, { file, "-o", program, "-lm" })
	return cmd, program, dir
end

-- <Space>r saves, builds and runs the current C file in a terminal at the bottom (you can type
-- input to the program there); press any key once it exits to close it
local function c_run()
	vim.cmd("silent! write")
	local cmd, program, dir = c_build_command()
	local shell = table.concat(vim.tbl_map(vim.fn.shellescape, cmd), " ") .. " && " .. vim.fn.shellescape(program)
	vim.cmd("botright 15new")
	vim.fn.jobstart({ "sh", "-c", shell }, { term = true, cwd = dir })
	vim.cmd("startinsert")
end

-- <Space>k opens the man page of the C function under the cursor (malloc, printf, open, ...),
-- looking in the C library (3) and system call (2) sections before the shell commands (1)
local function c_man()
	local word = vim.fn.expand("<cword>")
	local path = vim.fn.system({ "man", "-w", "-S", "3:2:3p:7:1", word }):gsub("%s+$", "")
	local section = vim.v.shell_error == 0 and path:match("/man([%w]+)/") or nil
	if not section then
		vim.notify("No man page for " .. word, vim.log.levels.WARN)
		return
	end
	vim.cmd(("Man %s %s"):format(section, word))
end

vim.api.nvim_create_autocmd("FileType", {
	pattern = { "c", "cpp" },
	callback = function(args)
		-- 2 spaces per indent, like clang-format's default style (the formatter on save); a file
		-- already indented with tabs keeps tabs, shown 4 wide
		local tabs = _G.c_indents_with_tabs(args.buf)
		vim.opt_local.expandtab = not tabs
		vim.opt_local.shiftwidth = tabs and 4 or 2
		vim.opt_local.tabstop = tabs and 4 or 2
		vim.keymap.set("n", "<leader>r", c_run, { buffer = args.buf, desc = "Build and run" })
		vim.keymap.set("n", "<leader>k", c_man, { buffer = args.buf, desc = "Man page" })
		-- <Space>a jumps between foo.c and foo.h
		vim.keymap.set("n", "<leader>a", "<cmd>LspClangdSwitchSourceHeader<cr>", { buffer = args.buf, desc = "Header / source" })
	end,
})

-- Debugger: F5 builds the current C file (as <Space>r does) and starts it under gdb, or
-- continues to the next breakpoint once running. <Space>b sets or clears a breakpoint on the
-- line, F10 steps over a line, F11 steps into a call, F12 steps out of the function, Shift+F5
-- stops. The panels open on start; <Space>u hides or shows them. In the panels, hovering a
-- variable shows its value; e on a variable in the Scopes panel edits it.
local function debug_start_or_continue()
	local dap = require("dap")
	if dap.session() then
		dap.continue()
		return
	end
	if vim.bo.filetype ~= "c" and vim.bo.filetype ~= "cpp" then
		dap.continue()
		return
	end
	vim.cmd("silent! write")
	local cmd, program, dir = c_build_command()
	local result = vim.system(cmd, { cwd = dir, text = true }):wait()
	if result.code ~= 0 then
		vim.notify("Build failed:\n" .. (result.stderr ~= "" and result.stderr or result.stdout), vim.log.levels.ERROR)
		return
	end
	dap.run({
		type = "gdb",
		request = "launch",
		name = "Debug " .. vim.fs.basename(program),
		program = program,
		cwd = dir,
		stopAtBeginningOfMainSubprogram = false,
	})
end

local dap_ready = false
local function setup_dap()
	if dap_ready then
		return
	end
	dap_ready = true
	local dap, dapui = require("dap"), require("dapui")
	require("nvim-dap-virtual-text")
	-- gdb 14+ speaks the debug adapter protocol itself. LeakSanitizer can't run under a
	-- debugger, so leak checks are off while debugging (still on with <Space>r).
	dap.adapters.gdb = {
		type = "executable",
		command = "gdb",
		args = {
			"--interpreter=dap",
			"--eval-command", "set print pretty on",
			"--eval-command", "set environment ASAN_OPTIONS=detect_leaks=0",
		},
	}
	dap.listeners.after.event_initialized["dapui"] = function() dapui.open() end
	vim.fn.sign_define("DapBreakpoint", { text = "●", texthl = "DiagnosticError" })
	vim.fn.sign_define("DapBreakpointCondition", { text = "◆", texthl = "DiagnosticWarn" })
	vim.fn.sign_define("DapStopped", { text = "▶", texthl = "DiagnosticOk", linehl = "Visual" })
end

local function with_dap(fn)
	return function()
		setup_dap()
		fn(require("dap"), require("dapui"))
	end
end

vim.keymap.set("n", "<F5>", with_dap(debug_start_or_continue), { desc = "Debug: start / continue" })
vim.keymap.set("n", "<S-F5>", with_dap(function(dap) dap.terminate() end), { desc = "Debug: stop" })
vim.keymap.set("n", "<F10>", with_dap(function(dap) dap.step_over() end), { desc = "Debug: step over" })
vim.keymap.set("n", "<F11>", with_dap(function(dap) dap.step_into() end), { desc = "Debug: step into" })
vim.keymap.set("n", "<F12>", with_dap(function(dap) dap.step_out() end), { desc = "Debug: step out" })
vim.keymap.set("n", "<leader>b", with_dap(function(dap) dap.toggle_breakpoint() end), { desc = "Breakpoint" })
vim.keymap.set("n", "<leader>B", with_dap(function(dap)
	dap.set_breakpoint(vim.fn.input("Stop when: "))
end), { desc = "Breakpoint with condition" })
vim.keymap.set("n", "<leader>u", with_dap(function(_, dapui) dapui.toggle() end), { desc = "Debugger panels" })

-- Cargo picks up every file in src/bin/, examples/, tests/ and benches/ on its own, but
-- rust-analyzer only reads that list at startup, so a file made later shows "not included in any
-- crates" with no completions. The first time such a file is opened or saved, rust-analyzer
-- reloads the project.
local cargo_target_files = {}
local function reload_rust_project(buf)
	local path = vim.api.nvim_buf_get_name(buf)
	local in_target_dir = path:match("/src/bin/[^/]+%.rs$") or path:match("/src/bin/[^/]+/main%.rs$")
		or path:match("/examples/.+%.rs$") or path:match("/tests/.+%.rs$") or path:match("/benches/.+%.rs$")
	if not in_target_dir or cargo_target_files[path] or vim.fn.filereadable(path) == 0 then
		return
	end
	local client = vim.lsp.get_clients({ bufnr = buf, name = "rust_analyzer" })[1]
	if client then
		cargo_target_files[path] = true
		client:request("rust-analyzer/reloadWorkspace", nil, function() end, buf)
	end
end
vim.api.nvim_create_autocmd("LspAttach", {
	callback = function(args) reload_rust_project(args.buf) end,
})
vim.api.nvim_create_autocmd("BufWritePost", {
	pattern = "*.rs",
	callback = function(args) reload_rust_project(args.buf) end,
})

-- <Space>i sorts imports and removes unused ones (TS/JS)
vim.api.nvim_create_autocmd("FileType", {
	pattern = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
	callback = function(args)
		vim.keymap.set("n", "<leader>i", function()
			vim.lsp.buf.code_action({ apply = true, context = { only = { "source.organizeImports" }, diagnostics = {} } })
		end, { buffer = args.buf, desc = "Organize imports" })
	end,
})

-- K shows a function's full signature and docs, gd jumps to its definition
vim.api.nvim_create_autocmd("LspAttach", {
	callback = function(args)
		vim.keymap.set("n", "gd", vim.lsp.buf.definition, { buffer = args.buf, desc = "Go to definition" })
		-- inline gray hints (parameter names, inferred types) start off; <Space>h shows/hides them
		vim.keymap.set("n", "<leader>h", function()
			vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = args.buf }), { bufnr = args.buf })
		end, { buffer = args.buf, desc = "Toggle inlay hints" })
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

-- Inside /** */ comments the built-in TS/JS indent pushed each new " * " line a full indent
-- right; this lines every " * " and " */" up one space in from the "/**", and leaves all
-- other lines to the built-in indent (kept in b:base_indentexpr).
function _G.doc_comment_indent()
	local prev = vim.fn.prevnonblank(vim.v.lnum - 1)
	local line = vim.fn.getline(prev)
	if line:match("^%s*/%*") and not line:match("%*/") then
		return vim.fn.indent(prev) + 1 -- first line under "/**"
	end
	if line:match("^%s*%*") and not line:match("^%s*%*/") and not line:match("%*/%s*$") then
		return vim.fn.indent(prev) -- the next " * " line
	end
	if line:match("^%s*%*/") then
		return math.max(vim.fn.indent(prev) - 1, 0) -- the code right after " */"
	end
	return vim.fn.eval(vim.b.base_indentexpr)
end

vim.api.nvim_create_autocmd("FileType", {
	pattern = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
	callback = function()
		vim.opt_local.includeexpr = "v:lua.import_path(v:fname)"
		vim.opt_local.suffixesadd = { ".ts", ".tsx", ".js", ".jsx", "/index.ts", "/index.tsx" }
		-- 2 spaces per indent, like prettier (the projects' formatter), instead of 8-wide tabs
		vim.opt_local.expandtab = true
		vim.opt_local.shiftwidth = 2
		vim.opt_local.tabstop = 2
		-- /** */ comments continue as aligned " * " lines (see doc_comment_indent above)
		if vim.bo.indentexpr ~= "" and vim.b.base_indentexpr == nil then
			vim.b.base_indentexpr = vim.bo.indentexpr
			vim.opt_local.indentexpr = "v:lua.doc_comment_indent()"
		end
	end,
})
