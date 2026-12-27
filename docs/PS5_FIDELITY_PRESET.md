# พรีเซ็ต "ภาพสวยระดับ PS5 · 30 FPS" (experience id `ps5_fidelity30`)

เพิ่มเมื่อ 27 ธ.ค. 2026 — การ์ดที่ 4 ในแท็บ **ประสิทธิภาพ** ต่อจาก ลื่นที่สุด / สมดุล / สวยที่สุด
**ออกแบบใหม่แบบปลอดภัย 28 ธ.ค. 2026** หลังทดสอบในเกมจริงแล้วเจอพื้นผิวโหลดไม่ทัน (บล็อกเทา/ดำ) และ FPS ตกหนัก — ดูสาเหตุที่พิสูจน์ได้ในหัวข้อ "เหตุการณ์ทดสอบจริง" ด้านล่าง

## ค่าเริ่มต้นที่พรีเซ็ตนี้ตั้ง (ดีไซน์ใหม่)

| กลุ่ม | คีย์ | ค่า | ผลจริง |
|---|---|---|---|
| โปรไฟล์เกม | `preset` | `rtx4070-12-balanced` (NVIDIA) / `amd16-quality` (AMD) / `lowvram-8gb` (VRAM < 11 GB) / `lowend` (เครื่องอ่อน) | **Series S profile + DLSS/FSR Quality + stream budget = ค่าเริ่มต้นของเกม (ไม่ลด pool)** |
| ความละเอียด | `resolution` | หน้าจอเดิม (1080p บนจอนี้; สูงสุด 1440p) | ความละเอียด output ของเกม |
| Upscaler | `upscaler` / `upscaler_mode` | DLSS (FSR ถ้าไม่มี DLL) โหมด **Quality** เสมอ — ไม่ไต่เป็น DLAA/native และไม่ใช้ `native` | เหลือ GPU headroom สำหรับฉากหนักและกันกระตุก |
| เฟรมเรต | `max_fps`, `frame_generation`, `fps_cap`, `frame_pacing_owner` | 30, `off`, 30, `cap` | ล็อก 30 FPS ไม่มี frame gen; launcher ส่งแค่ `LARP_FRAME_RATE=30` |
| Pacing เดียว | `reflex`, `no_tearing`, `antilag2`, `even_pacing` | `off`, `0`, `0`, `1` | ไม่ซ้อน Reflex/VSync กับ launcher cap |
| CPU | `cpu_assist` | `on` | ใช้ worker env ของ CPU assist (play workers/dstorage) + even pacing แต่ **ไม่เขียนทับค่าภาพ** ด้วยโหมด `cpu-assist` |
| โหมดภาพ | `perf_mode` | `ps5-fidelity` | เขียนเฉพาะ **คีย์ที่ tested** จากหน้า `picture` ลง `data\<title id>\settings.ini` (ตารางด้านล่าง) |
| คีย์ untested | `ps5_fidelity_untested` | `off` (ค่าเริ่มต้น) | ถ้า `on` เท่านั้นจึงเขียนคีย์ high/ultra จากหน้า `untested` (พร้อมคำเตือน) |

### ค่าที่เขียนลง `settings.ini` ของเกม (โหมด `ps5-fidelity`, ดีฟอลต์)

`texture_detail=full`, `crowd_density=50%`, `traffic_density=50%`

- ทั้ง 3 คีย์อยู่ในหน้า `picture` (tested) ของ `LnwZaTH.settings-catalog.txt` และมีผลทั้งภาพ (texture เต็ม) และ CPU (คน/รถน้อยลงจาก 85/85 เดิม)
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

1. เปิด launcher → แท็บ **ประสิทธิภาพ** → การ์ดประมาณการ (VRAM/RAM/CPU) อยู่บนสุด → เลือกการ์ด **"ภาพสวยระดับ PS5 · 30 FPS"** (สีทอง) → ตรวจว่าบรรทัด "ประเมินจาก" แสดง `ps5-fidelity: DLSS/FSR Quality, 30 FPS cap, tested picture keys only` และ **ไม่มี** `ps5 untested keys ON`
2. กดเล่น — ตรวจ `logs\perf\<session>\launch.json`: ต้องเห็น `preset=rtx4070-12-balanced` (หรือ `amd16-quality`), `console=series-s`, `stream_budget=""` (ไม่มี `--stream-budget 3000`), `upscaler_mode=quality`, `frame_rate=30`, `frame_generation=off`, `perf_mode_used=ps5-fidelity`, `settings_written` มีเพียง 3 คีย์ (`texture_detail`, `crowd_density`, `traffic_density`) และ `console.log` ต้อง **ไม่มี** บรรทัด `pool budget lowered`
3. ดู `console.log` ว่ามี `refusals` ไหม; ถ้ามีน้อย/เป็น 0 และภาพครบ ไม่มีบล็อก แปลว่าผ่าน
4. ถ้าอยากลองคีย์ untested: Pro Mode → เปิด `ps5_fidelity_untested=on` (มีคำเตือน) — ถ้าเจอบล็อกเทา/ดำหรือ FPS ตก ให้ปิดกลับ `off` (ค่า mode.* จะถูกคืน)
5. Rollback: เลือกการ์ด "สมดุล/สวยสุด/ลื่นที่สุด" (คืน `fps_cap=0`, `frame_pacing_owner=auto`, `frame_generation=auto`, `perf_mode` เดิม + คีย์ `mode.*` คืนเป็นค่าเดิมของเกม), หรือ `LnwZaTH.cmd -NoGui -PerfRollback`, หรือสำรอง `data\<title>\settings.ini` ที่ launcher สร้างไว้

## ทำได้จริงตอนนี้ vs ยังไม่ยืนยัน

- **ทำได้จริงและมีผลทันทีเมื่อกดเล่น**: โปรไฟล์ Series S (DLSS/FSR Quality), resolution, frame cap 30, ปิด frame generation, frame pacing owner = cap (`LARP_FRAME_RATE=30`), ปิด Reflex/VSync ซ้อน, CPU assist worker env, `texture_detail=full`, `crowd_density=50%`, `traffic_density=50%` (คีย์หน้า picture ที่ tested)
- **ยังไม่ยืนยันด้วยตาในเกม**: ภาพรวมของพรีเซ็ตใหม่ (คาดว่าปลอดภัยกว่าเดิมเพราะไม่บีบ stream pool และไม่เขียนคีย์ untested แต่ยังไม่ได้ทดสอบรอบใหม่) — ห้ามกล่าวอ้างว่าภาพสวยเท่า PS5 จนกว่าจะทดสอบจริง
- **ไม่ต้องใช้ overlay/data.rpf** ไม่แตะไฟล์เกม; overlay manifest ใน mapping เป็น template `enabled_by_default=false`
- **งบประมาณ (budget model)**: พรีเซ็ตนี้คำนวณที่ scale quality 67% (ไม่ใช่ 100%), ลด VRAM/RAM/CPU ตามคีย์ tested (texture full, crowd 50%, traffic 50%) และไม่บวก DLAA/native; ถ้าเปิด `ps5_fidelity_untested=on` จะบวก VRAM +500 MB, RAM +100 MB, CPU +2 พร้อมคำเตือนใน factors/deltas
