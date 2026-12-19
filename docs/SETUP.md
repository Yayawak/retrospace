# RetroSpace — Setup & Troubleshooting

## 1. สิ่งที่ต้องมี

| สิ่งที่ต้องมี | ตรวจด้วย |
|---|---|
| macOS 13 ขึ้นไป | `sw_vers` |
| Xcode Command Line Tools (มี `swift`) | `swift --version` (ถ้าไม่มี ติดตั้งด้วย `xcode-select --install`) |
| yabai (กำลังรันอยู่) | `yabai --version`, `yabai -m query --displays` |
| skhd (กำลังรัน และได้สิทธิ์ Accessibility) | `skhd --version`, `pgrep skhd` |

ถ้าจะสลับ Space ได้ตรงๆ ต้องโหลด scripting addition ของ yabai (`yabai --load-sa` และปิด SIP บางส่วน) ถ้าไม่มี แอปยังทำงานได้ แต่ macOS จะเป็นคนสลับ Space ให้ พร้อม animation

## 2. ติดตั้ง

> ตัวอย่างคำสั่งด้านล่างเป็น **fish** เพราะ shell หลักของเครื่องนี้คือ fish ตัวสคริปต์ `.sh` รันด้วย bash เสมอ ใช้ได้กับทุก shell

```fish
cd ~/Desktop/Projects/RetroSpace
./scripts/doctor.sh                  # ตรวจสภาพเครื่อง (อ่านอย่างเดียว ไม่แก้อะไร)
./scripts/install.sh                 # build + ติดตั้ง + พิมพ์บรรทัด config ให้ copy เอง
```

| Option | ผล |
|---|---|
| `--configure` | เพิ่ม yabai rule กับ skhd binding ลง rc ให้ (สำรองไฟล์ `*.bak.YYYYMMDD-HHMMSS` ไว้ก่อน) และไม่แก้ถ้ามี `hyper - 8` อยู่แล้ว |
| `--login` | ติดตั้ง LaunchAgent ให้แอปเปิดแบบซ่อนตอน login (ทำให้กดครั้งแรกก็เร็ว) |
| `--universal` | build ทั้ง arm64 และ x86_64 |

## 3. บรรทัดที่ต้องมีใน config

**`~/.config/skhd/skhdrc`**
```
# >>> retrospace >>>
hyper - 8 : /usr/bin/pgrep -xq RetroSpace && /usr/bin/notifyutil -p com.retrospace.toggle || /usr/bin/open -a "$HOME/Applications/RetroSpace.app"
# <<< retrospace <<<
```

**`~/.config/yabai/yabairc`**
```
# >>> retrospace >>>
yabai -m rule --add label=retrospace app="^RetroSpace$" manage=off
yabai -m signal --add label=retrospace_focus event=window_focused \
  action='echo "$YABAI_WINDOW_ID" > "$HOME/Library/Caches/com.retrospace.focus"; /usr/bin/notifyutil -p com.retrospace.focus'
# <<< retrospace <<<
```

เพิ่มบรรทัดเองจาก fish (fish ใช้ heredoc `<<'EOF'` ไม่ได้):
```fish
printf '%s\n' '' '# >>> retrospace >>>' 'hyper - 8 : /usr/bin/pgrep -xq RetroSpace && /usr/bin/notifyutil -p com.retrospace.toggle || /usr/bin/open -a "$HOME/Applications/RetroSpace.app"' '# <<< retrospace <<<' >> ~/.config/skhd/skhdrc
skhd --restart-service
```

## 4. ตั้งค่า (`~/.config/retrospace/config.json`)

```json
{
  "columns": 4,
  "panelWidth": 520,
  "maxVisibleRows": 4,
  "compact": false,
  "sort": "recent",
  "excludedApps": ["System Settings"],
  "preferredApps": ["Visual Studio Code", "iTerm2", "Google Chrome"],
  "aliases": { "Visual Studio Code": "VS Code", "Google Chrome": "Chrome" },
  "yabaiPath": null,
  "showMinimized": true,
  "showHidden": true,
  "sound": true,
  "soundVolume": 0.35
}
```
แก้แล้วมีผลตอนเปิด panel ครั้งถัดไป ไม่ต้อง restart แอป ชื่อแอปใน `excludedApps` และ `aliases` ต้องตรงกับฟิลด์ `app` ของ yabai (ดูได้จาก `doctor.sh`)

### Memory / Layout / Keys

| Key | ค่าเริ่มต้น | ความหมาย |
|---|---|---|
| `memory.enabled` | `true` | ปิดเพื่อให้ตอน idle ไม่มีงานเบื้องหลังเลย |
| `memory.thresholdGB` | `1.5` | เกณฑ์ต่อแอป (เหมาะกับเครื่อง 8 GB) |
| `memory.perAppGB` | `{"Docker VM": 3.0}` | เกณฑ์แยกรายแอป |
| `memory.ignoredApps` | `[]` | แอปที่ไม่ต้องเตือน (ปุ่ม Ignore จะเก็บไว้ใน UserDefaults แยกต่างหาก) |
| `memory.checkIntervalSec` | `60` | ตรวจทุกกี่วินาที (ต่ำสุด 15) |
| `memory.cooldownMin` | `15` | ไม่เตือนแอปเดิมซ้ำภายในเวลานี้ เว้นแต่ RAM โตเกิน 25% |
| `memory.alertOnPressure` | `true` | เตือนเมื่อ kernel แจ้ง pressure warning/critical |
| `layout.rules` | ดู ARCHITECTURE 7.3 | `{ "app": "Code", "title": "dormitory", "space": 7 }` |
| `skhdrc` | auto | path ของ skhdrc ถ้าไม่ได้อยู่ที่ปกติ |

### Hotkey เสริม (ไม่ใส่ก็ได้)
```
hyper - 9 : /usr/bin/notifyutil -p com.retrospace.keys      # เปิดแท็บ Keys ตรงๆ (แทน goto_skhdrc)
hyper - 0 : /usr/bin/notifyutil -p com.retrospace.arrange   # จัด Space ตาม layout ทันที
```

## 5. วัดประสิทธิภาพ

```fish
./scripts/measure.sh 20
```
สคริปต์จะรายงานขนาด binary, RSS/CPU ตอน idle 30 วินาที, และเวลาเปิด panel (median/p95) ระหว่างวัด panel จะกระพริบเปิดปิด 20 รอบ

## 6. Troubleshooting (ปัญหาที่เจอจริงระหว่างพัฒนา)

| อาการ | สาเหตุ | วิธีแก้ |
|---|---|---|
| `cannot find 'notify_post' in scope` | macOS SDK ไม่เปิด `libnotify` ให้ Swift | แก้แล้วใน v0.2 (ใช้ `DarwinNotify.swift`) ให้ดึงโค้ดล่าสุด |
| `fish: Expected a string, but found a redirection` | fish ไม่รองรับ heredoc | ใช้คำสั่ง `printf` ในข้อ 3 หรือ `install.sh --configure` |
| กด Hyper+8 แล้วไม่มีอะไรเกิดขึ้น | skhdrc มี binding `hyper - 8` ซ้ำ หรือมีบรรทัดที่ skhd parse ไม่ได้ (เช่นเผลอวาง `--- skhdrc ---` จาก output ลงไฟล์) | `grep -n 'hyper *- 8' ~/.config/skhd/skhdrc` ให้เหลือบรรทัดเดียว แล้ว `skhd --restart-service` |
| skhd ไม่เห็นการกดปุ่มเลย | skhd ยังไม่ได้สิทธิ์ Accessibility | System Settings → Privacy & Security → Accessibility → เปิด skhd |
| Hyper ของฉันไม่ใช่ 4 ปุ่ม | `hyper` ใน skhd = cmd+alt+shift+ctrl | เปลี่ยนเป็นปุ่มที่ใช้จริง เช่น `ctrl + alt + cmd - 8` |
| ทดสอบแอปโดยไม่ผ่าน skhd | | `/usr/bin/notifyutil -p com.retrospace.toggle` |
| panel ขึ้น "yabai error" | yabai ไม่รัน หรือหา path ไม่เจอ | `yabai --start-service` หรือตั้ง `"yabaiPath"` |
| สลับ Space แล้วมี animation / ไปไม่ถึง | ไม่มี scripting addition | เปิด "When switching to an application, switch to a Space with open windows" ใน Desktop & Dock หรือโหลด SA |

## 7. ถอนการติดตั้ง

```fish
./scripts/uninstall.sh          # ลบแอป, LaunchAgent, rule/signal, และบล็อกใน rc (สำรองไฟล์ไว้ก่อน)
./scripts/uninstall.sh --purge  # ลบ config และ log ด้วย
```
