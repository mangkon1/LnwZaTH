# LnwZaTH — HANDOFF (เอกสารส่งต่องาน)

อัปเดตล่าสุด: 22 ธ.ค. 2026 (เวลาไทย UTC+7)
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
4. **ห้ามเพิ่มตัวดาวน์โหลดเกม / torrent / magnet / self-updater** ทุกชนิด ผู้ใช้เตรียมโฟลเดอร์เกมเอง **ข้อยกเว้นเดียว (Round 14):** การดึง **คอมโพเนนต์ runtime** (DLSS / DLSS-FG / Streamline / FSR / SDL3) จากแหล่ง HTTPS ทางการที่ปัก URL และ SHA-256 ไว้ตายตัวใน `LnwZaTH-Runtimes.ps1` ทำได้ **เฉพาะไฟล์ที่หายไป (missing) เท่านั้น** — ตรวจ hash ก่อนย้ายเข้าที่, ไม่เขียนทับไฟล์ที่มีอยู่, ไฟล์ที่ hash ไม่ตรงรายงานอย่างเดียวไม่แตะ; ห้ามใช้กลไกนี้ดาวน์โหลดตัวเกม ไฟล์เกม หรือ self-update ตัว Launcher/engine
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
├─ LnwZaTH-Ui.ps1              UI แบบ WPF dark theme (Round 15: flat slab — แผ่นเอียงเฉพาะแท็บที่เลือก/โหมดที่เลือก/ปุ่ม PLAY, ไม่มี effect เบลอ) (+ WinForms fallback)
├─ LnwZaTH-System.ps1          ตรวจฮาร์ดแวร์, Doctor/ตรวจเครื่อง, Get-CrashAdvice
├─ LnwZaTH-Settings.ps1        อ่าน/เขียนค่าตั้ง
├─ LnwZaTH-Analyze.ps1         วิเคราะห์ perf log หลังเล่น
├─ LnwZaTH-Runtimes.ps1        pre-flight ก่อน PLAY (Round 14): ตรวจไฟล์ runtime ที่ค่าที่เลือกต้องใช้ (DLSS / DLSS-FG / Streamline / FSR / SDL3) เทียบ SHA-256 ที่ปักไว้ แล้วดาวน์โหลดเฉพาะไฟล์ที่หายจากแหล่ง HTTPS ทางการ (NVIDIA DLSS repo, NVIDIA Streamline release, GPUOpen FidelityFX-SDK, libsdl-org SDL release); ไม่เขียนทับไฟล์เดิม; อ่านอย่างเดียวต่อโฟลเดอร์เกม (`Get-RuntimeGameIssues`)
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
| `logs\runtimes.log` | บันทึกการตรวจ/ดาวน์โหลดคอมโพเนนต์ runtime (Round 14): ติดตั้ง/ล้มเหลว/ชื่อไฟล์พร้อม hash |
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
- DLSS upscaling + DLSS Frame Generation 2x (RTX 40 ทำ FG ได้สูงสุด 2x) — Launcher ตั้ง `LARP_FG_BACKEND=ngx` เมื่อเฟรมเจเนอเรชันเป็น DLSS (Round 14)
- `LARP_DSP_REVERB` — ปิด DSP reverb ของเกมเมื่อเครื่องติด CPU (`dsp_reverb=auto`: ปิดเมื่อ CPU assist เปิดหรือ `perf_mode=cpu-saver`, `on` = เก็บเสียงรีเวิร์บ, `off` = ปิดเสมอ; Round 14)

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

**Round 14 — การเตรียมไฟล์อัตโนมัติ (`auto_runtimes=1`):** ก่อน PLAY (ปุ่มใน WPF และ console `Start-Game`) Launcher ตรวจไฟล์ที่ preset/แผนเฟรมที่เลือกต้องใช้ (`Get-IntendedPreparation` → `Get-RuntimeSelectionFor`) ว่าครบและ SHA-256 ตรงกับที่ปักไว้หรือไม่:
- ขาด (missing) → ดาวน์โหลดจากแหล่ง HTTPS ทางการ (manifest `$script:LnwRuntimePackages` ใน `LnwZaTH-Runtimes.ps1`) ลงไฟล์ชั่วคราว `.lnwzath-*.part`, ตรวจ SHA-256 และขนาดก่อน แล้วจึงย้ายเข้าที่แบบไม่เขียนทับ (เช็คว่าไม่มีไฟล์ปลายทางก่อน `[IO.File]::Move`)
- hash ไม่ตรง (mismatch) → รายงานอย่างเดียว ไม่เขียนทับ ไม่บล็อกการเล่น
- ดาวน์โหลดล้มเหลว/ยังขาด → WPF ถาม "จะเริ่มเกมต่อหรือไม่?" (ค่าเริ่มต้น = ไม่); ปุ่ม "Download runtime files..." ในหน้า PC Check และปุ่มแก้ในหน้าแรกโหลดใหม่ได้
- ปิดได้ด้วย `auto_runtimes=0` (ตรวจอย่างเดียว) ในหน้า Advanced; ตัวดาวน์โหลดรับเฉพาะ `https://` (รวม URL หลัง redirect), ตั้ง TLS 1.2, จำกัดขนาด 512 MB ต่อไฟล์ และ 192 MB ต่อ member ใน zip, จับคู่ชื่อ member ใน zip แบบตรงทั้ง path (ไม่มี fallback ตามชื่อไฟล์ล้วน), cache ผล hash ต่อโปรเซส (path|ขนาด|mtime)
- ตรวจโฟลเดอร์เกมแบบอ่านอย่างเดียว (`Get-RuntimeGameIssues`): มี exe ของตัวเกม, มี `*.rpf` อย่างน้อยหนึ่งไฟล์, มี `data\ttdb\graphics\ttdb_graphics.ttpf`
- ฟังก์ชันหลัก: `Get-RuntimeStatus`, `Get-RuntimeQuickStatus` (เช็คแค่มีไฟล์+ขนาด ใช้ในหน้า UI), `Invoke-RuntimePreflight` (`-CheckOnly` สำหรับ `-DryRun`), `Get-DefaultRuntimeSelection`; บันทึกผลที่ `logs\runtimes.log`
- UI: หน้าแรกแสดงแถบความพร้อม (health) และข้อความใต้ปุ่ม PLAY เมื่อไฟล์รันไทม์ขาด (`health.runtime_missing`, `prep.play_sub`), หน้า PC Check ใช้ `Get-RuntimeStatus` ตรวจ hash จริง, หน้า Advanced แสดง `prep.adv_missing` / `prep.adv_mismatch` จากสถานะเร็ว, มี toggle `opt.auto_runtimes`, `opt.dsp_reverb` และ help note ใน `lang/*-help.psd1` (คีย์ทั้งหมดอยู่ใน `lang/*-ui.psd1` / `*-help.psd1` เพราะ `en.psd1`/`th.psd1` ชนเพดาน 500 คีย์)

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
- ตรวจซ้ำวันที่ 19 ธ.ค. 2026 ทั้ง `logs\perf\*\console.log`, `logs\crash\` และ `data\7952987A\crashes.log`: offset `+0x2ab96f` และ `0xC0000005` มีเฉพาะรอบ 09:59 ครั้งเดียว (first-chance กับ unhandled ของเหตุการณ์เดียวกัน) จึงยังไม่เปลี่ยนค่าเพื่อไล่แครชนี้ และไม่ลบ `cache\pipelines`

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
`Get-CrashAdvice` เดิมทำ `$rc -band 0xFFFFFFFF` แล้ว cast เป็น `[uint32]` แต่ใน PowerShell 5.1 ผลของ `-band` กับค่าติดลบยังเป็น signed จึง cast ไม่ได้ ทำให้รอบ 09:59 **ไม่มีไฟล์ `*-advice.txt`** แก้แล้วใน `LnwZaTH-System.ps1` เป็น `'0x{0:X8}' -f ([int64]$rc -band 0xFFFFFFFFL)` คำแนะนำของ `0xC0000005` บอกให้เปิดใหม่และเก็บ log ถ้า offset เดิมซ้ำ และไม่ให้ลบ `cache\pipelines`

### 7.4 อื่น ๆ
- ไฟล์ `assets\LnwZaTH.ico` และ `assets\LnwZaTH-icon.png` ใน `D:\LnwZaTH\` บนเครื่องทดสอบเป็นไฟล์โลโก้คนละเวอร์ชันกับใน repo (ขนาดไฟล์เล็กกว่า) สคริปต์และไฟล์ภาษาบนเครื่องตรงกับ repo ทั้งหมด ไม่ต้อง sync
- ประสิทธิภาพรอบล่าสุด (`summary.json`): avg 27.9 fps, shown 32.7 fps, 1% low 11.9 fps, stutters 20.2 ครั้ง/นาที, stability score 37, GPU busy เฉลี่ย 34% → ยังเป็น CPU-bound และยังมีอาการกระตุก ควรเก็บเป็นข้อมูลเทียบในรอบถัดไป

---

## 8. งานที่ควรทำต่อ

1. แก้ `Get-CrashAdvice` แล้ว (ข้อ 7.3) รวมคำแนะนำ `0xC0000005` ที่ไม่ให้ลบแคช pipeline
2. ติดตาม crash `+0x2ab96f` แล้ว: เกิดครั้งเดียวในรอบ 09:59 (ข้อ 7.2) ยังไม่เปลี่ยนค่าเพื่อไล่แครชนี้
3. ข้อความ prewarm อยู่ใน Launcher (`main.prewarm_note`) และในแถบของ engine (เปอร์เซ็นต์, บรรทัดที่บอกว่าปุ่มไม่ทำงานระหว่าง hold, เวลาที่เหลือโดยประมาณ) ยังไม่มีตัวข้าม prewarm: การเลื่อนคิวไปตอนเล่นคือที่มาของช่วงคอมไพล์ยาว ~3001 วินาทีในรอบ 09:59 บน CPU 6 เธรด แถบนี้มีผลเมื่อ build `LnwZaTH.exe` ใหม่
4. `pack-LnwZaTH.ps1` จัด zip ของ Release พร้อม `bin\SDL3.dll` และ license zlib และไม่รวม DLL ของ NVIDIA หรือ AMD
5. ไอคอนใน `D:\LnwZaTH\assets\` ให้ตรงกับไฟล์ใน repo
6. ตรวจ PR #1 แล้ว ยังไม่ merge: เอกสารและตัวตรวจโฟลเดอร์ยังมีชื่อไฟล์ของตัวเกม, ประวัติ commit เก่ายังไม่ถูกเขียนใหม่ (งาน Round 14–16 ถูก commit และ push ขึ้น `lnwzath-rx9060xt` แล้วเมื่อ 23 ธ.ค. 2026 — ดูข้อ 8–11)
7. ความนิ่งของ FPS: รอบ 12:42 เรนเดอร์ 2560x1440 แบบ native ในหน้าต่าง 1920x1079 (GPU ว่างไม่ถูกใช้ให้อัปสเกล และ Frame Generation วาดพิกเซลที่จอไม่เห็น 44%) และ `frame_rate` ในไฟล์ค่าของตัวเกมค้างที่ 60 ทั้งที่แผนคือเพดานจริง 30 งานส่งคำสั่งวาดย้ายไป GPU ไม่ได้ ทางที่ใช้ GPU คือ DLSS อัปสเกลกับ Frame Generation 2x Launcher จึงบังคับแผนเฟรมเมื่อ CPU assist เปิดอยู่ จำกัดภาพไม่ให้ใหญ่กว่าจอ และบน CPU ไม่เกิน 6 เธรดลดคน/รถ/ระยะ/เงา/อนุภาคอีกขั้น ค่าบนเครื่องทดสอบตั้งเป็นประสบการณ์ลื่น ภาพ 1080p, DLSS Balanced, เพดานจริง 30, Frame Generation 2x ยังไม่ได้วัดรอบใหม่
8. Round 14 (commit และ push แล้ว 23 ธ.ค. 2026; ยังไม่ทดสอบเปิดเกมจริง): pre-flight + ดาวน์โหลดคอมโพเนนต์ runtime ที่ขาด (`LnwZaTH-Runtimes.ps1`), `LARP_FG_BACKEND=ngx` เมื่อใช้ DLSS FG, `dsp_reverb` (auto/on/off → `LARP_DSP_REVERB=0`), toggle ในหน้า Advanced, ค่า `present_queue=1`/`reflex=boost`/`no_tearing=1` สำหรับ RTX 4070 + จอ 60 Hz ใน `Get-ExperienceValues` — สิ่งที่ยังไม่ได้ทดสอบ: การดาวน์โหลดจริงผ่านเน็ต (ทดสอบแค่สถานะไฟล์ในเครื่อง), การเรียก `Invoke-RuntimePreflight` จากหน้าต่าง WPF จริง, การเปิดเกมหลังเปลี่ยนค่า
9. Round 15 (commit และ push แล้ว 23 ธ.ค. 2026; ยังไม่ทดสอบกับโฟลเดอร์เกมจริง): เขียน `LnwZaTH-Ui.ps1` ใหม่ทั้งไฟล์เป็นหน้าต่าง WPF แบบ flat slab — แถบชื่อบาง + ปุ่มหน้าต่างแบน, แบรนด์ + แท็บนำทางเอียง (เฉพาะแท็บที่เลือกเป็นแผ่นสีส้ม), เนื้อหากลางความกว้างสูงสุด 980 px, หัวข้อ + บล็อก THIS PC ชิดขวา, แบนเนอร์สุขภาพเครื่องพร้อมจุดสถานะและปุ่มแก้, แผ่นเลือกโหมดการเล่นแบบเอียง (เลือกแล้วเป็นไล่สีส้ม + ป้ายแนะนำ + สรุปบรรทัด), แถวเช็กลิสต์แบบแบนพร้อมช่องสัญลักษณ์ ✓ / ! / – และปุ่มแก้, แถบล่างพร้อมสถานะ 3 บรรทัด + ปุ่มซับไทย/ขั้นสูง + ปุ่ม PLAY แบบแผ่นเอียงไล่สีส้มพร้อมปุ่มลูกศรเปิดเมนู (เตรียมไฟล์ก่อน / ตัวเลือกการเปิดเกม / วิเคราะห์รอบล่าสุด) — คงฟังก์ชันเดิมทั้งหมด (pre-flight, health fix, tour, สลับภาษา, ตรวจเครื่อง, วิเคราะห์, ขั้นสูง), ไม่มี effect เบลอ/เงา, ใช้ brush แบบ freeze, สร้างการ์ดโหมดใหม่เฉพาะเมื่อข้อความเปลี่ยน; เพิ่มคีย์ภาษา `ui.tip_more`, `ui.launch_prepare`, `ui.launch_options`, `ui.launch_analyze` ใน `lang/en-ui.psd1` และ `lang/th-ui.psd1`; แก้บั๊กเดิมที่ `Get-FpsPlan` ไม่มีฟิลด์ `Target` (ใช้ `FrameRate`) — ทดสอบแล้ว: parse 0 error, XAML โหลดได้ในฮาร์เนสเรนเดอร์, เปิดหน้าต่างจริงในโฟลเดอร์ทดสอบแล้วเปิด-ปิดได้โดยไม่มี error; ยังไม่ได้ทดสอบ: การกดปุ่มจริงทุกปุ่มในหน้าต่าง (pre-flight/ดาวน์โหลด/เมนู PLAY), การแสดงผลที่หน้าจอความละเอียดอื่น
10. เครื่องมือ RPF (commit และ push แล้ว 23 ธ.ค. 2026 — อยู่ที่ `tools\rpf\` ใน repo): เครื่องมือถอด/แพ็กข้อความ localization ในคลัง `.rpf` (RPF9) — `tools\rpf\README.md`, `extract_crypto_data.ps1` (ดึงข้อมูลถอดรหัสจาก exe ของตัวเกมแบบอ่านอย่างเดียวสำหรับ forge9), `po_set.ps1` (แพตช์ PO จาก TSV), `edits.example.tsv`; ใช้ vicerpf v0.9.8 ที่ดาวน์โหลดไว้ใน `D:\tmp\rpf-tools\` (ไม่ commit) ส่งออก/แพ็กคลัง และ forge9 สำหรับวิเคราะห์ cipher; ข้อความซับ/เมนูอยู่ในตาราง `.zldbmt` ในคลัง `.rpf`; ผลลัพธ์ (`*.po`, `*.json`, `keys.bin`, `tables*.bin`, `*.rpf`) และคีย์/ตารางที่สกัดได้ห้าม commit เก็บใน `D:\tmp\` เท่านั้น; ฐานข้อมูล `.ttpf` (RDS5) ยังไม่ได้ถอด
11. Round 16 (commit และ push แล้ว 23 ธ.ค. 2026; ยังไม่ทดสอบกับโฟลเดอร์เกมจริง/ในเกม): ระบบแพ็กภาษา — repo แยก `mangkon1/LnwZaTHSUB` (ที่ `D:\LnwZaTHSUB`, push แล้ว `origin/main` = `04b3215`; `.gitattributes` เก็บ `*.tsv`/`*.json` เป็น byte-exact CRLF ให้ไฟล์จาก raw.githubusercontent.com ตรงกับ SHA-256 ใน catalog เดิม `641d5cd` ที่มีปัญหา CRLF ถูกแก้แล้ว; catalog `packs/index.json` sha256 `88b9ff289a5fb9aca3127c6b44f914a258aef85bb56310b41a1eb3d8b647b378`): `packs/index.json` (schema 1) + 4 แพ็ก (`th-menu` 213 แถว, `th-sub-l1`/`th-sub-l2`/`th-sub-l3` อย่างละ 32 แถว; `overlay.tsv` = `<table>.zldbmt<TAB>0xHASH<TAB>ข้อความไทย`, ไม่มีข้อความอังกฤษต้นฉบับ), `tools/lp-*.ps1` (export-ref / check-keys / build-po / import-mod / make-pack / verify), `translation/*.tsv`, `docs/*.md`, README ไทย/อังกฤษ, CHANGELOG; ฝั่ง launcher: `LnwZaTH-LangPack.ps1` (catalog, ดาวน์โหลด raw HTTPS หรือโฟลเดอร์ท้องถิ่น, ตรวจ size+SHA-256 ของ `pack.json` และไฟล์ทุกไฟล์, stage ไป `<game folder>\LnwZaTH_LangPacks\<pack>\`, บันทึก `langpacks\installed.json`, ลบเฉพาะ `langpacks` + โฟลเดอร์ stage), คีย์ ini `menu_lang` (auto|th|en), `sub_lang` (original|th-l1|th-l2|th-l3), `lang_pack_source`, การ์ด "ภาษา" ใน `LnwZaTH-Ui.ps1` (ปุ่มเมนู ไทย/อังกฤษ, ปุ่มระดับซับ 4 ปุ่ม, ปุ่มโหลดภาษา / ลบแพ็กภาษา, บรรทัดสถานะ), คีย์ภาษา `lang.*` ใน `lang/en-ui.psd1` + `lang/th-ui.psd1` (ตอนนี้ 143 คีย์ต่อไฟล์) — ทดสอบแล้ว: `D:\tmp\lp_mod_test.ps1` ผ่าน 35/35 (รวมไฟล์ถูกแก้, path/id ผิด, http, ลบเฉพาะโฟลเดอร์ของเรา, ใช้แคชซ้ำ), `D:\tmp\lp_live_test.ps1` ดาวน์โหลดจริงผ่าน raw HTTPS สำเร็จ (th-menu + th-sub-l2, ~2.9 วินาที, stage ครบในโฟลเดอร์ทดสอบ `D:\tmp\lp-livetest`), `D:\tmp\lp_ui_test.ps1` กดปุ่มโหลดภาษาในหน้าต่าง WPF จริงบน sandbox (`D:\tmp\lp-ui-test`, FAILS=0: บรรทัดสถานะ, ไฟล์ cache+stage ตรง size+SHA-256 ตาม index.json, เคส TH+L1, เพิ่ม L3, สลับ UI เป็นไทยแล้วเลือก L2, เคสอังกฤษ+In-game ไม่โหลดอะไรและไม่เขียน installed.json, ini/เกมจริงไม่ถูกแตะ), `lnwzath_validate.ps1` ผ่าน, `render_ui.ps1` ผ่าน, `ui_smoke.ps1` เปิด-ปิดหน้าต่างได้ — ยังไม่ได้ทดสอบ: การนำแพ็กไปใส่ในคลังเกม (ยังต้องรัน `lp-build-po` + `vicerpf` เอง และต้องมี mod loader), ฟอนต์ไทยในเกม (GFX ยังไม่มี glyph ไทย), ความครอบคลุมยังน้อย (เมนู 213/36,888 = 0.58%, ซับ 32/323,915 = 0.01%)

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
