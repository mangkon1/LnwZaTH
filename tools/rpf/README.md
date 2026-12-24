# tools\rpf — แกะ/แก้/แพ็กข้อความ localization ในคลัง .rpf (RPF9)

เครื่องมือในโฟลเดอร์นี้ช่วยดึงข้อความ localization (ซับ/เมนู/ข้อความในเกม) ออกจากคลัง `.rpf`
ของตัวเกม แก้ข้อความ แล้วแพ็กกลับเป็นคลังใหม่ **โดยไม่แตะไฟล์ต้นฉบับ** (อ่านอย่างเดียว +
เขียนผลลัพธ์ใหม่ลงโฟลเดอร์แยก)

> ไฟล์ในโฟลเดอร์นี้เป็นสคริปต์/เอกสารของ LnwZaTH ล้วนๆ ไม่มีไฟล์ของตัวเกมหรือไฟล์ที่สกัดจากตัวเกม
> และไม่ควร commit ไฟล์ผลลัพธ์ (`*.po`, `*.json`, `keys.bin`, `tables*.bin`, `*.rpf`)

## สิ่งที่ต้องมี (ดาวน์โหลดไว้ใน `D:\tmp\` เท่านั้น ไม่ติดตั้งลงระบบ)

| สิ่งที่ต้องมี | ที่มา | หมายเหตุ |
|---|---|---|
| vicerpf v0.9.8 (windows-x64) | https://github.com/0x000NULL/vicerpf/releases/tag/v0.9.8 | แตกไฟล์ไว้ที่ `D:\tmp\rpf-tools\vicerpf\vicerpf-v0.9.8-windows-x64\vicerpf.exe` |
| forge9 v0.2.0 (ทางเลือก ใช้วิเคราะห์/วิจัยตัว cipher) | https://github.com/nineforge0/forge9 | `D:\tmp\rpf-tools\forge9.exe` ต้องมี `--data-dir` ที่มี `keys.bin` + `tables.bin` |

zip ของ vicerpf v0.9.8: sha256 = `01629656fb641089729c09b0bc1877943507cedcb6e7145b6b042a827081f1d8`
(ตรวจกับ `SHA256SUMS` ในหน้า release ก่อนใช้)

ทั้งสองตัวเป็น open-source (MIT) และ **อ่านคีย์/ตารางถอดรหัสจาก exe ของตัวเกมของผู้ใช้เองตอนรัน**
(`vicerpf --exe <exe>` ค่าเริ่มต้นคือ exe ที่อยู่ในโฟลเดอร์เดียวกับคลัง) จึงไม่ต้องมีไฟล์คีย์เก็บไว้
และไม่ต้องอ่านหน่วยความจำของโปรเซสเกม

## สคริปต์ในโฟลเดอร์นี้

### `extract_crypto_data.ps1`
สแกน exe ของตัวเกมแบบอ่านอย่างเดียว เพื่อดึงข้อมูลถอดรหัสคลัง RPF9 ออกมาเป็นไฟล์สำหรับ forge9
(ชื่อ exe อ่านจาก `$GameExeName` ใน `LnwZaTH.ps1`, โฟลเดอร์เกมอ่านจาก `game_dir=` ใน `LnwZaTH.ini`
หรือส่ง `-GameDir` / `-ExeName` เองก็ได้)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File D:\LnwZaTH\tools\rpf\extract_crypto_data.ps1
# ผลลัพธ์ -> D:\tmp\rpf-tools\data\  (keys.bin, tables_cand0..8.bin)
# คัดลอก tables_cand0.bin เป็น tables.bin (ตัวที่คลังใช้จริง) แล้วส่งโฟลเดอร์นี้ให้ forge9 --data-dir
```

- `keys.bin` = 22 บล็อก × 0x10F4 ไบต์: แท็กตระกูล cipher 4 ไบต์ + round key 60 คำ (0xF0) + เอาต์พุต S-box 16×256 (0x1000)
- `tables_cand0.bin` = ตาราง cipher 0x5000 ไบต์ (16 อินพุต S-box + 16 T-table + 16 เอาต์พุต S-box)
- ต้องมี PowerShell 5.1 ขึ้นไป; ใช้เวลาไม่ถึงนาทีกับ exe ประมาณ 120 MB

### `po_set.ps1`
แพตช์ไฟล์ PO (ที่ `vicerpf lang export` สร้าง) จากตาราง TSV: `ตาราง<TAB>hash<TAB>ข้อความใหม่`
(col 1 = ชื่อไฟล์ตาราง เช่น `0691181643bace08.zldbmt`, col 2 = label hash `0x...`, col 3 = ข้อความใหม่ UTF-8)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File D:\LnwZaTH\tools\rpf\po_set.ps1 `
  -InPo  D:\tmp\subs-export\po\american.po `
  -Tsv   D:\LnwZaTH\tools\rpf\edits.example.tsv `
  -OutPo D:\tmp\subs-export\edit\american_test.po
```

`edits.example.tsv` เป็นตัวอย่าง 5 บรรทัดที่ใช้ทดสอบรอบแรก (แก้ข้อความอังกฤษสั้นลง/ยาวขึ้น + ข้อความไทย)
สคริปต์จะ error ถ้า key ใน TSV ไม่มีใน PO หรือบรรทัด `msgstr` เดิมเป็นแบบหลายบรรทัด

## ขั้นตอนใช้งานจริง (รันในโฟลเดอร์เกม)

ตั้งตัวแปรช่วยก่อน (ใน Bash ของ Git หรือ PowerShell ปรับตามสะดวก):

```bash
VP=/d/tmp/rpf-tools/vicerpf/vicerpf-v0.9.8-windows-x64/vicerpf.exe
# รันจากโฟลเดอร์เกม (ค่า game_dir ใน LnwZaTH.ini) แล้วใช้ path แบบ relative
```

1. ดูโครงสร้าง/รายการไฟล์ในคลัง
   ```bash
   "$VP" info data.rpf
   "$VP" ls data.rpf -r -l | head
   ```
2. ส่งออกข้อความทั้งภาษาที่ต้องการเป็น PO (repeat ต่อภาษา: `american german french italian spanish polish russian japanese korean chinesesimp chinesetrad brazilian mexican`)
   ```bash
   "$VP" lang export . american -o D:/tmp/subs-export/po/american.po
   ```
   หรือส่งออกเฉพาะคลังภาษาเป็น JSON รายตาราง (แก้ทีละ label ตรงๆ ได้)
   ```bash
   "$VP" convert data.rpf/data/lang/american_final.rpf -o D:/tmp/subs-export/json_en
   ```
3. แก้ข้อความ
   - ทาง PO: แก้ `edits.tsv` แล้วรัน `po_set.ps1` (ด้านบน) จากนั้น
     `"$VP" lang import . D:/tmp/subs-export/edit/american_test.po -o D:/tmp/subs-export/mod_en`
   - ทาง JSON: แก้ค่าใน `<ตาราง>.zldbmt.json` ในโฟลเดอร์ที่ `convert` เขียน แล้ววางในโครงเดียวกับ
     `mod_en\data.rpf\data\lang\american_final.rpf\<ตาราง>.zldbmt.json`
4. ตรวจ mod ก่อนแพ็ก
   ```bash
   "$VP" mod check . D:/tmp/subs-export/mod_en
   ```
5. แพ็กเป็นคลังโฟลเดอร์ทดสอบ (สร้าง `data.rpf` ใหม่ ~481 MB; **ไม่แตะต้นฉบับ**)
   ```bash
   "$VP" mod pack . D:/tmp/subs-export/mod_en -o D:/tmp/subs-export/repack
   # อ่านคลังจากโฟลเดอร์เกม (path `.`) จึงไม่ต้องระบุ --exe; ถ้าคลังต้นทางอยู่นอกโฟลเดอร์เกมให้เพิ่ม --exe "<path exe>"
   ```
   ทางเลือกสำหรับดูคลังภาษาเดี่ยวที่แพ็กแล้ว: `"$VP" extract D:/tmp/subs-export/repack/data.rpf --exe <exe> -p "*<name64 ของคลังภาษา>.rpf" -o <dir>`
6. ตรวจผล
   ```bash
   "$VP" verify D:/tmp/subs-export/repack/data.rpf --exe <exe> --data
   "$VP" diff <คลังต้นฉบับ> D:/tmp/subs-export/repack/data.rpf --exe <exe>
   ```

## ข้อควรรู้ / ข้อจำกัด

- **คลังโฟลเดอร์ภาษาไม่ได้ถูก mount แบบไฟล์หลวม** (โหลดผ่าน content changeset) — ต้องส่งมอบเป็น
  `data.rpf` ที่แพ็กใหม่ทั้งก้อน หรือใช้ mod loader (`vicerpf_mods.dll` จาก
  https://github.com/0x000NULL/vicerpf-modloader) ซึ่งปิดการตรวจ signature ให้
- คลังที่เขียนใหม่จะเก็บ TOC แบบไม่เข้ารหัสและ signature RSA เดิมไม่ตรงอีก (สร้างใหม่ไม่ได้) —
  ตัวเกมจะโหลดได้ผ่าน mod loader เท่านั้น ยังไม่ได้ทดสอบในเกมจริงในรอบนี้
- **แก้ข้อความให้ยาวไม่เกินเดิม = ปลอดภัยที่สุด** (เขียนทับในที่เดิม, ขนาดเอนทรีไม่เปลี่ยน, signature ใช้ได้ต่อ)
  ถ้าข้อความยาวขึ้นจนตารางต้องเพิ่มหน้า (page) ของสตริง อาจทำให้เกมแครชได้ (เอกสาร vicerpf ระบุว่า
  ตาราง `global` ภาษาอังกฤษที่มี 5 หน้าแครช, 4 หน้ายังไม่ทดสอบ) — ถ้าเลี่ยงได้ให้คงจำนวนหน้าเดิม
- label เป็นค่า hash joaat 32-bit (ไม่มีชื่อกำกับ); จะได้ชื่อต้องสร้าง name list เอง (`vicerpf names build`)
- `audio.rpf` ยังเปิดด้วย forge9 ไม่ได้ (คีย์ตระกูลนั้นกู้ไม่ได้) — ไม่เกี่ยวกับงาน localization
- `story000.rpf` มีคลังภาษาอีกชุด (~1,227 ตารางต่อภาษา) ยังไม่ได้ส่งออก
- คีย์/ตาราง/ไฟล์ที่สกัดได้เป็นข้อมูลที่ได้จากไฟล์ตัวเกม **ห้าม commit** เก็บไว้ใน `D:\tmp\` เท่านั้น
