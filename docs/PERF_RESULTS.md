# ผลการปรับปรุงประสิทธิภาพ LnwZaTH (P0 / P1)

เอกสารนี้บันทึกผลของแผน `docs/OPTIMIZATION_PLAN.md` (สำเนาตรงกับ `LnwZaTH_OPTIMIZATION_PLAN.md`) และ prompt `docs/AI_TEAM_PROMPT.md`

| รายการ | ค่า |
|---|---|
| วันที่ | 27 ธันวาคม 2026 (เวลาไทย UTC+7) |
| Branch ที่พัฒนา | `perf/p0-p1-launcher` แตกจาก `lnwzath-rx9060xt` ที่ `64d3224` |
| เหตุผลที่ไม่แตกจาก `main` | `main` มีเพียง commit แรก `35532fd` (README.md ไฟล์เดียว) โค้ด launcher ทั้งหมดอยู่บน `lnwzath-rx9060xt` ซึ่งเป็น PR #1 ที่ยังเปิดอยู่ |
| Launcher | PowerShell 5.1 + WPF |
| เครื่องทดสอบเกมจริง | ยังไม่ทดสอบบนเครื่องจริง (เครื่อง Windows ออฟไลน์) |

## 1. สถานะผลวัด

**ยังไม่ทดสอบบนเครื่องจริง (เครื่อง Windows ออฟไลน์)**

ยังไม่มีตัวเลข avg FPS, 1% low, p95, p99, RAM, VRAM หรือ launch time จากการเล่นเกมจริงในเอกสารนี้ ตัวเลขเป้าหมายในแผนเป็นเป้าหมายเชิงออกแบบ ไม่ใช่ผลวัด และไม่ได้คัดลอกมาเป็นผล

การตรวจที่ทำได้ในรอบนี้เป็นการตรวจโค้ดบน Linux ด้วย PowerShell 7.4.6 (parse, logic test, คำสั่ง `-PerfStatus` / `-PerfBackup` / `-PerfBaseline`) ไม่ใช่การวัด FPS

## 2. ตารางผล A/B (template)

ทำอย่างน้อย 3 ฉากคงที่ ฉากละอย่างน้อย 3 รอบ ลำดับ A-B-A-B หรือ A-B-B-A warm-up 10-30 วินาที แล้วเก็บ 60-180 วินาที

- A = `perf_ab=off` (ทุกคีย์ `[perf]` กลับเป็นค่าเริ่มต้น ยกเว้น `crash_guard`)
- B = ค่าที่ต้องการทดสอบ เช่น `-PerfSet affinity_mode=pcore_main`

| วันที่ | เครื่อง | game build | config (A/B) | ฉาก | รอบ | avg FPS | 1% low | p95 ms | p99 ms | RAM | VRAM | launch time | raw log | หมายเหตุ |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| - | Mangkon | ยังไม่ได้วัด | A baseline | ฉาก 1 | 1-3 | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | - | ยังไม่ทดสอบบนเครื่องจริง (เครื่อง Windows ออฟไลน์) |
| - | Mangkon | ยังไม่ได้วัด | B | ฉาก 1 | 1-3 | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | ยังไม่ได้วัด | - | ยังไม่ทดสอบบนเครื่องจริง (เครื่อง Windows ออฟไลน์) |

สรุป: **ยังไม่ได้วัด** จึงยังไม่ตัดสินว่าผ่าน / ไม่ผ่าน / neutral และไม่เปิด tweak ใดเป็นค่าเริ่มต้น

### สูตรที่ใช้

- avg FPS = 1000 / ค่าเฉลี่ย frame time (ms)
- 1% low = 1000 / ค่าเฉลี่ยของ 1% เฟรมที่ช้าที่สุด (สูตรเดียวกับ `LnwZaTH-Analyze.ps1`)
- p95 / p99 = frame time ที่ตำแหน่ง ceil(n × 0.95) − 1 และ ceil(n × 0.99) − 1 ของรายการที่เรียงแล้ว

### วิธีเก็บข้อมูลบน Windows

```
LnwZaTH.cmd -NoGui -PerfBaseline
tools\perf\Capture-LnwZaTH-Counters.ps1 -Label A-scene1-run1 -Seconds 120
PresentMon (ผู้ใช้ติดตั้งเอง) เก็บ CSV ไว้ที่ docs\perf\raw\
tools\perf\Measure-LnwZaTH-Frames.ps1 -Csv docs\perf\raw\A-scene1-run1.csv -SkipSeconds 20
```

launch time ฝั่ง launcher อยู่ใน `logs\perf-baseline\launch-timing.csv` (เวลาจากเริ่ม Start-Game ถึงเริ่ม process ของ engine) ส่วนเวลาถึงเฟรมแรกต้องอ่านจาก PresentMon

## 3. สภาพแวดล้อมที่ต้องบันทึก

Windows build, ไดรเวอร์ GPU, CPU/GPU/RAM, refresh rate, power plan, HAGS, game build, launcher commit บันทึกด้วย `-PerfBaseline` ลง `logs\perf-baseline\environment-*.json` ค่าที่อ่านไม่ได้จะเป็น `unknown`

## 4. สิ่งที่เพิ่มใน P0

| รายการ | ไฟล์ | สถานะ |
|---|---|---|
| สำเนาแผนและ prompt | `docs/OPTIMIZATION_PLAN.md`, `docs/AI_TEAM_PROMPT.md` | ตรงกับไฟล์ต้นฉบับทุกไบต์ |
| สถิติ frame time จาก CSV | `LnwZaTH-Benchmark.ps1`, `tools/perf/Measure-LnwZaTH-Frames.ps1` | ทดสอบด้วยข้อมูลจำลอง |
| snapshot สภาพแวดล้อม + typeperf | `tools/perf/Capture-LnwZaTH-Counters.ps1`, `-PerfBaseline` | `-PerfBaseline` รันบน Linux ได้บางส่วน (ไม่มี CIM) |
| launch timing | `logs\perf-baseline\launch-timing.csv` | เขียนเมื่อจบการเล่น |
| backup ini + hash + atomic write | `LnwZaTH-Safety.ps1`, `Save-Ini` | ทดสอบแล้ว |
| journal + rollback | `backups\perf\journal.jsonl`, `tools/perf/Rollback-LnwZaTH-Perf.ps1`, `-PerfRollback` | logic สถานะทดสอบแล้ว; การคืน registry/power plan จริงยังไม่ทดสอบบน Windows |
| crash guard / safe mode | `logs\perf-guard.json` | ทดสอบด้วยการจำลองสถานะ |
| A/B flag | `perf_ab`, `-PerfSet key=value` | ทดสอบแล้ว |

## 5. สิ่งที่เพิ่มใน P1

ค่าเริ่มต้นของ tweak ที่เปลี่ยนระบบหรือ process เป็น "ไม่เปลี่ยน" ทั้งหมด เพราะยังไม่ได้ A/B กับเกมจริง

| รายการ | คีย์ | ค่าเริ่มต้น | ทำอะไร | Rollback |
|---|---|---|---|---|
| Profile | `perf_profile` | `auto` | `low` ตั้ง `launch_log=quiet` เฉพาะเมื่อผู้ใช้ยังใช้ค่าเริ่มต้น | คืนค่าใน ini จาก backup |
| A/B | `perf_ab` | `on` | `off` = ฝั่ง A | - |
| Affinity | `affinity_mode` | `off` | `pcore_main` / `x3d_ccd` / `auto` ตั้ง affinity ของ process engine เมื่อเปิดขึ้นมา | จบเมื่อ process จบ |
| Power throttling | `power_throttling` | `unchanged` | `off` ปิด EcoQoS ของ process engine | จบเมื่อ process จบ |
| dGPU | `dgpu_preference`, `swap_effect_upgrade` | `unchanged`, `off` | `force` เขียน HKCU UserGpuPreferences ของ engine exe หลังบันทึกค่าเดิม | `-PerfRollback` |
| ค่าเดิมของ launcher | `set_gpu_preference=1` | เปิดอยู่เดิม | ยังทำงานเหมือนเดิม ไม่ได้เปลี่ยน | - |
| Resizable BAR | `resizable_bar_check` | `on` | อ่านอย่างเดียวจาก `nvidia-smi -q`; ถ้าไม่มีข้อมูลจะขึ้น unknown | ไม่มีการแก้ค่า |
| NVIDIA profile | `nvidia_profile` | `checklist` | แสดง checklist ใน `-PerfStatus` ไม่แก้ไดรเวอร์ | - |
| Power plan | `power_plan_mode` | `unchanged` | `high_performance` ระหว่างเล่น แล้วคืน GUID เดิมเมื่อเกมจบ; ไม่สร้าง plan ใหม่ | อัตโนมัติเมื่อเกมจบ หรือ `-PerfRollback` |
| Game Bar/DVR | `game_dvr` | `unchanged` | `off` ตั้งค่า HKCU 2 ค่า หลังบันทึกค่าเดิม | `-PerfRollback` |
| HAGS | `hags_preference` | `unchanged` | checklist เท่านั้น ไม่เขียน HKLM | - |
| SHA-256 cache | `sha_cache_enabled` | `on` | ใช้ hash เดิมเมื่อ path, size, mtime ไม่เปลี่ยน; ยังเทียบกับ hash ที่ปักไว้เสมอ | ลบ `cache\sha256.json` |
| Log | `launch_log` | `normal` | `quiet` ลดบรรทัดรายละเอียด CPU ตอนเปิด | ตั้งกลับ |
| Frame pacing | `frame_pacing_owner`, `fps_cap` | `auto`, `0` | เลือกเจ้าของเดียวและเตือนเมื่อซ้อน; ตั้ง `LARP_FRAME_RATE` เฉพาะ launch นั้นเมื่อ launcher เป็นเจ้าของและ fps_cap > 0 | ไม่เขียนไฟล์ |
| Crash guard | `crash_guard`, `perf_safe_mode` | `on`, `auto` | crash เร็ว 2 ครั้งติด (หรือ launcher หายไป 2 ครั้ง) เข้า safe mode ซึ่งปิด tweak P1 | `-PerfResetSafeMode` |
| คีย์ P2+ | `timer_resolution`, `io_priority`, ... | ตามแผน | เก็บและตรวจค่าเท่านั้น ยังไม่มีผลใน P0/P1 | - |

หน้าต่าง WPF ปิดก่อน `Start-Game` อยู่แล้ว จึงไม่มี UI timer ทำงานระหว่างเล่น การลด timer ตอน idle จึงไม่มีจุดให้ลดในรอบนี้

## 6. ผลตรวจโค้ด (27 ธ.ค. 2026, Linux, pwsh 7.4.6)

| การตรวจ | ผล |
|---|---|
| Parse ทุกไฟล์ .ps1 ที่เพิ่ม/แก้ | ผ่าน 0 error |
| `tests/Test-LnwZaTH-Perf.ps1` | ผ่าน 54/54 |
| `-PerfStatus`, `-PerfSet`, `-PerfBackup`, `-PerfBaseline` | ทำงาน; ค่าไม่ถูกต้องขึ้น warning และใช้ค่าเริ่มต้น |
| คู่ตัวแปรที่ชนกันเพราะตัวพิมพ์ | ไม่มีคู่ใหม่ (คู่ที่พบใน `LnwZaTH.ps1` และ `LnwZaTH-Runtimes.ps1` มีอยู่ก่อนแล้ว) |
| DMCA | ไฟล์ใหม่และ diff ไม่มีคำต้องห้าม; มีของเดิม 2 จุดใน `LnwZaTH-LangPack.ps1` บรรทัด 221 และ 225 (ชื่อไฟล์ของ mod ภาษาไทย) ซึ่งไม่ได้แก้ในรอบนี้ |

## 7. Rollback

```
LnwZaTH.cmd -NoGui -PerfRollback
LnwZaTH.cmd -NoGui -PerfRestoreIni latest
tools\perf\Rollback-LnwZaTH-Perf.ps1 -Ini
```

ถ้า launcher หยุดก่อนเกมจบ การเปลี่ยนแปลงที่ค้างจะถูกคืนก่อน launch ครั้งถัดไป

## 8. สิ่งที่ยังต้องทดสอบบนเครื่อง Mangkon

- เปิด launcher และเกมจริงด้วยค่าเริ่มต้น เพื่อดูว่าไม่มี regression
- A/B ของแต่ละ tweak ใน P1 อย่างน้อย 3 ฉาก 3 รอบ
- คืนค่า registry (UserGpuPreferences, Game DVR) และ power plan บน Windows จริง
- affinity บน Intel hybrid และ AMD X3D
- crash guard เมื่อเกม crash จริง
- เวลาเปิด launcher ก่อน/หลังใช้ SHA-256 cache

## 9. Checklist สำหรับผู้ใช้ (ต้อง admin หรือทำเอง)

- HAGS: Settings > System > Display > Graphics แล้ว reboot ทำ A/B เอง launcher ไม่เปลี่ยนให้
- NVIDIA profile: ตั้งเองตาม checklist ใน `-PerfStatus`
- Resizable BAR: ตรวจใน BIOS / GPU-Z / หน้าไดรเวอร์
