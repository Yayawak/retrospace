# RetroSpace — Architecture

## 1. ภาพรวมระบบ

```mermaid
flowchart LR
    K[Hyper + 8] --> S[skhd]
    S -- "pgrep → notifyutil -p\ncom.retrospace.toggle" --> D((Darwin notify))
    S -- "ถ้าแอปไม่รัน: open -a" --> A
    D --> A[RetroSpace.app<br/>resident, hidden]
    A -- "yabai -m query --windows" --> Y[yabai]
    A -- "space/display/window --focus" --> Y
    Y -- "signal window_focused\n(optional)" --> F[~/Library/Caches/com.retrospace.focus]
    F -. notify com.retrospace.focus .-> A
    A --> P[NSPanel<br/>Win98 grid]
```

**หลักการออกแบบ 3 ข้อ**

1. **เปิดค้างไว้แต่ไม่ทำงาน:** แอปเปิดค้างไว้เพื่อให้กดแล้วขึ้นทันที (warm) แต่ตอนซ่อนไม่มี timer ไม่มี polling มีแค่ observer ของ Darwin notification ซึ่ง kernel เป็นคนปลุก
2. **yabai คือ source of truth:** ไม่ใช้ Accessibility API หรือ screen capture เอง จึงไม่ต้องขอสิทธิ์ใดๆ เพิ่ม
3. **ทำงานเฉพาะตอนมีเหตุ:** query yabai เฉพาะตอนเปิด panel และตอนเลือกการ์ดเท่านั้น

## 2. Components

| Component | ไฟล์ | หน้าที่ |
|---|---|---|
| Bootstrap | `main.swift` | กันรันซ้ำ (ถ้ามีตัวเดิมอยู่ ให้ส่ง toggle ไปแล้วออก), ตั้ง activation policy เป็น `.accessory` |
| AppController | `AppController.swift` | ศูนย์กลาง: รับ hotkey, show/hide, เก็บ MRU, เลือกจอ, สั่ง focus, เขียน trace log |
| DarwinNotify | `DarwinNotify.swift` | ห่อ `CFNotificationCenterGetDarwinNotifyCenter` สำหรับ post/observe |
| YabaiClient | `Yabai.swift` | เรียก yabai CLI (timeout 1 วินาที), parse JSON, focus แบบรู้ว่าเครื่องทำอะไรได้บ้าง |
| WindowItem | `WindowItem.swift` | model ของการ์ด, ย่อ title, ค้นหา, เรียงลำดับ, cache ไอคอน |
| ConfigStore | `Config.swift` | อ่าน `~/.config/retrospace/config.json` ใหม่เฉพาะตอนไฟล์ถูกแก้ |
| SwitcherPanel | `SwitcherPanel.swift` | `NSPanel` แบบไม่มีขอบ, จัด layout, ช่องค้นหา, ดักคีย์บอร์ด, title bar |
| CardGridView | `CardGridView.swift` | วาดการ์ดทั้งหมดใน view เดียว, จัดการ selection และเมาส์ |
| Retro | `Retro.swift` | สีและการวาดขอบนูน/ยุบ |
| Chiptune | `Chiptune.swift` | สร้างเสียง square wave 8-bit ใน memory (open/close/select/alert) แล้วเล่นด้วย `NSSound` |
| Tabs / ListView | `ListView.swift` | enum `Tab`, `ListRow`, list box สีขาวแบบ Win98, แถบแท็บ |
| Skhd / KeysPane | `Skhd.swift`, `KeysPane.swift` | parse skhdrc, แปลคำสั่งเป็นภาษาคน, วาดคีย์บอร์ด |
| Memory | `Memory.swift` | `MemoryProbe` (sysctl + host_statistics64 + ps) และ `MemoryMonitor` (pressure source + timer) |
| Ports / Layout | `PortsLayout.swift` | `PortScanner` (lsof), `LayoutRule`, `LayoutPlanner` |
| Balloon | `Balloon.swift` | balloon มุมจอแบบไม่แย่ง focus และ `RetroButton` |

## 3. Sequence: กด Hyper+8 → เลือกหน้าต่าง

```mermaid
sequenceDiagram
    participant U as User
    participant K as skhd
    participant A as AppController
    participant Y as yabai
    participant P as SwitcherPanel
    U->>K: Hyper+8
    K->>A: notifyutil -p com.retrospace.toggle
    A->>A: config.reloadIfNeeded()
    A->>Y: query --windows (JSON)
    Y-->>A: windows[]
    A->>A: filter + sort (MRU) + default selection
    A->>P: present(items, screen)
    A->>A: NSApp.activate, 🔊 open
    U->>P: พิมพ์ / ลูกศร / Enter
    P->>A: onActivate(item)
    A->>P: orderOut, 🔊 select
    A->>Y: query --windows (ตำแหน่งล่าสุด)
    alt มี scripting addition
        A->>Y: space --focus N
    else ไม่มี
        A->>Y: display --focus D (ให้ macOS สลับ Space เอง)
    end
    A->>Y: window --focus ID
```

## 4. การตัดสินใจทางเทคนิค (ADR สั้นๆ)

| เรื่อง | ทางที่เลือก | ทางอื่นที่พิจารณา | เหตุผล |
|---|---|---|---|
| ช่องทาง hotkey → แอป | Darwin notification (`notifyutil -p`) | สั่ง `open -a` ทุกครั้ง, Unix socket, ให้แอปรับ hotkey เอง | `notifyutil` มากับ macOS อยู่แล้ว, ใช้ ~ms, ตอน idle ไม่กินอะไร, และไม่ไปชนกับ skhd |
| API notify | CoreFoundation Darwin center | `libnotify` (`notify_post`) | macOS SDK ไม่เปิด `libnotify` ให้ Swift ใช้ (build error จริงตอน v0.1) |
| แหล่งข้อมูลหน้าต่าง | yabai CLI | Accessibility API, CGWindowList | ไม่ต้องขอสิทธิ์และได้ Space/display มาเลย |
| Parse JSON | `JSONSerialization` | `Codable` | key ของ yabai เปลี่ยนตามเวอร์ชัน (`focused` → `has-focus`) จึงอ่านแบบยืดหยุ่น |
| วาด UI | custom `draw(_:)` ใน view เดียว | `NSCollectionView`, subview ต่อการ์ด | เร็ว เบา และคุมหน้าตา Win98 ได้ทุก pixel |
| ระดับหน้าต่าง | `NSPanel` borderless, `.popUpMenu`, `canJoinAllSpaces` | หน้าต่างปกติ + yabai rule | yabai ไม่จัดการหน้าต่าง non-standard อยู่แล้ว (rule มีไว้กันพลาด) |
| ลำดับ MRU | yabai signal → ไฟล์ + notify | poll yabai | ไม่มี polling ทำงานเฉพาะตอน focus เปลี่ยน |
| เสียง | สร้าง WAV ใน memory + `NSSound` | ไฟล์ .wav, AVAudioEngine | ไม่มีไฟล์ asset, ไม่ต้องโหลด AVFoundation, ไม่กิน RAM ตอนไม่ได้เล่น |

## 5. State และ lifecycle

```
[Not running] --open -a / login--> [Hidden, resident]
[Hidden] --toggle--> [Shown] --Esc/คลิกนอก/toggle--> [Hidden] (NSApp.hide → คืน focus)
[Shown] --เลือกการ์ด--> [Hidden] → yabai focus (async บน serial queue)
```

- `isShown` เป็นตัวกัน hide ซ้อน เพราะ `orderOut` จะยิง `didResignKey` ตามมา
- ตอนซ่อนจะล้างรายการหน้าต่าง (`clear()`) เหลือไว้แค่ cache ไอคอน (จำกัด 96 ตัว), MRU (256 id) และเสียงที่สร้างไว้แล้ว

## 6. ไฟล์และ path ที่ระบบใช้

| Path | ใช้ทำอะไร |
|---|---|
| `~/Applications/RetroSpace.app` | ตัวแอปหลังติดตั้ง |
| `~/.config/retrospace/config.json` | การตั้งค่า |
| `~/.config/skhd/skhdrc`, `~/.config/yabai/yabairc` | บล็อกที่อยู่ระหว่าง `# >>> retrospace >>>` กับ `# <<< retrospace <<<` |
| `~/Library/Caches/com.retrospace.focus` | id หน้าต่างล่าสุดที่ yabai signal เขียนไว้ |
| `~/Library/Logs/RetroSpace/trace.log` | timing log (บันทึกเฉพาะตอนมีไฟล์ `trace-enabled`) |
| `~/Library/LaunchAgents/com.retrospace.app.plist` | เปิดตอน login (ติดตั้งด้วย `--login`) |

## 7. ระบบเสริม (v0.3)

### 7.1 Memory monitor

```mermaid
flowchart LR
    K[Kernel] -- "memory pressure
warning/critical" --> M[MemoryMonitor]
    T[Timer 60s<br/>leeway 10s] --> M
    M -- "ps -axo pid,rss,comm" --> G[group by .app]
    G --> R{เกินเกณฑ์?<br/>ไม่ ignored?<br/>พ้น cooldown?}
    R -- yes --> B[Balloon + 🔊 alert]
    B -- Details --> P[Panel: Memory tab]
    B -- Ignore --> U[(UserDefaults)]
    B -- Silence 1h --> U
```

- ระบบใช้ RSS รวมต่อแอป: helper process ของ Chrome, Claude และ Brave รวมเข้าแอปแม่ด้วยการตัด path ที่ `.app/` ตัวแรก ส่วน VM ของ Docker (`Virtualization.VirtualMachine`) นับเป็น "Docker VM"
- **ทำไมไม่ใช้ % RAM:** macOS ตั้งใจใช้ RAM เป็น cache จนเกือบเต็ม จึงใช้ memory pressure ของ kernel และเกณฑ์รายแอปแทน
- **Cooldown:** แอปเดิมจะไม่เตือนซ้ำภายใน 15 นาที เว้นแต่ RAM โตขึ้นเกิน 25%
- **ต้นทุน:** timer ใช้ leeway เพื่อให้ระบบรวบรวมการปลุกได้ แต่ละรอบคือ `ps` หนึ่งครั้ง (ไม่กี่ ms) ปิดได้ด้วย `memory.enabled=false`

### 7.2 Keys tab
`Skhd.parse` → `[SkhdBinding]` แบ่งหมวดตาม comment แล้วแต่ละ binding มี `description` (ภาษาคน), `glyph` (สัญลักษณ์บนปุ่ม) และ `modGroup` เมื่อเลือกแถว `KeyboardView` จะแสดงทุกปุ่มใน modGroup เดียวกัน ทำให้เห็นภาพ เช่น `L⇧ L⌃` ซึ่งเป็นการวาง Space 1–16 ตามแถวคีย์บอร์ด

### 7.3 Layout
`LayoutPlanner.plan` จับคู่หน้าต่างกับกฎ (กฎแรกที่ตรงชนะ) ถ้า Space ปลายทางไม่มีอยู่ ให้รายงานเป็น note และไม่สร้าง Space ใหม่ การย้ายใช้ `yabai -m window <id> --space N` บน serial queue และไม่ focus ตาม

**Layout เริ่มต้น** ออกแบบตามปุ่ม `lshift + lctrl` ที่มีอยู่แล้ว:

| แถวคีย์บอร์ด | Space | ใช้ทำ |
|---|---|---|
| ล่าง `n m , . /` | 1–5 | งานรอง: 1 Spotify · 3 Terminal · 5 Brave (ส่วนตัว/YouTube) |
| **กลาง (home row)** `h j k l ;` | **6–10** | **งานหลัก:** 6 Chrome ค้นคว้า · **7 VS Code dormitory** · 8 Claude · **9 VS Code FinGuy** · 10 Codex |
| บน `y u i o p [` | 11–16 | โปรเจ็กต์อื่น / ML / Roblox · 16 (last) Docker |

home row คือแถวที่นิ้ววางอยู่แล้ว จึงเร็วที่สุด VS Code อยู่ Space คี่ตรงกลาง (7, 9) โดยมี research อยู่ซ้าย และ AI อยู่ขวา `hyper - h/l` (prev/next) จึงพาไล่ไปตาม research ↔ code ↔ AI ได้พอดี
