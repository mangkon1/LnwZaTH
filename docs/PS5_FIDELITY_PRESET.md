# พรีเซ็ต "ภาพสวยระดับ PS5 · 30 FPS" (experience id `ps5_fidelity30`)

เพิ่มเมื่อ 27 ธ.ค. 2026 — การ์ดที่ 4 ในแท็บ **ประสิทธิภาพ** ต่อจาก ลื่นที่สุด / สมดุล / สวยที่สุด
**ออกแบบใหม่แบบปลอดภัย 28 ธ.ค. 2026** หลังทดสอบในเกมจริงแล้วเจอพื้นผิวโหลดไม่ทัน (บล็อกเทา/ดำ) และ FPS ตกหนัก — ดูสาเหตุที่พิสูจน์ได้ในหัวข้อ "เหตุการณ์ทดสอบจริง" ด้านล่าง

## ค่าเริ่มต้นที่พรีเซ็ตนี้ตั้ง (ดีไซน์ใหม่)

| กลุ่ม | คีย์ | ค่า | ผลจริง |
|---|---|---|---|
| โปรไฟล์เกม | `preset` | `rtx4070-12-balanced` (NVIDIA) / `amd16-quality` (AMD) / `lowvram-8gb` (VRAM < 11 GB) / `lowend` (เครื่องอ่อน) | **Series S profile + DLSS/FSR Quality + stream budget = ค่าเริ่มต้นของเกม (ไม่ลด pool)** |
| ความละเอียด | `resolution` | หน้าจอเดิม (1080p บนจอนี้; สูงสุด 1440p) | ความละเอียด output ของเกม |
| Upscaler | `upscaler` / `upscaler_mode` | DLSS (FSR ถ้าไม่มี DLL) โหมด **Quality** เสมอ — ไม่ไต่เป็น DLAA/native และไม่ใช้ `native` | เหลือ GPU headroom สำหรับฉากหนักและกันกระตุก |
| โมเดล DLSS | `dlss_preset` → `LARP_DLSS_PRESET` | `K` (DLSS 4.5 transformer model ที่ NVIDIA แนะนำสำหรับ Quality/Balanced/DLAA; M = Performance, L = Ultra Performance) | ภาพคมขึ้น/ghosting น้อยลงด้วย `nvngx_dlss.dll` 310.9.16 (DLSS 4.5, 23 พ.ย. 2026) |
| Sharpening | `upscaler_sharpening` (settings.ini, หน้า `picture`) | `0.2` | NVIDIA Image Scaling sharpening หลัง DLSS — เป็นคีย์ tested, ไม่เพิ่ม draw calls |
| เฟรมเรต | `max_fps`, `frame_generation`, `fg_engine`, `fps_cap`, `frame_pacing_owner` | `unlimited` (title `frame_rate=240`), **`3x`**, `dlss`, `0`, `auto` | ปลดเพดาน FPS — ไม่ล็อก 15 เมื่อเปิด Frame Gen (cap 30 + FG 2x เดิมทำให้ได้ real 15 / shown 30); 3x = DLSS MFG ผ่าน MFG Unlocker บน RTX 40 |
| Pacing / latency | `reflex`, `no_tearing`, `antilag2`, `even_pacing` | `boost`, `0`, `0`, `1` | Reflex Boost เปิดคู่ FG (ลด latency + ล็อกคล็อกการ์ด), tearing allowed (ไม่ซ้อน VSync), launcher ไม่ใส่ `LARP_FRAME_RATE` cap |
| MFG Unlocker | `mfg_unlocker` → `LARP_MFG_UNLOCKER` | `auto` | เปิดเองเมื่อแผนเป็น DLSS 3x–6x บน RTX 40/50 (RTX 50 ทำ MFG ได้เอง); เลือก `off` = DLSS สูงสุด 2x |
| CPU | `cpu_assist` | `on` | ใช้ worker env ของ CPU assist (play workers/dstorage) + even pacing แต่ **ไม่เขียนทับค่าภาพ** ด้วยโหมด `cpu-assist` |
| โหมดภาพ | `perf_mode` | `ps5-fidelity` | เขียนเฉพาะ **คีย์ที่ tested** จากหน้า `picture` ลง `data\<title id>\settings.ini` (ตารางด้านล่าง) |
| คีย์ untested | `ps5_fidelity_untested` | `off` (ค่าเริ่มต้น) | ถ้า `on` เท่านั้นจึงเขียนคีย์ high/ultra จากหน้า `untested` (พร้อมคำเตือน) |

### ค่าที่เขียนลง `settings.ini` ของเกม (โหมด `ps5-fidelity`, ดีฟอลต์)

`texture_detail=full`, `upscaler_sharpening=0.2`, `crowd_density=50%`, `traffic_density=50%`

- ทั้ง 4 คีย์อยู่ในหน้า `picture` (tested) ของ `LnwZaTH.settings-catalog.txt` — `texture_detail=full` และ `upscaler_sharpening=0.2` ฝั่ง GPU/ภาพล้วน (ไม่เพิ่ม draw calls), `crowd_density=50%`/`traffic_density=50%` ลดภาระ CPU
- ไม่มีคีย์ `untested` ใด ๆ ถูกเขียนโดยดีฟอลต์ (ก่อนหน้านี้เขียน 27 คีย์ untested + texture streaming = high → ต้นเหตุหลักของบล็อกเทา/ดำ)
- stream budget ไม่ถูกส่ง `--stream-budget` (preset balanced ใช้ค่าเริ่มต้น; เกมจึงใช้ pool 6236 MB ตามที่เกมตั้งไว้ ไม่ถูกบีบเหลือ 3000 MB)
- ดู mapping แบบ machine-readable: `docs\perf\ps5_fidelity_mapping.json`

### ตัวเลือกเสี่ยง: `ps5_fidelity_untested=on`

ถ้าต้องการลองคีย์ high/ultra ของหน้า `untested` (texture streaming/distance high, shadow soft ultra, volumetrics ultra, RT shadows high, vehicle_hd 4, ...) ให้เปิด `ps5_fidelity_untested=on` (ช่องใน Pro Mode หรือแก้ ini) — ระบบจะเขียนคีย์ชุด `$Ps5UntestedSettings` เพิ่ม (27 คีย์) และ budget model จะบวก VRAM/RAM/CPU พร้อมคำเตือน
**คำเตือนจากผลทดสอบจริง:** คีย์เหล่านี้ไม่ผ่านการทดสอบอิสระ + เคยทำให้เกิดบล็อกเทา/ดำเต็มจอและ FPS 14–22 บน RTX 4070 12 GB / i5-9400F — **ไม่แนะนำ**; เมื่อปิดกลับเป็น `off` คีย์ที่เคยเขียนจะถูกคืนเป็นค่าเดิมของเกมผ่าน `mode.*` tracking

## เหตุการณ์ทดสอบจริง (27–28 ธ.ค. 2026) — สาเหตุที่พิสูจน์ได้

ผู้ใช้ทดสอบพรีเซ็ตเดิมในเกมจริง: FPS overlay ~14 fps / 70.9 ms, GPU 64%, VRAM 8.1–11.0 GB, ภาพเป็นบล็อกเทา/ดำเต็มจอ
หลักฐานจาก `logs\perf\20261228_000329_rtx4070-12-quality\`:

- `launch.json`: `preset=rtx4070-12-quality`, `upscaler_mode=native`, `stream_budget=3000`, `frame_rate=30`, `perf_mode_used=ps5-fidelity`
- `console.log` บรรทัด 91: `streamed memory: the title's pool budget lowered from 6236 MB to 3000 MB (--stream-budget), its category budgets ... to 892.4, 118.3, ... MB` (pool ถูกบีบเหลือ 48% ของที่เกมตั้ง)
- `console.log` บรรทัด 349: `24531 refusals of 2787.6 MB ... (in use 3000.0 MB of a 3000.0 MB budget, asked for at launch); while refused, the title may show lower-detail or missing streamed models and textures`
- `console.log` บรรทัด 401: `9095726 refusals of 2235426.4 MB ... in the last 60 s (in use 2998.6 MB of a 3000.0 MB budget)` — ระบบขอ stream พื้นผิว/model ไม่สำเร็จกว่า 9 ล้านครั้งใน 60 วินาที
- `console.log` บรรทัด 429: `15.3 fps, 65.5 ms/frame ... 3868 draws/frame ... the card about 74% busy`; sessionwatch นาทีที่ 4: `11.3 fps` (แย่สุดนาที 3 `14.2 fps`)
- `summary.json`: avg 22.4 fps, 1% low 5.2 fps, p95 87.5 ms, p99 142.8 ms, stutters 176.3/min, GPU busy เฉลี่ย 28%, shader compile 53 s, draws เฉลี่ย 1424 / peak 6575, VRAM peak 8718 MB
- `logs\perf-guard.json`: เซสชันจบด้วย exit_code 1 หลัง 262 s (crash guard consecutive=1)

**สรุปสาเหตุ** = 3 ปัจจัยซ้อนกัน:
1. **Stream budget 3000 MB (preset rtx4070-12-quality)** บีบ pool ของเกมจาก 6236 → 3000 MB ทำให้ request พื้นผิวถูกปฏิเสธสะสมเป็นล้านครั้ง → บล็อกเทา/ดำ (missing/lower-detail streamed textures)
2. **คีย์ untested ระดับ high/ultra** (texture streaming high + texture distance 1.5/2.0, ultra shadows/volumetrics, RT shadows high, vehicle_hd 4) เพิ่มความต้องการ stream/GPU เกิน pool ที่บีบไว้
3. **DLAA/native (scale 100%) + CPU 6 เธรด** ทำให้ฉากหนัก GPU 74% busy แต่ได้แค่ ~15 fps (CPU/draw-bound + GPU หนัก) และเกิด stutter 176 ครั้ง/นาที

## การแก้/ถอยค่าผู้ใช้ (ทำแล้ว)

- สำรองสภาพพังไว้ที่ `D:\LnwZaTH\backups\ps5-fidelity-incident-20261228-000853\` (`LnwZaTH.ini.broken`, `settings/settings.ini.broken`, `logs/launch.json`, `logs/summary.json` ฯลฯ)
- คืน `D:\LnwZaTH\LnwZaTH.ini` จาก backup ก่อนใช้ ps5 (`experience=quality`, `preset=rtx4070-12-quality`, `max_fps=60`, `frame_generation=auto`, `perf_mode=balanced`, ...)
- คืน `D:\LnwZaTH\data\7952987A\settings.ini` จาก backup `lnwzath-backups\settings-20261228_000330_110.ini` (upscaler_mode=quality, texture_detail=default, crowd 65%, traffic 75%)
- **ยังไม่ได้ทดสอบพรีเซ็ตใหม่อีกครั้งในเกม** (ไม่ได้รันเกมในงานนี้) — ต้องทดสอบเองตามหัวข้อถัดไป

## วิธีใช้ / ทดสอบซ้ำ

1. เปิด launcher → แท็บ **ประสิทธิภาพ** → การ์ดประมาณการ (VRAM/RAM/CPU) อยู่บนสุด → เลือกการ์ด **"ภาพสวยระดับ PS5 · DLSS FG 2x"** (ชื่อเดิมแต่ตอนนี้ปลดล็อก FPS + Frame Gen 2x + Reflex Boost) → ตรวจว่าบรรทัด "ประเมินจาก" แสดง `ps5-fidelity: DLSS 4.5 Quality (preset K, sharpening 0.2), FPS unlocked (unlimited), Frame Gen 2x + Reflex Boost, tested picture keys only` และ **ไม่มี** `ps5 untested keys ON`
2. กดเล่น — ตรวจ `logs\perf\<session>\launch.json`: ต้องเห็น `preset=rtx4070-12-balanced` (หรือ `amd16-quality`), `console=series-s`, `stream_budget=""`, `upscaler_mode=quality`, `dlss_preset=K`, `max_fps=unlimited`, `frame_rate=240`, `frame_generation=2x`, `frame_generator=dlss`, `mfg_unlocker=off` (auto ไม่ต้องใช้ MFG Unlocker กับ 2x), `perf_mode_used=ps5-fidelity`, `settings_written` มี 4 คีย์ (`texture_detail`, `upscaler_sharpening`, `crowd_density`, `traffic_density`) และ `console.log` ต้องมี `preset K`, `DLSS frame generation: on, 1 generated ... (2x)`, `reflex=boost`, ไม่มี `LARP_FRAME_RATE` และ **ไม่มี** บรรทัด `pool budget lowered`
3. ดู `console.log` ว่ามี `refusals` ไหม; ถ้ามีน้อย/เป็น 0 และภาพครบ ไม่มีบล็อก แปลว่าผ่าน; `perf.csv` คอลัมน์ `fg_x` ต้องเป็น 3 (หรือ 2/4 ตามที่เลือก) และ `shown_fps > fps`
4. เปลี่ยนโหมด Frame Gen ได้ใน Pro Mode (`frame_generation`: off / 2x / 3x / 4x / 5x / 6x) หรือ Advanced → Frame generation; เปลี่ยนเพดาน FPS ที่ปุ่ม 30/60/90/120/144/∞ หน้าแรก (`max_fps=unlimited` = title `frame_rate=240`, ไม่มี cap)
5. Rollback: เลือกการ์ด "สมดุล/สวยสุด/ลื่นที่สุด" (คืน `fps_cap=0`, `frame_pacing_owner=auto`, `frame_generation=auto`, `perf_mode` เดิม + คีย์ `mode.*` คืนเป็นค่าเดิมของเกม), หรือ `LnwZaTH.cmd -NoGui -PerfRollback`, หรือสำรอง `data\<title>\settings.ini` ที่ launcher สร้างไว้

## ทำได้จริงตอนนี้ vs ยังไม่ยืนยัน

- **ทำได้จริงและมีผลทันทีเมื่อกดเล่น**: โปรไฟล์ Series S (DLSS Quality + DLSS 4.5 model preset K), resolution, **FPS ไม่จำกัด** (`frame_rate=240`, ไม่มี `LARP_FRAME_RATE` cap), **DLSS Frame Gen 2x** (`fg_engine=dlss`; 3x–6x เลือกเองได้ผ่าน MFG Unlocker/Pro Mode/F10), **Reflex Boost**, tearing allowed, CPU assist worker env, `texture_detail=full`, `upscaler_sharpening=0.2`, `crowd_density=50%`, `traffic_density=50%` (คีย์หน้า picture ที่ tested)
- **อัปเดต 28 ธ.ค. 2026 รอบ 2 (FG 3x + FPS ไม่จำกัด + Reflex Boost)**: ยังไม่ได้วัดในเกมรอบใหม่เพราะเกมผู้ใช้รันอยู่ (PID 18968) ตลอดเวลาที่แก้ — ตรวจแล้วด้วย `-DryRun`: `frame_rate=240`, `frame_generation=3x`, `LARP_MFG_UNLOCKER=1`, `LARP_REFLEX=boost`, ไม่มี `LARP_FRAME_RATE`; ข้อมูลจากเซสชันที่ผู้ใช้เปิด FG 2x เอง (`20261228_230238`): cap 30 ทำให้ real 15.0 / shown 30.0 (66.67 ms) ส่วน FG off ได้ ~19.3 fps — ดู `docs/PERF_RESULTS.md` ข้อ 15
- **ยืนยันแล้วบางส่วน**: รันจริง 28 ธ.ค. 2026 (22:52–22:57, 318 วิ, session `20261228_225226_rtx4070-12-balanced`): `console.log` แสดง `preset K`, `upscaler_sharpening=0.2`, ไม่มี refusal/pool lowered/device removed; window ในโลก 150 วิ: real fps avg 20.06 (min 12.8 / max 30.0), frame avg 50.85 ms (p95 64.0), GPU busy 77.8%, VRAM 6.48 GB / 11.24 GB, CPU ทุกคอร์ 88–89% (ยัง CPU-bound), hitches 0, stutters 7 — เทียบ baseline ก่อนหน้า (clean, 75 วิ) 17.72 fps / 57.08 ms / VRAM 8.44 GB → เร็วขึ้น ~13% และ VRAM ลด ~2 GB; **ยังไม่ถึง 30 FPS คงที่**
- **ยังไม่ยืนยันด้วยตา**: คุณภาพภาพ/artefact ของ DLSS preset K + sharpening 0.2 ต้องดูด้วยตาเอง (ไม่มี screenshot ในงานนี้); ไม่มี artifact/จอฟ้าใน log; มี crash ตอนเริ่มเกม 1 ครั้งระหว่างทดสอบ (write to 0x0 ใน engine pipeline compile หลัง force-stop รอบก่อน) แล้วรันใหม่ผ่าน 318 วิ — ไม่ reproduce
- **ไม่ต้องใช้ overlay/data.rpf** ไม่แตะไฟล์เกม; overlay manifest ใน mapping เป็น template `enabled_by_default=false`
- **งบประมาณ (budget model)**: พรีเซ็ตนี้คำนวณที่ scale quality 67% (ไม่ใช่ 100%), ลด VRAM/RAM/CPU ตามคีย์ tested (texture full, sharpening 0.2, crowd 50%, traffic 50%) และไม่บวก DLAA/native; ถ้าเปิด `ps5_fidelity_untested=on` จะบวก VRAM +500 MB, RAM +100 MB, CPU +2 พร้อมคำเตือนใน factors/deltas

## DLSS 3 / 4 / 4.5 / 5 บนเครื่องนี้ (ตรวจ 28 ธ.ค. 2026)

- **Runtime ที่ติดตั้ง (`D:\LnwZaTH\bin\dlss`)**: `nvngx_dlss.dll` 310.9.16, `nvngx_dlssg.dll` 310.9.16, Streamline `sl.*.dll` 2.14.16 — เป็นชุด DLSS 4.5 release 23 พ.ย. 2026 และเป็นเวอร์ชันล่าสุด ณ ตอนตรวจ (ไม่ต้องสลับ DLL; มี backup `backups\pre-dlss45-upgrade-*` ของ ini/settings แล้ว)
- **DLSS 4.5 Super Resolution (ใช้ได้จริง)**: เอนจิลรองรับ `LARP_DLSS_PRESET` (A–O; ค่าเริ่มต้น M) — ตั้ง `K` สำหรับ Quality ตาม NVIDIA Recommended (M = Performance, L = Ultra Performance) และใช้ `nvngx_dlss.dll` 310.9.16 ที่มี 2nd-gen transformer; `console.log` ยืนยัน `preset K`
- **DLSS 3/4 Frame Generation (ใช้ได้จริง)**: `nvngx_dlssg.dll` 310.9.16 + เอนจิลสร้างเฟรม 2x ผ่าน NGX; RTX 40 เปิด 3x–6x ได้ผ่าน MFG Unlocker ที่ฝังในเอนจิล (`LARP_MFG_UNLOCKER` / F10) — พรีเซ็ตนี้ตั้ง `frame_generation=3x`, `fg_engine=dlss`, `mfg_unlocker=auto`; **ข้อจำกัด**: CPU i5-9400F คอขวด real FPS ~17-20 เท่าเดิม, FG 3x/4x เพิ่มความลื่นของภาพที่แสดงแต่ไม่ลด input latency (base latency มาจาก real frame ~50-60 ms + คิว FG) — ใช้ `2x`/`off` ถ้าต้องการ latency ต่ำสุด
- **DLSS 5 (ยังใช้ไม่ได้บนเครื่องนี้)**: DLSS 5 Neural Rendering เปิดตัวบน RTX 50 เท่านั้น (as of 28 ธ.ค. 2026); NVIDIA ประกาศว่าจะรองรับ RTX 40 ภายหลังแต่ยังไม่มีวันเปิดตัว และเอนจิล larp ยังไม่มีตัวโหลด `nvngx_dlssnr.dll`/DLSS 5 เลย — **ห้ามอ้างว่าใช้ DLSS 5 ได้**
- **อื่น ๆ**: ไม่มี Ray Reconstruction (`nvngx_dlssd.dll`) ในเอนจิล; FSR และ DittoSR ไม่มี runtime ใน `bin\fsr`/`bin\dittosr`; ไม่มี XeSS
- **F10 ที่ค้างจากรอบก่อน**: เคลียร์ใน `data\7952987A\settings.ini` แล้ว (สำรอง `backups\pre-dlss45-upgrade-20261228_224518\`): `upscaler_mode`, `frame_generation`, `directional_shadow_quality`, `volumetrics_quality`, `water_quality`, `graphics_quality_preset`, `desired_fps` และคีย์ `[untested]` อื่น ๆ กลับเป็น `default`; หลังรันจริง launcher เขียนเฉพาะ `upscaler_sharpening=0.2` + คีย์ ps5-fidelity (และ `mode.*` 4 คีย์)
- **หมายเหตุ F10**: เมนู F10 ยังเปลี่ยนค่า live ได้ (บางค่าทันที, บางค่า frame reset, บางค่าต้อง restart) และเขียน `settings.ini` ทับเอง; อย่าแก้ `settings.ini` จากภายนอกตอนเกมรัน (ไม่มี file watcher)

## อัปเดต 29 ธ.ค. 2026 (FG 2x default + ผลวัดจริง + F10 ไม่ต้องปิดเกม)

- **ค่าเริ่มต้นใหม่**: `max_fps=unlimited` (title `frame_rate=240`, ไม่มี `LARP_FRAME_RATE`), `frame_generation=2x` (`fg_engine=dlss`), `reflex=boost`, `fps_cap=0`, `frame_pacing_owner=auto`, `no_tearing=0`, `dlss_preset=K`, `upscaler_sharpening=0.2`, tested keys 4 ตัว, untested off — 3x–6x ยังเลือกได้ใน Pro Mode/F10 และมีคำเตือน latency
- **แก้บั๊กซ่อน**: `Get-AssistPlan` เดิมแปลง `unlimited + 2x` เป็น `เพดานจริง 30 + FG 2x = 60` (CPU assist on) ตอนนี้ return `$null` เมื่อ `max_fps=unlimited` → plan คงเป็น 240/2x
- **ผลวัดในเกมจริง (clean settings, หน้าจอ gameplay เดียวกัน, ห้ามเปิด/ปิดเกมซ้ำในรอบนี้ — ข้อมูลจากรอบวัดก่อนหน้าใน `logs\perf\`)**:
  - FG off (`20261229_220816`): real/shown 20.23 fps, avg 49.9 ms (p95 60.3), GPU 78.7%, VRAM 6.5 GB, draws 5725
  - FG 2x default (`20261229_215313`): real 15.17 / shown 29.83 fps, avg 66.2 ms (median 66.67, p95 66.8), GPU 79.4%, VRAM 7.0 GB, draws 4015
  - FG 3x (`20261229_214425`): real 15.0 / shown 30.0 fps, avg 66.7 ms, GPU 78%
  - ทดสอบซ้ำแล้วยังเป็น 15/30 เหมือนเดิมเมื่อ: ปิด `LARP_EVEN_PACING` + `LARP_PRECISE_PACING` + `LARP_PRESENT_QUEUE` (`20261229_221105`: 15.12/29.69), ใช้ DLSS preset M, ปิด sharpening, ใช้ DLSS Balanced, ใช้เกม settings ชุดเก่า, ปิด Reflex, ปิด MFG — **ไม่ใช่ cap 30 หรือ env pacing**
  - สาเหตุที่ยืนยันจาก log/host: `frame interval requested 16.667 ms selected 4.1667 ms` (240 Hz clock, ไม่มี cap 30), `frame generation shown`/overlay แสดง 30 pictures/s, host log `15.0 fps, 66.5 ms/frame ... the card about 84% busy` เทียบ FG off `20.2 fps, 49.9 ms ... 78.7% busy` — FG เพิ่ม GPU work ~15 ms ต่อ title frame ผลัก frame time จาก ~50 ms ไปตกที่ cadence 66.67 ms (4×16.67 ms) ทำให้ real เหลือ 15 และ pacer แสดง 2 pictures/frame = 30
- **F10 แบบไม่ต้องปิดเกม** (ดู `crates/larp-game/src/settings.rs`: `when` ของแต่ละคีย์):
  - `When::Now` (มีผลทันที): Frame-rate cap (`frame_rate`), Frame generation (`frame_generation`), Frame generator (`frame_generator`), NVIDIA Reflex (`reflex`), Upscaler sharpening (`upscaler_sharpening`)
  - `When::Reset` (มีผลตอน title frame reset โดยไม่ปิดเกม): Upscaler, Upscaler mode
  - `When::Start` / env อ่านตอนเริ่มเท่านั้น: `LARP_DLSS_PRESET=K`, `LARP_FG_BACKEND=ngx`, `LARP_EVEN_PACING`, `LARP_PRECISE_PACING`, `LARP_PRESENT_QUEUE`, `LARP_REFLEX` (ถ้า launcher ส่ง env นี้ F10 แถว Reflex จะถูกตรึงพร้อมข้อความ `fixed by the environment`) — `mfg_unlocker` เป็น Start-only ใน F10
  - ในเซสชันที่รันอยู่: เปิด F10 → หน้า Picture → ตั้ง `Frame-rate cap = 240` (ถ้าไม่ใช่), `Frame generation = 2x`, `Frame generator = DLSS`, `Reflex = Boost` (ถ้าถูกตรึงจะเห็นค่าจาก env), `Upscaler = DLSS`, `Upscaler mode = Quality`, `Upscaler sharpening = 0.2` — หลีกเลี่ยงหน้า Untested (ultra shadows/GI/texture quality/upscaler ultra quality) เพราะทำให้ VRAM พุ่ง 14 GB และ GPU 100% (หลักฐาน 28 ธ.ค. `20261228_233501`)
- **Hot-reload `settings.ini` (ข้อเสนอ ยังไม่แก้เอนจิล)**: เอนจิลโหลด `larp_hle::settings::load` ครั้งเดียวใน `apps/larp/src/run.rs` (~บรรทัด 196) ไม่มี watcher. ทำได้โดยเพิ่ม poll mtime 1 วิ ใน main loop/thread แยก แล้วเรียก logic เดียวกับ `menu::change`/`when` (`crates/larp-hle/src/settings/menu.rs`, `crates/larp-hle/src/settings.rs`): คีย์ `When::Now` ส่งเข้า apply ทันที (`frame_rate` → `frame.rs::setting_rate`, `reflex` → `reflex.rs::set`, `frame_generation`/`generator` → `dlssfg::switch`), `When::Reset` รอ title frame reset, `When::Start`/env-fixed ข้าม; ต้อง whitelist เฉพาะคีย์ของ launcher + debounce + กัน title เขียนกลับทับ และไม่แตะ `settings.ini` ตอนเกมรันRisk: ชนกับการเขียน settings.ini ของ F10/ตัวเกม; ควรทำหลังมี unit test/integration และไม่ rebuild engine ระหว่างที่ผู้ใช้เล่นอยู่

