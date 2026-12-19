# RetroSpace — Code Guide (อธิบายโค้ดทีละไฟล์)

โค้ด Swift ทั้งหมดประมาณ 1,100 บรรทัด ใน `Sources/RetroSpace/` เป็น executable target เดียวของ SwiftPM แล้ว `build.sh` ห่อเป็น `.app` ให้

แนะนำให้อ่านตามลำดับนี้: `main` → `AppController` → `Yabai` → `WindowItem` → `SwitcherPanel` → `CardGridView` → `Retro` / `Chiptune` / `Config` / `DarwinNotify`

---

## `main.swift` — จุดเริ่มต้น

```swift
let alreadyRunning = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    .contains { $0.processIdentifier != selfPID }
if alreadyRunning { DarwinNotify.post(AppController.toggleNotification); exit(0) }
```
- **กันรันซ้ำ:** ถ้ามี RetroSpace อีกตัวรันอยู่ ตัวใหม่จะส่ง toggle ไปให้ตัวเดิมแล้วออกทันที (ทำงานคู่กับ `LSMultipleInstancesProhibited` ใน Info.plist)
- `setActivationPolicy(.accessory)` ทำให้ไม่มี Dock icon และไม่มี menu bar
- ไม่ใช้ `@main` / storyboard เพื่อให้เริ่มต้นเร็วที่สุด

## `AppController.swift` — ศูนย์กลางของแอป

| Method | ทำอะไร |
|---|---|
| `applicationDidFinishLaunching` | ลงทะเบียน observer 2 ตัว (`toggle` และ `focus`) ถ้าไม่ได้เปิดด้วย `--background` ให้ show เลย |
| `applicationShouldHandleReopen` | ทำให้ `open -a RetroSpace` ตอนแอปรันอยู่แล้วเท่ากับการ toggle |
| `show()` | reload config → query yabai → `noteFocus` หน้าต่างปัจจุบัน → สร้าง `WindowItem` → `panel.present` → activate → เล่นเสียง → เขียน trace |
| `hide(restoreFocus:sound:)` | ตั้ง `isShown = false` *ก่อน* `orderOut` (กันวนซ้ำจาก `didResignKey`), ล้างข้อมูล, ถ้าเป็นการยกเลิกให้ `NSApp.hide` เพื่อคืน focus ให้แอปเดิม |
| `focus(_:)` | ซ่อน panel (เสียง select) แล้วสั่ง `yabai.focus` แบบ async ผลลัพธ์บันทึกลง trace ถ้าล้มเหลวให้ beep |
| `noteFocus` / `readFocusFile` | MRU list (สูงสุด 256) ข้อมูลมาจาก 3 ทาง: หน้าต่างที่ focus ตอนเปิด panel, การ์ดที่เลือก, และ yabai signal |
| `screen(for:)` | แปลงพิกัด yabai (มุมบนซ้าย, global) เป็นพิกัด Cocoa (มุมล่างซ้าย) แล้วหาจอที่มีจุดกึ่งกลางหน้าต่างนั้น |

`Trace` บันทึกเวลาลง `~/Library/Logs/RetroSpace/trace.log` เฉพาะตอนมีไฟล์ `trace-enabled` (ใช้โดย `measure.sh`) ปกติจึงไม่มี I/O

## `DarwinNotify.swift` — สะพานระหว่าง skhd กับแอป

- `post(name)` → `CFNotificationCenterPostNotification` บน Darwin center ช่องเดียวกับ `notifyutil -p`
- `observe(name, handler)` ใช้ C callback ที่จับ context ไม่ได้ จึงเก็บ closure ใน `Box` แล้วส่ง pointer ผ่าน `Unmanaged.passRetained` (retain ไว้ตลอดอายุ process ซึ่งตั้งใจไว้)
- `.deliverImmediately` ทำให้ callback มาทันทีบน main run loop

## `Yabai.swift` — คุยกับ yabai

**`YabaiWindow.init?(_ d: [String: Any])`** อ่าน JSON แบบยืดหยุ่น:
```swift
hasFocus = bool("has-focus", "focused")      // yabai 5+ / yabai เก่า
isMinimized = bool("is-minimized", "minimized")
```
`bool(...)` รองรับทั้ง `true/false` และ `0/1`

**`run(_:timeout:)`** เรียก `Process` ด้วย path เต็มของ yabai อ่าน stdout/stderr ให้หมดก่อน `waitUntilExit` (กัน pipe เต็มแล้ว deadlock) และมี `DispatchWorkItem` คอย terminate ถ้าเกิน 1 วินาที

**`focusSync(windowID:)`** ลำดับการทำงาน:
1. query ใหม่เพื่อดูตำแหน่งปัจจุบัน ถ้าหน้าต่างหายไปให้คืน error
2. ถ้าแอปถูก hide ให้ `unhide()` ถ้าหน้าต่างย่ออยู่ให้ `--deminimize`
3. ถ้าหน้าต่างไม่อยู่บน Space ที่มองเห็น ให้ลอง `space --focus` ถ้าล้มเหลว ให้จำไว้ใน `canFocusSpaces = false` เพื่อไม่ต้องลองอีก แล้วใช้ `display --focus` แทน
4. `window --focus` ถ้ายังล้มเหลว ให้ fallback เป็น `NSRunningApplication.activate`

การทำงานทั้งหมดอยู่บน serial `actionQueue` จึงไม่บล็อก UI และไม่ชนกันเอง

## `WindowItem.swift` — model, ค้นหา, เรียงลำดับ

- **`shorten(title:app:)`** ตัด `● ` (ไฟล์ยังไม่ save ของ VS Code), ตัด suffix ` - Google Chrome` / ` — Brave` ฯลฯ และสำหรับ editor ให้เอาส่วนหลัง ` — ` ตัวสุดท้าย (ชื่อ workspace)
- **`matches(_ tokens:)`** ทุก token ต้องเจอ ส่วน token รูปแบบ `s<เลข>` / `d<เลข>` เทียบกับ Space / display แบบตรงตัว (`s4` จะไม่ไปเจอ `s45`)
- **`build(...)`** กรอง (pid ตัวเอง, subrole ระบบ, ขนาด ≤1px, excluded, minimized/hidden ตาม config) แล้ว sort ด้วย tuple key:
  - `recent`: (ลำดับ MRU, preferred, space, ชื่อ, id)
  - `space`: (space, preferred, ชื่อ, id)
  - `app`: (preferred, ชื่อ+space, id)
- **`defaultSelection`** ถ้าการ์ดแรกคือหน้าต่างที่ใช้อยู่ ให้เริ่มที่การ์ดที่ 2 (แบบ Alt-Tab)
- **`IconCache`** ใช้ `NSRunningApplication.icon` cache ตาม pid เกิน 96 ตัวให้ล้าง

## `SwitcherPanel.swift` — หน้าต่างและคีย์บอร์ด

- `NSPanel` แบบ `.borderless + .nonactivatingPanel` override `canBecomeKey = true` เพื่อให้รับคีย์บอร์ดได้แม้ไม่มีขอบ
- `level = .popUpMenu` (อยู่เหนือ floating window), `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]`
- **Layout** วางทุกอย่างด้วยมือในพิกัดแบบ flipped: title 18 → search 22 → grid → status 18 และความสูงคำนวณจาก `min(rows, maxVisibleRows)`
- **`sendEvent(_:)`** ดักปุ่มลัดก่อนถึง field editor: Esc(53), Return(36/76), Tab(48), ลูกศร(123–126), Ctrl-N/P, เลข 1–9, ⌘W ปุ่มที่เหลือปล่อยให้ช่องค้นหาตามปกติ
- **`controlTextDidChange`** กรองจาก `allItems` โดยลำดับเดิมไม่เปลี่ยน แล้วเลือกผลลัพธ์แรก
- `TitleBarView` วาด title สีกรมท่า, ไอคอนสี่เหลี่ยม 4 ช่อง และปุ่ม × แบบนูน

## `CardGridView.swift` — วาดการ์ด

- วาดทุกการ์ดใน `draw(_:)` ของ view เดียว และวาดเฉพาะการ์ดที่ตัดกับ `dirtyRect`
- `select(_:)` สั่ง redraw แค่การ์ดเก่าและการ์ดใหม่ แล้ว `scrollToVisible`
- `move(.down)` ถ้าแถวล่างไม่เต็ม จะกระโดดไปการ์ดสุดท้ายแทนการค้าง
- โหมดปกติ (สูง 66 px): เลข/Space ด้านบน, ไอคอน 20 px, ชื่อตัวหนา, subtitle ตัด middle
- โหมด compact (สูง 36 px): เรียงแนวนอน ไอคอน 16 px
- การ์ดที่เลือก: พื้นกรมท่า + ขอบยุบ + กรอบประ (dotted focus rect) สีขาว
- `◆` หน้า Space แปลว่าเป็นหน้าต่างที่ใช้อยู่ตอนนี้

## `Retro.swift` — ภาษาภาพ Win98

- สีหลัก: `silver #C0C0C0`, `face #D4D0C8`, `navy #000080`, `light #DFDFDF`, `shadow #808080`
- `draw(.raised)` = ขาว/ดำด้านนอก + light/shadow ด้านใน ส่วน `.sunken` คือสลับกัน และ `.window` คือกรอบหน้าต่าง
- เส้นทุกเส้นเป็น `NSRect.fill()` ขนาด 1pt ที่พิกัดจำนวนเต็ม จึงคมไม่เบลอ

## `Chiptune.swift` — เสียง 8-bit

- สร้าง WAV 8-bit mono 22.05 kHz ใน memory: square wave duty 25% (เสียงแบบ NES pulse), ให้เสียงค่อยๆ เบาลงในแต่ละโน้ต และ fade 220 sample ท้ายเพื่อกันเสียงคลิก
- เสียง open = C5 E5 G5 C6, close = G5 E5 C5, select = B5 → E6 (แบบเสียงเหรียญ), alert = A5 A5 E5 (มีช่วงเงียบคั่น)
- สร้างครั้งแรกตอนเล่นแล้ว cache `NSSound` ไว้ (ไม่กี่ KB) และ `play()` ไม่บล็อก

## `ListView.swift` — แท็บและรายการ

- `Tab` เก็บชื่อ, placeholder, ข้อความปุ่มลัดใน status bar และ prefix (`? : ! =`)
- `ListRow` มี `id` (เช่น `port:123:3000`, `mem:Google Chrome`, `move:4521`) ที่ controller ใช้หาข้อมูลจริงกลับมา ส่วน `style` มี `normal/dim/warn/header`
- `ListRow.filter` เก็บหัวข้อหมวดไว้เฉพาะเมื่อมีแถวที่ตรงคำค้นอยู่ใต้หัวข้อนั้น
- `ListView` วาดเองทั้งหมด (พื้นขาว, แถวที่เลือกเป็นสีกรมท่า, กรอบประ) `move()` ข้ามแถว header ให้
- `TabStripView` วาดแท็บแบบ property sheet ของ Win98 โดยแท็บที่เลือกจะสูงกว่าและติดกับเนื้อหา

## `Skhd.swift` + `KeysPane.swift` — คู่มือ hotkey

- regex `mods - key : command` รองรับบรรทัดต่อ `\`, รองรับ `hyper`/`meh` และ keycode hex (`0x2B` → `,`)
- `describe()` แปลงคำสั่ง yabai เป็นภาษาคน ส่วน `glyph()` ให้สัญลักษณ์สั้นสำหรับวาดบนปุ่ม
- `KeyboardView.caps` คือ layout ANSI 15 หน่วยต่อแถว ปุ่ม ↑↓ แบ่งครึ่งความสูงเหมือนคีย์บอร์ด Mac จริง
- สีปุ่ม: เหลือง = มีหน้าที่ในกลุ่ม modifier นี้, เทาเข้มยุบ = modifier ที่ต้องกด, กรมท่า = ปุ่มที่เลือก

## `Memory.swift`

- `MemoryProbe.system()` ใช้ `hw.memsize`, `kern.memorystatus_vm_pressure_level`, `vm.swapusage` (อ่าน byte offset 16) และ `host_statistics64` (internal − purgeable + wired + compressed)
- `MemoryProbe.apps()` เรียก `ps` ครั้งเดียวแล้ว `groupName()` จัดกลุ่ม พร้อมกรอง process ของระบบ (`/System`, `/usr/libexec` …)
- `MemoryProbe.quit()` ใช้ `NSRunningApplication.terminate()` (เหมือน ⌘Q) ถ้าไม่ใช่แอป ให้ส่ง SIGTERM
- `MemoryMonitor` ทำงานบน queue `.utility`: `configure()` สร้าง timer และ pressure source ใหม่เฉพาะเมื่อค่าเปลี่ยน ส่วน `check()` ใช้ cooldown/ignored/silenced แล้วส่ง `MemoryAlert` ขึ้น main

## `PortsLayout.swift`

- `PortScanner.scan()`: `lsof -nP -iTCP -sTCP:LISTEN -Fpcn` แล้ว `lsof -a -d cwd -p … -Fpn` เพื่อหาโฟลเดอร์โปรเจ็กต์ (timeout 3 วินาที)
- `LayoutRule`: `app` ใช้ `|` คั่นทางเลือกได้, `title` เป็นคำที่ต้องมีใน title, ส่วน `space` เป็นเลข / `first` / `last` / ค่าติดลบ
- `LayoutPlanner.plan()` เรียงหน้าต่างที่ต้องย้ายขึ้นก่อน และหน้าต่างที่อยู่ที่แล้ว (✓) ไว้ท้าย

## `Balloon.swift`

- `Balloon` เป็น NSPanel ที่ `canBecomeKey = false` จึงไม่แย่ง focus จากงานที่ทำอยู่ ปิดตัวเองใน 15 วินาที
- `RetroButton` เป็นปุ่มนูน/ยุบแบบ Win98 ที่ทำงานตอนปล่อยเมาส์ภายในปุ่ม

## `Config.swift`

- `Config(json:)` อ่านทีละ key แบบ optional และ clamp ค่า (`columns` 2–6, `panelWidth` 360–1000 …)
- `ConfigStore.reloadIfNeeded()` เทียบ modification date ถ้าไฟล์ไม่เปลี่ยนก็ไม่อ่านซ้ำ ถ้า JSON เสียให้ใช้ค่า default และ log เตือน
- `resolvedYabaiPath()`: config → `/opt/homebrew/bin` → `/usr/local/bin` → nix

## สคริปต์

| ไฟล์ | หน้าที่ |
|---|---|
| `build.sh` | `swift build -c release` → ห่อเป็น `.app` → `strip -x` → `codesign -s -` (ad-hoc) → พิมพ์ขนาด |
| `scripts/common.sh` | ตัวแปร path, marker, บล็อก config, `find_bin`, `find_rc`, `backup` |
| `scripts/install.sh` | build, copy ไป `~/Applications`, สร้าง config เริ่มต้น, ใส่ yabai rule ตอนรัน, ตัวเลือก `--configure` / `--login` |
| `scripts/uninstall.sh` | ย้อนทุกอย่างที่ติดตั้ง และลบบล็อกระหว่าง marker ด้วย `sed` (สำรองไฟล์ไว้ก่อน) |
| `scripts/doctor.sh` | ตรวจ macOS / swift / yabai / skhd / SIP / binding ที่ซ้ำ / สถานะการติดตั้ง |
| `scripts/measure.sh` | วัดขนาด, idle RSS/CPU, latency (median/p95) จาก trace log |

## วิธีเพิ่มฟีเจอร์ใหม่ (แนวทาง)

1. ถ้าต้องดึงข้อมูลใหม่จาก yabai ให้เพิ่มฟิลด์ใน `YabaiWindow` (ใช้ `d["key"]` แบบ optional เสมอ)
2. ถ้าเป็นการตั้งค่าใหม่ ให้เพิ่มใน `Config` + `init(json:)` + `config.example.json` + `docs/SETUP.md`
3. ห้ามเพิ่ม `Timer` ที่ทำงานตอน panel ซ่อน ถ้าจำเป็นต้องมีงานเบื้องหลัง ให้ใช้ event source (Darwin notify, `DispatchSource`, yabai signal) แทน
4. รัน `measure.sh` ก่อนและหลังแก้ แล้วบันทึกตัวเลขไว้ใน PR/commit
