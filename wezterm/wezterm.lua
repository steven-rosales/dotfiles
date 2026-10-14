-- Kept in ~/dotfiles (wezterm/wezterm.lua). On Windows, ./install.sh copies it to
-- C:\Users\<you>\.wezterm.lua, so edit the dotfiles copy and run ./install.sh again.
local wezterm = require("wezterm")
local config = wezterm.config_builder()

local is_windows = wezterm.target_triple:find("windows") ~= nil
-- install.sh fills these in with your WSL distro and Linux home when it copies this file
local wsl_distro = "Ubuntu"
local wsl_home = "/home/steven"
local home = is_windows and wsl_home or wezterm.home_dir

if is_windows then
  -- Open straight into Ubuntu (WSL) instead of Command Prompt
  config.default_domain = "WSL:" .. wsl_distro

  -- Start Ubuntu in your Linux home folder (~) instead of C:\Users\<you>
  local wsl_domains = wezterm.default_wsl_domains()
  for _, dom in ipairs(wsl_domains) do
    dom.default_cwd = "~"
  end
  config.wsl_domains = wsl_domains
end

-- Same palette as the old Windows Terminal (Catppuccin Macchiato)
config.color_scheme = "Catppuccin Macchiato"

-- See-through window, with Windows 11's blurred Acrylic backdrop on Windows
config.window_background_opacity = 0.6
if is_windows then
  config.win32_system_backdrop = "Acrylic"
end

-- JetBrains Mono (built into WezTerm): straight, even letters. Extra fonts can go in ~/.wezterm-fonts
config.font_dirs = { wezterm.home_dir .. "/.wezterm-fonts" }
config.font = wezterm.font("JetBrains Mono", { weight = "Bold" })
config.font_size = 12
config.line_height = 1.1

-- Straight, even text: snap letters to the pixel grid (WezTerm turns hinting off by default)
config.freetype_load_flags = "DEFAULT"
config.freetype_load_target = "Normal"

-- Breathing room around the text
config.window_padding = { left = 14, right = 14, top = 10, bottom = 8 }

-- Slim tab bar in the theme's colors, hidden when there's only one tab
config.use_fancy_tab_bar = false
config.hide_tab_bar_if_only_one_tab = true
config.tab_bar_at_bottom = true

-- Cursor
config.default_cursor_style = "BlinkingBar"
config.cursor_blink_rate = 600

-- New tabs and split panes always open in your home folder (Ubuntu on Windows, even from a PowerShell tab)
local act = wezterm.action
local new_tab = act.SpawnCommandInNewTab({ domain = "DefaultDomain", cwd = home })
local split_right = act.SplitHorizontal({ domain = "DefaultDomain", cwd = home })
local split_down = act.SplitVertical({ domain = "DefaultDomain", cwd = home })
config.keys = {
  { key = "t", mods = "CTRL|SHIFT", action = new_tab },
  { key = "t", mods = "SUPER", action = new_tab },
  { key = "%", mods = "CTRL|ALT", action = split_right },
  { key = "%", mods = "CTRL|SHIFT|ALT", action = split_right },
  { key = "5", mods = "CTRL|SHIFT|ALT", action = split_right },
  { key = '"', mods = "CTRL|ALT", action = split_down },
  { key = '"', mods = "CTRL|SHIFT|ALT", action = split_down },
  { key = "'", mods = "CTRL|SHIFT|ALT", action = split_down },
}

-- The "+" on the tab bar opens Ubuntu too (right-click still shows the menu)
wezterm.on("new-tab-button-click", function(window, pane, button)
  if button == "Left" then
    window:perform_action(new_tab, pane)
    return false
  end
end)

return config
