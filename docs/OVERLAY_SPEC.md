# สเปก overlay และแนวทาง P3 (data.rpf / overlay) — ยังไม่แก้ไฟล์เกม

เอกสารนี้กำหนดแนวทางที่ปลอดภัยสำหรับ Phase 3 ของแผน LnwZaTH
**ค่าเริ่มต้น: ปิดทั้งหมด** — ไม่มีโค้ดใน repo นี้ที่แก้ `data.rpf` หรือไฟล์เกม

## 1. สิ่งที่ทำแล้ว (read-only)

- `LnwZaTH.cmd -NoGui -ScanGame auto` (หรือ `-ScanGame "C:\Games\..."`) เรียก `Invoke-LnwGameArchiveScan`
  - อ่านรายชื่อ `*.rpf` ในโฟลเดอร์เกมและ `data\` เท่านั้น
  - บันทึกขนาด / เวลา / SHA-256 (ไฟล์เกิน 100 MB จะข้ามการ hash)
  - เขียน mapping ฉบับร่าง `docs\perf\game_tables.<build>.json` (`candidate_settings` ทุกรายการเป็น `not_applied`)
  - ไม่เปิด archive เพื่อเขียน และไม่แก้ไฟล์ใด ๆ ในโฟลเดอร์เกม
- `tools\perf\New-LnwOverlay.ps1` สร้างโฟลเดอร์ overlay + `overlay-manifest.json`
  (`enabled_by_default=false`, `game_build`, hash ของ archive, hash ของไฟล์ทุกไฟล์)

## 2. รูปแบบ overlay

```
<OverlayId>\
  overlay-manifest.json
  <ไฟล์ overlay...>
```

```json
{
  "schema": "lnwzath-overlay-1",
  "id": "shadows-low",
  "game_build": "1.0.0.0",
  "archives": [ { "name": "data.rpf", "bytes": 123, "sha256": "..." } ],
  "enabled_by_default": false,
  "dry_run_required": true,
  "backup_required": true,
  "files": [ { "path": "...", "bytes": 1, "sha256": "..." } ]
}
```

## 3. กฎก่อนใช้งาน overlay ใด ๆ (บังคับ)

1. **Game-version guard**: `game_build` และ hash ของ archive ต้องตรงกับ manifest (`Test-LnwGameVersionGuard` / `-ScanGame`) ถ้าไม่ตรงให้ปิดฟีเจอร์อัตโนมัติ
2. **Dry-run ก่อน**: แสดงรายการไฟล์/ค่าที่จะเปลี่ยนและผลกระทบให้ผู้ใช้เห็น
3. **Backup**: คัดลอกไฟล์ต้นฉบับ + SHA-256 + manifest ลง `backups\game\` ก่อนเขียน และมี rollback script
4. **ไม่เขียนขณะเกมทำงาน** และไม่แจกจ่ายไฟล์เกม/archive ที่ดัดแปลง
5. **ค่าเริ่มต้นปิด** จนกว่าจะผ่านการทดสอบ 3 ฉาก × 3 รอบ (A/B) และบันทึกใน `docs\PERF_RESULTS.md`

## 4. ค่าที่เป็นเป้าหมายของ P3 (ยังไม่ปรับ)

| ค่า | คีย์ที่เกี่ยวข้อง | สถานะ |
|---|---|---|
| draw distance | `object_detail_distance` | ยังไม่ทดสอบ / not_applied |
| streaming budget | `streaming_budget_mb` | ยังไม่ทดสอบ / not_applied |
| shadow / texture / LOD | `shadow_tier`, `texture_tier`, `resolution_scale` | ยังไม่ทดสอบ / not_applied |
| NPC/crowd density | `crowd_density` | ยังไม่ทดสอบ / not_applied |
| worker threads บนเครื่อง ≤4 คอร์ | `perf_mode`, `play_workers` | ค่าใน launcher เดิมมีอยู่; P3 ยังไม่ปรับ |
| memory growth / trim / warm shader cache | — | ยังไม่ทำ (ต้องมีเซสชันยาว 60 นาที + log) |

## 5. ขั้นตอน manual ที่ยังต้องทำกับเกมจริง

```powershell
# 1) สแกน read-only
LnwZaTH.cmd -NoGui -ScanGame auto

# 2) สร้าง overlay จากไฟล์ที่คุณมีสิทธิ์ (ตัวอย่าง)
.\tools\perf\New-LnwOverlay.ps1 -OverlayId test-overlay -SourceDir .\my_overlay_files -GameDir "C:\Games\..." -OutDir .\dist\test-overlay
```
จากนั้นต้องทดสอบ overlay แยกกับสำเนาเกม + backup + rollback และบันทึกผลก่อนเปิดใช้
