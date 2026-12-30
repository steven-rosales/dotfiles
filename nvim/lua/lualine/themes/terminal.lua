-- Status line in the terminal's colors (~/dotfiles/wezterm/wezterm.lua); init.lua picks it by name
local function mode(color)
	return {
		a = { fg = "#0a0a0a", bg = color, gui = "bold" },
		b = { fg = color, bg = "#323232" },
		c = { fg = "#ffffff", bg = "NONE" },
	}
end

return {
	normal = mode("#ffc4a0"),
	insert = mode("#b3f0ae"),
	visual = mode("#d6b5ff"),
	replace = mode("#ff99b5"),
	command = mode("#96e9f8"),
	terminal = mode("#b3f0ae"),
	inactive = {
		a = { fg = "#808080", bg = "NONE" },
		b = { fg = "#808080", bg = "NONE" },
		c = { fg = "#808080", bg = "NONE" },
	},
}
