# Shared helpers for RetroSpace scripts (sourced, not executed).
MARK_BEGIN="# >>> retrospace >>>"
MARK_END="# <<< retrospace <<<"
APP_DEST="$HOME/Applications/RetroSpace.app"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/retrospace"
AGENT="$HOME/Library/LaunchAgents/com.retrospace.app.plist"

find_bin() { # find_bin yabai
  for p in "/opt/homebrew/bin/$1" "/usr/local/bin/$1" "/run/current-system/sw/bin/$1"; do
    [[ -x "$p" ]] && { echo "$p"; return; }
  done
  command -v "$1" 2>/dev/null || true
}
find_rc() { # find_rc yabai|skhd -> existing config path (or empty)
  local n=$1
  for p in "$HOME/.${n}rc" "${XDG_CONFIG_HOME:-$HOME/.config}/$n/${n}rc"; do
    [[ -f "$p" ]] && { echo "$p"; return; }
  done
}

YABAI_BLOCK=$(cat <<'B'
# >>> retrospace >>>
# RetroSpace: never tile the switcher panel
yabai -m rule --add label=retrospace app="^RetroSpace$" manage=off
# Optional: event-driven MRU ordering (no polling). Remove these two lines if unwanted.
yabai -m signal --add label=retrospace_focus event=window_focused \
  action='echo "$YABAI_WINDOW_ID" > "$HOME/Library/Caches/com.retrospace.focus"; /usr/bin/notifyutil -p com.retrospace.focus'
# <<< retrospace <<<
B
)

SKHD_BLOCK=$(cat <<'B'
# >>> retrospace >>>
# RetroSpace: Hyper+8 toggles the switcher (starts it if not running)
hyper - 8 : /usr/bin/pgrep -xq RetroSpace && /usr/bin/notifyutil -p com.retrospace.toggle || /usr/bin/open -a "$HOME/Applications/RetroSpace.app"
# <<< retrospace <<<
B
)

backup() { local f=$1 b; b="$f.bak.$(date +%Y%m%d-%H%M%S)"; cp -p "$f" "$b"; echo "  backup: $b"; }
