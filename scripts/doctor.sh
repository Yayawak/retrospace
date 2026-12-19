#!/usr/bin/env bash
# Inspect the local environment RetroSpace depends on. Read-only.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/common.sh"
ok(){ printf '  \033[32m✓\033[0m %s\n' "$*"; }; warn(){ printf '  \033[33m!\033[0m %s\n' "$*"; }

echo "System"
ok "macOS $(sw_vers -productVersion) ($(uname -m))"
if command -v swift >/dev/null; then ok "$(swift --version 2>&1 | head -1)"; else warn "swift missing: xcode-select --install"; fi
echo "SIP: $(csrutil status 2>/dev/null | sed 's/System Integrity Protection status: //')"

echo; echo "yabai"
Y=$(find_bin yabai)
if [[ -z "$Y" ]]; then warn "yabai not found"; else
  ok "$Y ($("$Y" --version 2>&1))"
  if "$Y" -m query --displays >/dev/null 2>&1; then
    ok "yabai responding: $("$Y" -m query --displays | /usr/bin/python3 -c 'import json,sys;print(len(json.load(sys.stdin)))' 2>/dev/null) display(s), $("$Y" -m query --spaces | /usr/bin/python3 -c 'import json,sys;print(len(json.load(sys.stdin)))' 2>/dev/null) space(s), $("$Y" -m query --windows | /usr/bin/python3 -c 'import json,sys;print(len(json.load(sys.stdin)))' 2>/dev/null) window(s)"
    "$Y" -m query --windows | /usr/bin/python3 -c '
import json,sys
w=json.load(sys.stdin)
keys=sorted(w[0].keys()) if w else []
print("    window keys:", ", ".join(keys))
for x in w[:8]: print("    #%s  S%s D%s  %-20s %s" % (x.get("id"),x.get("space"),x.get("display"),x.get("app","")[:20],x.get("title","")[:50]))
' 2>/dev/null
  else warn "yabai not responding (yabai --start-service ?)"; fi
  R=$(find_rc yabai); [[ -n "$R" ]] && ok "config: $R" || warn "no yabairc found"
  [[ -n "$R" ]] && grep -qF "$MARK_BEGIN" "$R" && ok "retrospace block present in yabairc"
  if [[ -n "$R" ]] && grep -q "load-sa" "$R"; then ok "yabairc loads the scripting addition (direct Space switching available)"
  else warn "no 'load-sa' in yabairc: RetroSpace will rely on macOS to switch Spaces when focusing"; fi
fi

echo; echo "skhd"
S=$(find_bin skhd)
if [[ -z "$S" ]]; then warn "skhd not found"; else
  ok "$S ($("$S" --version 2>&1))"
  pgrep -xq skhd && ok "skhd running" || warn "skhd not running (skhd --start-service)"
  R=$(find_rc skhd); [[ -n "$R" ]] && ok "config: $R" || warn "no skhdrc found"
  if [[ -n "$R" ]]; then
    grep -En 'hyper[[:space:]]*-[[:space:]]*8[[:space:]]*:' "$R" | grep -v notifyutil | sed 's/^/    conflicting binding: /' || true
    grep -qF "$MARK_BEGIN" "$R" && ok "retrospace binding present"
  fi
fi

echo; echo "RetroSpace"
[[ -d "$APP_DEST" ]] && ok "installed: $APP_DEST" || warn "not installed (scripts/install.sh)"
pgrep -xq RetroSpace && ok "running (pid $(pgrep -x RetroSpace))" || warn "not running"
[[ -f "$CONFIG_DIR/config.json" ]] && ok "config: $CONFIG_DIR/config.json"
