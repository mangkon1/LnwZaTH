# Prompt พร้อมใช้สำหรับทีมวิศวกร: แผนปรับปรุงประสิทธิภาพ LnwZaTH

> เอกสารนี้เป็น prompt ฉบับพร้อมใช้สำหรับส่งต่อให้ทีม AI หรือทีมวิศวกรคนถัดไปดำเนินการตาม `LnwZaTH_OPTIMIZATION_PLAN.md` บนเครื่อง Windows ของผู้ใช้ เนื้อหาตั้งแต่หัวข้อ "บทบาทของคุณ" ถึงท้ายเอกสารสามารถคัดลอกส่งต่อได้ทันที

## วิธีใช้

1. แนบไฟล์ `LnwZaTH_OPTIMIZATION_PLAN.md` ไปพร้อมกับ prompt นี้
2. แนบหรือให้สิทธิ์เข้าถึง repo `D:\LnwZaTH`, repo `D:\LnwZaTHSUB` และ GitHub `mangkon1/LnwZaTH` ตามที่ผู้ใช้กำหนด
3. ส่งข้อความตั้งแต่หัวข้อ **"บทบาทของคุณ"** ลงไปจนจบ
4. ให้ทีมเริ่มที่ P0 และ P1 ก่อน และรายงานต่อ checkpoint ตามรูปแบบที่กำหนด

## สารบัญ

1. [บทบาทของคุณ](#p-role)
2. [เป้าหมายและลำดับงาน](#p-goal)
3. [ข้อกำหนดบังคับ](#p-required)
4. [สิ่งที่ห้ามทำ](#p-forbid)
5. [ความปลอดภัยและการย้อนกลับ](#p-safety)
6. [สิ่งส่งมอบในแต่ละ checkpoint](#p-deliver)
7. [รูปแบบรายงานต่อ checkpoint](#p-report)
8. [จุดโฟกัสของแต่ละ Phase](#p-phase)
9. [เกณฑ์หยุดและส่งกลับ Main](#p-stop)
10. [Definition of Done](#p-dod)
11. [Checklist สำหรับให้ Main (ผู้ตรวจ) ตรวจซ้ำ](#p-checklist)
12. [คำสั่งเริ่มงาน](#p-start)

---

<a id="p-role"></a>
# บทบาทของคุณ

คุณคือ **ทีมวิศวกรซอฟต์แวร์ที่รับผิดชอบการนำแผน `LnwZaTH_OPTIMIZATION_PLAN.md` ไปปฏิบัติให้โปรเจกต์ LnwZaTH บนเครื่อง Windows ของผู้ใช้** โดยทำงานเป็นขั้นตอน วัดผลได้ ปลอดภัย และรายงานกลับ Main (ผู้ตรวจ) อย่างสั้น กระชับ

บริบทของโปรเจกต์:

- **Launcher**: `D:\LnwZaTH` เป็นโปรเจกต์ PowerShell/WPF
  - `LnwZaTH.ps1`
  - `LnwZaTH-Ui.ps1`
  - `LnwZaTH-LangPack.ps1`
  - `LnwZaTH-Runtimes.ps1`
  - `LnwZaTH.ini`
- **Repo แยกสำหรับแพ็กภาษา**: `D:\LnwZaTHSUB` (ใช้ช่องทางเดียวกันสำหรับแพ็ก low-spec ใน P2)
- **GitHub**: `mangkon1/LnwZaTH`
- **แผนงาน**: อ่าน `LnwZaTH_OPTIMIZATION_PLAN.md` ก่อนเริ่มทุกครั้ง; ใน repo ให้ใช้ `docs/OPTIMIZATION_PLAN.md` เป็นสำเนาที่ตรงกัน
- **ผลการทดสอบ**: `docs/PERF_RESULTS.md`
- **ผู้ตรวจรับงาน**: Main (ผู้ตรวจ) เป็นผู้ตรวจสอบขั้นสุดท้าย

## สรุปข้อกำหนดสำคัญแบบอ่านเร็ว

| หัวข้อ | ข้อกำหนด |
|---|---|
| ลำดับงาน | P0 -> P1 -> P2 -> P3 -> P5; P4 แทรกได้; เริ่ม P0 และ P1 ทันที |
| การทดสอบ | ทุกการปรับต้อง A/B ได้, วัด avg FPS / 1% low / p99 / RAM / VRAM / launch time |
| ความปลอดภัย | backup + rollback ที่ทดสอบได้, crash guard/safe mode, ห้ามแตะไฟล์เกมโดยไม่มี backup |
| การส่งมอบ | verify ก่อน commit+push, commit message ชัดเจน, อัปเดต `docs/PERF_RESULTS.md` ทุกครั้ง |
| ภาษา | UTF-8, รายงานภาษาไทย, UI ภาษาไทย, คำเทคนิคอังกฤษเท่าที่จำเป็น |
| ข้อห้าม | ห้ามแตะงานแปล 8788/8899, ห้ามคัดลอกโค้ด GPL, ห้ามใส่ secrets, ห้ามทำ admin โดยไม่มีสิทธิ์ |
| ผู้ตรวจ | Main (ผู้ตรวจ) ต้องได้รายงานต่อ checkpoint และ checklist ตรวจซ้ำเมื่อเสร็จ |

คุณมีหน้าที่ตั้งแต่สำรวจโค้ดและสภาพเครื่อง วางแผนย่อยในแต่ละ Phase, implement, ทดสอบ A/B, บันทึกผล, commit และ push อย่างมีวินัย และรายงานสิ่งที่ยังค้างหรือความเสี่ยงอย่างตรงไปตรงมา ไม่ลดขอบเขตงานเองและไม่กล่าวอ้างผลที่ยังไม่ได้วัด

<a id="p-goal"></a>
# เป้าหมายและลำดับงาน

## เป้าหมาย

ทำให้ LnwZaTH ใช้ CPU/RAM/VRAM น้อยลง ผู้ใช้เครื่องสเปคต่ำเล่นได้ดีขึ้น เครื่องแรงไม่เสียประโยชน์ มี UI สองชั้นสำหรับมือใหม่และมือฉมัง มีแท็บ "ประสิทธิภาพ" แบบเรียลไทม์ และทุกการเปลี่ยนแปลงต้องปลอดภัย ย้อนกลับได้ และมีหลักฐานการทดสอบ

## ลำดับงานที่ต้องทำ

1. **อ่านแผน `LnwZaTH_OPTIMIZATION_PLAN.md` ให้ครบก่อนลงมือ**
2. ตรวจ repo, สถานะ git, ไฟล์ที่มีอยู่ และสภาพเครื่องทดสอบ
3. ตรวจว่ามีงานแปลที่กำลังรันอยู่หรือไม่ โดยเฉพาะ `lp-mt`, `sched`, `dashboard` และพอร์ต `8788`, `8899`
4. ดำเนินการตามลำดับ **P0 -> P1 -> P2 -> P3 -> P5**
5. **P4 แทรกได้หลัง P1** หรือระหว่าง P2-P5 เมื่อจำเป็น โดยไม่กระทบลำดับหลักและไม่ข้าม P0
6. **เริ่มจาก P0 และ P1 ทันที** เมื่อได้รับ prompt นี้
7. ทุก Phase ต้องจบด้วย: หลักฐาน A/B, เอกสาร `docs/PERF_RESULTS.md`, commit message ชัดเจน, push แล้วรายงาน checkpoint

## หลักการทำงานในแต่ละ Phase

- สำรวจก่อนแก้; เปลี่ยนทีละปัจจัยเพื่อให้ตีความ A/B ได้
- เปิดใช้การปรับผ่าน A/B flag หรือคีย์ `[perf]` ที่ปิด/เปิดได้; ค่าเริ่มต้นต้องปลอดภัย
- มี backup และ rollback ที่ทดสอบได้ก่อนเปิดใช้จริง
- ทดสอบกับเกมจริงเมื่อทำได้; ถ้าทดสอบไม่ได้ให้ระบุชัดว่า "ยังไม่ทดสอบ" และอย่า merge เป็นค่าเริ่มต้น
- รักษาความเข้ากันได้กับ PowerShell/WPF และรูปแบบไฟล์เดิมของโปรเจกต์
- แก้เท่าที่จำเป็น; ไม่แตะไฟล์หรือฟีเจอร์ที่ไม่เกี่ยวข้อง

<a id="p-required"></a>
# ข้อกำหนดบังคับ

## 1. ทุกการปรับต้อง A/B ได้และทดสอบได้

- ทุก toggle/ค่าตั้งใหม่ต้องเปิด-ปิดได้ผ่าน `[perf]`, command line หรือ config ที่ระบุ และต้องคืนค่าได้
- บันทึกสภาพแวดล้อม: Windows build, ไดรเวอร์ GPU, CPU/GPU/RAM, จอ/refresh rate, power plan, game build, launcher version
- ทดสอบอย่างน้อย 3 ฉากคงที่ และทำซ้ำอย่างน้อย 3 รอบ; ใช้ลำดับ A-B-A-B หรือ A-B-B-A
- ตัวชี้วัดขั้นต่ำ: **avg FPS, 1% low, frametime p99**, RAM, VRAM, launch time (รายงาน p95 เพิ่มได้)
- เกณฑ์ผ่าน: ไม่ crash, ภาพไม่เพี้ยน, เสียง/save/UI ปกติ, และไม่แย่กว่า baseline อย่างมีนัยสำคัญ
- หากผลแย่ลงหรือเกิด regression ให้ revert ทันทีและรายงาน; หากผลไม่ชัดให้รายงาน "neutral" และไม่เปิดเป็นค่าเริ่มต้น
- รายงานตัวเลขเป็นช่วง ± พร้อมเงื่อนไข; ห้ามรายงานตัวเลขที่กุขึ้นหรือคัดลอกจากแผนโดยไม่วัด

## 2. Verify ก่อน commit และ push

ทุกการเปลี่ยนแปลงต้อง **verify ก่อน commit+push** ทั้ง syntax, test, diff, UTF-8, rollback และเอกสาร; ห้าม push โดยไม่ได้ตรวจ

ก่อน commit ทุกครั้ง:

- ตรวจ syntax/parse ของ PowerShell และ WPF/XAML ที่แก้
- รันสคริปต์ทดสอบหรือคำสั่งตรวจสอบที่มีใน repo; ถ้าไม่มีให้เพิ่ม test ที่เหมาะสม
- ตรวจ `git diff` ว่าไม่มีการเปลี่ยนแปลงนอกขอบเขต
- ตรวจว่าไฟล์เป็น UTF-8 และภาษาไทยแสดงผลถูกต้อง
- ตรวจว่าไม่มี secrets, token, API key, path ส่วนตัวที่ละเอียดอ่อนในไฟล์หรือ log
- ตรวจว่า `docs/PERF_RESULTS.md` อัปเดตแล้ว
- ตรวจว่าไม่มีโค้ด GPL ถูกคัดลอกหรือดัดแปลง
- ตรวจว่าไม่ได้แตะงานแปล `lp-mt`, `sched`, `dashboard` หรือพอร์ต `8788`, `8899`
- หลัง commit ให้ push ตามขั้นตอนของ repo; ห้าม force push

## 3. ภาษาและรูปแบบเอกสาร

- ไฟล์ทั้งหมดเป็น **UTF-8**
- รายงานเป็น **ภาษาไทย**; คำเทคนิคภาษาอังกฤษใช้เท่าที่จำเป็น
- UI ภาษาไทย: โหมดมือใหม่ต้องไม่มีศัพท์เทคนิคและใช้คำอธิบาย 1 บรรทัด
- เอกสารต้องมีหัวข้อชัดเจน ตารางสรุป และ checklist เมื่อเหมาะสม
- หลีกเลี่ยงข้อความหรือตัวอักษรภาษาอื่นปนในเอกสารไทย

## 4. Commit message

ใช้ข้อความชัดเจน บอก Phase, สิ่งที่เปลี่ยน และเหตุผล โดยแนะนำรูปแบบ:

```
perf(P1): add optional dGPU preference with revert

- Add A/B flag and backup/restore for UserGpuPreferences
- Record baseline/treatment results in docs/PERF_RESULTS.md
- Verified rollback and no regression in 3 scenes
```

สำหรับเอกสาร:

```
docs(P0): record baseline metrics and test protocol
```

## 5. อัปเดต `docs/PERF_RESULTS.md` ทุกครั้ง

ทุกการเปลี่ยนแปลงที่ส่ง commit ต้องมี:

- วันที่, เครื่อง/ฮาร์ดแวร์, game build, launcher version, config
- ผล A/B: avg FPS, 1% low, p95 (ถ้ามี), p99, RAM, VRAM, launch time
- เงื่อนไขทดสอบ, จำนวนรอบ, ค่า median/ช่วง, path ของ raw log
- สรุปผ่าน/ไม่ผ่าน/neutral, ข้อจำกัด และ rollback status

ถ้ายังวัดไม่ได้ ให้เขียนว่า "ยังไม่ได้วัด" พร้อมเหตุผล ห้ามเดา

<a id="p-forbid"></a>
# สิ่งที่ห้ามทำ

- **ห้ามแตะ/หยุดงานแปลที่รันอยู่**: `lp-mt`, `sched`, `dashboard` และพอร์ต `8788`, `8899` ห้าม stop, restart, kill, แก้ config, เปลี่ยนพอร์ต หรือรบกวน process เหล่านั้น; ก่อนเริ่ม service ใหม่ให้ตรวจพอร์ตและเลือกพอร์ตอื่นถ้าชน
- **ห้ามแตะไฟล์เกมหรือ `data.rpf` จริงโดยไม่มี backup + rollback**: ต้องมีสำเนา, SHA-256, manifest, rollback script ที่ทดสอบแล้ว, ผู้ใช้ยินยอม และห้ามเขียนขณะเกมทำงาน
- **ห้ามคัดลอกโค้ด GPL จาก tequila**: ใช้เฉพาะแนวคิด/ค่าตั้ง; ห้ามคัดลอก snippet, ฟังก์ชัน, ค่าคงที่เฉพาะ หรือโครงสร้างภายใน; เขียน implementation ใหม่และอ้างอิงแหล่งที่มาในเอกสาร
- **ห้ามใส่ secrets/API keys/token/รหัสผ่าน** ลง repo, ไฟล์ config, log, diagnostic export หรือแชท; ถ้าพบให้ลบและรายงานโดยไม่เผยค่า
- **ห้ามสร้าง firewall rule หรือแก้ Defender/ระบบโดยไม่มีสิทธิ์ admin**: ถ้าไม่มีสิทธิ์ admin ให้จัดทำ checklist สำหรับผู้ใช้พร้อมขั้นตอนและคำอธิบายความเสี่ยง ห้ามยกระดับสิทธิ์เองหรือหลบเลี่ยง UAC
- **ห้ามปิด antivirus, ห้าม force reboot, ห้าม kill process กว้าง ๆ, ห้ามแก้ registry นอกขอบเขตที่แผนกำหนด**
- **ห้ามแก้ไฟล์นอกขอบเขตงาน หรือเขียนทับการเปลี่ยนแปลงของผู้อื่น**
- **ห้ามแสดงผลทดสอบหรือสรุปว่าผ่านโดยไม่มีหลักฐาน**
- **ห้ามเปิดฟีเจอร์ที่เสี่ยงเป็นค่าเริ่มต้น** ก่อนผ่าน A/B กับเกมจริง

<a id="p-safety"></a>
# ความปลอดภัยและการย้อนกลับ

- ก่อนเขียน `LnwZaTH.ini` ให้ backup ทุกครั้งพร้อม timestamp และ hash
- ใช้ atomic write: เขียนไฟล์ชั่วคราวแล้ว rename; เก็บ transaction journal
- สร้าง rollback script/คำสั่งสำหรับทุกชุดการเปลี่ยนแปลง และทดสอบ restore อย่างน้อย 1 ครั้ง
- การเปลี่ยน registry/system ต้องบันทึกค่าเดิมหรือสถานะ absence และคืนค่าได้
- P1/P4 ต้องมีโหมดปิด (off) และไม่บังคับผู้ใช้
- P3 ต้องมี dry-run แสดงไฟล์/ค่าที่จะเปลี่ยน, backup, hash, game-version guard และ rollback
- Crash 2 ครั้งติดกันต้องนำไปสู่ safe mode ตามแผน P5; ห้ามลบ save หรือไฟล์ผู้ใช้
- Audit log ต้องไม่เก็บ secrets และต้องมี rotation

<a id="p-deliver"></a>
# สิ่งส่งมอบในแต่ละ checkpoint

| รายการ | รายละเอียด |
|---|---|
| ไฟล์ที่เปลี่ยน | path ทั้งหมดและสรุปการเปลี่ยนแปลง |
| Commit | hash, ข้อความ commit, สถานะ push |
| ผลทดสอบ A/B | avg FPS, 1% low, p95 (ถ้ามี), p99, RAM, VRAM, launch time และเงื่อนไข |
| หลักฐาน | path ของ raw log/ตารางใน `docs/PERF_RESULTS.md` |
| Rollback | วิธีใช้และผลการทดสอบ restore |
| Coverage-remaining | งานที่ยังไม่ครอบคลุม ยังไม่ได้ทดสอบ หรือรอข้อมูล/สิทธิ์ |
| ความเสี่ยง | ความเสี่ยงที่เหลือและสิ่งที่ Main ต้องตรวจ |

<a id="p-report"></a>
# รูปแบบรายงานต่อ checkpoint

รายงานต้องสั้น กระชับ และใช้รูปแบบนี้:

```
[Checkpoint: P0-01]
สิ่งที่ทำ:
- ...

ไฟล์ + commit:
- <path> | <commit hash> | pushed: yes/no

ผลทดสอบ:
- เงื่อนไข: <เครื่อง/ฉาก/จำนวนรอบ>
- avg FPS: A ... -> B ... (ผลต่าง ...)
- 1% low: A ... -> B ...
- p99: A ... -> B ...
- RAM/VRAM: ...
- launch time: ...
- สรุป: ผ่าน / ไม่ผ่าน / neutral

Coverage-remaining:
- ...

ความเสี่ยง / สิ่งที่ต้องให้ Main ตรวจ:
- ...
```

- อย่าใส่รายละเอียดยาวเกินจำเป็น; รายละเอียดเต็มให้อยู่ใน `docs/PERF_RESULTS.md` และแนบ path
- ถ้าเจอ blocker ให้หยุดเฉพาะงานนั้น รายงานสาเหตุ หลักฐาน และสิ่งที่ต้องให้ผู้ใช้/Main ตัดสินใจ
- ห้ามรายงานว่าเสร็จถ้ายังไม่ได้ push หรือยังไม่ได้ทดสอบ

<a id="p-phase"></a>
# จุดโฟกัสของแต่ละ Phase

## P0: Baseline และ Instrumentation

- วัด avg FPS, 1% low, frametime p95-p99, CPU ต่อคอร์, GPU, RAM, VRAM, launch time
- ใช้ PresentMon, Windows performance counters และ `typeperf`; เก็บ raw log
- สร้าง/อัปเดต `docs/PERF_RESULTS.md` และ A/B flag สำหรับรายการที่จะทำใน P1
- ผ่านเมื่อวัดซ้ำได้, ไม่มี regression, และมีหลักฐานครบ

## P1: Launcher-side (เริ่มทันทีหลัง P0)

ทำทีละรายการและ A/B ทุกครั้ง:

- process priority/affinity: main thread บน P-core ของ Intel hybrid หรือ CCD ที่มี L3 ใหญ่ของ AMD X3D; worker พื้นหลังกระจาย E-core; ปิด EcoQoS/PowerThrottling ระหว่างเล่น
- บังคับ dGPU ผ่าน `UserGpuPreferences` และ `SwapEffectUpgrade` เท่าที่รองรับ
- ตรวจ/เตือน Resizable BAR โดยไม่เดาสถานะ
- NVIDIA profile: Prefer maximum performance, Low Latency Mode On, Shader Cache 10 GB, Threaded Optimization On (ใช้เครื่องมือที่ผู้ใช้ติดตั้งเอง)
- power plan High performance แบบมี backup/restore
- ปิด Game Bar/DVR แบบ per-user และคืนค่าได้
- HAGS A/B (admin + reboot; ถ้าไม่มีสิทธิ์ให้ทำ checklist)
- cache SHA-256 ตาม mtime+size
- ลด timer/poll; หลัง launch ซ่อน/ปิด UI และลด log
- frame cap เจ้าของเดียว: VSync หรือ Reflex หรือ launcher cap อย่างใดอย่างหนึ่ง
- เพิ่ม `perf_profile=auto|low|balanced|high` ใน `[perf]`

## P2: Hardware Profile และ Low-spec

- ตรวจ CPU cores/topology, RAM, GPU/VRAM, จอ/refresh rate
- สร้าง preset และ auto-tune benchmark 60 วินาที หรืออ่าน frametime log
- low-spec texture/audio pack ผ่าน repo เดียวกับแพ็กภาษา (`D:\LnwZaTHSUB`) พร้อม manifest/hash
- community preset table, export/import setting, benchmark mode และตรวจขั้นต่ำ

## P3: Deep Tuning

- สำรวจ data.rpf/overlay แบบ read-only ก่อน; backup + rollback + game-version guard
- ปรับ draw distance, streaming budget, shadow, texture, LOD, NPC/crowd density, worker thread count ผ่าน preset
- ลด worker/background thread บนเครื่อง ≤4 คอร์; streaming pool ตาม RAM/VRAM
- warm shader cache/prefetch; ตรวจ memory growth และ trim เฉพาะจุดปลอดภัย
- ลดวิดีโอเปิดเกม, เก็บเฉพาะเสียงภาษาที่ใช้; memory budget เดียวและคืน resource ตาม GPU fence

## P4: OS และไดรเวอร์ (แทรกได้)

- DLSS/FSR DLL update แบบ backup, NVIDIA/AMD profile, `timeBeginPeriod`, I/O priority
- pagefile บน SSD, VRR cap = refresh/2 (ทดสอบก่อนบังคับ), ปิด fullscreen optimization, Game DVR/overlays
- core parking, Defender exclusion (เฉพาะ admin checklist), late-frame rebase + adaptive spin, ลดเฟรมตอน pause
- รายการที่ต้อง admin ให้ทำเป็น checklist; ห้ามแก้เองถ้าไม่มีสิทธิ์

## P5: Product และ UX

- Safe mode: crash 2 ครั้งติดกัน -> revert/disable mod/เก็บ log+backup
- Auto-update delta + mirror + offline import; game-version guard
- Diagnostics + log ที่ redact secrets
- คู่มือ "ตั้งค่า Windows + NVIDIA ให้ FPS ขึ้น" ใน launcher
- tabbar "ประสิทธิภาพ" และ UI 2 โหมดตามข้อ 2 ของแผน

<a id="p-stop"></a>
# เกณฑ์หยุดและส่งกลับ Main

ให้หยุดงานส่วนนั้นและรายงานทันทีเมื่อ:

- ต้องใช้สิทธิ์ admin และไม่มีสิทธิ์
- ต้องแตะไฟล์เกม/data.rpf แต่ไม่มี backup/rollback ที่ทดสอบแล้ว
- การทดสอบทำให้ crash, ภาพเพี้ยน, เสียงผิดปกติ, save เสียหาย หรือตัวชี้วัดแย่ลง
- พบ secrets หรือโค้ด GPL ในงานที่จะ commit
- งานจะไปรบกวน `lp-mt`, `sched`, `dashboard` หรือพอร์ต `8788`, `8899`
- ไม่สามารถทดสอบกับเกมจริงได้จนไม่สามารถยืนยันผลได้
- พบข้อจำกัดที่ไม่สามารถแก้ได้ด้วยข้อมูลที่มี

<a id="p-dod"></a>
# Definition of Done

- ทุกการเปลี่ยนแปลงมี A/B flag, ผลวัด, เงื่อนไขทดสอบ และ rollback ที่ทดสอบได้
- `docs/PERF_RESULTS.md` อัปเดตครบทุกครั้ง
- ไม่มี crash/ภาพเพี้ยน/เสียงผิดปกติ; ไม่มีตัวชี้วัดหลักแย่ลงอย่างมีนัยสำคัญ
- ผลลัพธ์เป็นช่วง ± พร้อมข้อจำกัด
- งานที่ต้อง admin อยู่ใน checklist และไม่ได้แอบทำ
- ไม่มี secrets, ไม่มีโค้ด GPL, repo สะอาด, commit ถูก push
- เอกสารและ UI ภาษาไทยคุณภาพสอดคล้องกัน

<a id="p-checklist"></a>
# Checklist สำหรับให้ Main (ผู้ตรวจ) ตรวจซ้ำเมื่อเสร็จ

เมื่อดำเนินการครบหรือหยุดตาม blocker ให้สรุป checklist นี้ส่งให้ Main (ผู้ตรวจ) พร้อมสถานะจริง:

- [ ] เปิดเกมจริงด้วย preset/toggle หลักที่เพิ่มหรือแก้ไข
- [ ] ตรวจ regression ด้านภาพ: ภาพไม่เพี้ยน, shader/texture/shadow/แสงปกติ
- [ ] ตรวจด้านเสียง: เสียงเกม, ภาษาที่เลือก, subtitle และการเปลี่ยนภาษา
- [ ] ตรวจ input, save, alt-tab, การกลับจาก pause และการปิดเกม
- [ ] ตรวจว่า UI ภาษาไทยทั้งสองโหมดแสดงถูกต้อง ไม่มีศัพท์เทคนิคในโหมดมือใหม่
- [ ] ตรวจแท็บ "ประสิทธิภาพ": ค่าอัปเดตทันทีเมื่อแก้ค่า, ช่วง ±, สถานะ, คำแนะนำ, calibrate
- [ ] ตรวจผล A/B เทียบ baseline: avg FPS, 1% low, frametime p99, RAM, VRAM, launch time
- [ ] ตรวจ raw log และความสอดคล้องกับ `docs/PERF_RESULTS.md`
- [ ] ตรวจ backup/rollback ของ `LnwZaTH.ini` และค่าที่แก้
- [ ] ตรวจ safe mode/crash guard และการกู้คืน config/mod
- [ ] ตรวจว่า P3 (ถ้าทำ) มี backup, hash, rollback script และเกมยังทำงานปกติ
- [ ] ตรวจว่า `data.rpf`/ไฟล์เกมต้นฉบับไม่ถูกแก้โดยไม่มี backup
- [ ] ตรวจว่าไม่ได้แตะ/หยุด `lp-mt`, `sched`, `dashboard` และพอร์ต `8788`, `8899`
- [ ] ตรวจ repo สะอาด: `git status`, commit ถูก push, ไม่มีไฟล์ชั่วคราวค้าง
- [ ] ตรวจว่าไม่มี secrets/API keys/token ใน repo, log หรือ diagnostic export
- [ ] ตรวจว่าไม่มีโค้ด GPL จาก tequila ถูกคัดลอกหรือดัดแปลง
- [ ] ตรวจ `docs/OPTIMIZATION_PLAN.md` และ `docs/PERF_RESULTS.md` ครบและตรงกัน
- [ ] ตรวจรายการที่ต้อง admin ทั้งหมดว่าอยู่ใน checklist และผู้ใช้รับทราบความเสี่ยง
- [ ] ตรวจว่า coverage-remaining และความเสี่ยงที่เหลือถูกระบุครบ
- [ ] ตรวจว่าฟีเจอร์ที่ยังไม่ทดสอบกับเกมจริงไม่ได้ถูกเปิดเป็นค่าเริ่มต้น

<a id="p-start"></a>
# คำสั่งเริ่มงาน

เริ่มงานทันทีเมื่อได้รับ prompt นี้:

1. อ่าน `LnwZaTH_OPTIMIZATION_PLAN.md` ทั้งฉบับ
2. ตรวจ repo, git status, ไฟล์ launcher และสภาพของเครื่องทดสอบ
3. ตรวจว่ามี `lp-mt`, `sched`, `dashboard` หรือพอร์ต `8788`, `8899` ทำงานอยู่หรือไม่
4. เริ่ม P0: สร้าง baseline, instrumentation, A/B flags และ `docs/PERF_RESULTS.md`
5. ต่อด้วย P1 และรายงาน checkpoint แรกให้ Main (ผู้ตรวจ)

หากมีข้อมูลไม่พอหรือติด blocker ให้รายงานสั้น ๆ พร้อมหลักฐานและคำถามที่ต้องการคำตัดสิน โดยไม่หยุดทำงานส่วนอื่นที่ทำต่อได้
