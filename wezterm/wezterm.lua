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

-- Look: the same colors as Neovim (nvim/init.lua): Catppuccin Mocha, each a touch lighter, on neutral greys.
-- Also used by the status line (nvim/lua/lualine/themes/terminal.lua), bin/book, the prompt
-- (bash/prompt.sh) and Claude Code (claude/themes/opencode.json), so change them together.
local c = {
  background = "#1a1a1a",
  foreground = "#ffffff",
  peach = "#ffc4a0",
  red = "#ff99b5",
  green = "#b3f0ae",
  yellow = "#fbe1ac",
  blue = "#9bc1ff",
  mauve = "#d6b5ff",
  sky = "#96e9f8",
  grey = "#adadad", -- dim text, the same grey as comments in Neovim
  bright_black = "#5f5f5f", -- some programs fill backgrounds with this, so it stays dark
  border = "#808080",
  black = "#0a0a0a",
  -- the tab bar
  bar = "#242424",
  bar_line = "#343434",
  bar_text = "#adadad",
}

config.colors = {
  background = c.background,
  foreground = c.foreground,
  cursor_bg = c.foreground,
  cursor_border = c.foreground,
  cursor_fg = c.background,
  selection_bg = c.peach,
  selection_fg = c.background,
  split = c.border,
  scrollbar_thumb = c.bar_line,
  --       black    red    green    yellow    blue    magenta  cyan   white
  ansi = { c.black, c.red, c.green, c.yellow, c.blue, c.mauve, c.sky, c.foreground },
  brights = { c.bright_black, c.red, c.green, c.yellow, c.blue, c.mauve, c.sky, c.foreground },
  tab_bar = {
    background = c.bar,
    active_tab = { bg_color = c.background, fg_color = c.foreground },
    inactive_tab = { bg_color = c.bar, fg_color = c.bar_text },
    inactive_tab_edge = c.bar_line,
    inactive_tab_hover = { bg_color = c.bar_line, fg_color = c.foreground },
    new_tab = { bg_color = c.bar, fg_color = c.bar_text },
    new_tab_hover = { bg_color = c.bar_line, fg_color = c.foreground },
  },
}
config.window_background_opacity = 1.0

-- JetBrains Mono (built into WezTerm): straight, even letters. Extra fonts can go in ~/.wezterm-fonts
config.font_dirs = { wezterm.home_dir .. "/.wezterm-fonts" }
config.font = wezterm.font("JetBrains Mono", { weight = "Bold" })
-- Dim text is the theme's grey
config.font_rules = {
  { intensity = "Half", italic = false, font = wezterm.font("JetBrains Mono", { weight = "Bold", foreground = c.grey }) },
}
config.font_size = 12
config.line_height = 1.1

-- Straight, even text: snap letters to the pixel grid (WezTerm turns hinting off by default)
config.freetype_load_flags = "DEFAULT"
config.freetype_load_target = "Normal"

-- Breathing room around the text, and a hairline around the window
config.window_padding = { left = 20, right = 20, top = 16, bottom = 10 }
config.window_frame = {
  -- Tab names: a little smaller than the terminal's text. Ctrl+= doesn't change this size.
  font = wezterm.font("JetBrains Mono", { weight = "Bold" }),
  font_size = 13,
  active_titlebar_bg = c.bar,
  inactive_titlebar_bg = c.bar,
  active_titlebar_fg = c.foreground,
  inactive_titlebar_fg = c.bar_text,
  button_bg = c.bar,
  button_fg = c.bar_text,
  button_hover_bg = c.bar_line,
  button_hover_fg = c.foreground,
  border_left_width = "1px",
  border_right_width = "1px",
  border_top_height = "1px",
  border_bottom_height = "1px",
  border_left_color = c.bar_line,
  border_right_color = c.bar_line,
  border_top_color = c.bar,
  border_bottom_color = c.bar_line,
}

-- The tab bar doubles as the title bar. Drag the window by its empty part.
-- Only the "fancy" bar can have its own text size.
config.use_fancy_tab_bar = true
config.hide_tab_bar_if_only_one_tab = not is_windows
config.tab_max_width = 22

-- Minimize, maximize and close on the right, as in other Windows apps
if is_windows then
  config.window_decorations = "INTEGRATED_BUTTONS|RESIZE"
  config.integrated_title_button_alignment = "Right"
  config.integrated_title_buttons = { "Hide", "Maximize", "Close" }
  config.integrated_title_button_style = "Windows"
end

-- Every tab is the same width, with its name centered. All of them shrink together when space runs out.
-- A peach dot means Claude is working there.
-- The bar shrinks its tabs but not their names, so work out how many letters fit: a letter is about
-- 10 pixels wide at this size, and each tab needs about 72 for its × and margins.
local function letters_per_tab(tabs, panes, max_width)
  local right, pixels = 0, 0
  for _, p in ipairs(panes) do
    if p.left + p.width > right then
      right = p.left + p.width
      pixels = right * p.pixel_width / p.width
    end
  end
  if pixels == 0 then
    return max_width
  end
  return math.max(math.min(max_width, math.floor((pixels / #tabs - 72) / 10)), 3)
end

wezterm.on("format-tab-title", function(tab, tabs, panes, _, hover, max_width)
  local title = tab.tab_title ~= "" and tab.tab_title or tab.active_pane.title
  if title == "wslhost.exe" or title == "wsl.exe" then
    title = wsl_distro -- a new tab, before the shell has named it
  end
  -- Claude Code starts its title with a braille spinner while working and a star when idle
  local working = title:find("^\xe2[\xa0-\xa3][\x80-\xbf] ")
  title = title:gsub("^\xe2[\x80-\xbf][\x80-\xbf]%s+", "")
  -- "you@host: ~/code/project" becomes "project"
  local path = title:match("^[%w_.-]+@[%w_.-]+: (.+)$")
  if path then
    title = path == "~" and "Home" or path:match("([^/]+)/*$") or path
  end

  local dot = working and "● " or ""
  local width = letters_per_tab(tabs, panes, math.min(max_width, config.tab_max_width))
  local room = math.max(width - 2 - (working and 2 or 0), 1)
  if wezterm.column_width(title) > room then
    title = wezterm.truncate_right(title, room - 1):gsub("%s+$", "") .. "…"
  end
  local gap = math.max(width - wezterm.column_width(title) - (working and 2 or 0), 0)
  local left = math.floor(gap / 2)
  local bg = tab.is_active and c.background or hover and c.bar_line or c.bar
  return {
    { Background = { Color = bg } },
    { Foreground = { Color = c.bar_text } }, -- the tab's × takes this first color
    { Text = string.rep(" ", left) },
    { Foreground = { Color = c.peach } },
    { Text = dot },
    { Foreground = { Color = (tab.is_active or hover) and c.foreground or c.bar_text } },
    { Text = title .. string.rep(" ", gap - left) },
  }
end)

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
