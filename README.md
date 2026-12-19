# RetroSpace

A keyboard-driven window switcher for **yabai + skhd** on macOS: you press `Hyper + 8` and a small Windows-98-style grid of your open windows shows up. Pick one and RetroSpace switches to its Space and focuses it.

Swift + AppKit, one `NSPanel`, no dependencies, no WebView, and no polling. 8-bit blips on open, close and select.

**Docs (Thai):** [Requirements](docs/REQUIREMENTS.md) · [Architecture](docs/ARCHITECTURE.md) · [Setup & troubleshooting](docs/SETUP.md) · [Code guide](docs/CODE_GUIDE.md)

```
┌──────────────────────────────────────────────┐
│▣ RetroSpace — Switch Window               [×]│  navy #000080 title bar
├──────────────────────────────────────────────┤
│ Find application, title, project or s<N>…    │  sunken search field
├──────────┬──────────┬──────────┬─────────────┤
│1      S1 │2      S2 │3      S3 │4     ◆ S4   │  ◆ = window you're in now
│   ♫      │   ◎      │   ◉      │   </>       │
│ Spotify  │  Brave   │  Chrome  │  VS Code    │  raised cards, selected = navy
│Now Play… │ YouTube  │localhost…│ dormitory   │
├──────────┴──────────┴──────────┴─────────────┤
│ 8 windows │ ↑↓←→ Move · ⏎ Focus · 1–9 Pick · Esc │
└──────────────────────────────────────────────┘
```

## Tabs (v0.3)

| Tab | Open with | What it does |
|---|---|---|
| 1 Windows | `Hyper+8` | the switcher grid |
| 2 Keys | `?`, `⌥2`, `⌃⇥` | your skhdrc as a guide: grouped hotkeys in plain English, drawn on a keyboard by modifier group. Enter runs one |
| 3 Ports | `:`, `⌥3` | listening dev servers (port · process · project). Enter opens localhost, `⌘K`×2 kills |
| 4 Memory | `!`, `⌥4` | RAM per app (helpers rolled up). Over-limit alerts arrive as a Win98 balloon. `⌘I` ignore, `⌘S` silence 1h, `⌘K`×2 quit |
| 5 Layout | `=`, `⌥5` | preview of space-arrangement rules (Spotify → S1, VS Code → S7…). Enter applies, `⌘M` moves one |

Nothing is killed or moved automatically. Every destructive action needs a deliberate keypress, and kill/quit needs it twice.

## Quick start

```bash
cd RetroSpace
scripts/doctor.sh              # read-only check of yabai/skhd/swift; review it first
scripts/install.sh             # builds, installs to ~/Applications, prints config snippets
# or let it edit your rc files (each one is backed up first as *.bak.YYYYMMDD-HHMMSS):
scripts/install.sh --configure --login
scripts/measure.sh             # real size / RAM / CPU / latency numbers
```

You need the Xcode Command Line Tools (`xcode-select --install`). Works on macOS 13 and later, Apple Silicon or Intel (`--universal` builds a fat binary).

## Recommended config

**yabairc**

```sh
# >>> retrospace >>>
yabai -m rule --add label=retrospace app="^RetroSpace$" manage=off
# Optional: event-driven recently-used ordering (runs only when focus changes, no polling)
yabai -m signal --add label=retrospace_focus event=window_focused \
  action='echo "$YABAI_WINDOW_ID" > "$HOME/Library/Caches/com.retrospace.focus"; /usr/bin/notifyutil -p com.retrospace.focus'
# <<< retrospace <<<
```

(yabai already skips the panel because it's a borderless pop-up-level window. The rule is a safety net.)

**skhdrc**

```sh
# >>> retrospace >>>
hyper - 8 : /usr/bin/pgrep -xq RetroSpace && /usr/bin/notifyutil -p com.retrospace.toggle || /usr/bin/open -a "$HOME/Applications/RetroSpace.app"
# <<< retrospace <<<
```

If you define Hyper yourself (for example Caps Lock through Karabiner sending `cmd+alt+ctrl+shift`), skhd's `hyper` keyword matches that same chord. If it doesn't, replace `hyper` with your own modifiers.

## Keys

| Key | Action |
|---|---|
| `Hyper + 8` | Toggle the switcher |
| `← → ↑ ↓`, `Ctrl-N/P` | Move the selection |
| `Tab` / `Shift-Tab` | Next / previous card |
| `Enter` | Focus the selected window |
| `1`–`9` (search empty), `⌘1`–`⌘9` (always) | Focus card N |
| type | Filter by app, alias, title, or project. `s4` = Space 4, `d2` = display 2 |
| `Esc`, `⌘W`, clicking outside | Dismiss and return focus to where you were |

When the panel opens, the window you're already in comes first and the selection starts on the **previous** window, the same way Alt-Tab works. Ordering stays fixed while the panel is open, and filtering never reshuffles it.

## How it works

- **Hotkey → app:** skhd runs `notifyutil -p com.retrospace.toggle`, which sends a Darwin notification. The resident app receives it through CoreFoundation's Darwin notify center. While it waits there are no sockets, no timers and no polling. If the app isn't running, `open -a` starts it and it shows the panel right away.
- **Discovery:** one `yabai -m query --windows` call each time the panel opens. The JSON is parsed leniently, so key names from older yabai versions (`focused`, `minimized`, …) still work. Windows are filtered for subroles like `AXUnknown`, zero-size frames, `excludedApps`, and optionally minimized or hidden windows.
- **Titles:** editors (VS Code, Cursor, Windsurf, Zed, …) show the workspace name (`index.ts — dormitory` → `dormitory`). Browsers lose their ` - Google Chrome` suffix. A window with no title shows just the app name. Each browser *window* is one card: tabs aren't windows, so only the active tab's title is visible.
- **Navigation:** the app re-queries yabai so it acts on where the window is *now*, then:
  1. unhides the app or deminimizes the window if needed
  2. if the window isn't on a visible Space, runs `yabai -m space --focus N` (this needs the scripting addition)
  3. if that isn't available, focuses the display and lets macOS switch Spaces itself ("When switching to an application, switch to a Space with open windows" must be on)
  4. runs `yabai -m window --focus ID`, falling back to activating the app

  It never moves a window.
- **Panel:** a borderless, non-activating `NSPanel` at `.popUpMenu` level with `canJoinAllSpaces` and `fullScreenAuxiliary`. It's centered on the display that holds the focused window, or the display under the mouse if nothing is focused. `LSUIElement` keeps it out of the Dock, and it has no menu bar icon. `LSMultipleInstancesProhibited` plus a startup check means only one instance can run.
- **Rendering:** one custom `NSView` draws every card (no subview per card). Changing the selection redraws only the two affected cards. Icons are `NSRunningApplication.icon`, cached per pid. No screenshots, no screen recording, no Accessibility permission. All of that goes through yabai.

## Configuration: `~/.config/retrospace/config.json`

Every key is optional. The file is re-read on open only if its modification time changed.

| Key | Default | Notes |
|---|---|---|
| `columns` | `4` | 2–6 |
| `panelWidth` | `520` | px, 360–1000 |
| `maxVisibleRows` | `4` | rows beyond this scroll |
| `compact` | `false` | single-line horizontal cards (36 px instead of 66 px) |
| `sort` | `"recent"` | `recent` (MRU), `space`, `app` |
| `excludedApps` | `[]` | yabai `app` names |
| `preferredApps` | `[]` | listed first, in order, within the sort (tie-break in `recent`) |
| `aliases` | VS Code / Chrome / Brave / Edge | `{ "yabai app name": "shown name" }` |
| `yabaiPath` | auto | otherwise `/opt/homebrew/bin` → `/usr/local/bin` → nix |
| `showMinimized` / `showHidden` | `true` | shown with `[min]` / `[hidden]` tags |
| `sound` | `true` | 8-bit blips: rising on open, falling on close, "coin" on select |
| `soundVolume` | `0.35` | 0–1 |

## Measuring

`scripts/measure.sh` prints numbers measured on your machine. They aren't promises:

- binary and bundle size (`stat`, `du`)
- idle RSS, CPU-seconds used over 30 s while hidden, and `footprint`
- warm activation over N cycles: in-app time (yabai query + layout + draw) and the cost of the hotkey command (`pgrep` + `notifyutil`), as median, p95, min and max

Timing is logged only while `~/Library/Logs/RetroSpace/trace-enabled` exists. The script creates that file and removes it afterward.

## Uninstall

```bash
scripts/uninstall.sh          # removes the app, login item, runtime yabai rule/signal, and marked rc blocks (backed up first)
scripts/uninstall.sh --purge  # also deletes ~/.config/retrospace and logs
```

## Known limits (MVP)

- Browser tabs: only the active tab of each window shows up, because yabai has no data on other tabs.
- Without yabai's scripting addition, Space switching relies on macOS and plays the system slide animation.
- Recently-used ordering across sessions needs the optional yabai signal. Without it, MRU only learns from windows focused while RetroSpace was opened or used.
- The first launch is cold (dyld + AppKit). Use `--login` to keep it warm.

## Project layout

```
Package.swift
build.sh
Resources/Info.plist
Sources/RetroSpace/
  main.swift            single-instance bootstrap, accessory activation policy
  AppController.swift   hotkey notification, show/hide, MRU, focus, timing trace
  Yabai.swift           yabai CLI wrapper: query + capability-aware focus
  WindowItem.swift      model, title shortening, search, ordering, icon cache
  SwitcherPanel.swift   NSPanel, layout, search field, keyboard handling, title bar
  CardGridView.swift    custom-drawn card grid
  Retro.swift           palette + bevel drawing
  DarwinNotify.swift    CoreFoundation Darwin notifications (hotkey channel)
  Chiptune.swift        in-memory 8-bit sound synthesis
  ListView.swift        tabs, list rows, Win98 list box + tab strip
  Skhd.swift            skhdrc parser + plain-English descriptions
  KeysPane.swift        keyboard guide view
  Memory.swift          memory probe + background monitor
  PortsLayout.swift     lsof port scanner, layout rules/planner
  Balloon.swift         corner alert balloon + retro buttons
docs/                   requirements, architecture, setup, code guide
config/config.example.json
scripts/ install.sh uninstall.sh doctor.sh measure.sh common.sh
```
