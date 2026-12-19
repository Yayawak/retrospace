#!/usr/bin/env bash
# Install RetroSpace to ~/Applications.
#   --configure   append the yabai rule + skhd binding to your rc files (backs them up first)
#   --login       start RetroSpace (hidden) at login via a LaunchAgent
#   --universal   build arm64 + x86_64
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/common.sh"

CONFIGURE=0; LOGIN=0; BUILD_ARGS=()
for a in "$@"; do case "$a" in
  --configure) CONFIGURE=1 ;;
  --login) LOGIN=1 ;;
  --universal) BUILD_ARGS=(--universal) ;;
  *) echo "unknown option: $a"; exit 1 ;;
esac; done

"$ROOT/build.sh" ${BUILD_ARGS[@]+"${BUILD_ARGS[@]}"}

echo "==> Installing to $APP_DEST"
pkill -x RetroSpace 2>/dev/null || true
mkdir -p "$HOME/Applications"
rm -rf "$APP_DEST"
cp -R "$ROOT/build/RetroSpace.app" "$APP_DEST"

if [[ ! -f "$CONFIG_DIR/config.json" ]]; then
  mkdir -p "$CONFIG_DIR"
  cp "$ROOT/config/config.example.json" "$CONFIG_DIR/config.json"
  echo "==> Wrote default config: $CONFIG_DIR/config.json"
fi

YABAI=$(find_bin yabai)
if [[ -n "$YABAI" ]] && "$YABAI" -m query --displays >/dev/null 2>&1; then
  "$YABAI" -m rule --remove retrospace >/dev/null 2>&1 || true
  "$YABAI" -m rule --add label=retrospace app="^RetroSpace$" manage=off && echo "==> Applied yabai rule for this session"
fi

if (( CONFIGURE )); then
  echo "==> Updating configs (with backups)"
  YRC=$(find_rc yabai); SRC=$(find_rc skhd)
  if [[ -n "$YRC" ]]; then
    if grep -qF "$MARK_BEGIN" "$YRC"; then echo "  $YRC already has a retrospace block"; else
      backup "$YRC"; printf '\n%s\n' "$YABAI_BLOCK" >> "$YRC"; echo "  updated $YRC"; fi
  else echo "  no yabairc found; add the yabai block manually (see below)"; fi
  if [[ -n "$SRC" ]]; then
    if grep -qF "$MARK_BEGIN" "$SRC"; then echo "  $SRC already has a retrospace block"
    elif grep -Eq '^[[:space:]]*hyper[[:space:]]*-[[:space:]]*8[[:space:]]*:' "$SRC"; then
      echo "  ! $SRC already binds 'hyper - 8'. Not changing it; resolve manually:"; grep -En 'hyper[[:space:]]*-[[:space:]]*8' "$SRC"
    else backup "$SRC"; printf '\n%s\n' "$SKHD_BLOCK" >> "$SRC"; echo "  updated $SRC (skhd reloads automatically)"; fi
  else echo "  no skhdrc found; add the skhd block manually (see below)"; fi
  if [[ -n "$YABAI" && -n "$YRC" ]]; then
    "$YABAI" -m signal --remove retrospace_focus >/dev/null 2>&1 || true
    "$YABAI" -m signal --add label=retrospace_focus event=window_focused \
      action='echo "$YABAI_WINDOW_ID" > "$HOME/Library/Caches/com.retrospace.focus"; /usr/bin/notifyutil -p com.retrospace.focus' \
      >/dev/null 2>&1 || true
  fi
else
  cat <<MSG

==> Add these to your configs yourself (or re-run with --configure, which backs them up first)

--- yabairc ---
$YABAI_BLOCK

--- skhdrc ---
$SKHD_BLOCK
MSG
fi

if (( LOGIN )); then
  mkdir -p "$(dirname "$AGENT")"
  cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.retrospace.app</string>
  <key>ProgramArguments</key><array><string>$APP_DEST/Contents/MacOS/RetroSpace</string><string>--background</string></array>
  <key>RunAtLoad</key><true/>
  <key>ProcessType</key><string>Interactive</string>
</dict></plist>
PLIST
  launchctl bootout "gui/$(id -u)" "$AGENT" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$AGENT" && echo "==> Login item installed ($AGENT)"
else
  open -g "$APP_DEST" --args --background
fi
echo "==> Done. Press Hyper+8 (after the skhd binding is in place)."
