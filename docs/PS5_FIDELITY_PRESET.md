# พรีเซ็ต "ภาพสวยระดับ PS5 · 30 FPS" (experience id `ps5_fidelity30`)

เพิ่มเมื่อ 27 ธ.ค. 2026 — เป็นการ์ดที่ 4 ในแท็บ **ประสิทธิภาพ** ต่อจาก ประหยัดสุด / สมดุล / สวยสุด

## ค่าเริ่มต้นที่พรีเซ็ตนี้ตั้ง

| กลุ่ม | คีย์ | ค่า | ผลจริง |
|---|---|---|---|
| โปรไฟล์เกม | `preset` | `rtx4070-12-quality` (NVIDIA) / `amd16-quality` (AMD) / `lowvram-8gb` (VRAM < 11 GB) / `lowend` (เครื่องอ่อน) | Series X profile + DLSS/FSR + stream budget 3000 MB |
| ความละเอียด | `resolution` | หน้าจอเดิม (1080p บนจอนี้; สูงสุด 1440p; 4K เฉพาะจอ 4K + VRAM ≥ 16 GB) | ความละเอียด output ของเกม |
| Upscaler | `upscaler` / `upscaler_mode` | DLSS เมื่อมี `bin\dlss\nvngx_dlss.dll` ไม่งั้น FSR / **native (DLAA)** เมื่อ RAM ≥ 32 GB + VRAM ≥ 12 GB + Series X; `ultra quality` ที่ RAM ≥ 24 GB + VRAM ≥ 10 GB; `quality` ต่ำกว่านั้น | คมสุดเท่าที่เครื่องรับไหว |
| เฟรมเรต | `max_fps`, `frame_generation`, `fps_cap`, `frame_pacing_owner` | 30, `off`, 30, `cap` | ล็อก 30 FPS ไม่มี frame gen; launcher ตั้ง `LARP_FRAME_RATE=30` เฉพาะ launch นั้น |
| Pacing เดียว | `reflex`, `no_tearing`, `antilag2`, `even_pacing` | `off`, `0`, `0`, `1` | ไม่ซ้อน Reflex/VSync กับ launcher cap |
| CPU | `cpu_assist` | `on` | ใช้ worker env ของ CPU assist (play workers/dstorage) + even pacing แต่ **ไม่เขียนทับค่าภาพ** ด้วยโหมด `cpu-assist` |
| โหมดภาพ | `perf_mode` | `ps5-fidelity` | เขียนค่าภาพสูง/ultra ลง `data\<title id>\settings.ini` (ตารางด้านล่าง) |
| โหมด CPU เบา | คีย์ `crowd_density`, `traffic_density`, `vehicle_hd_count` | 85%, 85%, 4 | ลดภาระ simulation ของ i5-9400F เล็กน้อยโดยไม่ลดรายละเอียดภาพฝั่ง GPU |

### ค่าที่เขียนลง `settings.ini` ของเกม (โหมด `ps5-fidelity`)

`texture_detail=full`, `texture_streaming_quality=high`, `texture_distance_all=1.5`, `texture_distance_buildings=1.5`, `texture_distance_objects=1.5`, `texture_distance_hd_models=1.5`, `texture_distance_distant=2`, `directional_shadow_quality=high`, `shadow_soft_shadows=ultra`, `shadow_long_shadows=on`, `shadow_grass_shadows=high`, `shadow_alpha_shadow_quality=high`, `local_shadow_quality=high`, `volumetrics_quality=ultra`, `volumetrics_lighting_quality=ultra`, `global_illumination_quality=high`, `reflection_quality=high`, `mirror_quality=high`, `water_quality=high`, `water_lighting_quality=high`, `particle_quality=high`, `decal_quality=high`, `tree_quality=high`, `grass_lod=1`, `object_detail_distance=1`, `rt_directional_shadows=high`, `rt_local_shadows=high`, `crowd_density=85%`, `traffic_density=85%`, `vehicle_hd_count=4`

ทุกคีย์/value อยู่ใน `LnwZaTH.settings-catalog.txt` (ตัวเลือกถูกต้องตาม catalog) และเขียนผ่านกลไกเดิมของ launcher (`Get-ModeWrites` → `Update-GameSettings`) ไฟล์ `docs\perf\ps5_fidelity_mapping.json` เก็บ mapping นี้แบบ machine-readable

## ทำได้จริงตอนนี้ vs ยังไม่ยืนยัน

- **ทำได้จริงและมีผลทันทีเมื่อกดเล่น**: โปรไฟล์ Series X, ความละเอียด output, upscaler/mode (DLSS/FSR native หรือ quality), frame cap 30, ปิด frame generation, frame pacing owner = cap (ตั้ง `LARP_FRAME_RATE=30`), ปิด Reflex/VSync ซ้อน, CPU assist worker env — ทั้งหมดเป็นคีย์ที่ launcher/เอนจินใช้อยู่เดิม
- **เขียนลง settings.ini ของเกมแล้ว แต่ยังไม่ยืนยันผลภาพด้วยตา**: คีย์กลุ่ม "untested" ของเอนจิน (เช่น `texture_streaming_quality`, `volumetrics_quality`, `shadow_soft_shadows`, `rt_directional_shadows`, `rt_local_shadows`, `water_quality`, ...) — เอนจินระบุว่า "ชื่ออ่านค่าได้ (field mapping ใน `engine/crates/larp-game/src/settings.rs`) แต่ผลภาพยังไม่ผ่านการทดสอบอิสระ" จึง **ไม่กล่าวอ้างว่าภาพเปลี่ยนแน่นอน** ต้องทดสอบในเกม/เทียบภาพเอง (ดูข้อ "ทดสอบ")
- **ไม่ต้องใช้ overlay/data.rpf**: ไม่มีการแตะไฟล์เกม/`data.rpf`; overlay manifest ใน mapping เป็น template ที่ `enabled_by_default=false` เท่านั้น
- **ข้อควรระวัง**: เอนจิน docs แนะนำ Series S สำหรับการ์ด 12 GB (มี 2 รายงานว่าใช้ Series X บน RTX 4070 ได้) — พรีเซ็ตนี้เลือก Series X ตามคำขอ "ภาพสวยระดับ PS5" พร้อม DLAA/Quality; ถ้า VRAM ตึง/กระตุก ให้ลด `resolution` หรือเปลี่ยนการ์ดเป็น "สมดุล/สวยสุด" (Series S) หรือลด `upscaler_mode` ใน Advanced

## วิธีใช้

1. เปิด launcher → แท็บ **ประสิทธิภาพ** → ด้านบนสุดคือ **การ์ดประมาณการ (VRAM/RAM/CPU)** ของค่าที่ตั้งอยู่ → เลือกการ์ด **"ภาพสวยระดับ PS5 · 30 FPS"** (สีทอง) → ตัวเลข/แถบ/สถานะ/บรรทัด "ประเมินจาก" และ "ผลต่างจากค่าฐาน" จะคำนวณใหม่ทันที (ไม่ต้องกดเล่น) และมีแถว **What-if** ให้ลองเปลี่ยน resolution / scale / fps / cpu_assist ดูผลก่อนโดยไม่บันทึก
2. กดเล่นได้ทันที (ไม่ต้อง restart launcher) — ครั้งแรก `Update-GameSettings` จะสำรอง `settings.ini` เกมก่อนเขียน
3. ตรวจใน `logs\perf\<session>\launch.json`: `preset`, `frame_rate=30`, `frame_generation=off`, `upscaler_mode=native`, `perf_mode_used=ps5-fidelity`, `stream_budget=3000`
4. กลับไปโหมดเดิม: เลือกการ์ด "สมดุล/สวยสุด/ลื่นที่สุด" — `Set-Experience` จะคืน `fps_cap=0`, `frame_pacing_owner=auto`, `frame_generation=auto`, `perf_mode` เดิม และคีย์ `mode.*` ของ `ps5-fidelity` จะถูกคืนเป็นค่าเดิมของเกม (เฉพาะคีย์ที่ยังไม่ได้แก้ใน F10)

## ทดสอบด้วยตา (manual — ยังไม่ได้ทำ)

- เปิดเกมด้วยพรีเซ็ตนี้ในฉากกลางเมือง/ขับรถ/ฉากคนเยอะ อย่างละ 2-3 นาที
- ตรวจ FPS overlay (F9) ว่า ~30 FPS นิ่ง, GPU/CPU/VRAM ไม่เกินเพดาน (ดูจากแท็บประสิทธิภาพของ launcher และ log)
- เทียบภาพกับ "สมดุล" และ "สวยสุด" (screenshot เดียวกัน) — ถ้าคีย์ untested ไม่เปลี่ยนภาพ ให้รายงานตรง ๆ และพิจารณาตัดออกจาก `$ModeSettings['ps5-fidelity']`
- Rollback: เลือกการ์ดอื่น (คืนค่า `mode.*` อัตโนมัติ), หรือ `LnwZaTH.cmd -NoGui -PerfRollback`, หรือสำรอง `data\<title>\settings.ini` ที่ launcher สร้างไว้
