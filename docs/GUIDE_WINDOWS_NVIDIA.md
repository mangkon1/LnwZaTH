# คู่มือ: ตั้งค่า Windows + NVIDIA/AMD ให้ลื่นขึ้น (LnwZaTH)

คู่มือนี้อยู่ใน launcher แท็บ **สำรอง / ย้อนกลับ** ด้วย (ติ๊ก "ทำแล้ว" ได้)
ทุกข้อเป็น **ทางเลือก** — ไม่ใช่ทุกเครื่องจะได้ผล และ launcher ไม่แก้ระบบให้อัตโนมัติ
รายการที่ต้องสิทธิ์ admin ระบุไว้ชัดเจน ให้ผู้ใช้ทำเองเท่านั้น

## ไม่ต้อง admin
1. **Power plan / Power mode**: Settings > System > Power > Power mode = Best performance
   (หรือเลือก High performance ใน Control Panel > Power Options) — ช่วยลดการลดคล็อก
   (ถ้าใช้ Pro Mode เปิด "สลับ Power Plan อัตโนมัติ" ระหว่างเล่นแล้ว ข้ามข้อนี้ได้)
2. **Game Bar / Game DVR**: Settings > Gaming > Xbox Game Bar = Off, Captures = Off
   (หรือให้ launcher ปิดระหว่างเล่นใน Pro Mode — launcher จะคืนค่าให้ตอนจบเกม/ปิดสวิตช์)
3. **Graphics settings**: Settings > System > Display > Graphics > เพิ่ม `LnwZaTH.exe` แล้วเลือก High performance
4. **NVIDIA Control Panel** (ถ้าใช้การ์ด NVIDIA):
   - Power management mode: Prefer maximum performance
   - Low Latency Mode: On (ถ้าเกมใช้ Reflex อยู่แล้ว ไม่ควรซ้อนกัน)
   - Shader Cache Size: 10 GB (ต้องเหลือพื้นที่ดิสก์พอ)
   - Threaded Optimization: On
5. **VRR / G-Sync / FreeSync**: เปิดทั้งในไดรเวอร์และจอ; ถ้าจะตั้ง FPS cap ให้เริ่มที่ refresh/2 หรือ refresh-1 แล้วทดสอบ
6. **Overlays**: ปิด Discord overlay, GeForce Experience overlay, OBS preview ฯลฯ เมื่อไม่ใช้

## ต้อง admin (ทำเองตามขั้นตอน)
7. **HAGS (A/B)**: Settings > System > Display > Graphics > Hardware-accelerated GPU scheduling
   เปิด/ปิดแล้ว reboot เพื่อเทียบผล — VRAM counter อาจเปลี่ยนเมื่อเปิด/ปิด
8. **Pagefile บน SSD**: System Properties > Advanced > Performance > Advanced > Virtual memory
   ใช้ System managed หรือตั้งขนาดเหมาะกับ RAM/พื้นที่ดิสก์; **อย่าปิด pagefile** ต้อง reboot
9. **Defender exclusion (ทางเลือก)**: เพิ่มโฟลเดอร์เกม/launcher ใน Windows Security > Virus & threat protection > Exclusions
   — ลด overhead ได้บ้าง แต่ความปลอดภัยลดลง ควร 이해และยอมรับความเสี่ยงก่อน

## ตรวจสอบแบบอ่านอย่างเดียวจาก launcher
```powershell
LnwZaTH.cmd -NoGui -SysChecklist
```
แสดง power plan ปัจจุบัน, HAGS, Resizable BAR (ถ้าเครื่องมือรายงาน), Game DVR registry, refresh rate, pagefile, จำนวน Defender exclusion และ RAM ว่าง
โดยไม่เปลี่ยนค่าอะไร

## หมายเหตุ
- ไม่มีคำแนะนำให้ปิด antivirus หรือแก้ registry โดยไม่จำเป็น
- ค่าที่ต้อง admin ทั้งหมดเป็น checklist ใน launcher — ไม่มีการยกระดับสิทธิ์หรือ UAC bypass
- ตัวเลือก `timeBeginPeriod`, I/O priority, late-frame rebase/adaptive spin และ VRR cap เป็นแนวคิด Phase 4 ที่ต้องวัดผลก่อนเปิดใช้
