#!/usr/bin/env bash
# Measure real numbers on this Mac: binary size, idle RAM/CPU, warm activation latency.
# The panel will flash open/closed N times. Usage: scripts/measure.sh [iterations=20]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/common.sh"
N=${1:-20}
LOGDIR="$HOME/Library/Logs/RetroSpace"; LOG="$LOGDIR/trace.log"

BIN="$APP_DEST/Contents/MacOS/RetroSpace"
[[ -x "$BIN" ]] || { echo "Install first: scripts/install.sh"; exit 1; }
pgrep -xq RetroSpace || { open -g "$APP_DEST" --args --background; sleep 2; }
PID=$(pgrep -x RetroSpace)

rss_kb() { ps -o rss= -p "$PID" | tr -d ' '; }
cpu_s() { ps -o time= -p "$PID" | awk -F'[:.]' '{ if (NF==4) print $1*60+$2+$3/100; else print $1*3600+$2*60+$3+$4/100 }'; }

echo "== Size"
echo "binary:  $(stat -f%z "$BIN") bytes  ($(lipo -archs "$BIN"))"
echo "bundle:  $(du -sk "$APP_DEST" | cut -f1) KiB"

echo; echo "== Idle (panel hidden, 30 s window)"
C0=$(cpu_s); sleep 30; C1=$(cpu_s)
echo "RSS:     $(( $(rss_kb) / 1024 )) MiB  ($(rss_kb) KiB)"
awk -v a="$C0" -v b="$C1" 'BEGIN { printf "CPU:     %.3f s over 30 s  (%.3f%% avg)\n", b-a, (b-a)/30*100 }'
FP=$(footprint "$PID" 2>/dev/null | awk '/phys_footprint:/ {print $2, $3; exit}') || true
[[ -n "${FP:-}" ]] && echo "footprint: $FP"

echo; echo "== Activation ($N warm open/close cycles)"
mkdir -p "$LOGDIR"; : > "$LOG"; touch "$LOGDIR/trace-enabled"
HOTKEY_MS=()
for i in $(seq "$N"); do
  t0=$(perl -MTime::HiRes=time -e 'printf "%.6f", time')
  /usr/bin/pgrep -xq RetroSpace && /usr/bin/notifyutil -p com.retrospace.toggle
  t1=$(perl -MTime::HiRes=time -e 'printf "%.6f", time')
  HOTKEY_MS+=("$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.2f",(b-a)*1000}')")
  sleep 0.35
  /usr/bin/notifyutil -p com.retrospace.toggle
  sleep 0.25
done
RSS_AFTER=$(rss_kb)
rm -f "$LOGDIR/trace-enabled"

stats() { sort -n | awk '{a[NR]=$1} END { if (NR==0) {print "n/a"; exit}; m=a[int((NR+1)/2)]; p=a[int(NR*0.95+0.5)]; if(p=="")p=a[NR]; printf "median %.2f ms  p95 %.2f ms  min %.2f  max %.2f  (n=%d)\n", m, p, a[1], a[NR], NR }'; }
echo -n "in-app show (query+layout+draw): "; grep -o 'show total=[0-9.]*' "$LOG" | cut -d= -f2 | stats
echo -n "  of which yabai query:          "; grep -o 'query=[0-9.]*' "$LOG" | cut -d= -f2 | stats
echo -n "hotkey command (pgrep+notifyutil): "; printf '%s\n' "${HOTKEY_MS[@]}" | stats
echo "RSS after cycles: $(( RSS_AFTER / 1024 )) MiB"
echo
echo "Note: end-to-end ≈ skhd dispatch + hotkey command + in-app show + one display frame (~8–16 ms)."
