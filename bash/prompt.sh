# The prompt: peach path, grey $ (colors from wezterm/wezterm.lua). install.sh makes ~/.bashrc load this.
case "$TERM" in
  xterm-color | *-256color | wezterm)
    PS1='${debian_chroot:+($debian_chroot)}\[\e[38;2;255;196;160m\]\w\[\e[0m\] \[\e[38;2;173;173;173m\]\$\[\e[0m\] '
    # The window title, which WezTerm's tabs shorten to the folder's name
    PS1='\[\e]0;${debian_chroot:+($debian_chroot)}\u@\h: \w\a\]'"$PS1"
    ;;
esac
