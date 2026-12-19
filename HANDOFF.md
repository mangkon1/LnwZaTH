# LnwZaTH — HANDOFF (เอกสารส่งต่องาน)

อัปเดตล่าสุด: 19 ธ.ค. 2026 (เวลาไทย UTC+7)
Repository: https://github.com/mangkon1/LnwZaTH — branch หลักของงาน: `lnwzath-rx9060xt` (HEAD ก่อนเอกสารนี้: `8fa9086`)
PR ที่เปิดอยู่: PR #1 "LnwZaTH: NVIDIA RTX 4070 12GB + RX 9060 XT 16GB fork ..." (`lnwzath-rx9060xt` → `main`)

เอกสารนี้เขียนให้ผู้พัฒนาคนถัดไป หรือ AI coding agent อ่านแล้วทำงานต่อได้ทันที โดยไม่ต้องไล่ประวัติทั้งหมด

---

## 1. ภาพรวมโปรเจกต์และเป้าหมาย

**LnwZaTH** ประกอบด้วย 2 ส่วน:

1. **Launcher** (PowerShell 5.1 + WPF, มี WinForms เป็น fallback) — ไฟล์หลัก `LnwZaTH.ps1`, `LnwZaTH-Ui.ps1`, `LnwZaTH-System.ps1`, `LnwZaTH-Settings.ps1`, `LnwZaTH-Analyze.ps1` เปิดผ่าน `LnwZaTH.cmd` / `LnwZaTH.vbs` ใช้ตรวจเครื่อง เลือกประสบการณ์ (ลื่นที่สุด / สมดุล / ภาพสวยที่สุด) เขียนค่าตั้ง แล้วเปิด engine
2. **Engine** — runtime ที่รันตัวเกม (เวอร์ชันคอนโซล) บน Windows ผ่าน D3D12 เขียนด้วย Rust อยู่ใน `engine/` ผลลัพธ์คือ `LnwZaTH.exe`

**ฮาร์ดแวร์เป้าหมายหลัก:** PC ที่ **CPU เป็นคอขวด** เช่น
- NVIDIA GeForce RTX 4070 12 GB + Intel Core i5-9400F (6 คอร์ / 6 เธรด) + RAM 32 GB + จอ 60 Hz (เครื่องทดสอบจริง)
- i5-12400F หรือ CPU ระดับใกล้เคียง

รองรับ AMD (เช่น RX 9060 XT 16 GB) ด้วย แต่ค่าเริ่มต้นแยกตามยี่ห้อการ์ด

**ลำดับความสำคัญ:** FPS ที่ **นิ่งและสม่ำเสมอ** มาก่อน FPS เฉลี่ยสูงสุด แผนเฟรมของเครื่อง RTX 4070 + i5-9400F คือ เพดานเฟรมจริง 30 + DLSS Frame Generation 2x = สูงสุด 60 FPS ที่แสดง (ตรงกับจอ 60 Hz)

---

## 2. กฎเหล็กของโปรเจกต์ (ต้องทำตามทุกครั้ง)

1. **DMCA:** ห้ามใส่ชื่อเกมเป้าหมาย (ชื่อทางการของตัวเกมหรือชื่อผู้พัฒนาเกม) ในโค้ด, README, HANDOFF, commit message, ชื่อไฟล์ หรือเอกสารใด ๆ ให้เรียกว่า **"the target title" / "ตัวเกม" / "โฟลเดอร์เกม"** เท่านั้น ก่อน commit ทุกครั้งให้ตรวจไฟล์ที่จะ commit และ diff ว่าไม่มีชื่อเหล่านั้น
2. **Branding:** ใช้ชื่อ **LnwZaTH** ใน UI, README, HANDOFF และเอกสารทั้งหมด ห้ามใส่เครดิตของโปรเจกต์ต้นทาง/fork อื่นใน README, UI หรือ HANDOFF แต่ **ห้ามแก้ `LICENSE` (GPL-3.0) และ copyright header ในซอร์ส**
3. **ห้ามเพิ่ม `.github/workflows`** (โฟลเดอร์ `engine/ci/` เป็นของต้นทาง ไม่ต้องเปิดใช้)
4. **ห้ามเพิ่มตัวดาวน์โหลด / torrent / magnet / self-updater** ทุกชนิด ผู้ใช้เตรียมโฟลเดอร์เกมและ DLL ภายนอกเอง
5. **ห้าม commit ไฟล์ proprietary หรือไฟล์ runtime:** DLL ของ NVIDIA DLSS / Streamline (`bin/dlss/`), `bin/SDL3.dll`, `bin/LnwZaTH.exe`, `cache/`, `logs/`, `data/`, `mods/`, `LnwZaTH.ini`, ไฟล์เกม — ดู `.gitignore` (`LnwZaTH.exe` ไม่ได้ถูก track ใน git)
6. **PowerShell 5.1 compatibility:**
   - ชื่อตัวแปรใน PowerShell **ไม่แยกตัวพิมพ์เล็ก/ใหญ่** ห้ามใช้คู่ที่ชนกัน เช่น `$c/$C`, `$f/$F`, `$p/$P`, `$s/$S`, `$pt/$Pt` (เคยทำให้หน้าตั้งค่าพังในรอบ 6)
   - exit code ของโปรเซสที่เป็นค่าติดลบ (เช่น `-1073741819`) แปลงเป็น `[uint32]` ตรง ๆ ไม่ได้ (ดูข้อ 7.3)
   - native stderr ภายใต้ `$ErrorActionPreference = 'Stop'` ทำให้สคริปต์หยุดได้ (แก้แล้วใน `0c48b6c`)
   - ไฟล์ `.ps1` ที่มีภาษาไทยต้องบันทึกเป็น UTF-8 **มี BOM** ไม่อย่างนั้น PowerShell 5.1 อ่านเพี้ยน
7. **ภาษา:** ไฟล์ `lang/*.psd1` แต่ละไฟล์ต้องมีไม่เกิน 500 keys (ถ้าเกินให้แยกไฟล์ เช่น `th-ui.psd1`, `th-help.psd1`)
8. **ทุกตัวเลือกใน Launcher ต้อง map ไปยัง key/env ของ engine ที่มีอยู่จริง** (ตรวจกับ `engine/docs/environment-variables.md` และ `LnwZaTH.settings-catalog.txt`)
9. **เครื่องผู้ใช้ (Windows):** ทำงานแบบอ่านอย่างเดียวเมื่อเป็นการตรวจ log ห้ามเปิดเกม ห้ามเปลี่ยนค่า Windows ห้ามรันแบบ admin โดยไม่ได้รับอนุญาต และห้ามเขียนทับ `bin\LnwZaTH.exe` ขณะเกมเปิดอยู่

---

## 3. โครงสร้างไฟล์ใน Repo

```
LnwZaTH/
├─ LnwZaTH.cmd                 เปิด Launcher แบบไม่มีหน้าต่าง console (เรียก LnwZaTH.vbs); ใส่ argument เช่น -NoGui จะเปิดแบบ console
├─ LnwZaTH.vbs                 เรียก powershell.exe -WindowStyle Hidden -STA -File LnwZaTH.ps1
├─ LnwZaTH.ps1                 logic หลักของ Launcher (ตรวจเครื่อง, preset, Start-Game, perf log, crash advice)
├─ LnwZaTH-Ui.ps1              UI แบบ WPF dark theme (+ WinForms fallback)
├─ LnwZaTH-System.ps1          ตรวจฮาร์ดแวร์, Doctor/ตรวจเครื่อง, Get-CrashAdvice
├─ LnwZaTH-Settings.ps1        อ่าน/เขียนค่าตั้ง
├─ LnwZaTH-Analyze.ps1         วิเคราะห์ perf log หลังเล่น
├─ LnwZaTH.default.ini         ค่าเริ่มต้นของ Launcher (ค่าของแต่ละเครื่องอยู่ใน LnwZaTH.ini ซึ่งไม่ commit)
├─ LnwZaTH.settings-catalog.txt
├─ import-check.ps1            ตรวจโฟลเดอร์เกมที่ผู้ใช้มีอยู่
├─ build-LnwZaTH.cmd           build engine บน Windows แล้วคัดลอกไป bin\
├─ lang/                       th*.psd1, en*.psd1, LnwZaTH-Lang.ps1
├─ assets/                     LnwZaTH.ico, LnwZaTH-icon.png, fonts/IBMPlexSansThai-*.ttf (OFL), ภาพ preview/mockup
├─ README.md
├─ HANDOFF.md                  เอกสารนี้
├─ LICENSE                     GPL-3.0 (ห้ามแก้)
└─ engine/                     Rust workspace
   ├─ Cargo.toml, rust-toolchain.toml (1.98.1, target x86_64-pc-windows-msvc)
   ├─ apps/larp/               binary "LnwZaTH" (build.rs ฝัง LnwZaTH.ico, คอมไพล์ replacement shaders ด้วย dxc)
   ├─ crates/larp-core/        config, logging, pad
   ├─ crates/larp-loader/      โหลด image ของตัวเกม, crash handler (crash.rs)
   ├─ crates/larp-hle/         HLE ของระบบคอนโซล: gameinput (SDL3), lifecycle (ไอคอนหน้าต่าง), dstorage, placement
   ├─ crates/larp-gpu/         D3D12 host (host.rs: ชื่อหน้าต่าง), pipeline cache/prewarm (pipeline/make.rs), pacing, reflex, DLSS/FSR
   ├─ crates/larp-shader/      แปล shader
   ├─ crates/larp-pipeline/, larp-formats/, larp-game/, larp-pe/, larp-tracy/
   ├─ shaders/                 replacement shaders
   └─ docs/                    environment-variables.md, troubleshooting-and-crashes.md, lnwzath-*.md (บันทึกรอบงาน)
```

**โฟลเดอร์ runtime บน Windows** (ตัวอย่าง `D:\LnwZaTH\`, ไม่อยู่ใน git):

| โฟลเดอร์/ไฟล์ | ใช้ทำอะไร |
|---|---|
| `bin\LnwZaTH.exe` | engine |
| `bin\SDL3.dll` | SDL3 สำหรับจอยเกม (โหลดตอน runtime) |
| `bin\dlss\` | NVIDIA DLSS + Streamline DLLs |
| `bin\fsr\` | AMD FSR DLLs (ถ้าใช้) |
| `bin\shader-replace\` | replacement shaders ที่คอมไพล์แล้ว |
| `cache\pipelines\` | pipeline blobs (`blobs-windows-v1-...\00..ff\`), `created-pipelines.bin`, `created-shaders.bin`, `drawn-pipelines.txt` |
| `cache\shaders\`, `cache\dstorage\`, `cache\images\` | แคชอื่น ๆ |
| `data\` | settings ของตัวเกม, saves, `crashes.log`, `temp\*.crash.log` ของตัวเกม |
| `logs\perf\<วันเวลา>_<preset>\` | `console.log`, `launch.json` (รวม `exit_code`), `perf.csv`, `summary.json` |
| `logs\crash\` | สำเนา console.log, advice และ zip ของรอบที่จบด้วย exit code ไม่ใช่ 0 |
| `logs\launcher-error.txt` | error ของ Launcher เอง |
| `LnwZaTH.ini` | ค่าของ Launcher บนเครื่องนั้น |

หมายเหตุ: repo ปัจจุบัน **ไม่มีโฟลเดอร์ `presets/`** — preset ของแต่ละการ์ดถูกสร้างในโค้ด Launcher และ `LnwZaTH.default.ini`

---

## 4. สิ่งที่ทำเสร็จแล้ว (commit สำคัญบน `lnwzath-rx9060xt`)

| Commit | สรุป |
|---|---|
| `8fa9086` | ฝัง `LnwZaTH.ico` เป็นไอคอนของ `LnwZaTH.exe` (resource id 1 ผ่าน `apps/larp/build.rs`) และตั้งไอคอนให้หน้าต่างเกม/Taskbar/Alt+Tab (`crates/larp-hle/src/modules/lifecycle.rs`); เปลี่ยนชื่อหน้าต่างเป็น `LnwZaTH (dev) | 30 fps ...` (`crates/larp-gpu/src/host.rs`) |
| `d02594e` | เปิด Launcher และ engine โดยไม่แสดงหน้าต่าง cmd (`LnwZaTH.vbs`) |
| `0c48b6c` | แก้ Start-Game หยุดทำงานเมื่อ engine เขียน stderr บน PowerShell 5.1 |
| `f9073f5` | Round 13: เปิดตัวเลือกความลื่นทั้งหมดใน UI, ปรับ Doctor, แก้ข้อความซ้อนกันทั้งหมด |
| `615e2dc` | Round 12b: ฝังฟอนต์ IBM Plex Sans Thai, ตัวอักษรใหญ่และสว่างขึ้น |
| `2126629` | Round 12: ไอคอน LnwZaTH, UI WPF dark theme พร้อม guided tour |
| `845f20d` | Round 11: NVIDIA DXCache warm-map, async logging, absolute pacing, audio P-core QoS, retry error 1450, จับ crash 0xC0000374 |
| `ca4243a` | Round 10: สำหรับ PC ที่ CPU เป็นคอขวด — list lock แบบเบา, view cache, thread QoS |
| `91d3a0b` | Round 9: เน้น FPS นิ่ง — precise frame wait, steady caps, ตัววัดความนิ่ง |
| `69dbbed`, `296345a` | แผนเฟรมอ่านการ์ดจอที่ตรวจพบจริง; เลือกยี่ห้อการ์ด (`gpu_vendor`); ซ่อนค่าที่ engine ไม่ได้อ่าน |
| `b9bd74f` | CPU ระดับกลาง + GPU แรง = CPU-limited (ไม่ใช่เครื่องอ่อน) → เปิด CPU assist |
| `aef2f36`, `0713fa6` | หน้าหลักแบบเลือกครั้งเดียว; แก้ crash ตอนเปิด Launcher และบันทึก `launcher-error.txt` |
| `62f76d8` | ปรับเป้าเป็น RTX 4070 12 GB, ตรวจยี่ห้อ GPU, PC check, crash advice |
| `7320eaa` | เลือกภาษา ไทย/อังกฤษ, checklist นำเข้าโฟลเดอร์เกม |

**ฟีเจอร์ความลื่นของ engine ที่ Launcher ตั้งค่าได้** (ดูรายละเอียดใน `engine/docs/environment-variables.md`):
- `LARP_REFLEX` (on/off/boost) — NVIDIA Reflex
- `LARP_NO_TEARING` — ปิด tearing ของ DXGI
- `LARP_PRECISE_PACING`, `LARP_EVEN_PACING` — จัดจังหวะเฟรมให้สม่ำเสมอ
- `LARP_AUDIO_MMCSS` — MMCSS Pro Audio สำหรับเธรดเสียง (ปิดเป็นค่าเริ่มต้น)
- `LARP_PLAY_WORKERS` — จำกัด pipeline workers ระหว่างเล่น เพื่อเหลือเธรดให้เกม
- `LARP_DSTORAGE_WORKERS` — จำนวนเธรด DirectStorage
- `LARP_LIST_LOCK`, `LARP_VIEW_CACHE`, `LARP_THREAD_QOS` — ลดภาระ CPU
- DLSS upscaling + DLSS Frame Generation 2x (RTX 40 ทำ FG ได้สูงสุด 2x)

**จอยเกม:** engine โหลด `SDL3.dll` ตอน runtime (`crates/larp-hle/src/modules/gameinput/sdl.rs`; ระบุโฟลเดอร์ด้วย `LARP_SDL_PATH` ได้ ถ้าไม่ระบุจะหาในโฟลเดอร์ของ exe) ทดสอบกับ **Fantech WGP14V2 Nova Pro** ที่ต่อในโหมด PS4/DS4 HID (`VID_054C&PID_09CC`) — log รอบ 09:59 แสดง `host pads: from SDL 3.4.22 (D:\LnwZaTH\bin\SDL3.dll)` และ `connected: PS4 Controller`

---

## 5. วิธี Build `LnwZaTH.exe`

ผลลัพธ์ต้องเป็น **Windows x64, static CRT** (ไม่ต้องติดตั้ง Visual C++ Redistributable) profile release: opt-level 3, fat LTO, codegen-units 1

### 5.1 Cross-compile บน Linux (cargo-xwin)
ต้องมี: Rust ตาม `engine/rust-toolchain.toml`, `cargo-xwin`, `clang-cl`/`lld-link` (LLVM), `llvm-rc`, และ `dxc` สำหรับ Linux (ใช้คอมไพล์ replacement shaders)

```bash
cd engine
export RUSTFLAGS="-C target-feature=+crt-static"
export DXC=/path/to/dxc            # dxc ของ Linux (ถ้าต้องตั้ง LD_LIBRARY_PATH ให้ทำ wrapper script)
export XWIN_ACCEPT_LICENSE=1
export LARP_COMMIT=lnwzath-rx9060xt
cargo xwin build --release -p larp --target x86_64-pc-windows-msvc
# ผลลัพธ์: target/x86_64-pc-windows-msvc/release/LnwZaTH.exe
```

### 5.2 Build บน Windows (MSVC)
ต้องมี Rust, Visual Studio 2022 C++ Build Tools และ Windows SDK ที่มี `dxc.exe` และ `rc.exe`
```bat
build-LnwZaTH.cmd
rem หรือ:
cd engine
set RUSTFLAGS=-C target-feature=+crt-static
cargo build --release -p larp
rem ผลลัพธ์: engine\target\release\LnwZaTH.exe  -> คัดลอกไป bin\LnwZaTH.exe
```

### 5.3 ไอคอน
`engine/apps/larp/build.rs` (ฟังก์ชัน `icon()`) สร้าง `lnwzath.rc` ที่มี `1 ICON "LnwZaTH.ico"` แล้วเรียก `llvm-rc` / `rc.exe` (หรือตัวที่ระบุใน env `RC`) ถ้าไม่พบ resource compiler build จะผ่านแต่ **ไม่มีไอคอน** และขึ้น warning `LnwZaTH icon: no resource compiler`

### 5.4 ตรวจผลลัพธ์
```bash
llvm-readobj --coff-resources LnwZaTH.exe | grep -A3 "Type: ICON"                  # ต้องมี ICON / GROUP_ICON id 1
llvm-readobj --coff-imports LnwZaTH.exe | grep -iE "vcruntime|msvcp|ucrtbase"      # ต้องไม่มีผลลัพธ์ (static CRT)
sha256sum LnwZaTH.exe
```
exe ที่ติดตั้งบนเครื่องทดสอบตอนนี้ (สร้าง 09:39 น., SHA-256 `077322bf263cd37bca3136f4bdbc06b4c12c53c494b5ed33b6da88826863cd87`) มี resource ICON ครบ และ import เฉพาะ DLL ของระบบ

การติดตั้ง: ปิดเกมก่อน แล้วคัดลอกทับ `D:\LnwZaTH\bin\LnwZaTH.exe`

---

## 6. ไฟล์ Runtime ที่ไม่ได้เก็บใน Git

| ไฟล์ | วางที่ | ที่มา |
|---|---|---|
| `SDL3.dll` (v3.4.22 ขึ้นไป) | `bin\` (ข้าง `LnwZaTH.exe`) | GitHub Releases ทางการของ `libsdl-org/SDL` ไฟล์ `SDL3-<ver>-win32-x64.zip` (license zlib) — จำเป็นสำหรับจอย DS4 / DualSense / จอยบุคคลที่สาม |
| `nvngx_dlss.dll`, `nvngx_dlssg.dll` | `bin\dlss\` | NVIDIA DLSS SDK ทางการ (บนเครื่องทดสอบ: DLSS 310.9.16) |
| `sl.interposer.dll`, `sl.common.dll`, `sl.dlss.dll`, `sl.dlss_g.dll`, `sl.reflex.dll`, `sl.pcl.dll` | `bin\dlss\` | NVIDIA Streamline SDK ทางการ (บนเครื่องทดสอบ: v2.14.16) |
| FSR DLLs | `bin\fsr\` | AMD FidelityFX SDK (ใช้เมื่อไม่ใช้ DLSS) |

ถ้าไม่มี DLL ของ DLSS engine จะใช้ FSR แทน

---

## 7. ปัญหาที่พบและสถานะปัจจุบัน

### 7.1 หน้า "Loading cached pipelines" ตอนเปิดเกม และกดอะไรไม่ได้
- ตอนเริ่ม engine จะสร้าง pipeline ล่วงหน้าจากรายการของรอบก่อนและที่ตัวเกมสร้าง ระหว่างนั้น `holding_input()` (`engine/crates/larp-gpu/src/pipeline/make.rs`) **บล็อกอินพุตทั้งหมดทั้งจอยและคีย์บอร์ด** จนคิวว่างต่อเนื่อง 3 วินาที (`HOLD_EMPTY`) — เป็นพฤติกรรมที่ตั้งใจ เพื่อไม่ให้กระตุกระหว่างเล่น
- งานนี้คือการแปลและคอมไพล์ shader จึงใช้ **CPU** (ไดรเวอร์การ์ดจอคอมไพล์บน CPU) ไม่ใช่ GPU
- blob ที่คอมไพล์แล้วเก็บใน `cache\pipelines\blobs-windows-v1-...\00..ff\` และสะสมทุกรอบ รอบแรกจึงช้ามาก รอบถัดไปโหลดจากแคชเร็วขึ้น
- จำนวน blob ตอน 11:42 น.: **74,626 ไฟล์ (~2.6 GB)** โดย 16,311 ไฟล์ถูกเขียนระหว่างรอบ 09:59–11:38
- **ข้อควรระวัง:** `LARP_SKIP_PIPELINES` **ไม่ได้** ข้ามการ prewarm ตอนเปิดเกม ตัวแปรนี้รับรายการ shader hash 16 หลักที่ต้องการ "ไม่ใช้" pipeline นั้น (ใช้ debug เช่น DOF) ถ้าก่อนหน้านี้มีการบอกผู้ใช้ว่าเป็นโหมดข้าม prewarm ให้ถือว่าข้อมูลนั้นผิด ปัจจุบันยังไม่มีตัวเลือกใน Launcher สำหรับข้ามหรือลดการ prewarm

### 7.2 เกมหลุด 19 ธ.ค. 2026 เวลา 11:37:59 น. (UTC+7)
**หลักฐาน**
- รอบที่หลุด: `logs\perf\20261219_095905_rtx4070-12-balanced\` เริ่ม 09:59:07 จบ 11:38:02, `launch.json` → `"exit_code": -1073741819` = **0xC0000005 (ACCESS_VIOLATION)**
- `console.log` บรรทัด 4904 และ 4919:
  ```
  larp: first-chance exception 0xc0000005 at larp-image-b99f876b74d4a77f.dll+0x2ab96f (read 0x7ffa842c9c5f: nothing mapped there)
  larp: unhandled exception 0xc0000005 at larp-image-b99f876b74d4a77f.dll+0x2ab96f (read 0x7ffa842c9c5f: nothing mapped there)
    rax 0x80 rbx 0x7ff9842c9c60 rcx 0x7ff9842c1150 rdx 0x5d rsi 0x7ff9842c9c70 rdi 0x0 ... r11 0xffffffff ... r13 0x1e4013f8428
    code 42 8a 2c 1b 49 c1 e3 04 42 88 2c 33 49 c1 e6
  ```
- บันทึกเดียวกันอยู่ใน `data\7952987A\crashes.log` และ `logs\crash\20261219_095905-console.log`
- crash log ของตัวเกมเอง (`data\7952987A\temp\*.crash.log`, 11:37:59): เล่นมา 1h:38m:43s, "Game State: Game Running", ไม่ได้ pause, ผู้เล่นอยู่ในรถ สุขภาพเต็ม, wanted 0, pools ไม่เต็ม, หน่วยความจำของเกมยังเหลือมาก → ตัวเกมบันทึก crash ระหว่างเล่นในโลก
- หลังจากนั้น log แสดงตัวรายงาน crash ของตัวเกม (Breakpad) เตรียมส่ง minidump
- ก่อนหลุดไม่กี่วินาที: ~21 fps จริง (แสดง ~42 fps ด้วย FG 2x), VRAM 8.6 GB จากงบ ~11.2 GB, process private ~4.7 GB, ไม่มี WARN/ERROR ใน log, `device_removed: 0` ใน `summary.json`
- Windows Event Log: **ไม่มี** Application Error / WER ของ `LnwZaTH.exe` ในช่วงนั้น (engine จัดการ exception เองแล้วจบโปรเซส) และไม่มี error ของ `nvlddmkm`/Display ใน System log → ไม่ใช่ไดรเวอร์การ์ดจอหลุด
- `LnwZaTH.exe` ไม่ได้ทำงานอยู่แล้วหลังหลุด

**การวิเคราะห์**
- ที่อยู่ที่ผิดพลาดอยู่ใน **โค้ดของตัวเกมเอง** (`larp-image-...`, image ที่ engine โหลด) ไม่ใช่ใน DLL ของ engine, D3D12 หรือไดรเวอร์
- ถอดรหัสคำสั่งที่ผิดพลาด `42 8a 2c 1b` = `mov ch, byte ptr [rbx + r11]` โดย `rbx = 0x7ff9842c9c60`, `r11 = 0xffffffff` → `0x7ff9842c9c60 + 0xffffffff = 0x7ffa842c9c5f` ตรงกับที่อยู่ที่อ่านไม่ได้พอดี แปลว่าโค้ดใช้ค่า index **0xFFFFFFFF (เท่ากับ -1 / "ไม่พบ")** เป็น offset โดยไม่ตรวจสอบ ทำให้ชี้เลยออกไปเกือบ 4 GB
- รูปแบบนี้มักเกิดจากข้อมูลเกม/สคริปต์/ภารกิจที่อ้างถึงสิ่งที่ไม่มีอยู่ หรือสถานะที่ engine จำลองต่างจากคอนโซล แต่จากหลักฐานที่มี **ยังระบุไม่ได้ว่าเกิดจาก engine หรือเป็นบั๊กของตัวเกม** และยังไม่มี stack trace แบบมีชื่อฟังก์ชัน
- รอบก่อนหน้าในเช้าวันเดียวกัน (09:13, 09:19, 09:38, 09:43) จบด้วย exit code 1 และไม่มี access violation จึงเป็นคนละกรณี

**แนวทางแก้ / ลดปัญหา**
1. เปิดเกมใหม่ได้ตามปกติ แคช pipeline ยังอยู่ครบ ไม่ต้องลบ `cache\`
2. ถ้าเกิดซ้ำ ให้เก็บ `logs\crash\`, `data\7952987A\crashes.log` และ `data\...\temp\*.crash.log` ของแต่ละครั้ง แล้วเทียบว่า crash ที่ `+0x2ab96f` ซ้ำที่เดิมหรือไม่ และเกิดในภารกิจ/ฉากเดียวกันหรือไม่
3. ถ้าซ้ำที่ address เดิม ให้ไล่ใน engine ว่ามี HLE/hook ใดคืนค่า -1 หรือ pointer ที่ไม่ถูกต้องให้ตัวเกมในเส้นทางนั้น (ใช้ `LARP_STACKS_AT_KILL` เป็นตัวอย่างแนวทาง dump stack ของเธรดอื่น) และเทียบกับ upstream/fork อื่นว่ามีรายงานเดียวกันหรือไม่
4. ถ้าเกิดครั้งเดียวและเล่นต่อได้ ไม่ต้องเปลี่ยนค่าใด ๆ

### 7.3 บั๊กของ Launcher: ไม่แสดงคำแนะนำเมื่อ exit code ติดลบ
`logs\launcher-error.txt` เวลา 11:38:02:
```
Cannot convert value "-1073741819" to type "System.UInt32". ...
at Get-CrashAdvice, D:\LnwZaTH\LnwZaTH-System.ps1: line 327
at Start-Game, D:\LnwZaTH\LnwZaTH.ps1: line 1196
```
`Get-CrashAdvice` ทำ `$rc -band 0xFFFFFFFF` แล้ว cast เป็น `[uint32]` แต่ใน PowerShell 5.1 ผลของ `-band` กับค่าติดลบยังเป็น signed จึง cast ไม่ได้ ทำให้รอบนี้ **ไม่มีไฟล์ `*-advice.txt`** และไม่แสดงคำแนะนำ crash (log ยังถูกเก็บครบ) แนวทางแก้: แปลงผ่าน `[int64]` ก่อน เช่น `'0x{0:X8}' -f ([int64]$rc -band 0xFFFFFFFFL)` หรือใช้ `[BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$rc), 0)` แล้วทดสอบด้วย `-1073741819`

### 7.4 อื่น ๆ
- ไฟล์ `assets\LnwZaTH.ico` และ `assets\LnwZaTH-icon.png` ใน `D:\LnwZaTH\` บนเครื่องทดสอบเป็นไฟล์โลโก้คนละเวอร์ชันกับใน repo (ขนาดไฟล์เล็กกว่า) สคริปต์และไฟล์ภาษาบนเครื่องตรงกับ repo ทั้งหมด ไม่ต้อง sync
- ประสิทธิภาพรอบล่าสุด (`summary.json`): avg 27.9 fps, shown 32.7 fps, 1% low 11.9 fps, stutters 20.2 ครั้ง/นาที, stability score 37, GPU busy เฉลี่ย 34% → ยังเป็น CPU-bound และยังมีอาการกระตุก ควรเก็บเป็นข้อมูลเทียบในรอบถัดไป

---

## 8. งานที่ควรทำต่อ

1. แก้ `Get-CrashAdvice` ให้รับ exit code ติดลบได้ (ข้อ 7.3) และเพิ่มข้อความแนะนำสำหรับ 0xC0000005
2. ติดตาม crash `+0x2ab96f` ว่าเกิดซ้ำหรือไม่ (ข้อ 7.2)
3. ปรับ UX ของหน้า prewarm: แสดงข้อความว่า "กำลังเตรียม shader ครั้งแรก ใช้เวลานาน และจะกดปุ่มไม่ได้จนกว่าจะเสร็จ" พร้อมเปอร์เซ็นต์/เวลาโดยประมาณ และพิจารณาเพิ่มตัวเลือก engine/Launcher สำหรับลดหรือเลื่อนการ prewarm (ยังไม่มีในตอนนี้)
4. รวม `SDL3.dll` (zlib license แจกต่อได้ถ้าแนบ license) ใน zip ของ Release เพื่อให้จอยใช้งานได้ทันที — ห้ามรวม DLL ของ NVIDIA
5. ปรับไอคอนใน `D:\LnwZaTH\assets\` บนเครื่องทดสอบให้ตรงกับ repo ถ้าต้องการ
6. ตรวจ PR #1 อีกครั้ง (DMCA, branding, ไม่มีไฟล์ runtime) แล้ว merge เมื่อพร้อม
7. ปรับความนิ่งของ FPS ต่อสำหรับเครื่อง CPU-bound (stutter ~20 ครั้ง/นาทีในรอบล่าสุด)

---

## 9. ตำแหน่ง log ที่ใช้ตรวจเมื่อเกมหลุด

```powershell
Get-ChildItem D:\LnwZaTH\logs\perf | Sort-Object LastWriteTime | Select-Object -Last 3
Get-Content <โฟลเดอร์รอบล่าสุด>\launch.json          # มี exit_code
Get-Content <โฟลเดอร์รอบล่าสุด>\console.log -Tail 80
Select-String -Path <โฟลเดอร์รอบล่าสุด>\console.log -Pattern 'exception|panic|fatal|device removed|out of memory'
Get-Content D:\LnwZaTH\logs\launcher-error.txt
Get-Content D:\LnwZaTH\data\7952987A\crashes.log
Get-WinEvent -FilterHashtable @{LogName='Application'; StartTime=(Get-Date).AddHours(-2)}
(Get-ChildItem D:\LnwZaTH\cache\pipelines -Recurse -File).Count
```
(exit code ที่พบบ่อย: `-1073741819` = 0xC0000005 access violation, `-1073740940` = 0xC0000374 heap corruption, `0x887A0005/6/7` = DXGI device removed/hung/reset)
