#!/usr/bin/env bash
# Remove RetroSpace. --purge also deletes ~/.config/retrospace and logs.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/common.sh"
PURGE=0; [[ "${1:-}" == "--purge" ]] && PURGE=1

pkill -x RetroSpace 2>/dev/null || true
if [[ -f "$AGENT" ]]; then launchctl bootout "gui/$(id -u)" "$AGENT" 2>/dev/null || true; rm -f "$AGENT"; echo "removed login item"; fi
rm -rf "$APP_DEST" && echo "removed $APP_DEST"

YABAI=$(find_bin yabai)
if [[ -n "$YABAI" ]]; then
  "$YABAI" -m rule --remove retrospace >/dev/null 2>&1 || true
  "$YABAI" -m signal --remove retrospace_focus >/dev/null 2>&1 || true
fi

for n in yabai skhd; do
  f=$(find_rc "$n")
  if [[ -n "$f" ]] && grep -qF "$MARK_BEGIN" "$f"; then
    backup "$f"
    sed -i '' "/$MARK_BEGIN/,/$MARK_END/d" "$f"
    echo "removed retrospace block from $f"
  fi
done

if (( PURGE )); then rm -rf "$CONFIG_DIR" "$HOME/Library/Logs/RetroSpace"; echo "purged config and logs"; fi
echo "RetroSpace uninstalled."
