# RetroSpace — Functional & Non-functional Requirements

เวอร์ชันเอกสาร: 0.3 (19 ธ.ค. 2026) · สถานะ: v0.1 ใช้งานจริงแล้ว / v0.3 (แท็บ) เขียนเสร็จ รอ build ทดสอบ

## 1. ภาพรวมและเป้าหมาย

RetroSpace คือ **window switcher แบบคีย์บอร์ดล้วน** สำหรับ macOS ที่ทำงานร่วมกับ yabai และ skhd เมื่อกด `Hyper + 8` จะมีหน้าต่างเล็กหน้าตาแบบ Windows 98 โผล่ขึ้นมา แสดงหน้าต่างที่เปิดอยู่ทั้งหมดเป็นการ์ด เลือกการ์ดแล้วระบบจะพาไปที่ Space ของหน้าต่างนั้นและ focus ให้ทันที

**ปัญหาที่แก้:** มี 10–16 Spaces กับหลายโปรเจ็กต์เปิดพร้อมกัน (VS Code หลาย workspace, Chrome localhost, iTerm, Claude, Codex, Spotify) ทำให้จำไม่ได้ว่าอะไรอยู่ Space ไหน Mission Control ก็ช้าและต้องใช้เมาส์

**ขอบเขต:** เป็นเครื่องมือ *นำทางไปยังหน้าต่าง* เท่านั้น ไม่ใช่ app launcher และไม่ได้มาแทน Mission Control

**ผู้ใช้เป้าหมาย:** นักพัฒนาที่ใช้ yabai/skhd และทำงานด้วยคีย์บอร์ดเป็นหลัก (ตอนนี้คือเจ้าของเครื่องคนเดียว)

## 2. Functional Requirements

| ID | Requirement | สถานะ |
|---|---|---|
| **FR-1 การเรียกใช้** | | |
| FR-1.1 | กด `Hyper + 8` (ผ่าน skhd) แล้วสลับเปิด/ปิด panel | ✅ |
| FR-1.2 | ถ้าแอปยังไม่รัน ให้ hotkey สั่งเปิดแอปแล้วแสดง panel เลย | ✅ |
| FR-1.3 | panel อยู่กลางจอที่มีหน้าต่าง focus อยู่ (ถ้าไม่มี ใช้จอที่เมาส์อยู่) | ✅ |
| FR-1.4 | panel ลอยเหนือทุกหน้าต่าง, yabai ไม่จัด tile, ใช้ได้ทุก Space และทุกจอ | ✅ |
| **FR-2 การค้นหาหน้าต่าง** | | |
| FR-2.1 | ใช้ yabai เป็นแหล่งข้อมูลหลัก (window, Space, display) | ✅ |
| FR-2.2 | แต่ละการ์ดแสดง: ไอคอนแอป, ชื่อแอป, ชื่อหน้าต่างแบบย่อ, Space, ปุ่มลัดตัวเลข | ✅ |
| FR-2.3 | หน้าต่างหลายบานของแอปเดียวกันเลือกแยกกันได้ | ✅ |
| FR-2.4 | editor แสดงชื่อโปรเจ็กต์ (`index.ts — dormitory` → `dormitory`) และตัดชื่อเบราว์เซอร์ท้าย title ออก | ✅ |
| FR-2.5 | รองรับหน้าต่างที่ไม่มี title, ย่ออยู่ (`[min]`), แอปถูก hide (`[hidden]`) และหน้าต่างที่ปิดไปแล้ว | ✅ |
| FR-2.6 | กรองหน้าต่างระบบ/ขนาดศูนย์ และแอปที่ผู้ใช้สั่งยกเว้น | ✅ |
| **FR-3 การนำทาง** | | |
| FR-3.1 | ตอนเลือก ให้ถาม yabai ตำแหน่งล่าสุดของหน้าต่างก่อนเสมอ | ✅ |
| FR-3.2 | ถ้ามี scripting addition ใช้ `space --focus` ถ้าไม่มี ปล่อยให้ macOS สลับ Space เอง | ✅ |
| FR-3.3 | คืนหน้าต่างที่ย่ออยู่ / unhide แอปก่อน focus | ✅ |
| FR-3.4 | **ห้ามย้ายหน้าต่างข้าม Space** | ✅ |
| FR-3.5 | ซ่อน panel ทันทีที่เลือก | ✅ |
| **FR-4 คีย์บอร์ด** | | |
| FR-4.1 | ลูกศร / `Ctrl-N` `Ctrl-P` เลื่อน selection | ✅ |
| FR-4.2 | `Tab` / `Shift-Tab` ไปการ์ดถัดไป/ก่อนหน้า | ✅ |
| FR-4.3 | `Enter` focus การ์ดที่เลือก | ✅ |
| FR-4.4 | `1`–`9` (ตอนช่องค้นหาว่าง) และ `⌘1`–`⌘9` (ได้ทุกเมื่อ) เลือกการ์ดตามเลข | ✅ |
| FR-4.5 | `Esc`, `⌘W` หรือคลิกที่อื่น ปิด panel แล้วคืน focus ให้แอปเดิม | ✅ |
| FR-4.6 | พิมพ์เพื่อค้นหาจากชื่อแอป, alias, title, โปรเจ็กต์ และ `s4` (Space) / `d2` (จอ) | ✅ |
| FR-4.7 | ตอนเปิด เลือกหน้าต่าง "ก่อนหน้า" ไว้ให้อัตโนมัติแบบ Alt-Tab และลำดับไม่สลับระหว่างที่ใช้ | ✅ |
| **FR-5 หน้าตาและเสียง** | | |
| FR-5.1 | สไตล์ Win95/98: พื้นเงิน `#C0C0C0`, title bar กรมท่า `#000080`, ขอบนูน/ยุบ, มุมเหลี่ยม | ✅ |
| FR-5.2 | กว้าง 480–560 px, grid 3–4 คอลัมน์, ความสูงปรับตามจำนวนหน้าต่าง, เกินกำหนดให้ scroll | ✅ |
| FR-5.3 | มี title bar, ช่องค้นหา, status bar บอกจำนวนหน้าต่างและปุ่มลัด | ✅ |
| FR-5.4 | เสียง 8-bit ตอนเปิด / ปิด / เลือก (ปิดหรือปรับระดับเสียงได้) | ✅ |
| **FR-6 การตั้งค่า** | | |
| FR-6.1 | ไฟล์ JSON (ไม่ใส่ก็ได้) สำหรับ: จำนวนคอลัมน์, ความกว้าง, แถวสูงสุด, compact, การเรียง, แอปที่ยกเว้น, แอปที่ให้ขึ้นก่อน, alias, path ของ yabai, เสียง | ✅ |
| FR-6.2 | หา yabai เองทั้ง path ของ Apple Silicon และ Intel Homebrew | ✅ |
| FR-6.3 | ไม่มีหน้า Settings (ตั้งใจไว้สำหรับ MVP) | ✅ |
| **FR-7 การติดตั้ง** | | |
| FR-7.1 | มีสคริปต์ build / install / uninstall / doctor / measure | ✅ |
| FR-7.2 | ไม่เขียนทับ config ของ yabai/skhd ที่มีอยู่ แก้เฉพาะเมื่อสั่ง `--configure` และสำรองไฟล์ไว้ก่อน | ✅ |
| FR-7.3 | ถ้ามี binding `hyper - 8` อยู่แล้ว ให้เตือนและไม่แก้ไฟล์ | ✅ |

| **FR-8 แท็บ** | | |
| FR-8.1 | panel มี 5 แท็บ: Windows · Keys · Ports · Memory · Layout แท็บอื่นนอกจาก Windows จะแสดงเมื่อกดเรียกเท่านั้น | 🧪 |
| FR-8.2 | สลับแท็บด้วย `⌃⇥`/`⌃⇧⇥`, `⌥1`–`⌥5`, คลิกที่แท็บ, ลูกศร `←→` (ในแท็บที่เป็นรายการ) หรือพิมพ์ `?` `:` `!` `=` ตอนช่องค้นหาว่าง | 🧪 |
| **FR-9 Keys (คู่มือ skhd)** | | |
| FR-9.1 | อ่าน skhdrc ทุกครั้งที่เปิดแท็บ จัดกลุ่มตาม comment `# หัวข้อ` และใช้ `#!` เป็นหมายเหตุของ binding ถัดไป | 🧪 |
| FR-9.2 | แปลงคำสั่งเป็นภาษาคน เช่น `yabai -m space --focus 7` → "Focus space 7" | 🧪 |
| FR-9.3 | วาดคีย์บอร์ด ANSI: modifier ของ binding ที่เลือกจะยุบลง และทุกปุ่มในกลุ่ม modifier เดียวกันแสดงสัญลักษณ์บอกหน้าที่ (← ↓ ↑ →, เลข Space, ⇢N, ⇄, ⟳ …) | 🧪 |
| FR-9.4 | หมวดที่มีคำสั่ง navigation (`--focus`) ขึ้นก่อนและมี ★ กำกับ | 🧪 |
| FR-9.5 | กด Enter เพื่อรันคำสั่งของ hotkey นั้น (เหมือนกดปุ่มจริง) | 🧪 |
| **FR-10 Memory** | | |
| FR-10.1 | เตือนเมื่อแอปใดใช้ RAM เกินเกณฑ์ (ค่าเริ่มต้น 1.5 GB/แอป และตั้งแยกรายแอปได้) หรือเมื่อ memory pressure เป็น warning/critical | 🧪 |
| FR-10.2 | เตือนด้วย balloon Win98 มุมขวาล่าง (ไม่แย่ง focus) + เสียงเตือน 8-bit มีปุ่ม Details / Ignore app / Silence 1h | 🧪 |
| FR-10.3 | Ignore รายแอปได้ (เก็บถาวร) และ Silence ทั้งระบบ 1 ชั่วโมงได้ | 🧪 |
| FR-10.4 | แท็บ Memory แสดงแอปเรียงตาม RAM (รวม helper process เข้ากับแอปแม่) พร้อมแถบ █░ เทียบกับเกณฑ์ | 🧪 |
| FR-10.5 | **ไม่ kill อัตโนมัติ** ผู้ใช้กด `⌘K` สองครั้งเพื่อ quit เอง | 🧪 |
| **FR-11 Ports** | | |
| FR-11.1 | แสดง TCP port ที่กำลัง listen: port, process, โปรเจ็กต์ (จาก cwd), pid | 🧪 |
| FR-11.2 | Enter เปิด `http://localhost:PORT`, `⌘K` สองครั้ง kill (SIGTERM) | 🧪 |
| **FR-12 Layout (จัด Space)** | | |
| FR-12.1 | กฎใน config: แอป (+ คำใน title) → Space (เลข / `first` / `last` / ค่าติดลบ) | 🧪 |
| FR-12.2 | แท็บ Layout แสดง preview ว่าหน้าต่างไหนจะย้ายจากไหนไปไหน ยังไม่ย้ายจนกว่าจะกด Enter (ทั้งหมด) หรือ `⌘M` (ทีละอัน) | 🧪 |
| FR-12.3 | hotkey (ไม่ใส่ก็ได้) `notifyutil -p com.retrospace.arrange` จัดให้ทันทีโดยไม่ preview | 🧪 |

> 🧪 = เขียนโค้ดแล้ว รอ build และทดสอบบนเครื่องจริง

## 3. Non-functional Requirements

| ID | Requirement | วิธีตรวจ |
|---|---|---|
| NFR-1 | Swift + AppKit เท่านั้น ไม่มี dependency ภายนอก, ไม่มี WebView/Electron | `Package.swift` ไม่มี dependencies |
| NFR-2 | ตอนซ่อน CPU ต้อง ≈ 0 ข้อยกเว้นเดียวคือ Memory monitor ที่ตรวจทุก 60 วินาที (เรียก `ps` ครั้งเดียว, timer leeway 10 วินาที) ปิดได้ด้วย `memory.enabled=false` | `measure.sh` → CPU-seconds ใน 30 วินาที |
| NFR-3 | เปิด panel ครั้งที่สอง (warm) แทบทันที: เป้า median < 30 ms ฝั่งแอป | `measure.sh` → median/p95 |
| NFR-4 | binary เล็ก (`-Osize`, `strip`) | `measure.sh` → ขนาดไฟล์ |
| NFR-5 | RAM ตอน idle ต่ำ | `measure.sh` → RSS / footprint |
| NFR-6 | ไม่ขอสิทธิ์ Screen Recording / Accessibility / Automation (ใช้ข้อมูลจาก yabai) | ไม่มี usage description ใน Info.plist |
| NFR-7 | ไม่มี Dock icon, ไม่มี menu bar icon, รันได้ instance เดียว | `LSUIElement`, `LSMultipleInstancesProhibited` + เช็คตอนเริ่ม |
| NFR-8 | ถ้า yabai ไม่ตอบ ต้องไม่ค้าง (timeout 1 วินาที) แล้วแสดง error ใน panel | `YabaiClient.run` |
| NFR-9 | รองรับ macOS 13 ขึ้นไป ทั้ง arm64 และ x86_64 (`--universal`) | `build.sh` |

> ตัวเลขประสิทธิภาพทั้งหมดต้องมาจากการวัดด้วย `scripts/measure.sh` บนเครื่องจริง ห้ามเขียนตัวเลขที่ไม่ได้วัด

## 4. สิ่งที่ไม่อยู่ในขอบเขต (Out of scope)

- สลับ **แท็บ** เบราว์เซอร์ (yabai เห็นแค่ window จึงเห็นเฉพาะแท็บที่ active)
- เปิดแอปใหม่ / ใช้เป็น launcher
- ย้ายหรือจัดเรียงหน้าต่าง
- ภาพตัวอย่าง (thumbnail) ของหน้าต่าง เพราะต้องใช้สิทธิ์ Screen Recording

## 5. Backlog

| ID | Feature | สถานะ |
|---|---|---|
| BL-1 | RAM monitor + เตือน | ทำแล้ว → FR-10 |
| BL-2 | Keys cheat-sheet | ทำแล้ว → FR-9 |
| BL-3 | Project profiles (เปิดชุดแอปของโปรเจ็กต์) | ยังไม่ทำ |
| BL-4 | Dev-port monitor | ทำแล้ว → FR-11 |
| BL-5 | Space layout | ทำแล้ว → FR-12 |
| BL-6 | Space names บนการ์ด | ยังไม่ทำ |
