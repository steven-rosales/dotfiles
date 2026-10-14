-- Set leader key to Space
vim.g.mapleader = " "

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
		opts = {},
	},

	-- Autocompletion
	{
		"saghen/blink.cmp",
		version = "1.*",
		dependencies = { "rafamadriz/friendly-snippets" },
		opts = {},
	},

	-- Syntax highlighting
	{
		"nvim-treesitter/nvim-treesitter",
		branch = "master",
		lazy = false,
		build = ":TSUpdate",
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

	-- Formatter
	{ "stevearc/conform.nvim", opts = {} },
	
	-- Git indicators
	{ "lewis6991/gitsigns.nvim", opts = {} },

	-- Keybinding hints
	{
		"folke/which-key.nvim",
		event = "VeryLazy",
		opts = {},
	},
})

-- Enable the theme
vim.cmd.colorscheme("catppuccin")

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
