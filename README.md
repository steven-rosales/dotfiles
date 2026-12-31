# dotfiles

Neovim, WezTerm, the bash prompt, Claude Code's colors, and `pdfview`, a PDF reader for the terminal.

## New machine

```sh
git clone https://github.com/steven-rosales/dotfiles ~/dotfiles
~/dotfiles/install.sh
```

On Windows, run it inside WSL. It copies the WezTerm config to `C:\Users\<you>\.wezterm.lua`.
Install WezTerm itself with `winget install wez.wezterm`.

On Linux, install WezTerm from https://wezterm.org/install/linux.html, and Node for the TypeScript
language server and markdown math.

`install.sh` installs what's missing:
- git, curl, unzip, gcc, ripgrep, poppler and Neovim 0.10+, using apt, pacman, dnf or brew;
- uv, then the reader's Python with PyMuPDF and numpy;
- latex2text (pylatexenc) and the LaTeX treesitter parser, for math in markdown (the parser needs npm);
- on Windows, JetBrainsMono Nerd Font, set as Windows Terminal's font so file icons show.

Mason installs the Rust and TypeScript language servers the first time nvim starts.

It then links the configs into place, moving any old file aside rather than deleting it.
It is safe to run again.

## Where things live

| Here | Linked to |
| --- | --- |
| `nvim/` | `~/.config/nvim` |
| `bin/pdfview`, `bin/book`, `bin/latex-unicode` | `~/.local/bin/` |
| `wezterm/wezterm.lua` | `~/.config/wezterm/wezterm.lua`, or copied to `C:\Users\<you>\.wezterm.lua` on Windows |
| `bash/prompt.sh` | loaded by a line in `~/.bashrc` |
| `claude/themes/opencode.json` | `~/.claude/themes/opencode.json` |
| `claude/mods/editor-colors/` | `~/.claude/skills/editor-colors` |

On Windows the WezTerm config is a copy. Edit it here, then run `./install.sh` again.

## Claude Code's code colors

`claude/mods/editor-colors` draws Claude Code's code blocks and diffs with the colors of your nvim: it
runs nvim in the background to read them, so new sessions follow whatever theme nvim has. Code it can't
color (no treesitter parser for the language, no nvim) keeps Claude Code's own colors.
To turn it off, delete `~/.claude/skills/editor-colors`.

## Reader

- `book` opens `~/sandbox/books`; set `BOOKS=...` to read a different folder.
- `pdfview file.pdf` opens a single book.
- Press `?` while reading to see the keys.
- Reading positions are saved in `~/.local/state/pdfview/`, which is not in this repo.
- If the reader's Python breaks: `rm -rf ~/.local/share/pdfview/venv && ./install.sh`.
