#!/usr/bin/env bash
# Set up these dotfiles on this machine. Safe to run again: it only does what's missing.
#
#   git clone https://github.com/steven-rosales/dotfiles ~/dotfiles && ~/dotfiles/install.sh
#
# Works on Ubuntu/Debian (also inside WSL), Arch, Fedora and macOS (Homebrew).
set -euo pipefail

DOT="$(cd "$(dirname "$0")" && pwd)"
VENV="$HOME/.local/share/pdfview/venv"
BIN="$HOME/.local/bin"
say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
note() { printf '\033[1;33m  !\033[0m %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
SUDO=""
[ "$(id -u)" -ne 0 ] && SUDO="sudo"
is_wsl=false
{ [ -n "${WSL_DISTRO_NAME:-}" ] || have wslpath; } && is_wsl=true

# Put src at dst as a link; anything already there is moved aside, not deleted
link() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    return
  fi
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    local backup="$dst.backup-$(date +%Y%m%d-%H%M%S)"
    mv "$dst" "$backup"
    note "moved your old $dst to $backup"
  fi
  ln -s "$src" "$dst"
  say "linked $dst"
}

# 1. System packages: git, curl, unzip, a C compiler (for treesitter), ripgrep (for search), pdftotext
missing=()
for tool in git curl unzip gcc rg pdftotext; do
  have "$tool" || missing+=("$tool")
done
if [ ${#missing[@]} -gt 0 ]; then
  say "installing ${missing[*]}"
  pkgs=()
  for tool in "${missing[@]}"; do
    case "$tool" in
      rg) pkgs+=(ripgrep) ;;
      pdftotext) if have apt-get || have dnf; then pkgs+=(poppler-utils); else pkgs+=(poppler); fi ;;
      *) pkgs+=("$tool") ;;
    esac
  done
  if have apt-get; then
    $SUDO apt-get update -q && $SUDO apt-get install -y -q "${pkgs[@]}"
  elif have pacman; then
    $SUDO pacman -Syu --needed --noconfirm "${pkgs[@]}"
  elif have dnf; then
    $SUDO dnf install -y "${pkgs[@]}"
  elif have brew; then
    brew install "${pkgs[@]}"
  else
    note "install these yourself, then run this again: ${pkgs[*]}"
    exit 1
  fi
fi

# 2. Neovim 0.10 or newer (Ubuntu's own package is too old, so there it comes from GitHub)
nvim_ok() {
  have nvim && nvim --version | head -1 | grep -qE 'v0\.(1[0-9]|[2-9][0-9])|v[1-9]'
}
if ! nvim_ok; then
  say "installing Neovim"
  if have pacman; then
    $SUDO pacman -S --needed --noconfirm neovim
  elif have brew; then
    brew install neovim
  elif have dnf; then
    $SUDO dnf install -y neovim
  else
    arch="$(uname -m)"; [ "$arch" = aarch64 ] && arch=arm64
    mkdir -p "$HOME/.local/opt"
    curl -fsSL "https://github.com/neovim/neovim/releases/latest/download/nvim-linux-$arch.tar.gz" |
      tar -xz -C "$HOME/.local/opt"
    mkdir -p "$BIN"
    ln -sf "$HOME/.local/opt/nvim-linux-$arch/bin/nvim" "$BIN/nvim"
  fi
fi

# 3. ~/.local/bin on PATH (Ubuntu does this already; Arch doesn't)
case ":$PATH:" in
  *":$BIN:"*) ;;
  *)
    for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
      if [ -f "$rc" ] && ! grep -q 'dotfiles: ~/.local/bin' "$rc"; then
        printf '\nexport PATH="$HOME/.local/bin:$PATH"  # dotfiles: ~/.local/bin\n' >>"$rc"
        say "added ~/.local/bin to PATH in $rc (open a new terminal)"
      fi
    done
    export PATH="$BIN:$PATH"
    ;;
esac

# 4. uv, which builds the reader's own Python
if ! have uv; then
  say "installing uv"
  curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
fi

# 5. The PDF reader's Python (PyMuPDF + numpy), on a Python that uv manages,
#    so a system upgrade can't break it. To rebuild: rm -rf ~/.local/share/pdfview/venv; ./install.sh
if ! "$VENV/bin/python" -c "import pymupdf, numpy" >/dev/null 2>&1; then
  say "building the reader's Python in $VENV"
  rm -rf "$VENV"
  uv venv --quiet --managed-python --python 3.12 "$VENV"
  uv pip install --quiet --python "$VENV/bin/python" -r "$DOT/pdfview/requirements.txt"
fi

# latex2text, which turns $...$ math in markdown into Unicode (bin/latex-unicode wraps it)
if ! have latex2text; then
  say "installing latex2text"
  uv tool install --quiet pylatexenc
fi

# clang-format, nvim's formatter for C on save (Mason's copy needs pip, which Ubuntu's python lacks)
if ! have clang-format; then
  say "installing clang-format"
  uv tool install --quiet clang-format
fi

# 6. Link the configs and scripts into place
link "$DOT/nvim" "$HOME/.config/nvim"
link "$DOT/bin/pdfview" "$BIN/pdfview"
link "$DOT/bin/book" "$BIN/book"
link "$DOT/bin/latex-unicode" "$BIN/latex-unicode"

# The bash prompt
if ! grep -q 'dotfiles: prompt' "$HOME/.bashrc" 2>/dev/null; then
  printf '\n[ -f "%s" ] && . "%s"  # dotfiles: prompt\n' "$DOT/bash/prompt.sh" "$DOT/bash/prompt.sh" >>"$HOME/.bashrc"
  say "added the prompt to ~/.bashrc (open a new terminal)"
fi

# Claude Code's colors. Its settings file isn't in this repo; only the theme is set in it, and only
# if you haven't picked one there.
link "$DOT/claude/themes/opencode.json" "$HOME/.claude/themes/opencode.json"
# Code blocks and diffs in nvim's colors: Claude Code loads the mods it finds in its skills folder
link "$DOT/claude/mods/editor-colors" "$HOME/.claude/skills/editor-colors"
if have python3; then
  python3 - "$HOME/.claude/settings.json" <<'EOF' || note "couldn't set Claude Code's theme; pick it with /theme"
import json, os, sys
path = sys.argv[1]
settings = {}
if os.path.exists(path):
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
if "theme" not in settings:
    settings["theme"] = "custom:opencode"
    with open(path, "w", encoding="utf-8") as f:
        json.dump(settings, f, indent=2, ensure_ascii=False)
        f.write("\n")
EOF
fi

# 7. WezTerm: on Windows (from WSL) copy the config to your Windows home; elsewhere link it
if $is_wsl; then
  winprofile="$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')"
  winhome="$(wslpath "$winprofile")"
  target="$winhome/.wezterm.lua"
  generated="$(sed -e "s|^local wsl_distro = .*|local wsl_distro = \"${WSL_DISTRO_NAME:-Ubuntu}\"|" \
    -e "s|^local wsl_home = .*|local wsl_home = \"$HOME\"|" "$DOT/wezterm/wezterm.lua")"
  if [ ! -f "$target" ] || [ "$(cat "$target")" != "$generated" ]; then
    if [ -f "$target" ]; then
      backup="$target.backup-$(date +%Y%m%d-%H%M%S)"
      cp "$target" "$backup"
      note "saved your old WezTerm config as $backup"
    fi
    printf '%s\n' "$generated" >"$target"
    say "wrote $target"
  fi
  have wezterm.exe || note "WezTerm isn't installed on Windows: run  winget install wez.wezterm  in PowerShell"

  # JetBrainsMono Nerd Font for Windows Terminal, so nvim's file icons show instead of question marks
  fonts="$winhome/AppData/Local/Microsoft/Windows/Fonts"
  if [ ! -f "$fonts/JetBrainsMonoNerdFont-Regular.ttf" ]; then
    say "installing JetBrainsMono Nerd Font on Windows"
    tmp="$(mktemp -d)"
    curl -fsSL https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz |
      tar -xJ -C "$tmp" JetBrainsMonoNerdFont-{Regular,Bold,Italic,BoldItalic}.ttf
    mkdir -p "$fonts"
    cp "$tmp"/*.ttf "$fonts/"
    rm -rf "$tmp"
    (cd /mnt/c && powershell.exe -NoProfile -Command '
      $key = "HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts"
      foreach ($style in "Regular","Bold","Italic","BoldItalic") {
        $name = "JetBrainsMono Nerd Font $(if ($style -eq "BoldItalic") {"Bold Italic"} else {$style}) (TrueType)"
        $file = "$env:LOCALAPPDATA\Microsoft\Windows\Fonts\JetBrainsMonoNerdFont-$style.ttf"
        New-ItemProperty -Path $key -Name $name -Value $file -PropertyType String -Force | Out-Null
      }') >/dev/null
  fi
  terminal="$(ls "$winhome"/AppData/Local/Packages/Microsoft.WindowsTerminal_*/LocalState/settings.json 2>/dev/null | head -1)"
  if [ -n "$terminal" ] && ! grep -q "JetBrainsMono Nerd Font" "$terminal"; then
    cp "$terminal" "$terminal.backup-$(date +%Y%m%d-%H%M%S)"
    python3 - "$terminal" <<'EOF'
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    settings = json.load(f)
defaults = settings.setdefault("profiles", {}).setdefault("defaults", {})
defaults.setdefault("font", {})["face"] = "JetBrainsMono Nerd Font"
with open(path, "w", encoding="utf-8") as f:
    json.dump(settings, f, indent=4, ensure_ascii=False)
EOF
    say "set Windows Terminal's font to JetBrainsMono Nerd Font (close and reopen it)"
  fi
else
  link "$DOT/wezterm/wezterm.lua" "$HOME/.config/wezterm/wezterm.lua"
  have wezterm || note "WezTerm isn't installed: see https://wezterm.org/install/linux.html (Arch: pacman -S wezterm)"
fi

# 8. Neovim plugins, at the versions in nvim/lazy-lock.json
say "installing Neovim plugins"
nvim --headless "+Lazy! restore" +qa >/dev/null 2>&1 || note "plugin install had trouble; open nvim and run :Lazy"

# The LaTeX treesitter parser for markdown math has to be generated from its grammar, which
# takes the tree-sitter CLI from npm. Mason installs the Rust and TS language servers when
# nvim first starts; the TS one needs npm too.
if have npm; then
  if [ ! -f "$HOME/.local/share/nvim/lazy/nvim-treesitter/parser/latex.so" ]; then
    have tree-sitter || npm install -g --silent tree-sitter-cli
    say "building the LaTeX parser"
    nvim --headless "+TSInstallSync latex" +qa >/dev/null 2>&1 || note "LaTeX parser build failed; in nvim run :TSInstall latex"
  fi
else
  note "npm is missing (install Node, e.g. with nvm): markdown math and the TypeScript language server need it"
fi

# 9. Books
books="${BOOKS:-$HOME/sandbox/books}"
[ -d "$books" ] || note "put your PDFs in $books (or set BOOKS=...), then run: book"

say "done"
