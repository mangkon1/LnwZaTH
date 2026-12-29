# แผนปรับปรุงประสิทธิภาพและประสบการณ์ผู้เล่น LnwZaTH

> เอกสารแผนแม่บทฉบับรวมสมบูรณ์ สำหรับออกแบบ พัฒนา ทดสอบ และส่งมอบการปรับปรุงประสิทธิภาพของ LnwZaTH บน Windows โดยเน้นการวัดผลจริง ความปลอดภัยในการแก้ไขค่า และประสบการณ์ผู้ใช้สองระดับ

| รายการ | รายละเอียด |
|---|---|
| ฉบับ | 1.0 |
| วันที่ | 27 ธันวาคม 2026 |
| โปรเจกต์ | LnwZaTH launcher (PowerShell/WPF), แพ็กภาษาและแพ็กเสริมใน repo แยก |
| แพลตฟอร์ม | Windows 64-bit, Launcher `D:\LnwZaTH`, repo แยก `D:\LnwZaTHSUB` |
| เอกสารคู่กัน | `AI_TEAM_PROMPT.md` |
| แนวคิดอ้างอิง | `recompdev/tequila` (D3D12 runtime/launcher, GPL-3.0-or-later) ใช้เฉพาะแนวคิดและค่าตั้ง ไม่คัดลอกโค้ด |

## สารบัญ

1. [เป้าหมาย ขอบเขต และตัวชี้วัด](#sec-1)
2. [ข้อกำหนดด้านประสบการณ์ผู้ใช้และความปลอดภัย](#sec-2)
3. [Phase 0: Baseline และ Instrumentation](#sec-3)
4. [Phase 1: การปรับฝั่ง Launcher](#sec-4)
5. [Phase 2: Hardware Profile อัตโนมัติและ Low-spec](#sec-5)
6. [Phase 3: การปรับเชิงลึกผ่าน data.rpf และ Overlay](#sec-6)
7. [Phase 4: ระบบปฏิบัติการและไดรเวอร์](#sec-7)
8. [Phase 5: ผลิตภัณฑ์และประสบการณ์ผู้ใช้](#sec-8)
9. [สถาปัตยกรรม ไฟล์ และคีย์ที่แนะนำ](#sec-9)
10. [ความเสี่ยง ข้อจำกัด และแนวทางลดความเสี่ยง](#sec-10)
11. [Milestones, Acceptance Criteria และลำดับความสำคัญ](#sec-11)
12. [หลักฐานอ้างอิง](#sec-12)

## บทสรุปผู้บริหาร

แผนฉบับนี้กำหนดเส้นทางปรับปรุง LnwZaTH แบบวัดผลได้ เริ่มจากเก็บ baseline ที่เชื่อถือได้ก่อนแก้ไข แล้วจึงลงมือกับสิ่งที่เสี่ยงต่ำก่อน ได้แก่ การจัดสรร CPU, การบังคับใช้ GPU แยก, power plan, การลด overhead ของ launcher และการควบคุม frame pacing จากนั้นจึงพัฒนาระบบ preset อัตโนมัติสำหรับเครื่องสเปคต่ำ การปรับค่าภายในเกมผ่าน data.rpf/overlay และการปรับระบบปฏิบัติการ/ไดรเวอร์ตามความจำเป็น

หลักสำคัญมี 5 ข้อ:

- **วัดก่อนแก้**: ทุกการเปลี่ยนแปลงต้องมี A/B, ตัวชี้วัด และเงื่อนไขการทดสอบที่บันทึกใน `docs/PERF_RESULTS.md`
- **ปลอดภัยและย้อนกลับได้**: backup ก่อนเขียนทุกครั้ง, rollback script ใช้งานได้จริง, crash guard และ safe mode
- **ผู้ใช้สองระดับ**: มือใหม่เห็นเพียงปุ่มเดียวและการ์ด 3 แบบ ส่วนมือฉมังเข้าถึงค่าจริง สไลเดอร์ และ Reset ได้
- **ประสิทธิภาพเป็นศูนย์กลาง**: แท็บ "ประสิทธิภาพ" แสดง VRAM/RAM/CPU แบบเรียลไทม์ คำนวณใหม่ทันทีเมื่อแก้ค่า และเทียบกับเพดานที่เหลือ
- **ไม่คัดลอกโค้ด GPL**: แนวคิดจาก Tequila ใช้เพื่อออกแบบกลไกและค่าตั้งเท่านั้น ต้องสร้าง implementation ของ LnwZaTH ขึ้นใหม่

<a id="sec-1"></a>
## 1. เป้าหมาย ขอบเขต และตัวชี้วัด

### 1.1 เป้าหมายหลัก

1. **ลดการใช้ทรัพยากร (CPU/RAM/VRAM)**: ลด CPU overhead, RAM ของ launcher และ VRAM/RAM ที่เกิดจากค่าตั้งและแคช โดยไม่ทำให้คุณภาพภาพหรือความเสถียรแย่ลง
2. **ทำให้เครื่องสเปคต่ำเล่นได้ดีขึ้น**: ใช้การตรวจฮาร์ดแวร์และ preset อัตโนมัติ รวมถึงตัวเลือก low-spec pack เพื่อให้เครื่องระดับต่ำได้ทั้งความลื่นและภาพที่ยอมรับได้
3. **ไม่ทำให้เครื่องแรงเสียเปรียบ**: ผู้ใช้เครื่องสูงยังคงได้ภาพสูงขึ้นผ่านโหมด "สวยสุด" และการตั้งค่าขั้นสูง โดยไม่ถูกบังคับให้ใช้ค่าประหยัด
4. **รองรับผู้ใช้ทั่วไปและผู้ตั้งค่าเอง**: UI สองชั้นตามข้อ 2 และทุกค่ามีคำอธิบาย ผลกระทบ และ rollback
5. **มี tabbar ประสิทธิภาพแบบเรียลไทม์**: แสดงการใช้ VRAM/RAM/CPU เทียบเพดานและส่วนที่เหลือ พร้อมคำแนะนำที่ลงมือทำได้
6. **อ้างอิงแนวคิดจาก Tequila อย่างถูกต้องตามลิขสิทธิ์**: ใช้เฉพาะแนวคิดเรื่อง placement, frame pacing, memory limit, overlap, cache/store และ process threads; ไม่คัดลอกหรือดัดแปลงโค้ด GPL-3.0

### 1.2 ตัวชี้วัดและเป้าหมายเบื้องต้น

ตัวเลขต่อไปนี้เป็น **เป้าหมายเชิงออกแบบ** ไม่ใช่คำรับประกัน ต้องยืนยันกับ baseline ของเครื่องทดสอบแต่ละเครื่อง และรายงานเป็นช่วงพร้อมเงื่อนไขการวัด

| ตัวชี้วัด | นิยาม | เป้าหมายเบื้องต้น | วิธีวัด |
|---|---|---|---|
| FPS เฉลี่ย | ค่าเฉลี่ย framerate ในช่วงเก็บข้อมูล | P1: +5% ถึง +15%; P2: +10% ถึง +25% เทียบค่าตั้งเดิมที่เหมาะสม | PresentMon, ช่วงเก็บ 60 วินาทีขึ้นไป, ทำซ้ำ 3 รอบ |
| 1% low | FPS เฉลี่ยของ 1% เฟรมที่ช้าที่สุด | +10% ถึง +20% | คำนวณจาก frametime log |
| Frametime p95-p99 | percentile ของเวลาต่อเฟรม | p99 ลดลง 10% ถึง 25% | PresentMon CSV |
| RAM | Working set/private ของเกมและ launcher, RAM ที่ระบบเหลือ | launcher และแคชลดลง 5% ถึง 15% โดยไม่เพิ่ม swap | Performance counters |
| VRAM | Dedicated VRAM ที่ใช้จริงและ peak | ใช้ไม่เกินเพดานที่กำหนด, ลด peak 5% ถึง 15% ในโหมดประหยัด | GPU performance counters / DXGI |
| Launch time | จากคลิก "เล่น" ถึงเฟรมแรกที่แสดง | ลด overhead ของ launcher 20% ถึง 40% | timestamp ของ launcher + PresentMon |
| ความเสถียร | crash, hang, ภาพเพี้ยน, เสียงผิดปกติ | ไม่แย่กว่า baseline | ทดสอบจริงทุกรอบ |

### 1.3 ขอบเขตและสิ่งที่ไม่ทำ

- ทำเฉพาะ LnwZaTH launcher, แพ็กภาษา/แพ็กเสริมผ่าน `D:\LnwZaTHSUB`, เอกสาร และสคริปต์ทดสอบที่เกี่ยวข้อง
- ไม่คัดลอกโค้ด, binary, DLL, shader หรือ asset จาก Tequila หรือเกม
- ไม่ทำ cheat, bypass DRM, แก้ memory เพื่อเอาเปรียบออนไลน์ หรือละเมิดข้อตกลงการใช้งาน
- ไม่แก้ไฟล์ระบบโดยไม่ขออนุญาต ไม่สร้าง firewall rule หรือแก้ Defender โดยไม่มีสิทธิ์ admin และไม่มีการยกระดับสิทธิ์แบบอัตโนมัติ
- ไม่ส่ง telemetry ขึ้นคลาวด์โดยไม่ได้รับความยินยอม; ค่าเริ่มต้นเป็น local-only

<a id="sec-2"></a>
## 2. ข้อกำหนดด้านประสบการณ์ผู้ใช้และความปลอดภัย

### 2.1 UI สองชั้น

#### ชั้น ก: โหมดมือใหม่

เป้าหมายคือให้ผู้ใช้เล่นได้อย่างมั่นใจโดยไม่ต้องรู้จักคำเทคนิค หน้าแรกต้องมี:

- **ค่าเริ่มต้นที่ปลอดภัย**: เปิดแล้วใช้ preset "สมดุล" หรือค่าที่ตรวจจากเครื่องแล้วแต่ยังไม่เสี่ยง
- **ปุ่มเดียว "ปรับให้เหมาะกับเครื่อง"**: ตรวจ CPU/RAM/GPU/VRAM/จอ แล้วเลือก preset ที่เหมาะสม; ถ้าจะรัน benchmark 60 วินาทีต้องขอความยินยอมและบอกผลลัพธ์ก่อนใช้
- **การ์ด 3 แบบ**: เลือกได้ด้วยการคลิกเดียว โดยมีคำอธิบายภาษาไทย 1 บรรทัดและไม่ใช้ศัพท์เทคนิค
- **การซ่อนค่าที่เสี่ยง**: ค่าที่อาจทำให้กระตุกหรือใช้ VRAM เกินจะถูกล็อก/ซ่อนในโหมดนี้ พร้อมข้อความสั้นว่า "ตั้งค่าให้ปลอดภัยแล้ว"
- **แสดงผลลัพธ์เป็นภาพรวม**: "ลื่นขึ้น", "ภาพสวยขึ้น", "ประหยัดทรัพยากร" แทนการไล่ตัวเลขดิบ

| การ์ด | เหมาะกับ | คำอธิบาย 1 บรรทัด | ตัวอย่างค่าภายใน |
|---|---|---|---|
| ประหยัดสุด | เครื่อง RAM/VRAM น้อย, เน้นลื่น | "ลดรายละเอียดบางส่วนเพื่อให้เล่นลื่นบนเครื่องสเปคต่ำ" | resolution scale ต่ำ, texture/shadow ต่ำ, RT off, FPS cap 30/45 |
| สมดุล | ผู้ใช้ทั่วไป | "ภาพและความลื่นสมดุลกันสำหรับเล่นประจำวัน" | 1080p, FSR Quality ถ้าจำเป็น, texture/shadow ปานกลาง, FPS cap 60 |
| สวยสุด | เครื่องแรง/การ์ดจอแรง | "เปิดรายละเอียดสูงและเอฟเฟกต์ภาพเต็มที่เมื่อเครื่องรับไหว" | native, high, RT ตาม VRAM, DLSS/FSR Quality, cap ตามจอ |

ข้อความบนการ์ดต้องไม่ใช้คำเช่น "texture streaming", "draw call", "shader cache" โดยตรง ถ้าจำเป็นให้ใช้คำไทยและแสดงคำเทคนิคในวงเล็บเฉพาะในหน้าตั้งค่าขั้นสูง

#### ชั้น ข: โหมดมือฉมัง

แท็บ **"ตั้งค่าขั้นสูง"** ต้องเปิดทุกสไลเดอร์/ติ๊กที่รองรับ และมี:

- **ค่าจริง**: แสดงค่าปัจจุบัน หน่วย ปริมาณที่คาดว่าจะใช้ และค่าที่ระบบแนะนำ
- **สไลเดอร์/ช่องกรอก/ติ๊ก**: ทำงานทันทีกับงบประมาณโดยไม่ต้อง restart; มีค่าขั้นต่ำ-สูงสุดและค่าที่ปลอดภัย
- **ปุ่ม Reset**: Reset รายการ, Reset ตามหมวด, Reset ทั้งหมด และคืนค่า preset ล่าสุด
- **คำเตือนเฉพาะเมื่อเสี่ยง**: เช่น "ค่านี้จะใช้ VRAM เพิ่มประมาณ 1.2-1.8 GB และอาจเกิดกระตุกบนการ์ด 8 GB" ไม่แสดงคำเตือนซ้ำซากกับค่าปลอดภัย
- **ยืนยันก่อนใช้ค่าที่เสี่ยง**: แสดงค่าที่จะเปลี่ยน, ผลกระทบ, backup path และวิธี rollback
- **ประวัติการเปลี่ยนแปลง**: ดูย้อนหลังได้ ระบุเวลา ค่าเดิม ค่าใหม่ และผลการทดสอบล่าสุด

### 2.2 โครงสร้างแท็บที่แนะนำ

แท็บหลักมี 4 แท็บ โดยเรียงตามลำดับการใช้งาน:

| ลำดับ | แท็บ | หน้าที่หลัก |
|---|---|---|
| 1 | หน้าแรก | ปุ่มเล่น, "ปรับให้เหมาะกับเครื่อง", การ์ด 3 แบบ, สถานะล่าสุด, ทางลัดไปประสิทธิภาพ |
| 2 | ภาพ & ประสิทธิภาพ | ความละเอียด, upscaler, texture, shadow, ray tracing, FPS cap, VSync/Reflex, preset และค่าที่มีผลต่อภาพ |
| 3 | ประสิทธิภาพ | Gauge VRAM/RAM/CPU, ค่าที่ใช้/เพดาน/เหลือ, ผลคาดการณ์, คำแนะนำ, ปุ่ม calibrate |
| 4 | ตั้งค่าขั้นสูง | สไลเดอร์/ติ๊กทั้งหมด, ค่าจริง, affinity, dGPU, timer, I/O, HAGS test, export/import, Reset |

### 2.3 แท็บ "ประสิทธิภาพ"

แท็บนี้เป็นหัวใจของการตัดสินใจเรื่องประสิทธิภาพ ต้องตอบคำถาม "ค่าที่กำลังจะใช้ไหวไหม และควรลดอะไรก่อน" ได้ทันที

#### องค์ประกอบของหน้า

- **Gauge 3 ชุด**: VRAM, RAM, CPU แต่ละชุดแสดง "ใช้ไป / เพดาน / เหลือ"
  - **ใช้ไป**: ค่าที่วัดจริงจากระบบขณะเกมทำงาน และค่าคาดการณ์จากโปรไฟล์เมื่อยังไม่เริ่มเกม (แสดงเส้นประหรือป้าย "ประมาณ")
  - **เพดาน**: VRAM = VRAM เฉพาะการ์ดลบส่วนสงวนสำหรับระบบ/launcher; RAM = RAM ทั้งหมดลบส่วนสงวนสำหรับ Windows/แอปพื้นหลัง; CPU = สัดส่วนที่ตั้งเป้าไว้สำหรับเกมพร้อม margin
  - **เหลือ**: เพดานลบการใช้ไป; ถ้าติดลบให้แสดง "เกินเพดาน" ชัดเจน
- **เส้นงบประมาณจากการตั้งค่า**: เมื่อขยับสไลเดอร์ใด ๆ ต้องคำนวณใหม่ทันที (debounce ประมาณ 50-100 ms) โดยไม่ต้อง restart ไม่ต้องปิดเกม และไม่บล็อก UI
- **ช่วงความไม่แน่นอน ±**: ทุกค่าที่คาดการณ์ต้องแสดงเป็นช่วง เช่น "VRAM 6.8-7.6 GB (ประมาณ ±0.4 GB)" ไม่แสดงตัวเลขจุดเดียวที่ดูแม่นเกินจริง
- **สถานะ**: พอดี / เหลือน้อย / เกิน พร้อมสีและข้อความที่อ่านง่าย
- **คำแนะนำ**: 1-2 ข้อที่คุ้มที่สุด เช่น "ลด texture 1 ขั้น", "ปิด ray tracing", "ลด resolution scale 10%", "ลด crowd density", "ปิดแอปพื้นหลัง"; ต้องบอกผลข้างเคียงสั้น ๆ
- **ปุ่ม Calibrate**: ใช้ผล benchmark จริงหรือ frametime log ล่าสุดปรับค่าคงที่ของ model ต่อฮาร์ดแวร์

#### เกณฑ์สถานะเริ่มต้น

| สถานะ | เงื่อนไข | สี/ข้อความ | ตัวอย่างคำแนะนำ |
|---|---|---|---|
| พอดี | ใช้ไป ≤ 75% ของเพดาน และเหลือ ≥ 20% | เขียว "พอดี" | "ยังมีที่ว่างสำหรับแคชและฉากคนเยอะ" |
| เหลือน้อย | ใช้ไป 76%-90% หรือเหลือ 10%-20% | เหลือง "เหลือน้อย" | "ลด texture 1 ขั้นหรือปิด effect ที่กิน VRAM" |
| เกิน | ใช้ไป > 90% หรือค่าคาดการณ์เกินเพดาน | แดง "เกิน" | "ลด resolution scale 10% หรือปิด ray tracing" |

เกณฑ์นี้เป็นค่าเริ่มต้น ต้องปรับได้หลัง calibrate และต้องไม่ใช้ตัดสินแทนการทดสอบจริงในเกม

#### Cost model และการ calibrate

ให้เก็บ model เป็นไฟล์ข้อมูล versioned เช่น `docs/perf/budget_model.json` โดยมีโครงสร้าง:

- `base`: การใช้พื้นฐานของเกมที่ preset อ้างอิง
- `deltas`: ผลต่างต่อการตั้งค่าแต่ละค่า แยก VRAM (MB), RAM (MB), CPU (points), พร้อม `range` และ `confidence`
- `reserve`: ส่วนสงวนสำหรับ Windows, ไดรเวอร์, launcher และแอปพื้นหลัง
- `hardware_adjustments`: ค่าแก้ตาม GPU/CPU/RAM รุ่นหรือกลุ่ม
- `calibration`: ผล benchmark ล่าสุดที่ใช้ปรับค่า พร้อม hardware fingerprint, game build, launcher version และวันที่

สมการเริ่มต้น:

```
VRAM_est = base_vram + sum(delta_vram_i * scale_i) + launcher_vram + reserve_vram
RAM_est  = base_ram  + sum(delta_ram_i  * scale_i) + launcher_ram  + reserve_ram
CPU_est  = base_cpu  + sum(delta_cpu_i  * scale_i) + margin_cpu
report   = [estimate - uncertainty, estimate + uncertainty]
```

ตัวอย่างค่าตั้งต้น (ต้อง calibrate ก่อนใช้จริง):

| ค่าตั้ง | ผลต่อ VRAM โดยประมาณ | ผลต่อ RAM โดยประมาณ | ผลต่อ CPU โดยประมาณ | ความไม่แน่นอนเริ่มต้น |
|---|---|---|---|---|
| Resolution scale 100% -> 75% | ลด 25%-40% | ลดเล็กน้อย | ลด 0-10% | ±10% |
| Texture tier High -> Medium | ลด 0.8-1.6 GB | ลด 0.3-0.8 GB | ลดเล็กน้อย | ±20% |
| Shadow tier High -> Medium | ลด 0.2-0.5 GB | ลดเล็กน้อย | ลด 5-15% | ±20% |
| Ray tracing on -> off | ลด 0.5-2.0 GB | ลดเล็กน้อย | ลด 10-25% | ±25% |
| Crowd density High -> Low | ลด 0.1-0.4 GB | ลด 0.2-0.7 GB | ลด 10-30% | ±30% |
| FPS cap 60 -> 30 | ไม่เปลี่ยน | ลดเล็กน้อย | ลด 10-25% | ±20% |

หลักการ calibrate:

1. เริ่มจากค่ากลางและช่วง ± ที่ conservative
2. รัน benchmark 60 วินาที หรืออ่าน frametime log ที่ผู้ใช้ยินยอมให้ใช้
3. เทียบค่าที่วัดจริงกับค่าที่คาดไว้ แยกตาม GPU/CPU/RAM และ game build
4. ปรับ `calibration` เฉพาะ hardware fingerprint นั้น; ห้ามนำผลของเครื่องหนึ่งไปเหมารวมทุกเครื่อง
5. แสดง `model version` และวันที่ calibrate ในแท็บประสิทธิภาพ เพื่อให้ตรวจสอบได้

CPU เป็นตัวแปรที่ซับซ้อนกว่า VRAM/RAM เพราะไม่ได้บวกแบบตรงตัว ให้แสดงเป็น "ภาระ CPU โดยประมาณ" และใช้ค่าที่วัดจริงจาก benchmark เป็นตัวตัดสินสุดท้าย

### 2.4 ความปลอดภัย (Safety)

| ข้อกำหนด | รายละเอียด | หลักฐานที่ต้องมี |
|---|---|---|
| Backup ini | ก่อนเขียน `LnwZaTH.ini` ทุกครั้ง ให้คัดลอกเป็นไฟล์ backup พร้อม timestamp และ hash | ไฟล์ใน `backups\ini\` และบันทึกใน log |
| Backup ไฟล์เกม | ก่อนแตะไฟล์เกม/data.rpf ต้องคัดลอกไฟล์ต้นฉบับและคำนวณ SHA-256 | manifest และ backup ที่ restore ได้ |
| Atomic write | เขียนไฟล์ชั่วคราวในโฟลเดอร์เดียวกัน แล้ว rename ทับเมื่อตรวจสอบผ่าน | ไม่มีไฟล์ config ครึ่งเขียน |
| Transaction journal | บันทึกการเปลี่ยนแปลงเป็นชุด: ก่อน, หลัง, backup, สถานะ | ย้อนกลับได้ทั้งชุด |
| Rollback script | สร้างสคริปต์/คำสั่ง rollback สำหรับการเปลี่ยนแปลงนั้นก่อนใช้งาน | ทดสอบ restore สำเร็จอย่างน้อย 1 ครั้ง |
| Crash guard | ถ้า crash 2 ครั้งติดกันก่อนถึงเกณฑ์ที่กำหนด ให้เริ่ม safe mode | เปิดเกมได้และไม่ crash ซ้ำ |
| Audit log | บันทึกทุกการเปลี่ยนแปลง: เวลา, แหล่งที่มา, ค่าเดิม, ค่าใหม่, ผล, backup, ไม่มี secrets | log อ่านได้และมี rotation |
| Path safety | เขียนได้เฉพาะ path ที่ประกาศไว้; ตรวจ path traversal และสิทธิ์ก่อนเขียน | ไม่มีการเขียนนอกขอบเขต |
| ไม่แตะไฟล์เกมโดยไม่มี backup + rollback | บังคับใช้กับทุก Phase โดยเฉพาะ P3 | ตรวจสอบด้วย manifest/hash |

<a id="sec-3"></a>
## 3. Phase 0: Baseline และ Instrumentation

**เป้าหมาย**: สร้างตัวเลขฐานที่เชื่อถือได้และเครื่องมือวัดที่ใช้ซ้ำได้ ก่อนแก้ไขใด ๆ ทั้งสิ้น

### 3.1 ข้อมูลที่ต้องเก็บ

| ตัวชี้วัด | รายละเอียด | เครื่องมือ/แหล่งข้อมูล | ข้อควรระวัง |
|---|---|---|---|
| FPS เฉลี่ย | เฉลี่ยตลอดช่วงเก็บ | PresentMon CSV | ต้องเก็บช่วงเดียวกันและฉากเดียวกัน |
| 1% low | FPS เฉลี่ยของ 1% เฟรมที่ช้าที่สุด | คำนวณจาก frametime log | ระบุสูตรให้ชัดในรายงาน |
| Frametime p95-p99 | percentile ของเวลาต่อเฟรม | PresentMon / frametime log | แยก CPU/GPU ถ้าเครื่องมือให้ |
| CPU ต่อคอร์ | การใช้ CPU รวมและรายคอร์ | Performance counters / `typeperf` | ดู main thread และคอร์ที่ถูก pin |
| GPU | utilization, clock, temp, power ถ้ามี | Performance counters / PresentMon / vendor tool | ข้อมูลบางรายการอาจไม่มี ต้องระบุ |
| RAM | working set/private ของเกมและ launcher, available system RAM | Performance counters | แยก RAM ของ launcher และเกม |
| VRAM | dedicated/shared, peak และ average | GPU performance counters / DXGI | ค่าอาจต่างกันเมื่อ HAGS เปิด/ปิด |
| Launch time | คลิกเล่น -> เฟรมแรกที่แสดง | timestamp ของ launcher + PresentMon | แยก time-to-UI และ time-to-first-frame |

### 3.2 ขั้นตอนการวัด

1. บันทึกสภาพแวดล้อม: Windows build, ไดรเวอร์ GPU, รุ่น CPU/GPU, RAM, ความละเอียด/refresh rate, power plan, launcher version, game version, ค่าตั้ง และโปรแกรมพื้นหลัง
2. กำหนดฉากทดสอบคงที่อย่างน้อย 3 แบบ เช่น เมือง/ขับรถ, ป่า/กลางคืน, ฉากคนเยอะหรือต่อสู้
3. แต่ละรอบมี warm-up 10-30 วินาที แล้วเก็บ 60-180 วินาที; ทำซ้ำอย่างน้อย 3 รอบ
4. ใช้ลำดับ A-B-A-B หรือ A-B-B-A เพื่อลดผลของอุณหภูมิและ background drift
5. ทุกการปรับต้องมี **A/B flag**: เปิด/ปิดได้จาก `[perf]` หรือ command line, ค่าเริ่มต้นปิดจนกว่าจะผ่านการทดสอบ
6. บันทึกผลดิบและผลสรุปใน `docs/PERF_RESULTS.md`; ไฟล์ CSV/log ขนาดใหญ่วางใน `docs/perf/raw/` และระบุ path

### 3.3 เกณฑ์ผ่านของ Phase 0

- วัดครบทุกตัวชี้วัดหลักและมี baseline สำหรับเครื่องทดสอบอย่างน้อย 1 เครื่อง
- มีสคริปต์หรือคู่มือที่ทำให้วัดซ้ำได้
- มี template ตารางใน `docs/PERF_RESULTS.md` พร้อม columns: วันที่, เครื่อง, game build, config, avg FPS, 1% low, p95, p99, RAM, VRAM, launch time, หมายเหตุ
- มี A/B flag อย่างน้อยสำหรับ toggle ที่จะเริ่มใน P1
- **เกณฑ์ผ่านด้านคุณภาพ**: ไม่ crash, ภาพไม่เพี้ยน, เสียงปกติ, และไม่มีตัวชี้วัดหลักแย่กว่าก่อนแก้อย่างมีนัยสำคัญ; หากผลไม่ชัดให้รายงานว่า "neutral" และไม่ merge เป็นค่าเริ่มต้น

<a id="sec-4"></a>
## 4. Phase 1: การปรับฝั่ง Launcher

**เป้าหมาย**: เก็บผลลัพธ์ที่มีความเสี่ยงต่ำและย้อนกลับได้ง่ายทั้งหมดจากฝั่ง launcher โดยยังไม่แตะไฟล์เกม

### 4.1 Process priority และ affinity

- **Intel hybrid (P-core/E-core)**: ตรวจ topology ของ CPU แล้วให้ main/UI/render thread อยู่บน P-core; งานพื้นหลังและ worker ที่ไม่เร่งด่วนให้กระจายไป E-core
- **AMD X3D/dual CCD**: ตรวจ CCD ที่มี L3 cache ใหญ่กว่า แล้ว pin เกม/thread หลักไปที่ CCD นั้น; งานพื้นหลังไปอยู่อีก CCD เมื่อทำได้
- **worker กระจาย E-core**: เปิดเป็นตัวเลือก `auto` หรือ `pcore_main`; ต้องไม่ pin ทุก thread ไปคอร์เดียว และต้องเผื่อคอร์ให้ระบบ
- **ปิด EcoQoS/PowerThrottling**: ตั้ง process power throttling state ให้ไม่ลดความเร็ว execution และไม่ละเลย timer resolution ระหว่างเล่น; คืนค่าเมื่อเกมปิด
- **ความเสี่ยง**: affinity ผิดอาจทำให้เกมกระตุกหรือ crash; ต้องมีโหมด `off` และ A/B ก่อนเปิดเป็นค่าเริ่มต้น
- **P1 ที่ปลอดภัยกว่า**: เริ่มจาก process priority/affinity ระดับ process และ helper ที่ตรวจ main thread ได้; การ pin ราย thread ต้องทดสอบกับเกมจริงก่อนขยายผล

### 4.2 บังคับใช้ dGPU

- ตั้ง preference ของ executable เกมใน `HKCU\Software\Microsoft\DirectX\UserGpuPreferences` ให้เลือก GPU ประสิทธิภาพสูง (`GpuPreference=2`) และเพิ่ม `SwapEffectUpgrade=1` เฉพาะเมื่อ Windows/ไดรเวอร์รองรับ
- ก่อนเขียนให้ backup ค่าเดิมของ value นั้น; ถ้าไม่มีค่าเดิมให้บันทึกสถานะ absence เพื่อลบคืนได้
- หลีกเลี่ยงการเขียนคีย์ระบบสำหรับทุกแอป; จำกัดเฉพาะ executable ของเกม
- UI ต้องแสดงว่า "กำลังบังคับใช้การ์ดจอหลัก" และให้ปุ่มคืนค่า

### 4.3 ตรวจและเตือน Resizable BAR

- ตรวจสอบเท่าที่ทำได้จากข้อมูล GPU/ไดรเวอร์; หากตรวจไม่ได้ให้แสดง "ตรวจไม่พบข้อมูล" อย่างตรงไปตรงมา
- แสดงคำแนะนำให้ตรวจใน BIOS/GPU-Z/ไดรเวอร์ และให้ผู้ใช้ยืนยันเอง; ห้ามเดาว่าเปิดอยู่
- บันทึกผลในรายงานผลวินิจฉัย; ไม่แก้ BIOS หรือค่า register โดยอัตโนมัติ

### 4.4 ตั้ง NVIDIA profile

- ค่าที่แนะนำ: **Prefer maximum performance**, **Low Latency Mode On**, **Shader Cache Size 10 GB**, **Threaded Optimization On**
- ไม่รวม binary ของ NVIDIA Profile Inspector หรือเครื่องมือของบุคคลที่สามใน repo; ถ้าจะใช้ต้องให้ผู้ใช้เป็นผู้ติดตั้ง/เรียกใช้เอง
- ต้องเตือนว่า Shader Cache 10 GB ต้องมีพื้นที่ดิสก์เพียงพอ และ Low Latency Mode ไม่ควรซ้อนกับ Reflex
- บันทึกค่าที่ร้องขอกับค่าที่ตรวจพบ; ถ้าตั้งอัตโนมัติไม่ได้ ให้แสดง checklist สำหรับทำด้วยมือ

### 4.5 Power plan

- บันทึก active power scheme GUID เดิมก่อนเปลี่ยน
- ตั้ง **High performance** ระหว่างเล่นตามตัวเลือกของผู้ใช้ แล้วคืนค่าเมื่อจบ หรือให้เลือก "ใช้ถาวร" พร้อมคำเตือนเรื่องพลังงาน/ความร้อน
- ไม่สร้าง power plan ใหม่ถ้าไม่จำเป็น; ถ้าต้องสร้างต้องขอสิทธิ์และมี rollback

### 4.6 ปิด Game Bar/DVR

- ตั้งค่า per-user สำหรับ Game DVR/App Capture ที่เกี่ยวข้อง; บันทึกค่าเดิมหรือสถานะ absence
- แจ้งผลข้างเคียง: การบันทึกภาพ/คลิปด้วย Game Bar จะใช้ไม่ได้จนกว่าจะเปิดคืน
- ไม่ kill process ของ Xbox Game Bar หรือบริการระบบแบบกว้าง

### 4.7 ทดสอบ HAGS แบบ A/B

- HAGS ปกติต้องใช้สิทธิ์ admin และ reboot; launcher ต้องไม่แก้เองโดยไม่มีการยืนยัน
- จัดทำขั้นตอน A/B: เปิด/ปิด `HwSchMode` ตาม Windows ที่รองรับ, reboot, รันชุดทดสอบเดิม, บันทึกผลและคืนค่า
- ค่า VRAM counter อาจเปลี่ยนตาม HAGS; ต้องระบุในตารางผลทดสอบ
- แสดงคำแนะนำตามผลของเครื่องนั้น ไม่เหมารวมทุกระบบ

### 4.8 Cache SHA-256 ตาม mtime+size

- แคชผล hash ใน `cache\sha256.json` โดย key คือ path, size, mtime UTC; value คือ hash, algorithm, computed_at
- ใช้ cache เพื่อลดการ hash ไฟล์ใหญ่ซ้ำตอนเปิด launcher; ต้องตรวจ manifest/hash ใหม่เมื่อมีการอัปเดตหรือเมื่อไฟล์เปลี่ยน
- ห้ามใช้ cache แทนการตรวจสอบความถูกต้องของแพ็กอัปเดต; การติดตั้ง/อัปเดตต้องตรวจ hash จาก manifest ที่เชื่อถือได้
- เขียนแบบ atomic และมี lock กันเขียนชนกัน

### 4.9 ลด timer/poll และ overhead หลัง launch

- ลดความถี่ UI timer ขณะ idle (เช่นจากทุก 1 วินาทีเป็นทุก 5 วินาที) และหยุด animation เมื่อหน้าต่างซ่อน
- หลังเริ่มเกม: ซ่อนหรือปิด WPF UI, หยุด polling ที่ไม่จำเป็น, ลด log ระดับ debug, flush log แบบ batch
- ใช้ event แทน polling เมื่อทำได้; หลีกเลี่ยง loop ที่กิน CPU ระหว่างรอเกม
- ตรวจว่า UI กลับมาแสดงได้เร็วเมื่อเกมปิดหรือผู้ใช้กดกลับ

### 4.10 Frame cap เจ้าของเดียว

ต้องมีเจ้าของการควบคุม frame pacing เพียงหนึ่งรายการ ณ เวลาใดเวลาหนึ่ง:

| สถานการณ์ | เจ้าของ | ค่าที่ต้องปิด/หลีกเลี่ยง |
|---|---|---|
| เปิด NVIDIA Reflex | Reflex | launcher cap, driver cap, หลีกเลี่ยง VSync ซ้อน |
| เปิด VSync ในเกม | VSync | launcher cap และ driver cap |
| ใช้ launcher cap | launcher | in-game cap, driver cap |
| VRR | เลือกเจ้าของเดียวด้านบน | หลีกเลี่ยงการตั้ง cap หลายชั้น |

- UI ต้องใช้ตัวเลือกแบบ exclusive (radio) และเตือนเมื่อตรวจพบการตั้งซ้อน
- ค่า FPS cap เริ่มต้นต้องเลือกตามจอและฮาร์ดแวร์ ไม่บังคับค่าเดียวกับทุกเครื่อง

### 4.11 `perf_profile` ใน ini

เพิ่มใน `[perf]`:

```ini
[perf]
perf_profile=auto
```

ค่าที่รองรับ: `auto`, `low`, `balanced`, `high`; ค่าไม่รู้จักให้ fallback เป็น `auto` พร้อมเตือนใน log และไม่ทำให้ launcher พัง

- `auto` ใช้ผลตรวจฮาร์ดแวร์จาก P2 ถ้ายังไม่มีให้ใช้ค่ากลางที่ปลอดภัย
- การเปลี่ยน profile ต้อง backup ini, แสดง diff, และมี rollback
- profile ต้องไม่เขียนทับค่าที่ผู้ใช้ตั้งเองโดยไม่ถาม; ใช้เลเยอร์ "base profile + override"

### 4.12 สรุป P1

| รายการ | ผลที่คาด | ความเสี่ยง | ต้อง admin | Rollback | ตัวชี้วัด A/B |
|---|---|---|---|---|---|
| Priority/affinity | ลดการแย่ง CPU, 1% low ดีขึ้น | ปานกลาง | ไม่ | ปิดโหมด/คืนค่า | 1% low, p99, CPU per-core |
| dGPU preference | ไม่ไปใช้ iGPU โดยผิดพลาด | ต่ำ | ไม่ | ลบค่า/คืนค่าเดิม | GPU ที่ใช้, FPS |
| Resizable BAR warning | ผู้ใช้รู้สถานะ | ต่ำ | ไม่ | ไม่มีการแก้ค่า | ข้อมูลวินิจฉัย |
| NVIDIA profile | latency/cache ดีขึ้น | ปานกลาง | ขึ้นกับเครื่องมือ | export/import profile | p99, stutter |
| Power plan | ลดการลด clock | ต่ำ | ไม่ | คืน GUID เดิม | GPU/CPU clock, FPS |
| Game Bar/DVR off | ลด overhead | ต่ำ | ไม่ | คืน registry | CPU, p99 |
| HAGS A/B | เลือกค่าที่เหมาะกับเครื่อง | สูง | ใช่ + reboot | ตั้งค่ากลับ | FPS, p99, VRAM |
| SHA-256 cache | เปิด launcher เร็วขึ้น | ต่ำ | ไม่ | ลบ cache | launch time |
| ลด timer/poll | ลด CPU ขณะ idle/เล่น | ต่ำ | ไม่ | ปิดตัวเลือก | CPU, launch time |
| Frame cap owner | ลด pacing ซ้อน | ปานกลาง | ไม่ | ตั้ง auto | p99, 1% low |
| `perf_profile` | ควบคุมค่าตามเครื่อง | ต่ำ | ไม่ | backup ini | ทุกตัวชี้วัดหลัก |

<a id="sec-5"></a>
## 5. Phase 2: Hardware Profile อัตโนมัติและ Low-spec

**เป้าหมาย**: ให้ launcher เลือกค่าที่เหมาะกับเครื่องโดยไม่ต้องให้ผู้ใช้เดา และทำให้เครื่องสเปคต่ำเล่นได้อย่างยอมรับได้

### 5.1 การตรวจฮาร์ดแวร์

| ข้อมูล | วิธีตรวจ | หมายเหตุ |
|---|---|---|
| CPU | ชื่อรุ่น, จำนวน physical/logical core, P/E core ถ้ามี | ใช้ topology API; อย่าอ่านแค่ชื่อรุ่น |
| RAM | ขนาดรวม, available ขณะเปิด launcher | ใช้ค่าจริงตอนรัน |
| GPU | ชื่อรุ่น, vendor, dedicated VRAM | หลีกเลี่ยง WMI AdapterRAM อย่างเดียวเพราะมีข้อจำกัดการรายงาน; ใช้ DXGI/D3DKMT หรือ vendor API เมื่อทำได้ |
| จอ | ความละเอียด, refresh rate, VRR ถ้าตรวจได้ | ใช้เป็นข้อมูลเลือก FPS cap |
| พื้นที่ดิสก์ | พื้นที่ว่างสำหรับแคช/แพ็ก | ต้องเตือนก่อนดาวน์โหลดแพ็ก |
| OS/ไดรเวอร์ | Windows build, ไดรเวอร์ GPU | ใช้ผูกผล benchmark และ compatibility guard |

ผลตรวจต้องเก็บเป็น hardware fingerprint และแสดงในหน้าทดสอบ; ไม่ส่งออกโดยอัตโนมัติ

### 5.2 Preset ตามฮาร์ดแวร์

| Preset | กลุ่มเป้าหมาย | Resolution/Upscaler | Texture/Shadow | RT | FPS cap | หมายเหตุ |
|---|---|---|---|---|---|---|
| Low | 4-6 คอร์, RAM 8 GB, VRAM 4-6 GB | resolution scale 65%-75% + FSR Performance/Quality | Low | Off | 30 หรือ 45 ตามผลทดสอบ | เน้นลื่นและลดภาระ I/O |
| Balanced | 6-8 คอร์, RAM 16 GB, VRAM 6-10 GB | 1080p, FSR Quality ถ้าจำเป็น | Medium | Off หรือ selective | 60 | ค่าเริ่มต้นสำหรับผู้ใช้ทั่วไป |
| High | 8+ คอร์, RAM 32 GB, VRAM 12 GB+ | Native/Quality upscaling | High | On เมื่อมี headroom | 60/120/144 ตามจอและ GPU | ต้องเฝ้า VRAM ไม่ให้เกินเพดาน |

- **DLSS ใช้เฉพาะ RTX** และต้องตรวจว่าเกม/ไดรเวอร์รองรับ; เครื่องที่ไม่ใช่ RTX ใช้ FSR หรือไม่เปิด upscaler
- FPS cap เลือกตาม refresh rate และผล benchmark: 60 Hz เริ่ม 60, 144 Hz เริ่ม 60/120 ตามกำลัง GPU, VRR ใช้ค่า refresh/2 เป็นจุดเริ่มต้นใน P4
- ตารางนี้เป็นสมมติฐานตั้งต้น ต้อง calibrate ด้วย benchmark จริงและไม่ผูกกับชื่อรุ่นเท่านั้น

### 5.3 Auto-tune benchmark 60 วินาที หรืออ่าน frametime log

- **โหมด benchmark**: ขอความยินยอมก่อนเริ่ม, เตรียมฉากทดสอบ, warm-up 5-10 วินาที, เก็บ 60 วินาที, รายงาน avg FPS, 1% low, p95/p99, RAM/VRAM peak และค่าที่แนะนำ
- **การเลือก preset**: เริ่มจาก Balanced; ถ้าไม่ผ่านเป้าหมาย avg/1% low ให้ลดลงหนึ่งขั้น; ถ้าผ่านและมี headroom ให้ทดสอบขึ้นหนึ่งขั้น; หยุดเมื่อได้ค่าที่ผ่านหรือถึง Low
- **อ่าน frametime log**: ถ้าเกมไม่มี benchmark ให้ใช้ log ที่ผู้ใช้เลือกจากเซสชันจริง; วิเคราะห์ช่วงที่เป็นตัวแทน และแจ้งว่าเป็นข้อมูลจาก gameplay ไม่ใช่ฉากควบคุม
- **ความปลอดภัย**: ถ้า crash หรือภาพเพี้ยนระหว่าง tune ให้ revert ทันทีและเก็บ log; ไม่วนทดสอบซ้ำโดยไม่แจ้งผู้ใช้

### 5.4 Low-spec texture/audio pack

- ใช้ repo/ช่องทางเดียวกับแพ็กภาษา (`D:\LnwZaTHSUB`) เพื่อรวม manifest, เวอร์ชัน, hash และการอัปเดต
- Manifest ต้องมี: pack id, version, game build ที่รองรับ, รายการไฟล์, ขนาด, SHA-256, คำอธิบาย, วิธีถอน
- ดาวน์โหลดเฉพาะเมื่อผู้ใช้เลือก; ตรวจ hash ก่อนติดตั้ง; ติดตั้งลงโฟลเดอร์เสริมหรือ backup ได้; ไม่เขียนทับไฟล์เกมต้นฉบับโดยไม่มี backup
- **pack texture**: ลดขนาด texture สำหรับเครื่อง VRAM 4-6 GB หรือ RAM 8 GB; ต้องทดสอบภาพและเวลาโหลด
- **pack audio**: เก็บเฉพาะเสียงภาษาที่ผู้ใช้ใช้; ลดพื้นที่/IO; ต้องไม่ทำให้เสียงหรือข้อความเกมผิดปกติ
- **ข้อกฎหมาย**: แพ็กต้องไม่รวมสินทรัพย์เกมที่มีลิขสิทธิ์โดยไม่ได้รับอนุญาต; ใช้ได้เฉพาะข้อมูลที่ผู้ใช้มีสิทธิ์หรือแหล่งเผยแพร่ที่ชอบด้วยกฎหมาย

### 5.5 Preset ชุมชนตามรุ่น GPU

- เก็บใน `docs/perf/community_gpu_presets.json` แบบ versioned schema: `schema_version`, `game_build`, `gpu_match`, `preset`, `confidence`, `submitter_note`, `sha256`
- ต้องมี moderator/reviewer ตรวจก่อนเผยแพร่; ห้ามมีสคริปต์หรือ executable ฝังใน preset
- ตอน import ต้องแสดง diff และให้ผู้ใช้ยืนยัน; เก็บ preset เดิมเป็น backup
- ตัวอย่างเริ่มต้น (ต้องทดสอบจริงก่อนใช้): GPU 4-6 GB -> Low; GPU 8 GB -> Balanced (FSR Quality); GPU 12 GB -> Balanced/High; GPU 16 GB+ -> High
- หลีกเลี่ยงการระบุว่า "การันตี 60 FPS" เพราะขึ้นกับ CPU, RAM, จอ และ build ของเกม

### 5.6 Export/Import setting

- รูปแบบไฟล์ JSON: `schema_version`, `launcher_version`, `created_at`, `profile`, `settings`, `notes`, `sha256`
- Export ต้องไม่รวม path เฉพาะเครื่อง, token, API key, ข้อมูลส่วนตัว
- Import ต้อง validate allowlist ของ key/ช่วงค่า, แสดง diff, backup ตั้งค่าปัจจุบัน, เลือก import ทั้งหมดหรือเฉพาะหมวด, และมี rollback

### 5.7 Benchmark mode และการตรวจขั้นต่ำ

- หน้าทดสอบมีปุ่ม "ทดสอบเครื่อง 60 วินาที", กราฟ frametime, สรุปผล และปุ่มหยุด
- เปรียบเทียบกับขั้นต่ำของเกม/โปรไฟล์: แสดง "ผ่านขั้นต่ำ", "ต่ำกว่าขั้นต่ำบางข้อ" หรือ "ตรวจไม่ได้" พร้อมคำแนะนำ
- ไม่บล็อกการเล่นเพราะฮาร์ดแวร์ต่ำ; ให้คำเตือนและ preset ที่ปลอดภัยกว่า
- เก็บผลใน local ก่อน; ถ้าจะส่งรายงานให้ทีมพัฒนาต้องให้ผู้ใช้เลือกและไม่รวมข้อมูลส่วนตัว

### 5.8 เกณฑ์ผ่าน P2

- เครื่องสเปคต่ำได้ preset Low โดยไม่ crash และค่าที่ใช้ไม่เกินเพดานที่ตั้ง
- auto-tune ให้ผลซ้ำได้ในเงื่อนไขเดียวกัน และบันทึกผลใน `docs/PERF_RESULTS.md`
- import/export ตรวจ schema และ rollback ได้
- low-spec pack ติดตั้ง/ถอนได้และตรวจ hash ครบ

<a id="sec-6"></a>
## 6. Phase 3: การปรับเชิงลึกผ่าน data.rpf และ Overlay

**เป้าหมาย**: ลดภาระทรัพยากรภายในเกมอย่างมีหลักฐาน โดยยอมรับความเสี่ยงสูงกว่าและต้องมี backup/rollback เข้มงวด

### 6.1 แนวทางทำงานกับ data.rpf และ overlay

- เริ่มจากการอ่านแบบ read-only: index, hash, รายการไฟล์ และโครงสร้างตาราง
- ค้นหา table ค่า default กราฟิก เช่น draw distance, streaming budget, shadow, texture, LOD, NPC/crowd density, worker thread count
- จัดทำ mapping เป็นไฟล์ข้อมูล `docs/perf/game_tables.<build>.json` ผูกกับ game build และ archive hash; ถ้า build ไม่ตรงให้ปิดฟีเจอร์อัตโนมัติ
- **Overlay ก่อน patch archive**: ถ้าสามารถกำหนดค่าแทนที่ได้ runtime ให้ใช้ overlay/mod layer เพื่อลดความเสียหายเมื่อเกมอัปเดต; หากต้อง patch archive ให้ทำกับสำเนา, backup ต้นฉบับ, สร้าง rollback script และตรวจ hash ก่อน/หลัง
- ห้ามแก้ archive ขณะเกมทำงาน; ห้ามแจกจ่ายไฟล์เกมหรือ archive ที่ดัดแปลง
- ก่อนใช้กับผู้ใช้ ต้องมี dry-run ที่แสดงรายการไฟล์/ค่าที่จะเปลี่ยนและผลกระทบ

### 6.2 ค่าที่สำรวจและความเสี่ยง

| ค่า | ผลต่อทรัพยากร | ความเสี่ยงด้านภาพ/เกมเพลย์ | แนวทางทดสอบ |
|---|---|---|---|
| Draw distance | CPU/GPU/VRAM | วัตถุปรากฏช้า/หาย, ภาพเปลี่ยน | ฉากไกลและขับรถ; เทียบภาพ |
| Streaming budget | VRAM/RAM/I/O | texture โหลดช้า, pop-in | ฉากเปลี่ยนเร็ว |
| Shadow quality | GPU/VRAM | เงาหาย/เป็นขั้น | กลางคืน/แสงท้องถิ่น |
| Texture quality | VRAM/I/O | ภาพเบลอ | เดินสำรวจระยะใกล้/ไกล |
| LOD | CPU/GPU/VRAM | รายละเอียดเปลี่ยน | ฉากคนเยอะ |
| NPC/crowd density | CPU/GPU/RAM | เกมเพลย์เปลี่ยน, ภารกิจได้รับผลกระทบ | ฉากเมือง/ฝูงชน |
| Worker thread count | CPU | กระตุก, crash, ใช้ CPU เกิน | เครื่อง 4 คอร์และ 8 คอร์ |

### 6.3 ลด worker/background thread บนเครื่อง 4 คอร์หรือน้อยกว่า

- ตรวจจำนวน logical processor และ workload ของ main thread ก่อนกำหนดค่า
- บน 4C/4T เริ่มต้น worker pool ที่ 2 และเก็บอย่างน้อย 1 logical core ให้ main/render thread; บน 4C/8T เริ่มที่ 3
- ห้ามลดถึง 0 หรือ pin ทุกอย่างไว้คอร์เดียว; ต้องให้ OS ยังจัดสรรงานได้
- ทดสอบทั้งฉากปกติและฉากโหลดหนัก; ถ้า 1% low แย่ลงหรือมี crash ให้ revert

### 6.4 Streaming pool ตาม RAM/VRAM

หลักการ: ตั้งเพดานให้เกมใช้ VRAM ไม่เกินประมาณ 75%-85% ของ VRAM เฉพาะการ์ด หลังหักส่วนสงวนสำหรับ Windows/launcher และเหลือ headroom อย่างน้อย 0.5-1.0 GB

| VRAM | ช่วง streaming budget เริ่มต้น (ทดลอง) | เงื่อนไข |
|---|---|---|
| 4 GB | 2.0-2.5 GB | texture ต่ำ, ปิด RT |
| 6 GB | 3.5-4.2 GB | texture ต่ำ-กลาง |
| 8 GB | 5.0-6.0 GB | texture กลาง, ระวัง background apps |
| 12 GB | 8.0-9.5 GB | texture สูงได้ถ้า RAM พอ |
| 16 GB+ | 11.0-13.0 GB | ต้องมี RAM 32 GB ขึ้นไปสำหรับฉากหนัก |

- ค่าเหล่านี้เป็นจุดเริ่มต้น ไม่ใช่ค่าการันตี; ต้อง calibrate จาก benchmark และตรวจ GPU memory counter จริง
- RAM budget ต้องคำนึงถึง Windows + launcher + แอปอื่น: โดยทั่วไปเหลือ RAM ให้ระบบอย่างน้อย 2 GB และหลีกเลี่ยงการทำให้ pagefile ทำงานหนัก
- ใช้ budget เดียวร่วมกับแท็บ "ประสิทธิภาพ"; ห้ามมีตัวเลขเพดานหลายชุดที่ขัดกัน

### 6.5 Warm shader cache และ prefetch

- Warm shader cache ที่หน้าโหลด/ก่อนเข้าเกม หากเกมรองรับ; แสดงความคืบหน้าและเวลาที่เหลือ
- Prefetch เฉพาะไฟล์ที่ใช้บ่อยจาก benchmark trace หรือรายการ predefined; ใช้การอ่านแบบ sequential และไม่แย่ง I/O กับระบบจนเกินไป
- เก็บ cache แบบมี manifest/hash ของ game build และไดรเวอร์; invalidate เมื่อมีการอัปเดต
- แนวคิดจาก Tequila ที่นำมาปรับใช้ (ไม่คัดลอกโค้ด): persistent cache ที่ตรวจ integrity, การแบ่ง block เพื่อ eviction, และนโยบายรับเข้าที่ระมัดระวังบนเครื่อง RAM น้อย
- หลีกเลี่ยงการ compile shader ระหว่างเล่นเกมถ้าทำได้; ถ้าพบ hitch ให้บันทึกช่วงเวลาและชี้ไปที่ cache/precompile

### 6.6 ตรวจสอบ memory growth ในเซสชันยาวและ trim

- เก็บ sample ทุก 5 นาทีเป็นเวลา 60 นาทีขึ้นไป: private bytes, working set, GPU dedicated/shared, handles, threads, frametime
- ตรวจแนวโน้มเพิ่มขึ้นต่อเนื่อง; แยก cache ที่ตั้งใจเก็บออกจาก leak จริง
- Trim เฉพาะจุดปลอดภัย เช่น หน้าโหลด/พักเกม; หลีกเลี่ยงการเรียก trim เป็นระยะระหว่างเล่นเพราะอาจทำให้กระตุก
- ถ้าพบ leak ให้เก็บหลักฐานและรายงาน; ห้ามกลบอาการด้วยการ trim ถี่

### 6.7 ลดวิดีโอเปิดเกมและเก็บเฉพาะเสียงภาษาที่ใช้

- ข้ามวิดีโอเปิดเกมผ่านตัวเลือกที่รองรับหรือ overlay; ต้องมี backup และปิดได้
- เก็บเฉพาะเสียงภาษาที่ผู้ใช้ใช้; ตรวจว่า subtitle/เสียงบรรยายยังทำงาน
- การลบ/เปลี่ยนชื่อไฟล์ต้อง backup และมี rollback; เกมอัปเดตอาจเขียนทับหรือตรวจไฟล์ไม่ผ่าน

### 6.8 Memory budget เดียวและคืน resource ตาม GPU fence

- สร้าง `MemoryBudget` กลางที่รวม VRAM/RAM/streaming/texture cache และแสดงในแท็บ "ประสิทธิภาพ"
- เมื่อต้องปล่อย GPU resource ให้รอ fence ของงานที่ใช้ resource นั้นเสร็จก่อน แล้วจึงคืน pool; ห้ามคืนขณะยังมีงานอ้างอิงอยู่
- ใช้แนวคิด overlap/queue dependency และการตรวจ hazard แบบเดียวกับ Tequila ในระดับแนวคิด แต่ implement ใหม่ทั้งหมด
- เป้าหมายคือลด peak และลดกระตุกจาก allocation/deallocation โดยไม่เพิ่ม latency

### 6.9 เกณฑ์ผ่าน P3

- ทุกการแตะ archive/ไฟล์เกมมี backup, hash, rollback script และทดสอบ restore สำเร็จ
- ไม่มี crash/ภาพเพี้ยน/เสียงผิดปกติในฉากทดสอบทั้ง 3 แบบ
- ผล benchmark ดีขึ้นหรือไม่แย่ลงอย่างมีนัยสำคัญ; ถ้า tradeoff ต้องรายงานชัด
- game-version guard ปิดการ patch อัตโนมัติเมื่อ build ไม่ตรง

<a id="sec-7"></a>
## 7. Phase 4: ระบบปฏิบัติการและไดรเวอร์

Phase 4 สามารถแทรกหลัง P1 ได้เมื่อต้องการผลลัพธ์เร่งด่วน หรือทำควบคู่หลัง P2 หากไม่กระทบลำดับ P0 -> P1 -> P2 -> P3 -> P5 รายการที่ต้องใช้สิทธิ์ admin ต้องเป็น checklist ให้ผู้ใช้ ไม่ใช่การแก้เงียบ ๆ

| รายการ | แนวทาง | ต้อง admin | ความเสี่ยง | Rollback | ตัวชี้วัด A/B |
|---|---|---|---|---|---|
| อัปเดต DLL DLSS/FSR | backup DLL เดิม + hash, ใช้วิธีแบบ DLSS Swapper, ตรวจ version/game build | ไม่/ใช่ตามตำแหน่ง | ภาพเพี้ยน, crash, ละเมิดข้อตกลง | คืน DLL จาก backup | ภาพ, FPS, p99, crash |
| NVIDIA/AMD profile | ใช้ค่าที่แนะนำ, export profile เดิม, ทดสอบทีละค่า | ไม่/ใช่ตามเครื่องมือ | latency/ภาพเปลี่ยน | import profile เดิม | p99, FPS |
| `timeBeginPeriod` ความละเอียดสูง | เปิดเฉพาะระหว่างเล่น, คืนค่าด้วย `timeEndPeriod` | ไม่ | กินไฟ/CPU เพิ่ม | ปิดตัวเลือก | p99, CPU, battery |
| I/O priority | ตั้ง priority ของ process เกมชั่วคราวถ้า API รองรับ | ไม่ | แย่ง I/O ระบบ | คืนค่าเมื่อจบ | launch time, p99 |
| Pagefile บน SSD | แนะนำ system-managed หรือขนาดคงที่เหมาะสม, เก็บพื้นที่ว่าง | ใช่ + reboot | ระบบไม่พอ memory | ตั้งกลับเป็นค่าเดิม | RAM/commit, stutter |
| VRR cap = refresh/2 | เริ่มจาก 72 FPS บน 144 Hz หรือ 60 FPS บน 120 Hz | ไม่ | ภาพไม่ต่อเนื่อง/input lag | ปิด cap | p99, 1% low |
| ปิด fullscreen optimization | ตั้ง compatibility flag ต่อ executable | ไม่ | alt-tab/หน้าจอเปลี่ยน | ลบค่า | p99, latency |
| ปิด Game DVR/overlays | per-user registry + แนะนำปิด overlay อื่น | ไม่ | บันทึกภาพไม่ได้ | คืนค่า | p99, CPU |
| ปิด core parking | ปรับ power plan/registry และคืนค่า | ใช่บางระบบ | ร้อน/กินไฟ | ตั้งค่าเดิม | 1% low, CPU |
| Exclusion Defender | checklist สำหรับ admin; เฉพาะโฟลเดอร์เกม/launcher | ใช่ | ความปลอดภัยลดลง | ลบ exclusion | launch time, stutter |
| Late-frame rebase + adaptive spin | frame clock เริ่มจากเฟรมจริง, หลังเฟรมช้าเลื่อนรอบถัดไป, sleep + spin สั้น 0.5-2 ms | ไม่ | CPU เพิ่ม, jitter | ปิด/ปรับช่วง | p99, 1% low, CPU |
| ลดเฟรมตอน pause | cap 5-10 FPS หรือหยุด present เมื่อ pause/menu/minimized | ไม่ | เกมค้าง/เสียงผิด | ปิด | FPS ตอน pause, CPU |

ข้อควรระวัง:

- **DLSS/FSR DLL**: ต้องเคารพข้อตกลงของเกม/ผู้ให้บริการ และหลีกเลี่ยงเกมที่มี anti-cheat; ไม่รวม DLL ที่มีลิขสิทธิ์ใน repo
- **VRR cap**: refresh/2 เป็นจุดเริ่มต้นสำหรับทดสอบ ไม่ใช่กฎตายตัว; ต้องเทียบกับค่า refresh-1 หรือไม่ cap
- **timeBeginPeriod**: บน Windows 11 ผลกระทบต่างจาก Windows 10; เปิดเฉพาะเมื่อวัดแล้วได้ผล
- **Defender exclusion**: หลีกเลี่ยงการปิด real-time protection; จำกัดขอบเขตและอธิบายความเสี่ยงให้ผู้ใช้
- **late-frame rebase/adaptive spin**: ใช้แนวคิด frame clock และการชดเชยเฟรมช้าจาก Tequila แต่เขียนใหม่; ต้องไม่ทำให้ CPU วิ่ง 100%

<a id="sec-8"></a>
## 8. Phase 5: ผลิตภัณฑ์และประสบการณ์ผู้ใช้

### 8.1 Safe mode

- **Crash guard**: ถ้า crash 2 ครั้งติดกันก่อนถึงจุดที่กำหนด (เช่น ภายใน 5 นาทีหลังเริ่มเกม) ให้เปิด safe mode ในครั้งถัดไป
- **Safe mode ต้องทำ**: revert การเปลี่ยนแปลง config ล่าสุด, ปิด mod/overlay ที่เพิ่งเปิด, ใช้ preset ปลอดภัย, เก็บ log และ backup ไว้, แสดงสาเหตุและปุ่ม "ลองอีกครั้ง" / "ส่งรายงาน"
- ไม่ลบ save หรือไฟล์ของผู้ใช้; ไม่ snap ค่าแบบถาวรจนผู้ใช้ยืนยัน

### 8.2 Auto-update แบบ delta, mirror และ offline import

- Manifest ระบุ version, รายการไฟล์, hash, ขนาด, delta source/target และ signature/hash ระดับแพ็ก
- รองรับ delta patch, mirror หลายแหล่ง และ offline package import ที่ตรวจ hash ก่อนใช้
- ติดตั้งแบบ atomic: ดาวน์โหลด -> ตรวจ -> วางสำเนา -> swap -> เก็บเวอร์ชันก่อนหน้าไว้ rollback
- ห้ามอัปเดตขณะเกมทำงาน; ถ้าดิสก์ไม่พอให้หยุดก่อนเริ่ม

### 8.3 Game-version guard

- ตรวจ build/hash ของเกมและ archive ก่อนใช้ preset/overlay/แพ็ก
- ถ้าไม่ตรง: ปิด patch เฉพาะส่วน, แสดงคำเตือน, ใช้ค่าเริ่มต้นที่ปลอดภัย
- เก็บ mapping ของ game build กับ preset/patch ที่ผ่านการทดสอบ

### 8.4 Diagnostics และ log

- Log แบบมีระดับ: error/warn/info/debug; rotation และขนาดสูงสุด
- ปุ่ม "ส่งออกข้อมูลวินิจฉัย": รวม hardware fingerprint, config, ผล benchmark ล่าสุด, log ที่ตัด secrets แล้ว
- ห้ามเก็บ token, คีย์, path ส่วนตัวที่ไม่จำเป็น; ตรวจ redaction ก่อน export

### 8.5 คู่มือ "ตั้งค่า Windows + NVIDIA ให้ FPS ขึ้น" ใน launcher

- แสดงเป็นขั้นตอนสั้น ๆ พร้อมเหตุผลและความเสี่ยง: power plan, Game Mode/Game DVR, Graphics settings, NVIDIA control panel, VRR, HAGS (A/B), pagefile, Defender exclusion (admin), overlays
- แต่ละขั้นมี "ทำแล้ว / ยังไม่ได้ทำ", ลิงก์ไปแท็บที่เกี่ยวข้อง และคำเตือนว่าไม่ใช่ทุกเครื่องจะได้ผล
- ไม่สั่งให้ผู้ใช้ปิด antivirus หรือแก้ registry โดยไม่จำเป็น; งานที่ต้อง admin แสดงเป็น checklist

### 8.6 แท็บประสิทธิภาพและ UI สองโหมด

- ต้องเป็นไปตามข้อ 2 ครบ: มือใหม่/มือฉมัง, ประสิทธิภาพเรียลไทม์, ช่วง ±, calibrate, Reset, คำเตือนเมื่อเสี่ยง
- เพิ่ม onboarding ครั้งแรก: ตรวจเครื่อง -> แนะนำการ์ด -> อธิบายว่าปรับได้ตลอดและย้อนกลับได้

### 8.7 เกณฑ์ผ่าน P5

- ทดสอบ crash guard/safe mode ด้วยการจำลอง crash 2 ครั้งแล้วกู้คืนสำเร็จ
- update/rollback/offline import ผ่านการทดสอบ hash และ interrupted update
- diagnostics export ไม่มี secrets และเปิดอ่านได้
- คู่มือใน launcher ใช้งานได้ครบทุกขั้นตอนที่เกี่ยวข้อง

<a id="sec-9"></a>
## 9. สถาปัตยกรรม ไฟล์ และคีย์ที่แนะนำ

### 9.1 ไฟล์ที่มีอยู่และไฟล์ใหม่

โครงสร้างแนะนำ (ปรับได้ตาม repo จริง):

```
D:\LnwZaTH\
  LnwZaTH.ps1
  LnwZaTH-Ui.ps1
  LnwZaTH-LangPack.ps1
  LnwZaTH-Runtimes.ps1
  LnwZaTH.ini
  LnwZaTH-Perf.ps1
  LnwZaTH-Perf-Detect.ps1
  LnwZaTH-Perf-Budget.ps1
  LnwZaTH-Perf-Apply.ps1
  LnwZaTH-Safety.ps1
  LnwZaTH-Benchmark.ps1
  docs\
    OPTIMIZATION_PLAN.md
    PERF_RESULTS.md
    perf\budget_model.json
    perf\community_gpu_presets.json
    perf\raw\
  backups\
    ini\
    game\
  logs\
  cache\
    sha256.json
```

| ไฟล์/โมดูล | หน้าที่ | Phase | หมายเหตุ |
|---|---|---|---|
| `LnwZaTH.ps1` | entry point, orchestration, load config | ทุก Phase | แก้เท่าที่จำเป็น |
| `LnwZaTH-Ui.ps1` | WPF UI, tabs, controls | P1/P2/P5 | อาจแยก `LnwZaTH-Ui-Perf.ps1` |
| `LnwZaTH-Perf.ps1` | facade ของระบบ performance | P1-P4 | คุม profile, validate, rollback |
| `LnwZaTH-Perf-Detect.ps1` | ตรวจฮาร์ดแวร์/ระบบ | P2 | read-only เป็นหลัก |
| `LnwZaTH-Perf-Budget.ps1` | cost model, ช่วง ±, calibrate | P2/P5 | ใช้ในแท็บประสิทธิภาพ |
| `LnwZaTH-Perf-Apply.ps1` | ใช้/คืนค่า process, dGPU, power, registry | P1/P4 | ต้อง backup ทุกค่า |
| `LnwZaTH-Safety.ps1` | backup, transaction, crash guard, safe mode | P0/P1/P5 | ใช้ร่วมทุกโมดูล |
| `LnwZaTH-Benchmark.ps1` | เรียก PresentMon/import log/สรุป | P0/P2 | แยกการประมวลผลข้อมูลออกจาก UI |
| `LnwZaTH-LangPack.ps1` | ข้อความไทย/หลายภาษา | ทุก Phase | ข้อความมือใหม่ห้ามใช้ศัพท์เทคนิค |
| `LnwZaTH-Runtimes.ps1` | ตรวจ runtime ที่จำเป็น | P0/P4 | ไม่ติดตั้งโดยไม่ถาม |
| `D:\LnwZaTHSUB` | แพ็กภาษา/แพ็ก low-spec | P2 | manifest + hash + version |
| `docs\OPTIMIZATION_PLAN.md` | แผนฉบับใน repo | P0 | ควรตรงกับไฟล์นี้ |
| `docs\PERF_RESULTS.md` | ผล A/B ทุกครั้ง | P0-P5 | อัปเดตทุกการเปลี่ยนแปลง |

### 9.2 คีย์ `[perf]` ที่แนะนำ

```ini
[perf]
perf_profile=auto
budget_model_version=1
fps_cap=0
frame_pacing_owner=auto
affinity_mode=auto
dgpu_preference=auto
power_plan_mode=unchanged
game_dvr=unchanged
hags_preference=unchanged
timer_resolution=off
io_priority=normal
resolution_scale=auto
upscaler=auto
texture_tier=auto
shadow_tier=auto
ray_tracing=auto
crowd_density=auto
streaming_budget_mb=auto
shader_warm=auto
pause_fps_cap=0
crash_guard=on
sha_cache_enabled=on
last_safe_hash=
last_benchmark_id=
```

| กลุ่ม | คีย์ | ค่าเริ่มต้น | ค่าที่รองรับ/หมายเหตุ |
|---|---|---|---|
| Profile | `perf_profile` | `auto` | `auto`, `low`, `balanced`, `high` |
| ประสิทธิภาพ | `budget_model_version` | `1` | ต้องตรงกับ schema ใน `budget_model.json` |
| Frame pacing | `fps_cap` | `0` | 0 = ไม่ตั้งจาก launcher; ค่าอื่นเป็น FPS |
| Frame pacing | `frame_pacing_owner` | `auto` | `auto`, `vsync`, `reflex`, `cap` |
| CPU | `affinity_mode` | `auto` | `auto`, `off`, `pcore_main`, `x3d_ccd` |
| GPU | `dgpu_preference` | `auto` | `auto`, `force` |
| OS | `power_plan_mode` | `unchanged` | `unchanged`, `high_performance` |
| OS | `game_dvr` | `unchanged` | `unchanged`, `off` |
| OS | `hags_preference` | `unchanged` | `unchanged`, `on`, `off` (ต้อง admin/reboot) |
| OS | `timer_resolution` | `off` | `off`, `1ms` |
| OS | `io_priority` | `normal` | `normal`, `high` ถ้ารองรับ |
| ภาพ | `resolution_scale` | `auto` | เปอร์เซ็นต์หรือ auto |
| ภาพ | `upscaler` | `auto` | `auto`, `off`, `fsr_performance`, `fsr_quality`, `dlss_quality`, `dlss_balanced` |
| ภาพ | `texture_tier` | `auto` | `auto`, `low`, `medium`, `high` |
| ภาพ | `shadow_tier` | `auto` | `auto`, `low`, `medium`, `high` |
| ภาพ | `ray_tracing` | `auto` | `auto`, `off`, `on` |
| ฉาก | `crowd_density` | `auto` | `auto`, `low`, `medium`, `high` |
| ประสิทธิภาพ | `streaming_budget_mb` | `auto` | ตัวเลข MB หรือ auto |
| Cache | `shader_warm` | `auto` | `auto`, `off`, `on` |
| GPU | `pause_fps_cap` | `0` | 0 = ปิด; 5-10 = ลดเฟรมตอน pause |
| Safety | `crash_guard` | `on` | `on`, `off` |
| Safety | `sha_cache_enabled` | `on` | `on`, `off` |
| Safety | `last_safe_hash` | ว่าง | hash ของ config ที่ผ่านการทดสอบล่าสุด |
| Benchmark | `last_benchmark_id` | ว่าง | อ้างอิงผลใน `docs\PERF_RESULTS.md` |

### 9.3 หน้าทดสอบ

หน้าทดสอบ (ในแท็บตั้งค่าขั้นสูงหรือหน้าผลวินิจฉัย) ต้องแสดง:

- ผลตรวจฮาร์ดแวร์แบบดิบ: CPU topology, RAM, GPU/VRAM, จอ/refresh, driver
- ตาราง cost model: ค่าตั้ง, คาดการณ์ VRAM/RAM/CPU, ช่วง ±, ค่าที่วัดจริงล่าสุด
- ปุ่ม benchmark 60 วินาที/หยุด, กราฟ frametime, สรุป avg FPS, 1% low, p95, p99
- สถานะ A/B ของ toggle แต่ละรายการ, ค่า ini ปัจจุบัน, backup ล่าสุด
- ปุ่ม export diagnostics ที่ redact ข้อมูลแล้ว

### 9.4 ลำดับการไหลของข้อมูล

```
User/UI
  -> Perf facade (validate + backup)
  -> Detect hardware (P2)
  -> Budget model (P2/P5) -> gauge + recommendations
  -> Apply plan (P1/P4)
  -> Launch game -> monitor/benchmark (P0/P2)
  -> Calibrate -> update model + PERF_RESULTS.md
  -> On crash x2 -> Safety -> safe mode + rollback
```

<a id="sec-10"></a>
## 10. ความเสี่ยง ข้อจำกัด และแนวทางลดความเสี่ยง

| ความเสี่ยง/ข้อจำกัด | ผลกระทบ | แนวทางลดความเสี่ยง | เงื่อนไขหยุด/ย้อนกลับ |
|---|---|---|---|
| GPL-3.0 ของ Tequila | หากคัดลอกโค้ดจะกระทบสัญญาอนุญาตของ LnwZaTH | ใช้เฉพาะแนวคิด/ค่าตั้ง; เขียน implementation ใหม่; อ้างอิงในเอกสาร; ตรวจ diff ก่อน commit | พบโค้ดที่คล้ายกันจากแหล่ง GPL ให้ลบและทบทวน |
| เกมอัปเดตทับ archive | patch/overlay ใช้ไม่ได้หรือทำให้เกมพัง | game-version guard, manifest hash, backup, rollback, ปิดอัตโนมัติเมื่อ build เปลี่ยน | build ไม่ตรง -> ปิดฟีเจอร์ |
| ต้องทดสอบกับเกมจริง | ตัวเลข synthetic ไม่พอ | ทดสอบ 3 ฉาก, 3 รอบ, A/B, เก็บ raw log | ไม่มีหลักฐานจริง -> ห้าม merge เป็น default |
| ไม่มีสิทธิ์ admin | บางค่า (HAGS, pagefile, core parking, Defender, firewall) ทำไม่ได้ | แสดง checklist พร้อมขั้นตอน; ไม่ยกระดับสิทธิ์เอง; ระบุว่ายังไม่ได้ทำ | ผู้ใช้ไม่อนุญาต -> ข้ามและบันทึก |
| ตัวเลขประสิทธิภาพมีความแปรปรวน | ค่าที่วัดต่างกันตามเครื่อง/อุณหภูมิ/ไดรเวอร์ | รายงานเป็นช่วง ±, ระบุเงื่อนไข, ใช้ median/CI, เก็บหลายรอบ | ผลไม่ชัด -> รายงาน neutral |
| VRAM/RAM counter ต่างกันเมื่อ HAGS เปิด/ปิด | ตัวเลขประสิทธิภาพไม่ตรง | ระบุโหมด HAGS ในผลวัด, calibrate แยก, ใช้ DXGI/perf counters ที่เหมาะสม | คลาดเคลื่อนเกินเกณฑ์ -> แจ้งเตือนและ recalibrate |
| CPU utilization ไม่ additive | แบบจำลอง CPU คลาดเคลื่อน | ใช้หน่วย "ภาระโดยประมาณ", ช่วง ±, calibrate จาก benchmark | CPU model confidence ต่ำ -> แสดงเป็นคำแนะนำเท่านั้น |
| Third-party tools (PresentMon, profile tool, DLSS Swapper) | ลิขสิทธิ์/ความปลอดภัย/เวอร์ชัน | ไม่รวม binary ใน repo; ให้ผู้ใช้ติดตั้งเอง; ระบุแหล่งที่มา; ตรวจ hash | เครื่องมือไม่น่าเชื่อถือ -> ใช้วิธี manual/ไม่ทำ |
| Anti-cheat/ข้อตกลงเกม | การแก้ DLL/overlay อาจทำให้ถูกแบน | ตรวจข้อตกลง; ปิดฟีเจอร์ที่เสี่ยงในเกมออนไลน์; ให้ผู้ใช้ยืนยัน | เกมตรวจพบ/ไม่รองรับ -> ปิดฟีเจอร์ |
| Secrets/ข้อมูลส่วนตัว | รั่วไหลผ่าน log/export/repo | ไม่เก็บ secrets, redact path/token, ตรวจก่อน commit/export | พบ secrets -> ลบ/rotate และรายงาน |
| Registry/system changes | ระบบไม่เสถียร | จำกัด HKCU ก่อน; backup; คืนค่า; หลีกเลี่ยงการแก้หลายค่าพร้อมกัน | ระบบมีอาการผิดปกติ -> rollback ทันที |
| ไฟล์เกมขนาดใหญ่ | backup ใช้พื้นที่ | ตรวจพื้นที่ก่อน; backup เฉพาะไฟล์ที่แตะ; แจ้งขนาด; ลบ backup เก่าหลังผ่านเกณฑ์ | พื้นที่ไม่พอ -> ไม่เริ่ม |
| การรบกวนงานแปลที่รันอยู่ | งานแปลเสียหาย | ห้ามแตะ process/port 8788/8899; ตรวจ port ก่อนเริ่ม service ใหม่ | ตรวจพบ conflict -> หยุดและรายงาน |

<a id="sec-11"></a>
## 11. Milestones, Acceptance Criteria และลำดับความสำคัญ

### 11.1 ลำดับความสำคัญ

**P0 -> P1 -> P2 -> P3 -> P5** และแทรก **P4** ได้หลัง P1 หรือระหว่าง P2-P5 เมื่อจำเป็น โดยไม่ข้าม P0

| ลำดับ | Phase | เหตุผล | เงื่อนไขก่อนเริ่ม |
|---|---|---|---|
| 1 | P0 | ต้องมี baseline และเครื่องมือวัด | ไม่มี |
| 2 | P1 | ความเสี่ยงต่ำ ได้ผลเร็ว | P0 ผ่าน |
| 3 | P2 | ต่อยอดจาก P1 และข้อมูลฮาร์ดแวร์ | P1 มี A/B และ rollback ผ่าน |
| 4 | P3 | ความเสี่ยงสูง ต้องมี backup/game guard | P2 มี preset และ benchmark พร้อม |
| 5 | P5 | ผลิตภัณฑ์/UX ต้องมีข้อมูลจริงรองรับ | P1-P3 มีผลรวม |
| แทรก | P4 | OS/ไดรเวอร์ช่วยเพิ่มผล แต่บางค่าต้อง admin | หลัง P1 หรือเมื่อมีหลักฐานว่าจำเป็น |

### 11.2 Milestones

| Milestone | Phase | สิ่งส่งมอบ | เกณฑ์ผ่าน |
|---|---|---|---|
| M0 | P0 | baseline, instruments, `docs/PERF_RESULTS.md`, A/B flags | วัดครบ, ทำซ้ำได้, ไม่มี regression |
| M1 | P1 | launcher tweaks, `[perf]`, safety/backup, frame cap owner | A/B ผ่าน, rollback ทุกค่า, ไม่ crash |
| M2 | P2 | hardware detect, presets, benchmark 60s, low-spec pack, export/import | เครื่องต่ำเล่นได้, preset ผ่านขั้นต่ำ, hash ครบ |
| M3 | P3 | data.rpf/overlay analysis, streaming/worker tuning, memory growth, cache | backup/restore ผ่าน, game guard ทำงาน |
| M4 | P4 | OS/driver checklist, timer/IO, VRR cap, late-frame/adaptive spin | ทำได้เฉพาะที่ได้รับอนุญาต, ผล A/B ชัด |
| M5 | P5 | safe mode, delta update/mirror/offline, diagnostics, guide, UI 2 ชั้น | ผ่านการทดสอบ crash/update/UX |
| M6 | Final | รายงานสรุป, checklist ให้ Main ตรวจ, เอกสารครบ | ทุก acceptance ผ่านหรือระบุข้อยกเว้นชัด |

### 11.3 Acceptance Criteria

| รหัส | เกณฑ์ | วิธีตรวจ |
|---|---|---|
| A1 | baseline และ `docs/PERF_RESULTS.md` มีข้อมูลครบตาม template | ตรวจเอกสารและ raw log |
| A2 | ทุกการปรับใน P1 เปิด/ปิด A/B ได้และมี rollback ที่ทดสอบแล้ว | สุ่มทดสอบอย่างน้อย 3 รายการ |
| A3 | UI มือใหม่มีปุ่มเดียวและการ์ด 3 แบบ, ไม่มีศัพท์เทคนิค, ค่าเสี่ยงถูกล็อก | ทดสอบกับผู้ใช้/new user |
| A4 | UI ขั้นสูงมีค่าจริง, Reset, คำเตือนเมื่อเสี่ยง, และไม่แสดงคำเตือนเกินจำเป็น | ตรวจทุก control |
| A5 | ประสิทธิภาพคำนวณใหม่ทันทีเมื่อแก้ค่า, แสดงช่วง ± และสถานะ/คำแนะนำ | ทดสอบขยับสไลเดอร์และเทียบค่า |
| A6 | calibration จาก benchmark จริงทำงานและเก็บ version/hardware fingerprint | เปรียบเทียบค่าก่อน/หลัง calibrate |
| A7 | backup ini, transaction, rollback, crash guard/safe mode ทำงาน | จำลอง crash 2 ครั้งและ restore |
| A8 | P2 low-spec preset ไม่ crash และไม่เกินเพดาน; export/import ผ่าน | ทดสอบกับเครื่องจริง/VM |
| A9 | P3 ทุกการแตะเกมมี backup + rollback + game-version guard | ตรวจ hash และ restore |
| A10 | P5 safe mode, delta/mirror/offline, diagnostics, guide ครบ | ทดสอบ end-to-end |
| A11 | ไม่มี secrets, ไม่มีโค้ด GPL, repo สะอาด, เอกสารภาษาไทยครบ | ตรวจ repo และ diff |

### 11.4 Definition of Done

- ทุกการเปลี่ยนแปลงมี A/B flag, ผลวัด, เงื่อนไขทดสอบ และ rollback
- `docs/PERF_RESULTS.md` อัปเดตทุกครั้ง
- ไม่มี crash/ภาพเพี้ยน/เสียงผิดปกติ; ไม่มีตัวชี้วัดหลักแย่ลงอย่างมีนัยสำคัญ
- ผลลัพธ์รายงานเป็นช่วง ± และระบุข้อจำกัด
- งานที่ต้อง admin ถูกทำเป็น checklist; ไม่มีการยกระดับสิทธิ์เอง
- เอกสารและข้อความ UI เป็นภาษาไทย คุณภาพสอดคล้องกัน, คำเทคนิคใช้เท่าที่จำเป็น

<a id="sec-12"></a>
## 12. หลักฐานอ้างอิง

### 12.1 แหล่งอ้างอิงหลัก

- Repository: [recompdev/tequila](https://github.com/recompdev/tequila)
- README: [README.md](https://github.com/recompdev/tequila/blob/main/README.md)
- License: [GPL-3.0-or-later](https://github.com/recompdev/tequila/blob/main/LICENSE)

ตรวจสอบลิงก์ ณ วันที่ 27 ธันวาคม 2026 (branch `main`) ไฟล์อ้างอิงใน repo จริงอยู่ใต้ `native/crates/tequila-pc/src/` โดย `placement.rs` อยู่ใต้ `engine/` และ `pace.rs`, `limit.rs`, `overlap.rs`, `store.rs`, `threads.rs` อยู่ใต้ `render/` หรือ `system/` ตามลิงก์ด้านล่าง

### 12.2 ไฟล์ที่เกี่ยวข้องและแนวคิดที่นำมาใช้

| ไฟล์ | ลิงก์ | แนวคิดที่เกี่ยวข้องกับแผน | สิ่งที่ไม่ทำ |
|---|---|---|---|
| `placement.rs` | [engine/placement.rs](https://github.com/recompdev/tequila/blob/main/native/crates/tequila-pc/src/engine/placement.rs) | การจัดวาง thread บน P-core/E-core, AMD CCD ที่มี L3 ใหญ่, การลด EcoQoS | ไม่คัดลอก logic หรือ constants |
| `threads.rs` | [system/threads.rs](https://github.com/recompdev/tequila/blob/main/native/crates/tequila-pc/src/system/threads.rs) | process power throttling, timer resolution, priority boost, DPI awareness | ไม่คัดลอกโค้ด P/Invoke |
| `pace.rs` | [render/pace.rs](https://github.com/recompdev/tequila/blob/main/native/crates/tequila-pc/src/render/pace.rs) | frame clock, late-frame rebase, adaptive spin, frame cap, pause/loading cap | ไม่คัดลอก implementation |
| `limit.rs` | [render/limit.rs](https://github.com/recompdev/tequila/blob/main/native/crates/tequila-pc/src/render/limit.rs) | VRAM limit, reserve, fallback texture ไป system memory เมื่อใกล้เพดาน | ไม่คัดลอกโค้ดหรือค่า |
| `overlap.rs` | [render/overlap.rs](https://github.com/recompdev/tequila/blob/main/native/crates/tequila-pc/src/render/overlap.rs) | การซ้อนงานท้ายเฟรมกับต้นเฟรมถัดไปโดยตรวจ dependency/hazard | ไม่คัดลอกโค้ด |
| `store.rs` | [system/store.rs](https://github.com/recompdev/tequila/blob/main/native/crates/tequila-pc/src/system/store.rs) | persistent cache ของ texture ที่ unpack แล้ว, integrity/checksum, eviction และ admission policy | ไม่คัดลอกโค้ดหรือไฟล์ cache format |

### 12.3 ขอบเขตการใช้แนวคิด

แนวคิดจาก Tequila ใช้เพื่อกำหนดทิศทางสถาปัตยกรรมและการทดลองเท่านั้น:

- อ่านเอกสาร/ไฟล์เพื่อทำความเข้าใจหลักการ
- สรุปเป็นข้อกำหนดของ LnwZaTH ด้วยถ้อยคำของตนเอง
- ออกแบบ implementation และโครงสร้างข้อมูลของ LnwZaTH ใหม่ทั้งหมด
- ระบุแหล่งอ้างอิงในเอกสาร; ไม่คัดลอกโค้ด, ค่าคงที่เฉพาะ, ชื่อตัวแปรภายใน หรือโครงสร้างที่ทำให้เกิดการละเมิดสัญญาอนุญาต
- หากมีข้อสงสัยเรื่องลิขสิทธิ์ ให้ปรึกษาเจ้าของโปรเจกต์ก่อน merge

> หมายเหตุ: เอกสารนี้เป็นแผนและข้อกำหนด ไม่ใช่ผลการทดสอบจริง ตัวเลขเป้าหมายและค่าตัวอย่างทั้งหมดต้องผ่านการวัดและ calibrate กับเกมจริงก่อนนำไปใช้เป็นค่าเริ่มต้น

---

## ภาคผนวก A: พรีเซ็ต "ภาพสวยระดับ PS5 · 30 FPS" (เพิ่ม 27 ธ.ค. 2026 · ออกแบบใหม่แบบปลอดภัย 28 ธ.ค. 2026)

เพิ่ม experience `ps5_fidelity30` และโหมดภาพ `perf_mode=ps5-fidelity` เป็นทางเลือกในแท็บ "ประสิทธิภาพ"
(ไม่แก้ค่าเริ่มต้นของผู้ใช้เดิม และไม่แตะ `data.rpf`/ไฟล์เกม)

- เป้าหมาย: ล็อก 30 FPS แบบ fidelity (ปิด frame generation) + ภาพดีขึ้นโดยไม่ทำให้ texture streaming ขาด
- **ดีไซน์ใหม่ (28 ธ.ค. 2026) หลังทดสอบเกมจริงแล้วเจอ missing textures/FPS 14–22** (หลักฐานใน `docs/PERF_RESULTS.md` ข้อ 13):
  - `preset=rtx4070-12-balanced` (Series S + DLSS Quality + stream budget ค่าเริ่มต้นของเกม; AMD `amd16-quality`) — ไม่บีบ `--stream-budget 3000` อีก
  - upscaler เป็น **quality เสมอ** (ไม่ไต่เป็น DLAA/native)
  - `max_fps=unlimited` (title `frame_rate=240`), `frame_generation=2x` (`fg_engine=dlss`), `mfg_unlocker=auto` (3x–6x เลือกเองผ่าน MFG Unlocker บน RTX 40), `fps_cap=0`, `frame_pacing_owner=auto` (Reflex เป็นเจ้าของ pacing), `reflex=boost`, `no_tearing=0`, `even_pacing=1`, `cpu_assist=on` — 29 ธ.ค. 2026 ปรับ default เป็น FG 2x + แก้ `Get-AssistPlan` ไม่ให้ unlimited ถูกบีบเป็น 30/60 และยืนยันด้วยการวัดว่าปัญหา 15/30 มาจาก GPU work ของ FG/จังหวะ present ของเอนจิล ไม่ใช่ cap หรือ env pacing (ดู `docs/PERF_RESULTS.md` ข้อ 16)
  - โหมดภาพ `ps5-fidelity`: เขียนเฉพาะคีย์หน้า `picture` ที่ tested 4 คีย์ (`texture_detail=full`, `upscaler_sharpening=0.2`, `crowd_density=50%`, `traffic_density=50%`) ผ่าน `Get-ModeWrites`
  - DLSS 4.5: `dlss_preset=K` → `LARP_DLSS_PRESET=K` (NVIDIA Recommended สำหรับ Quality/Balanced; `nvngx_dlss.dll` 310.9.16 = DLSS 4.5 release 23 พ.ย. 2026 ไม่ต้องสลับ DLL); DLSS 5 ยังใช้ไม่ได้บน RTX 40 (RTX 50 เท่านั้น ณ ธ.ค. 2026) และเอนจิลยังไม่รองรับ; DLSS FG 2x พร้อมใช้/3x–6x ผ่าน MFG Unlocker ของเอนจิล (เปิดใช้ในพรีเซ็ตที่ 3x; ตัวเลือก 2x/3x/4x/5x/6x ใน Pro Mode + คำเตือน latency) — ดู `docs/PERF_RESULTS.md` ข้อ 14–15
  - คีย์ untested 27 คีย์ย้ายไป `$Ps5UntestedSettings` เป็น opt-in (`ps5_fidelity_untested=off` ค่าเริ่มต้น; `on` จึงเขียน + มีคำเตือนใน UI/budget) — ดู `docs/PS5_FIDELITY_PRESET.md` และ `docs/perf/ps5_fidelity_mapping.json`
- ข้อจำกัด: CPU i5-9400F ยังเป็นคอขวด (real FPS ~17–20) — FG 3x/4x เพิ่มความลื่นของภาพที่แสดงแต่ไม่ลด input latency; ไม่ต้องใช้ overlay และ overlay manifest ตั้งต้นเป็นปิด
- งบประมาณ (VRAM/RAM/CPU) ของพรีเซ็ตนี้คำนวณใน budget model (`Get-LnwBudgetEstimate`) ที่ scale quality 67% + delta คีย์ tested และอัปเดต UI ทันทีเมื่อเลือกการ์ด
