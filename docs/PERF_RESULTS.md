# ผลการปรับปรุงประสิทธิภาพ LnwZaTH (P0 / P1 / P2 / P5 + เครื่องมือ P3/P4)

เอกสารนี้บันทึกผลของแผน `docs/OPTIMIZATION_PLAN.md` และ prompt `docs/AI_TEAM_PROMPT.md`
> หมายเหตุความถูกต้องของสำเนาเอกสาร: ครั้งแรก (commit `7e7e056`) สำเนาแผนและ prompt ตรงกับไฟล์ต้นฉบับทุกไบต์
> แต่ commit `6f38eec` ได้แก้ถ้อยคำใน `docs/OPTIMIZATION_PLAN.md` (+15/-15) และ `docs/AI_TEAM_PROMPT.md` (+3/-3)
> (เปลี่ยนชื่อแท็บ "งบเครื่อง" → "ประสิทธิภาพ") และ commit `4f88b70` แก้ `docs/PERF_RESULTS.md` เอง
> ดังนั้นสำเนาใน repo **ไม่ตรงกับไฟล์ต้นฉบับภายนอกทุกไบต์อีกต่อไป** และไม่มีไฟล์ต้นฉบับภายนอกในเครื่องให้เทียบ

| รายการ | ค่า |
|---|---|
| วันที่ | 27 ธันวาคม 2026 (เวลาไทย UTC+7) |
| Branch ที่พัฒนา | `perf/p0-p1-launcher` แตกจาก `lnwzath-rx9060xt` (PR #1) ที่ `64d3224`; PR #2 เปิดอยู่ |
| เหตุผลที่ไม่แตกจาก `main` | `main` มีเพียง commit แรก `35532fd` (README.md ไฟล์เดียว) โค้ด launcher ทั้งหมดอยู่บน branch ของ PR #1 |
| Launcher | PowerShell 5.1 + WPF |
| เครื่องทดสอบเกมจริง | **ยังไม่ทดสอบกับเกมจริง** — การทดสอบทั้งหมดในเอกสารนี้เป็นการทดสอบโค้ด/logic บน Windows PowerShell 5.1 (เครื่อง Mangkon) |

## 1. สถานะผลวัด

**ยังไม่ทดสอบบนเครื่องจริงกับเกม**

ยังไม่มีตัวเลข avg FPS, 1% low, p95, p99, RAM, VRAM หรือ launch time จากการเล่นเกมจริงในเอกสารนี้
ตัวเลขเป้าหมายในแผนเป็นเป้าหมายเชิงออกแบบ ไม่ใช่ผลวัด และไม่ได้คัดลอกมาเป็นผล
การตรวจที่ทำได้คือ parse, logic test (`tests\Test-LnwZaTH-*.ps1`), `-PerfStatus`, `-PerfBudget`,
`-ExportSettings`/`-ImportSettings`, `-ExportDiagnostics`, `-ScanGame` (อ่านเท่านั้น) — ไม่ใช่การวัด FPS

## 2. ตารางผล A/B (template — ยังไม่ได้วัด)

ทำอย่างน้อย 3 ฉากคงที่ ฉากละอย่างน้อย 3 รอบ ลำดับ A-B-A-B หรือ A-B-B-A warm-up 10-30 วินาที แล้วเก็บ 60-180 วินาที

- A = `perf_ab=off` (ทุกคีย์ `[perf]` กลับเป็นค่าเริ่มต้น ยกเว้น `crash_guard`)
- B = ค่าที่ต้องการทดสอบ เช่น `-PerfSet affinity_mode=pcore_main`

| วันที่ | เครื่อง | game build | config (A/B) | ฉาก | รอบ | avg FPS | 1% low | p95 ms | p99 ms | RAM | VRAM | launch time | raw log | หมายเหตุ |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| - | Mangkon | ยังไม่ได้วัด | A baseline | ฉาก 1 | 1-3 | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | - | ยังไม่ทดสอบกับเกมจริง |
| - | Mangkon | ยังไม่ได้วัด | B | ฉาก 1 | 1-3 | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | - | ยังไม่ทดสอบกับเกมจริง |

สรุป: **ยังไม่ได้วัด** จึงยังไม่ตัดสินว่าผ่าน / ไม่ผ่าน / neutral และไม่เปิด tweak ใดเป็นค่าเริ่มต้นเกินกว่าเดิม

### สูตรที่ใช้
- avg FPS = 1000 / ค่าเฉลี่ย frame time (ms)
- 1% low = 1000 / ค่าเฉลี่ยของ 1% เฟรมที่ช้าที่สุด (สูตรเดียวกับ `LnwZaTH-Analyze.ps1`)
- p95 / p99 = frame time ที่ตำแหน่ง ceil(n × 0.95) − 1 และ ceil(n × 0.99) − 1 ของรายการที่เรียงแล้ว

### วิธีเก็บข้อมูลบน Windows (manual steps)
```
LnwZaTH.cmd -NoGui -PerfBaseline
tools\perf\Capture-LnwZaTH-Counters.ps1 -Label A-scene1-run1 -Seconds 120
PresentMon (ผู้ใช้ติดตั้งเอง) เก็บ CSV ไว้ที่ docs\perf\raw\
tools\perf\Measure-LnwZaTH-Frames.ps1 -Csv docs\perf\raw\A-scene1-run1.csv -SkipSeconds 20
LnwZaTH.cmd -NoGui -PerfAnalyzeFrames docs\perf\raw\A-scene1-run1.csv
```
launch time ฝั่ง launcher อยู่ใน `logs\perf-baseline\launch-timing.csv` (เริ่มจากช่วง perf ของ `Start-Game` ถึงเริ่ม process ของ engine)
ส่วนเวลาถึงเฟรมแรกต้องอ่านจาก PresentMon — เป็นตัวชี้วัดย่อย ไม่ใช่คลิก Play → เฟรมแรกเต็มรูปแบบ

## 3. สภาพแวดล้อมที่ต้องบันทึก
Windows build, ไดรเวอร์ GPU, CPU/GPU/RAM, refresh rate, power plan, HAGS, game build, launcher commit
บันทึกด้วย `-PerfBaseline` ลง `logs\perf-baseline\environment-*.json` และ `-ExportDiagnostics` (redact secrets/`%USERPROFILE%`)

## 4. สิ่งที่เพิ่มใน P0
| รายการ | ไฟล์ | สถานะ |
|---|---|---|
| สำเนาแผนและ prompt | `docs/OPTIMIZATION_PLAN.md`, `docs/AI_TEAM_PROMPT.md` | นำเข้า `7e7e056`; ถูกแก้ถ้อยคำภายหลังใน `6f38eec` (ดูหมายเหตุด้านบน) |
| สถิติ frame time จาก CSV | `LnwZaTH-Benchmark.ps1`, `tools/perf/Measure-LnwZaTH-Frames.ps1` | ทดสอบด้วยข้อมูลจำลอง |
| snapshot สภาพแวดล้อม + typeperf | `tools/perf/Capture-LnwZaTH-Counters.ps1`, `-PerfBaseline` | โค้ดมี; ยังไม่รันกับเกมจริง |
| launch timing | `logs\perf-baseline\launch-timing.csv` | เขียนเมื่อจบการเล่น |
| backup ini + hash + atomic write | `LnwZaTH-Safety.ps1`, `Save-Ini` | ทดสอบแล้ว |
| journal + rollback | `backups\perf\journal.jsonl`, `tools/perf/Rollback-LnwZaTH-Perf.ps1`, `-PerfRollback` | logic ทดสอบแล้ว; การคืน registry/power plan จริงยังต้องทดสอบบน Windows |
| crash guard / safe mode | `logs\perf-guard.json`, `logs\safe-mode\` | ทดสอบด้วยการจำลองสถานะ |
| A/B flag | `perf_ab`, `-PerfSet key=value` | ทดสอบแล้ว |

## 5. สิ่งที่เพิ่ม/แก้ใน P1 และ P1 follow-up
ค่าเริ่มต้นของ tweak ที่เปลี่ยนระบบหรือ process เป็น "ไม่เปลี่ยน" ทั้งหมด เพราะยังไม่ได้ A/B กับเกมจริง

| รายการ | คีย์ | ค่าเริ่มต้น | ทำอะไร | Rollback |
|---|---|---|---|---|
| Profile | `perf_profile` | `auto` | base profile + override: `low` ตั้ง `launch_log=quiet` เฉพาะเมื่อยังเป็นค่าเริ่มต้น และกำหนดเป้างบประมาณของ P2 (low 70% / balanced-auto 80% / high 85% ของเพดาน); ค่าที่ผู้ใช้ตั้งเองไม่ถูกเขียนทับ | คืนค่าใน ini จาก backup / Reset |
| A/B | `perf_ab` | `on` | `off` = ฝั่ง A | - |
| Affinity | `affinity_mode` | `off` | `pcore_main` / `x3d_ccd` / `auto` ตั้ง affinity ของ process engine | จบเมื่อ process จบ |
| Power throttling | `power_throttling` | `unchanged` | `off` ปิด EcoQoS ของ process engine | จบเมื่อ process จบ |
| dGPU / swap effect | `dgpu_preference`, `swap_effect_upgrade` | `unchanged`, `off` | `force` เขียน HKCU `UserGpuPreferences` ของ engine exe หลังบันทึกค่าเดิม | `-PerfRollback` |
| Resizable BAR | `resizable_bar_check` | `on` | read-only จาก `nvidia-smi -q`; ไม่พบ = unknown; แสดงทั้ง `-PerfStatus` และใน Pro Mode | ไม่มีการแก้ค่า |
| NVIDIA profile | `nvidia_profile` | `checklist` | checklist ใน `-PerfStatus` และ Pro Mode; ไม่แก้ไดรเวอร์ | - |
| Power plan | `power_plan_mode` | `unchanged` | `high_performance` ระหว่างเล่น คืน GUID เดิมเมื่อจบเกม (ตรวจผลด้วย `powercfg /getactivescheme` ก่อนนับว่าสำเร็จ) | อัตโนมัติเมื่อเกมจบ หรือ `-PerfRollback` |
| Game Bar/DVR | `game_dvr` | `unchanged` | `off` ตั้ง HKCU 2 ค่า หลังบันทึกค่าเดิม แล้ว **คืนค่าอัตโนมัติเมื่อจบเกม หรือเมื่อปิดสวิตช์ใน UI** (เดิมค้างจนกด Rollback) | จบเกม / ปิดสวิตช์ / `-PerfRollback` |
| HAGS | `hags_preference` | `unchanged` | checklist เท่านั้น ไม่เขียน HKLM; แสดงใน `-PerfStatus` และ Pro Mode | - |
| SHA-256 cache | `sha_cache_enabled` | `on` | ใช้ hash เดิมเมื่อ path, size, mtime ไม่เปลี่ยน; ยังเทียบกับ pinned hash เสมอ | ลบ `cache\sha256.json` |
| Log | `launch_log` | `normal` | `quiet` ลดบรรทัดรายละเอียด CPU ตอนเปิด | ตั้งกลับ |
| Frame pacing | `frame_pacing_owner`, `fps_cap` | `auto`, `0` | เลือกเจ้าของเดียว + เตือน overlap ใน console และ UI (`TxtPacingNote`); ตั้ง `LARP_FRAME_RATE` เฉพาะ launch เมื่อ launcher เป็นเจ้าของและ fps_cap > 0; slider บันทึกแบบ debounce 500 ms | ไม่เขียนไฟล์ |
| Crash guard | `crash_guard`, `perf_safe_mode` | `on`, `auto` | crash เร็ว 2 ครั้งติด (หรือ launch ไม่จบ 2 ครั้ง) → safe mode (ดู P5) | `-PerfResetSafeMode` |

## 6. สิ่งที่เพิ่มใน P2/P5 (follow-up)
| รายการ | ไฟล์/คีย์ | รายละเอียด |
|---|---|---|
| Hardware detect | `LnwZaTH-Perf-Detect.ps1` | `Get-LnwHardwareFingerprint` (16 hex), `Test-LnwMinRequirements` (CPU/RAM/VRAM/พื้นที่ดิสก์ → pass/below/unknown + คำแนะนำ) |
| Budget model | `LnwZaTH-Perf-Budget.ps1`, `docs/perf/budget_model.json` | ประมาณ VRAM/RAM/CPU เป็นช่วง ±, เพดาน/เหลือ, สถานะ พอดี/เหลือน้อย/เกิน (เกณฑ์ 75%/90%), คำแนะนำ 1-2 ข้อ, รองรับ override ชั่วคราวตอนลาก slider (คำนวณทันทีไม่ต้องบันทึก), `-PerfBudget` |
| Calibration | `docs/perf/budget_calibration.json` (ไม่ commit), `-PerfCalibrate <csv\|avg_fps>`, ปุ่ม Calibrate | ผูกกับ hardware fingerprint; ใช้ `frames-summary.csv` จาก `Measure-LnwZaTH-Frames.ps1` |
| Community presets | `docs/perf/community_gpu_presets.json`, `-PerfCommunity`, `-PerfApplyCommunity <id>` | schema_version 1, ตรวจ hash ของแต่ละรายการก่อน apply, backup ini, เปลี่ยนเฉพาะคีย์ `preset` |
| Export/Import settings | `-ExportSettings <file>`, `-ImportSettings <file>` | JSON มี schema_version, launcher_version, created_at, profile, settings (allowlist), notes, sha256; import ตรวจ allowlist/ค่า/ช่วง, แสดง diff, backup INI ก่อน |
| Benchmark report | `-PerfAnalyzeFrames <csv>` | สรุป avg/1% low/p95/p99 + คำแนะนำ preset, เขียน `docs/perf/raw/benchmark-report.json` |
| Low-spec pack tooling | `tools/perf/New-LnwLowSpecPack.ps1`, `Install-LnwLowSpecPack.ps1`, `docs/LOWSPEC_PACK_SPEC.md` | สร้าง manifest + SHA-256, ติดตั้งแบบตรวจ hash ก่อน/สำรอง/ถอนได้; ยังไม่มีแพ็กจริง (ไม่มี asset ที่แจกได้) |
| Safe mode เต็ม | `Invoke-LnwSafeModeRecovery` (`LnwZaTH-Safety.ps1`) | คืนค่า INI backup ล่าสุด, rollback system changes ที่ค้าง, เขียน `logs\safe-mode\safe-mode-<time>.txt` (เหตุผล + audit tail), UI แสดงสาเหตุ + ปุ่ม "ลองอีกครั้ง"; ไม่แตะ save/ไฟล์เกม |
| Diagnostics | `Export-LnwDiagnostics` (`-ExportDiagnostics <file>`) | รวม environment, fingerprint, [perf], crash guard, budget, benchmark ล่าสุด, log ท้าย; redact token/password และ `%USERPROFILE%` |
| คู่มือใน launcher | `docs/GUIDE_WINDOWS_NVIDIA.md`, `Get-LnwGuideItems`, หน้า Guide ในแท็บสำรอง/ย้อนกลับ | checklist 9 ข้อ ติ๊ก "ทำแล้ว" เก็บใน `guide_*`; launcher ไม่แก้ระบบ |
| Game-version guard | `Get-LnwGameVersion`, `Test-LnwGameVersionGuard`, `game_build` | อ่าน build จาก exe (file version หรือ size+mtime) และปิดฟีเจอร์ที่ผูกกับ build เมื่อไม่ตรง |
| Offline update / mirror | `LnwZaTH-Updater.ps1`, `tools/perf/New-LnwUpdatePackage.ps1`, `-OfflineUpdate <zip> -OfflineUpdateSha256 <sha>` | auto-update **ปิดโดยดีฟอลต์** (`auto_update=off`); เปิดด้วย `auto_update=on` / `-AutoUpdate` / `LNWZATH_AUTO_UPDATE=1`; ถามยืนยันก่อน, ตรวจ blob hash ทุกไฟล์กับ commit tree, สำรอง+สลับไฟล์แบบ atomic, mirror github→codeload; offline package ตรวจ sha256 ของ zip + manifest ภายใน; ไม่มี delta patch (ดูข้อจำกัด) |
| P3 read-only | `LnwZaTH-Perf-Game.ps1`, `-ScanGame [auto\|path]`, `tools/perf/New-LnwOverlay.ps1`, `docs/OVERLAY_SPEC.md` | สแกน `*.rpf` แบบอ่านเท่านั้น + hash ไฟล์ ≤100 MB + เขียน `docs/perf/game_tables.<build>.json`; overlay manifest ปิดโดยดีฟอลต์ ต้องมี build match/dry-run/backup; **ไม่มีการแก้ data.rpf** |
| P4 guidance | `-SysChecklist`, `docs/GUIDE_WINDOWS_NVIDIA.md` | แสดง power plan, HAGS, ReBAR, Game DVR, refresh, pagefile, จำนวน Defender exclusion, RAM ว่าง แบบอ่านเท่านั้น |

## 7. ผลตรวจโค้ด/เทสต์ (Windows PowerShell 5.1, 27 ธ.ค. 2026)
| การตรวจ | ผล |
|---|---|
| Parse ทุกไฟล์ `.ps1` ที่เพิ่ม/แก้ | ผ่าน 0 error |
| `tests/Test-LnwZaTH-Perf.ps1` | ผ่าน 54/54 |
| `tests/Test-LnwZaTH-Ui.ps1` | ผ่าน 146/146 |
| `tests/Test-LnwZaTH-Updater.ps1` | ผ่าน 85/85 |
| `tests/Test-LnwZaTH-P2P5.ps1` | ผ่าน 86/86 (รวม recalc/deltas ตาม toggle/slider/preset) |
| `tests/Test-LnwZaTH-Live.ps1` | ผ่าน 32/32 (mock parsing + live snapshot + background runspace + log redaction) |
| `tests/Test-LnwZaTH-Ps5Preset.ps1` | ผ่าน 60/60 (experience mapping, fps plan/pacing, native DLAA ceiling, mode writes vs settings catalog, budget recalc/deltas, lang/docs) |
| `-PerfStatus` (เครื่อง Mangkon, `-NoAutoUpdate`) | ทำงาน; ค่าเริ่มต้นทั้งหมด, `owner=reflex (overlap: reflex + vsync)` จากค่าผู้ใช้เดิม, ReBAR unknown, HAGS on |
| `-PerfBudget` / `-ExportSettings` / `-ImportSettings` / `-ExportDiagnostics` / `-SysChecklist` | ทำงาน (ตรวจในเทสต์/CLI) — ดู manual checklist ด้านล่างสำหรับของที่ต้องรันกับเครื่องจริง |
| ตัวแปรชนกันเพราะตัวพิมพ์ | ไม่มีคู่ใหม่ที่ทำให้ parse/รันพัง (พบ `$home` ชน `$HOME` ระหว่างพัฒนาและแก้เป็น `$userHome` แล้ว) |

## 8. Rollback
```
LnwZaTH.cmd -NoGui -PerfRollback
LnwZaTH.cmd -NoGui -PerfRestoreIni latest
tools\perf\Rollback-LnwZaTH-Perf.ps1 -Ini
```
- Backup ก่อน deploy ครั้งล่าสุด: `backups\pre-deploy-20261227-230225\` (ชุด `64d3224`)
- Backup ก่อนงาน follow-up: `backups\pre-p0p1-work-20261227-231909\` (รวม `LnwZaTH.ini`)
- การคืน registry/power plan ตรวจผลจริงหลังเขียน; ถ้าตรวจไม่ผ่านจะนับเป็น failed และเก็บไว้ใน state
- ถ้า launcher หยุดก่อนเกมจบ การเปลี่ยนแปลงที่ค้างจะถูกคืนก่อน launch ครั้งถัดไป; safe mode จะคืนค่าเพิ่ม

## 9. สิ่งที่ยังต้องทดสอบบนเครื่อง Mangkon (manual)
- เปิด launcher และเกมจริงด้วยค่าเริ่มต้น → ดูว่าไม่มี regression (ภาพ/เสียง/input/save/alt-tab)
- A/B ของแต่ละ tweak ใน P1 อย่างน้อย 3 ฉาก 3 รอบ → กรอกตารางข้อ 2
- คืนค่า registry (UserGpuPreferences, Game DVR) และ power plan บน Windows จริง
- affinity บน Intel hybrid และ AMD X3D; power throttling
- crash guard เมื่อเกม crash จริง + safe mode recovery (INI restore/log)
- เวลาเปิด launcher ก่อน/หลังใช้ SHA-256 cache
- Calibrate งบประมาณด้วย `-PerfCalibrate docs\perf\raw\frames-summary.csv` หลังวัดจริง
- `-ScanGame auto` กับโฟลเดอร์เกมจริง (อ่านเท่านั้น) และเก็บ `game_tables.<build>.json`
- ทดสอบ auto-update แบบ opt-in: ตั้ง `auto_update=on` ชั่วคราว หรือ `LnwZaTH.cmd -NoGui -AutoUpdate` (มีการถามยืนยัน)
- ทดสอบ low-spec pack: สร้างด้วย `New-LnwLowSpecPack.ps1` จากไฟล์ที่คุณมีสิทธิ์ แล้ว `-WhatIf` ก่อนติดตั้ง
- Overlay: ยังไม่มีpatcher — ต้องทำตาม `docs/OVERLAY_SPEC.md` (dry-run, backup, version guard) ก่อนใช้

## 10. Checklist สำหรับผู้ใช้ (ต้อง admin หรือทำเอง)
- HAGS: Settings > System > Display > Graphics แล้ว reboot ทำ A/B เอง launcher ไม่เปลี่ยนให้
- NVIDIA profile: ตั้งเองตาม checklist ใน `-PerfStatus` / แท็บ Pro Mode / `docs/GUIDE_WINDOWS_NVIDIA.md`
- Resizable BAR: ตรวจใน BIOS / GPU-Z / หน้าไดรเวอร์
- Pagefile / Defender exclusion: ตาม `docs/GUIDE_WINDOWS_NVIDIA.md` และ `-SysChecklist` (อ่านเท่านั้น)

## 11. ข้อจำกัดที่ยังเหลือ
- P3: ยังไม่มี overlay applier/patcher — ทำได้แค่ scan read-only + manifest tooling + สเปก (ห้ามแก้ไฟล์เกมถ้าไม่มี backup/rollback ที่ทดสอบแล้ว)
- P4: เป็น guidance/checklist เท่านั้น (timeBeginPeriod, I/O priority, late-frame rebase, VRR cap ยังไม่ implement ใน engine/launcher)
- Updater: ไม่มี delta patch (ใช้ zip เต็ม); mirror มี 2 แหล่ง (github, codeload); signature ระดับแพ็กยังไม่มี — ใช้ SHA-256 + git blob hash + TLS
- Low-spec pack: ยังไม่มีแพ็กจริงใน `D:\LnwZaTHSUB` (repo นั้นไม่ถูกแก้ในรอบนี้)
- ตัวเลข FPS/VRAM/RAM จริงทั้งหมดยัง "ยังไม่ได้วัด"

## 7.1 แก้บั๊ก live status / budget estimate (27 ธ.ค. 2026 หลัง deploy)

- อาการ: CPU เป็น "-" ค้าง, RAM/VRAM แสดงแค่ยอดรวม, การ์ดประมาณการไม่ขยับ, Pro Mode / การ์ดสำรองไม่ถูกสร้าง
- สาเหตุ:
  1. closure จาก `GetNewClosure()` มี `$script:` scope ของตัวเอง จึงแยก state async/controls/sync กัน -> timer อ่านค่าไม่เจอ และ initialize ล้มที่ `$script:LnwDashControls` ใน `$addCombo` (log `DASHBOARD: Cannot index into a null array` บรรทัด 313)
  2. ตัว sampler เดิมพึ่ง CIM/Get-Counter เส้นเดียว ไม่มี fallback/log บน Windows PowerShell 5.1
- แก้:
  - ใช้ state hashtable เดียว (`$script:LnwDashState`) ร่วมกันทุก closure
  - เพิ่ม `LnwZaTH-Live.ps1`: CPU (PerformanceCounter -> PerfFormattedData -> Win32_Processor), RAM (Win32_OperatingSystem), VRAM (nvidia-smi -> Get-Counter -> CIM GPUAdapterMemory) + log `logs\live-status.log` + แสดงแหล่งข้อมูล/error แทน "-" ค้าง
  - budget model รับ resolution / max_fps / frame_generation / cpu_assist / Pro Mode / perf_ab; recalc ทันทีทุกการเปลี่ยน (experience cards ผ่าน `refreshMain`, slider live preview แบบ debounce, toggle/combo, reset, community preset ผ่าน preset)
  - เพิ่มสรุปบนหน้าหลัก (`TxtHomePlanSummary`); ย่อการ์ด live ให้เห็นการ์ดประมาณการในหน้าจอ
- ทดสอบ GUI จริง 12 วินาทีบนเครื่อง Mangkon: launcher alive, ไม่มี launcher-error ใหม่, `live-status.log` อัปเดตทุก ~2 วิ (CPU 8->26->2->1%, RAM 10.1/31.9 GB, VRAM 0.96/11.99 GB ผ่าน nvidia-smi)

## 12. พรีเซ็ต "ภาพสวยระดับ PS5 · 30 FPS" (experience `ps5_fidelity30`) — ดีไซน์แรก (27 ธ.ค. 2026)

> **อัปเดต 28 ธ.ค. 2026:** ดีไซน์แรกนี้ถูกแทนที่ด้วยดีไซน์ปลอดภัยในข้อ 13 หลังทดสอบเกมจริงแล้วเจอ texture streaming starvation (บล็อกเทา/ดำ) และ FPS 14–22 — เก็บข้อ 12 ไว้เป็นประวัติ

เพิ่มเป็น experience ที่ 4 ในแท็บประสิทธิภาพ (ถัดจาก สมดุล / สวยสุด) พร้อมโหมดภาพใหม่ `perf_mode=ps5-fidelity`
รายละเอียดเต็มและ mapping: `docs/PS5_FIDELITY_PRESET.md`, `docs/perf/ps5_fidelity_mapping.json`

### สิ่งที่พรีเซ็ตตั้งบนเครื่องนี้ (RTX 4070 12 GB, i5-9400F 6c/6t, 32 GB, จอ 1080p 60 Hz)
| กลุ่ม | ค่า |
|---|---|
| preset / stream budget | `rtx4070-12-quality` (Series X profile, DLSS, 3000 MB) |
| resolution / upscaler | `1080p` / `dlss` + `upscaler_mode=native` (DLAA) เพราะ RAM 32 GB + VRAM 12 GB + Series X (RAM 16 GB → quality, RAM 24 GB → ultra quality, VRAM 8 GB → quality) |
| frame plan | `max_fps=30`, `frame_generation=off`, `fps_cap=30`, `frame_pacing_owner=cap` → launcher ตั้ง `LARP_FRAME_RATE=30` เฉพาะ launch นั้น |
| pacing เดียว | `reflex=off`, `no_tearing=0`, `antilag2=0`, `even_pacing=1` (ไม่มี overlap) |
| CPU | `cpu_assist=on` (worker env + even pacing; ไม่ заменяетโหมดภาพเป็น `cpu-assist`) |
| โหมดภาพ | `perf_mode=ps5-fidelity` เขียน `settings.ini` ของเกม 30 คีย์ (texture streaming/distance high, shadow ultra/high, volumetrics ultra, RT directional/local shadows high, water/reflection/tree/decal high, crowd/traffic 85%, vehicle_hd 4) |

### ทำได้จริง vs ยังไม่ยืนยัน
- **มีผลผ่านคีย์ที่ launcher/เอนจินใช้อยู่เดิม**: profile Series X, resolution, upscaler/mode (DLAA/FSR native), frame_rate 30, frame_generation off, LARP_FRAME_RATE cap, ปิด Reflex/VSync, worker env ของ CPU assist
- **เขียนลง settings.ini แต่ผลภาพยังไม่ยืนยันด้วยตา**: 27 คีย์กลุ่ม "Untested" ของเอนจิน (ตาม `LnwZaTH.settings-catalog.txt`) — เอนจินอ่านค่าได้ (`engine/crates/larp-game/src/settings.rs` field mapping) แต่เอกสารเอนจินระบุว่ายังไม่ผ่านการทดสอบ; ค่า/คีย์ทั้งหมดตรวจกับ catalog แล้วในเทสต์
- **ไม่ต้องใช้ overlay/data.rpf และไม่ได้แตะไฟล์เกม**; overlay manifest template ใน mapping ตั้ง `enabled_by_default=false`
- ยังไม่ได้ทดสอบ A/B/ภาพจริงในเกม — ต้องทดสอบ manual (ข้อ 9 + `docs/PS5_FIDELITY_PRESET.md`)
- ข้อควรระวัง: เอนจิน docs แนะนำ Series S สำหรับการ์ด 12 GB (มี 2 รายงานที่ใช้ Series X บน RTX 4070 ได้) — ถ้า VRAM ตึงให้เปลี่ยนการ์ดเป็นสมดุล/สวยสุด หรือลด resolution/upscaler_mode

## 13. เหตุการณ์ทดสอบพรีเซ็ต PS5 ในเกมจริง + ออกแบบใหม่แบบปลอดภัย (28 ธ.ค. 2026)

### หลักฐานจากเซสชันจริง `logs\perf\20261228_000329_rtx4070-12-quality\`
| แหล่ง | หลักฐาน |
|---|---|
| `launch.json` | `preset=rtx4070-12-quality`, `upscaler_mode=native` (DLAA), `console=series-x`, `stream_budget=3000`, `frame_rate=30`, `perf_mode_used=ps5-fidelity`, `settings_written` 31 คีย์ |
| `console.log:91` | `streamed memory: the title's pool budget lowered from 6236 MB to 3000 MB (--stream-budget), its category budgets from 1855.0, 246.0, ... to 892.4, 118.3, ... MB` |
| `console.log:349` | `24531 refusals of 2787.6 MB in all ... (in use 3000.0 MB of a 3000.0 MB budget, asked for at launch); while refused, the title may show lower-detail or missing streamed models and textures` |
| `console.log:401` | `9095726 refusals of 2235426.4 MB in all ... in the last 60 s (in use 2998.6 MB of a 3000.0 MB budget)` |
| `console.log:429` | `15.3 fps, 65.5 ms/frame ... 3868 draws/frame ... the card about 74% busy`; sessionwatch นาที 3 `14.2 fps`, นาที 4 `11.3 fps` |
| `summary.json` | `duration_s 241`, `avg_fps 22.4`, `low_1pct_fps 5.2`, `p95 87.5 ms`, `p99 142.8 ms`, `stutters 707` (`176.3/min`), `gpu_busy_pct_avg 28`, `vram_peak_mb 8718 / budget 11243`, `seconds_compiling_shaders 53`, `draws_avg 1424 / peak 6575` |
| `logs\perf-guard.json` | `consecutive 1`, `last: crash after 262 s` (`exit_code 1`) |

**สาเหตุ:** (1) `--stream-budget 3000` จาก preset `rtx4070-12-quality` บีบ stream pool ของเกมจาก 6236 → 3000 MB (48%) (2) โหมด `ps5-fidelity` เดิมเขียนคีย์ untested 27 คีย์ (texture_streaming_quality=high, texture_distance_all/buildings/objects/hd_models=1.5, distant=2, shadow soft ultra, volumetrics ultra, RT shadows high, vehicle_hd 4) เพิ่มความต้องการ streaming/GPU เกิน pool → ถูกปฏิเสธ 9.1 ล้านครั้ง/60 วิ → พื้นผิว/model เป็นบล็อกเทา/ดำ (missing/lower-detail streamed textures) (3) DLAA native (scale 100%) + CPU i5-9400F 6 เธรด ทำให้ฉากหนักได้แค่ ~15 fps และกระตุก 176 ครั้ง/นาที

### การถอยค่าผู้ใช้ (ทำแล้ว)
- สำรองสภาพพัง (broken state): `D:\LnwZaTH\backups\ps5-fidelity-incident-20261228-000853\` (`LnwZaTH.ini.broken`, `LnwZaTH.ini.pre-ps5`, `settings/settings.ini.broken`, `settings/settings.pre-ps5.ini`, `logs/launch.json`, `logs/summary.json`)
- `D:\LnwZaTH\LnwZaTH.ini` → คืนจาก backup ก่อน ps5 (`experience=quality`, `preset=rtx4070-12-quality`, `max_fps=60`, `frame_generation=auto`, `perf_mode=balanced`, `fps_cap=0`, `frame_pacing_owner=auto`, `reflex=boost`, `no_tearing=1`, `cpu_assist=on`)
- `D:\LnwZaTH\data\7952987A\settings.ini` → คืนจาก `data\7952987A\lnwzath-backups\settings-20261228_000330_110.ini`

### ดีไซน์ใหม่ `ps5_fidelity30` (safe redesign)
| กลุ่ม | ค่าใหม่ |
|---|---|
| preset | `rtx4070-12-balanced` (Series S + DLSS Quality + stream budget ค่าเริ่มต้นของเกม) / AMD `amd16-quality`; stream budget ไม่ถูกบีบ (ไม่มี `--stream-budget 3000`) |
| upscaler | DLSS/FSR **quality** เสมอ; `Get-EffectiveScale` ไม่ไต่เป็น ultra quality/native สำหรับการ์ดนี้ (แม้ `headroom_step` > 0) |
| frame plan | `max_fps=30`, `frame_generation=off`, `fps_cap=30`, `frame_pacing_owner=cap`, `reflex=off`, `no_tearing=0`, `even_pacing=1` (เหมือนเดิม) |
| CPU | `cpu_assist=on` (เหมือนเดิม) |
| โหมดภาพ (ดีฟอลต์) | `perf_mode=ps5-fidelity` เขียนเฉพาะคีย์หน้า `picture` (tested) 3 คีย์: `texture_detail=full`, `crowd_density=50%`, `traffic_density=50%` |
| คีย์ untested | ย้ายไป `$Ps5UntestedSettings` (27 คีย์) เขียนเฉพาะเมื่อ `ps5_fidelity_untested=on` (ini default `off`); ปิดแล้วคืนค่าเดิมผ่าน `mode.*`; มี toggle เตือนใน Pro Mode (TH/EN) + export/import key |
| budget model | scale = 67% (quality), delta `ps5-fidelity (tested keys only: texture full, crowd 50%, traffic 50%): -100 MB VRAM -400 MB RAM -4 CPU`; ถ้าเปิด untested เพิ่ม `+500 MB VRAM +100 MB RAM +2 CPU` + factor เตือน `ps5 untested keys ON (WARNING: may starve texture streaming / missing textures)`; factors: `ps5-fidelity: DLSS/FSR Quality, 30 FPS cap, tested picture keys only (...)` |
| docs/mapping/lang | อัปเดต `docs/PS5_FIDELITY_PRESET.md`, `docs/perf/ps5_fidelity_mapping.json` (schema 2), `lang/th|en.psd1` (`exp.ps5_fidelity30_desc`, `pmr.ps5_fidelity`) |

- ยังไม่ได้ทดสอบพรีเซ็ตใหม่อีกครั้งในเกม (ไม่ได้รันเกมในงานนี้) — ขั้นทดสอบ/rollback อยู่ใน `docs/PS5_FIDELITY_PRESET.md`

## 14. DLSS 3/4/4.5 กับการวัดพรีเซ็ต PS5 รอบใหม่ (28 ธ.ค. 2026)

### ตรวจ DLSS/upscaler ที่เอนจิลรองรับจริง
| หัวข้อ | ผลตรวจ |
|---|---|
| DLL ที่ติดตั้ง (`bin\dlss`) | `nvngx_dlss.dll` 310.9.16, `nvngx_dlssg.dll` 310.9.16, `sl.common/sl.dlss/sl.dlss_g/sl.interposer/sl.pcl/sl.reflex.dll` 2.14.16 — NVIDIA DLSS 4.5 release 23 พ.ย. 2026 (TechPowerUp: 310.9.16 = Latest) **ไม่ต้องสลับ DLL** |
| DLSS Super Resolution | รองรับผ่าน `LARP_DLSS_PRESET` (A–O, ค่าเริ่มต้น M) ใน `larp-gpu/src/dlss.rs`; ตั้ง `K` สำหรับ Quality/Balanced ตาม NVIDIA Recommended (DLSS 4.5: K = Quality/Balanced/DLAA, M = Performance, L = Ultra Performance). รันจริงแล้ว `console.log`: `DLSS ... preset K` |
| DLSS Frame Generation (DLSS 3/4) | `nvngx_dlssg.dll` 310.9.16 + เอนจิลสร้าง 2x ผ่าน NGX (`LARP_FG_BACKEND=ngx`); RTX 40 ทำ 3x–6x ได้ผ่าน MFG Unlocker ที่ฝังในเอนจิล (`larp-gpu/src/mfg.rs`, ต้อง DLSS-G 310.1+) — เป็นตัวเลือก ไม่ได้เปิดในพรีเซ็ตนี้เพราะ CPU คอขวด (FPS จริงเท่าเดิม + latency สูงขึ้น) |
| DLSS 5 | **ยังใช้ไม่ได้**: DLSS 5 Neural Rendering เปิดตัวเฉพาะ RTX 50 (ณ 28 ธ.ค. 2026); NVIDIA บอก RTX 40 จะตามมาภายหลังแต่ยังไม่มีวันเปิดตัว; เอนจิล larp ไม่มีโค้ดโหลด `nvngx_dlssnr.dll`/DLSS 5 |
| อื่น ๆ | ไม่มี Ray Reconstruction (`nvngx_dlssd.dll`) ในเอนจิล; `bin\fsr` และ `bin\dittosr` ว่าง (FSR/DittoSR fallback ไม่พร้อม); ไม่มี XeSS |

### สิ่งที่แก้ในโค้ด (commit ถัดจาก f163b92)
- `dlss_preset` ini ใหม่ (`auto` = เอนจิล default M; `J/K/L/M` → `LARP_DLSS_PRESET`), `ps5_fidelity30` ตั้ง `K`; ถ้า config เก่ามี `auto` กับ experience นี้จะใช้ K ให้เอง; บันทึกใน `launch.json.dlss_preset`; เพิ่ม combo ใน Pro Mode (TH/EN) + export/import (validate)
- `ps5-fidelity` mode เพิ่ม `upscaler_sharpening=0.2` (คีย์หน้า `picture` tested, ไม่เพิ่ม draw calls); รวมเป็น 4 คีย์: `texture_detail=full`, `upscaler_sharpening=0.2`, `crowd_density=50%`, `traffic_density=50%`; untested 27 คียังปิดดีฟอลต์ (`ps5_fidelity_untested=off`)
- budget model: factors/deltas อัปเดตเป็น `ps5-fidelity: DLSS 4.5 Quality (preset K, sharpening 0.2), 30 FPS cap, tested picture keys only ...` / `ps5-fidelity (tested keys: texture full, sharpening 0.2, crowd 50%, traffic 50%): -100 MB VRAM -400 MB RAM -4 CPU`
- เคลียร์คีย์ F10 ค้าง: สำรอง `D:\LnwZaTH\backups\pre-dlss45-upgrade-20261228_224518\{LnwZaTH.ini,settings.ini}` แล้วรีเซ็ต `upscaler_mode`, `frame_generation`, `directional_shadow_quality`, `volumetrics_quality`, `water_quality`, `graphics_quality_preset`, `desired_fps` + คีย์ `[untested]` อื่น ๆ ใน `settings.ini` กลับเป็น `default`

### วัดผลจริงกับเกม (launch ผ่าน launcher `-NoGui`, 28 ธ.ค. 2026 22:52–22:57)
Session `logs\perf\20261228_225226_rtx4070-12-balanced` — `launch.json`: preset `rtx4070-12-balanced`, console `series-s`, `upscaler_mode=quality`, `dlss_preset=K`, `frame_generation=off`, `stream_budget=""`; `settings_written` = 4 คีย์ (ps5-fidelity) + plan keys; `console.log` ไม่มี `pool budget lowered`, **0 refusal**, 0 device removed

| metric | baseline clean ก่อนหน้า (75 วิ: 00:36:57–00:38:13, session 20261228_002055) | รอบใหม่ 150 วิในโลก (22:54:52–22:57:22) | 5-min summary รอบใหม่ |
|---|---|---|---|
| real FPS avg (min–max) | 17.72 (12.4–21.5) | **20.06** (12.8–30.0) | 22.3 (300 วิ) |
| frame time avg / p95 / p99 | 57.08 / 67.3 / 78.4 ms (worst 187.7) | 50.85 / 64.0 / 68.5 ms (worst 153) | p50 44.9 / p95 63.2 / p99 79.8 ms |
| GPU busy avg (perf.csv) | 75.6% (max 83) | 77.8% (max 91) | 59% |
| GPU util (nvidia-smi) | 60.2% avg (max 73) | 70.4% avg (max 100) | — |
| VRAM (perf.csv used / budget) | 8,440 avg / 11,210 MB | **6,483 avg (max 6,520) / 11,243 MB** | peak 6,540 / 11,243 MB |
| draws avg / max | 5,038 / 7,313 | 5,334 / 6,917 | 3,851 / 6,996 |
| CPU per-core | 85–90% ทุกคอร์ | 88–89% ทุกคอร์ (proc 80.7%) | — |
| gpu_wait / hitches / stutters | 0 / 0 / 1 | 0 / 0 / 7 (150 วิ) | 0.03 ms / 13 / 6.4 ต่อนาที |
| refusals / pool lowered | 0 / 0 | 0 / 0 | 0 / 0 |
| low 1% fps | — | — | 8.6 (0.1% = 4.1) |

- สรุป: **เร็วขึ้น ~13%** (17.72 → 20.06 fps) frame time ลดลง 57.1 → 50.9 ms, **VRAM ลด ~2 GB** (8.44 → 6.48 GB), ไม่มี refusal — แต่ยัง **CPU-bound** (ทุกคอร์ 88–89%, gpu_wait 0) จึงยังไม่ถึง 30 FPS คงที่; GPU ยังเหลือ headroom ~20% และ VRAM เหลือ ~4.7 GB
- หมายเหตุ: รอบทดสอบมี crash ตอนเริ่ม 1 ครั้ง (`0xC0000005 write 0x0` ใน engine pipeline compile ที่ 76 วิ หลัง force-stop รอบก่อน) — reset crash guard (`-PerfResetSafeMode`) แล้วรันใหม่ผ่าน 318 วิ ไม่ reproduce; ก่อนหน้าเคย force-stop รอบทดสอบที่เมนู 1 ครั้ง (ไม่ได้นับเป็นผลของ DLSS); ไม่ได้เทียบภาพด้วยตา/ไม่แคปจอ

## 15. แก้บั๊ก Frame Gen ล็อก 15 FPS + ปลดเพดาน FPS + DLSS MFG 3x/4x + Reflex (28 ธ.ค. 2026)

### อาการและสาเหตุจากเซสชันจริง `logs\perf\20261228_230238_rtx4070-12-balanced` (ผู้ใช้เล่นอยู่ 23:02–23:26)
- `launch.json`: `preset=rtx4070-12-balanced`, `max_fps=30`, `frame_rate=30`, `frame_generation=off`, `dlss_preset=K`; `console.log` บรรทัด 6: launch env `LARP_FRAME_RATE=30`, `LARP_REFLEX=off`, `LARP_EVEN_PACING=1`, `LARP_PRECISE_PACING=1`, `LARP_PRESENT_QUEUE=1`
- `console.log` บรรทัด 24: `... reflex=on ...; fixed by the environment: frame_rate=30 (LARP_FRAME_RATE), reflex=off (LARP_REFLEX)` — ค่าที่ผู้ใช้เปลี่ยนใน F10 (`desired_fps` 30→60, `reflex=on`) ถูก env ของ launcher ตรึงทับ
- F10 (`console.log` บรรทัด 36–54): `frame_generation off -> 2x` (16:04:43), `frame_generator ... -> mvfg -> ... -> dlss`, ลอง `2x -> 4x -> 2x -> 3x -> 4x -> 6x -> 2x`
- `perf.csv`:
  - FG off (t=79–115): real/shown = 19.26 fps, `avg_ms` 52.37 ms (gpu busy 75.6%, VRAM 6,567 MB); FG off later (t=360–361) 24.45 fps / 40.9 ms
  - FG 2x (t=117–125): **real 15.0 / shown 30.0**, `avg_ms` 66.67 ms exact ทุกแถว, `fg_x=2`
  - FG 4x (MVFG, t=371–372): **real 15.0 / shown 30.0**, `avg_ms` ~66.8 ms, `fg_x=4`; `console.stderr.log`: `frame generation shown: 15.0 pictures/s (1 generated, 75 the title's, 0 late and left out)` → MVFG ไม่ได้สร้างเฟรมจริง (title frames ถูก pacing ที่ 15/s อยู่ดี)
- `console.log` บรรทัด 30: `frame generation by DLSS available: at most 1 generated to each frame of the title (2x)` — DLSS 3x/4x ใช้ไม่ได้เพราะยังไม่เปิด MFG Unlocker (`LARP_MFG_UNLOCKER`), F10 เลยได้แค่ 2x หรือต้องไป MVFG

**สาเหตุ lock 15:** พรีเซ็ต PS5 เดิมตั้ง `max_fps=30`, `fps_cap=30`, `frame_pacing_owner=cap` → `LARP_FRAME_RATE=30` + `frame_rate=30` ของเกม; เมื่อเปิด Frame Gen ปัจจัย pacing/เพดาน 30 ถูกใช้กับการแสดงผลต่อเนื่อง ทำให้ title frame จริงถูกตรึงที่ 15.0 fps (period 66.7 ms = 2×33.3 ms) และแสดง 30 fps แทนที่จะเป็น real ~20 → shown ~40; `desired_fps=60` ใน F10 แก้ไม่ได้เพราะ `LARP_FRAME_RATE=30` ตรึงค่าไว้. Input lag สูงเพราะ (1) `LARP_REFLEX=off` ตรึง Reflex ปิดทับ F10 `reflex=on` (2) real base 15 fps = 66.7 ms/frame + คิว FG (3) ไม่มี MFG Unlocker จึงไม่ได้ DLSS MFG จริง

### สิ่งที่แก้
- `ps5_fidelity30` ใหม่: `max_fps=unlimited` (Get-FpsPlan → title `frame_rate=240`, ไม่ใส่ `LARP_FRAME_RATE`), `frame_generation=3x`, `fg_engine=dlss`, `mfg_unlocker=auto` → `LARP_MFG_UNLOCKER=1`, `fps_cap=0`, `frame_pacing_owner=auto` (Reflex เป็นเจ้าของ pacing), `reflex=boost`, `no_tearing=0`, `even_pacing=1`, `cpu_assist=on`; ยังคง DLSS 4.5 preset K + `upscaler_sharpening=0.2` + tested keys 4 คีย์, untested 27 คีย์ปิดดีฟอลต์
- `Get-FpsPlan` รับ `$mfg`: RTX 40/50 + MFG Unlocker อนุญาต DLSS 3x–6x (`Generator=dlss`), RTX 50 ทำ MFG ได้เอง, ปิด unlocker = DLSS สูงสุด 2x, auto 3x โดยไม่มี unlocker = MVFG; `unlimited` → `FrameRate=240` (ไม่ถูกบีบเป็น 60); สรุป plan ใหม่ `plan.no_fg_unlimited` / `plan.fg_unlimited`
- `FrameGens` = `auto, off, 2x, 3x, 4x, 5x, 6x`; CLI `-FrameGen` รับ 5x/6x; Advanced tab เพิ่ม 5x/6x; Pro Mode มี combo `frame_generation`, `mfg_unlocker`, `reflex` (TH/EN) พร้อมคำเตือน latency; `launch.json` บันทึก `mfg_unlocker`
- `mfg_unlocker=auto` เป็น ini key ใหม่ (default.ini), export/import validate, budget model: `unlimited` นับเป็น 60 Hz ในสมการ CPU, factors เป็น `FPS unlocked (unlimited), Frame Gen 3x + Reflex Boost`
- ต้อง restart เกมเพื่อใช้ค่าที่เปลี่ยน (F10/hot reload อย่างเดียวไม่พอ เพราะ env/title frame_rate อ่านตอน start); เกมผู้ใช้ที่รันอยู่ตอนแก้ (PID 18968) ไม่ถูก kill/รบกวน — `LnwZaTH.ini` ถูกอัปเดตบนดิสก์แล้ว (backup `backups\pre-fg-unlock-20261228_232547\`)

### ผลวัดในเกม (FG off / 2x / 3x / 4x)
- ยังไม่ได้วัดรอบใหม่ในหน้านี้: เกมผู้ใช้รันอยู่ตลอดเวลาที่แก้ (ห้าม kill) — ต้อง restart เกมแล้วเปิดผ่าน launcher ใหม่ (หรือรัน `tests\Test-LnwZaTH-FgCap.ps1` สำหรับ logic; ดูผลจริงเมื่อปิดเกมแล้ววัดในรอบถัดไป)

## 7.2 ปรับ layout แท็บ "ประสิทธิภาพ": ประมาณการเป็นพระเอก, live status เป็นรอง (27 ธ.ค. 2026)

- ลำดับใหม่ในแท็บประสิทธิภาพ: ชื่อแท็บ → **การ์ดประมาณการ 3 ใบ (VRAM / RAM / CPU)** → การ์ด experience (ตัวควบคุม) → **"สถานะเครื่องตอนนี้ (ของจริง) — ไม่ใช่ประมาณการ"** (การ์ดเล็กลง, ด้านล่างสุด)
- การ์ดประมาณการแต่ละใบแสดง: คาดว่าจะใช้ X / เพดาน Y / เหลือ Z / ช่วง ± (LO–HI) + % + แถบ + สถานะรวม พอดี/ใกล้เต็ม/เกิน + คำแนะนำ
- บรรทัด "ประเมินจาก:" แสดง experience, preset, resolution, scale/upscaler, fps, frame_gen, cpu_assist, Pro Mode (factors)
- บรรทัด "ผลต่างจากค่าฐานของโมเดล:" แสดง delta ต่อทรัพยากรของทุกปัจจัย เช่น `fps 30: -8 CPU`, `cpu_assist on: -150 MB VRAM -300 MB RAM -10 CPU`, `ps5-fidelity (tested keys: texture full, sharpening 0.2, crowd 50%, traffic 50%): -100 MB VRAM -400 MB RAM -4 CPU`, `ps5 untested keys ON (...): +500 MB VRAM +100 MB RAM +2 CPU`, `texture low: -1.46 GB VRAM ...` (`Get-LnwBudgetEstimate().Deltas/DeltasText`; ดูข้อ 13 สำหรับดีไซน์ PS5 ใหม่)
- **What-if** (ไม่บันทึก): ComboBox resolution / resolution scale / fps cap / cpu_assist ในหน้าการ์ดประมาณการ เปลี่ยนแล้วตัวเลข/แถบ/สถานะ/ผลต่างขยับทันที; ปุ่ม "ล้าง What-if" และการเปลี่ยนค่าจริง (experience card / Pro Mode / Advanced) จะล้าง what-if
- หน้าหลัก `TxtHomePlanSummary` ใช้ค่า estimate ชุดเดียวกัน (VRAM/RAM/CPU/สถานะ)
- เทสต์: Ui 146/146 (ลำดับ element, label แยกประมาณการ/ของจริง, what-if, home summary ใช้ estimate), P2P5 86/86 (deltas, caps ตามสเปคเครื่อง 12 GB VRAM / 32 GB RAM / 80 CPU แต้ม), Ps5Preset 60/60, Live 32/32, Perf 54/54, Updater 85/85; parse 0 error
- GUI smoke 10 วิ (UI Automation คลิกแท็บประสิทธิภาพ + อ่านค่า + screenshot): `TxtPlanVramBig=3.78 / 8.8 GB (43%)`, `TxtPlanRamBig=5.7 / 29.5 GB (19%)`, `TxtPlanCpuBig=38.7 / 80 (48%)`, สถานะ "พอดี (ใช้สูงสุด 48% ของเพดาน)", บรรทัดประเมินจาก = `experience=quality preset=rtx4070-12-quality (scale 67%) resolution=1080p cpu_assist=on fps=60 frame_gen=auto`, deltas = `scale 67%: -1.99 GB VRAM -396 MB RAM -7.3 CPU • frame_gen auto: +200 MB VRAM +1 CPU • cpu_assist on: -150 MB VRAM -300 MB RAM -10 CPU`; live card ด้านล่างแสดง `TxtBudCpu=1–13%`, VRAM `1.0 / 12.0 GB`; launcher-error ไม่โต; screenshot เก็บที่ `D:\LnwZaTH\logs\ui-smoke\performance-tab-*.png` (ไม่ commit)

## 16. วินิจฉัย FG ยังล็อก 15/30 หลังปลด cap + เปลี่ยนค่าเริ่มต้นเป็น FG 2x (29 ธ.ค. 2026)

### หลักฐานจากเซสชันจริงหลัง commit 13d0226
- `logs\perf\20261228_233501_rtx4070-12-balanced` (ผู้ใช้เล่น 28 ธ.ค. 23:35–23:44): `launch.json` `max_fps=unlimited`, `frame_rate=240`, `frame_generation=3x`, `frame_generator=dlss`, `mfg_unlocker=on`, `dlss_preset=K`; `console.log` มี `MFG Unlocker: Ada ngx_mfg_gate patched ... max_x=6`, `frame generation by DLSS available: at most 5 generated ... (6x)`, `DLSS frame generation: on, 2 generated ... (3x)`, `frame_rate 240 (the title's 30)`, `fixed by the environment: reflex=boost (LARP_REFLEX)`, `Reflex: low latency mode on ... boost=true`; ไม่มี `holding Ada at 2x`; env ไม่มี `LARP_FRAME_RATE`; `settings.ini` มี `frame_rate=240`, `frame_generation=3x`, `reflex=on`, `desired_fps=60`
- `perf.csv` ช่วง FG on (t=81–97 fg_x=3, t=108–141 fg_x=2, t=155–167 fg_x=6): **real 15.0 / shown 30.0 fps, avg_ms 66.67 exact, p50 66.7**, GPU 73–85%, CPU 7.6–9.1 ms, VRAM 6.3–6.5 GB, draws ~5,000–5,900, hitches/stutters เกือบ 0; ช่วง FG off (t=102, 151, 169–178): real 21.8–22.8 fps, avg 44–46 ms
- ต่อมามี F10 เขียนทับ: `upscaler_mode quality -> ultra quality`, `directional_shadow_quality -> ultra`, `global_illumination_quality -> ultra`, `graphics_quality_preset -> 3` แล้วตามด้วย ultra อีกหลายคีย์ → GPU 100%, VRAM peak 14,147 MB (เกิน budget 11,243), avg 16.4 fps — เป็นสาเหตุของ stutter รอบหลัง ไม่ใช่สาเหตุ 15/30 ช่วงแรก
- `logs\perf\20261229_213134_rtx4070-12-performance` (ผู้ใช้สลับไปการ์ด smooth): `frame_generation=2x`, frame_rate 30 (CPU assist plan), `max_fps=60`, `perf_mode=cpu-assist`, `mfg_unlocker=off`, settings.ini ยังมีคีย์ ultra ที่ค้างจาก F10 (`lighting_quality`, `tessellation`, `texture_quality`, `volumetrics` ฯลฯ) → avg 23.1 real / 28.1 shown, stutters 107.9/min, p95 66.8 ms

### การทดลอง A/B ในเกม (clean settings, gameplay เดียวกัน; รอบนี้ไม่มีการเปิด/ปิดเกมเพิ่ม)
| การทดสอบ | session | real fps | shown fps | frame avg/median | GPU busy | draws | หมายเหตุ |
|---|---|---|---|---|---|---|---|
| FG off, unlimited, K | `20261229_220816` | **20.23** | 20.23 | 49.9 / 49.4 ms (p95 60.3) | 78.7% | 5725 | baseline |
| FG 2x default ใหม่ (unlimited 240 + boost + K) | `20261229_215313` | **15.17** | **29.83** | 66.2 / 66.67 ms (p95 66.8) | 79.4% | 4015 | launch 240/2x/dlss/no FRAME_RATE |
| FG 3x (unlimited 240 + boost + K) | `20261229_214425` | 15.0 | 30.0 | 66.67 ms | ~78% | ~5100 | 3x ยังได้ shown 30 เท่านั้น |
| FG 2x + ปิด EVEN/PRECISE_PACING + PRESENT_QUEUE=0 | `20261229_221105` | 15.12 | 29.69 | 66.44 / 66.67 ms | 80.8% | 5205 | ยืนยัน pacing env ไม่ใช่สาเหตุ |
| FG 2x, DLSS preset M | `20261229_215658` | 15.41 | 29.84 | 65.6 / 66.67 ms | 78.1% | 4533 | preset K ไม่ใช่สาเหตุ |
| FG 2x, ไม่มี sharpening / DLSS Balanced / เกม settings ชุดเก่า / Reflex off | `220109` / `223147` / `221501` | 14.95–15.39 | 29.7–29.9 | 65.6–66.9 ms | 78–82% | 4360–4959 | ทุกกรณี 15/30 เหมือนกัน |

### สาเหตุจริง
- **ไม่มี forced cap 30 หลงเหลือ**: `frame.rs` `set_interval` ได้ requested 16.667 ms → selected 4.1667 ms (240 Hz) และ log ไม่มี `fixed by the environment: frame_rate=...`; `desired_fps=60` เป็นคีย์ untested ที่ `settings.rs` ระบุว่า "no reader of it was found" จึงไม่ใช่ตัวตรึง
- **ทางเดิน FG ของเอนจิล**: `dlssfg.rs` pacer จัดภาพที่แสดงตาม `Presenting::interval` = ระยะ present ของ title (ไม่เติมเฟรมเกินบวกกับ cap); เมื่อ title frame จริงใช้เวลา 66.67 ms และมี generated 1 ภาพต่อ 1 title frame → shown = 2×real = 30
- **ทำไม title frame เป็น 66.67 ms**: host log ยืนยัน `15.0 fps, 66.5 ms/frame ... the card about 84% busy` เทียบ FG off `20.2 fps, 49.9 ms ... 78.7% busy` → FG เพิ่ม GPU work ~15 ms ต่อ title frame (DLSS-G evaluate + copy/present) ผลัก frame time จาก ~50 ms ไปที่ cadence 66.67 ms (4 × 16.67 ms ของ present 60 Hz) ทำให้ real ตกจาก ~20 → 15; งาน CPU เตรียม ~8–10 ms ไม่ใช่คอขวด
- **ทำไมหันเมาส์ช้า**: simulation/input วิ่งตาม real 15 fps (tick 66.7 ms) + คิว FG; Reflex ทำงานจริง (`boost=true`, sleep เฉลี่ย 0.0 ms ตอน 15 fps) แต่ Reflex ลด latency ของ pipeline ไม่ได้เพิ่ม real fps; การเปิด 3x–6x ยิ่งเพิ่มคิว/ความหน่วงโดย real เท่าเดิมหรือต่ำลง

### สิ่งที่แก้
- `ps5_fidelity30`: `frame_generation='2x'` (DLSS), คง `max_fps=unlimited`, `reflex=boost`, `dlss_preset=K`, `upscaler_sharpening=0.2`, tested keys 4 ตัว, untested off; 3x–6x ยังเลือกใน Pro Mode/F10 (มีคำเตือน latency)
- `Get-AssistPlan`: คืน `$null` เมื่อ `max_fps=unlimited` (กัน CPU assist แปลง unlimited+2x → 30+2x=60)
- `lan`/card title: "ภาพสวยระดับ PS5 · DLSS FG 2x"; budget factors/deltas, mapping, docs, tests (`Ps5Preset`, `FgCap`) อัปเดตตาม
- คง `LARP_PRESENT_QUEUE=1` (engine default บน NVIDIA และช่วย pacing ไม่ให้ภาพ FG ไปจอดคู่กัน issue #173), `LARP_EVEN_PACING=1`/`LARP_PRECISE_PACING=1` เป็น timing-only; ทดสอบปิดทั้งสามแล้วผล 15/30 ไม่เปลี่ยน จึงไม่ใช่ต้นเหตุ latency
- ค่า F10 live (`crates/larp-game/src/settings.rs`): `frame_rate` Now, `frame_generation` Now, `frame_generator` Now, `reflex` Now, `upscaler_sharpening` Now; `upscaler`/`upscaler_mode` Reset; `LARP_DLSS_PRESET`/`LARP_FG_BACKEND`/pacing env/`mfg_unlocker` Start-only — ผู้ใช้เปลี่ยน Frame-rate cap 240 / Frame generation 2x / Frame generator DLSS / Reflex Boost ได้ใน F10 โดยไม่ต้องปิดเกม (ถ้า launcher ส่ง `LARP_REFLEX` แถว Reflex จะถูก fixed โดย env)
