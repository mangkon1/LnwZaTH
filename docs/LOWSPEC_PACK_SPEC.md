# สเปก low-spec pack (Phase 2)

เอกสารนี้อธิบายรูปแบบแพ็กเครื่องสเปคต่ำสำหรับ LnwZaTH และเครื่องมือที่มากับ repo
แพ็กต้องเผยแพร่ผ่าน repo เดียวกับแพ็กภาษา (`D:\LnwZaTHSUB`) และห้ามรวมสินทรัพย์เกมที่มีลิขสิทธิ์โดยไม่ได้รับอนุญาต

## รูปแบบโฟลเดอร์แพ็ก

```
<pack-id>\
  manifest.json
  <ไฟล์ของแพ็ก...>
```

`manifest.json` (schema `lnwzath-lowspec-pack-1`) ผลิตโดย `tools\perf\New-LnwLowSpecPack.ps1`:

```json
{
  "schema": "lnwzath-lowspec-pack-1",
  "id": "lowtex-vram4",
  "kind": "texture",
  "version": "1.0.0",
  "game_build": "1.0.0.0",
  "description": "...",
  "uninstall": "Delete the pack folder and restore the backup ...",
  "created": "2026-12-27T23:00:00",
  "total_bytes": 12345,
  "files": [ { "path": "relative/file.ext", "bytes": 123, "sha256": "..." } ]
}
```

- `kind`: `texture` | `audio` | `config`
- `game_build`: ต้องตรงกับ build ของเกมก่อนติดตั้ง (เว้นว่าง = ไม่ตรวจ)
- `files[].path` ต้องเป็น path สัมพัทธ์ ไม่มี `..` และไม่อยู่ในโฟลเดอร์ระบบ
- ทุกไฟล์ต้องมี SHA-256 ใน manifest

## การสร้างแพ็ก (สำหรับผู้เผยแพร่)

```powershell
.\tools\perf\New-LnwLowSpecPack.ps1 -Id lowtex-vram4 -Kind texture -Version 1.0.0 `
    -GameBuild 1.0.0.0 -SourceDir .\pack_files -OutDir .\dist\lowtex-vram4 `
    -Description "Texture pack for 4-6 GB VRAM cards"
```

จากนั้นอัปโหลดโฟลเดอร์ `dist\lowtex-vram4` พร้อมคำนวณ hash ของ `manifest.json` ลง `packs\index.json` ใน `D:\LnwZaTHSUB`
(รูปแบบเดียวกับแพ็กภาษา) และให้ผู้ตรวจ (moderator) อนุมัติก่อนเผยแพร่

## การติดตั้ง / ถอน (ฝั่งผู้ใช้)

```powershell
# ดูสิ่งที่จะเปลี่ยนอย่างเดียว
.\tools\perf\Install-LnwLowSpecPack.ps1 -PackDir .\dist\lowtex-vram4 -GameDir "C:\Games\..." -WhatIf

# ติดตั้ง (เกมต้องปิดอยู่; สำรองไฟล์เดิมไว้ที่ backups\packs\<id>-<เวลา>)
.\tools\perf\Install-LnwLowSpecPack.ps1 -PackDir .\dist\lowtex-vram4 -GameDir "C:\Games\..."

# ถอน/คืนไฟล์เดิมจาก backup ล่าสุด
.\tools\perf\Install-LnwLowSpecPack.ps1 -PackDir .\dist\lowtex-vram4 -GameDir "C:\Games\..." -Uninstall
```

ตัวติดตั้งจะตรวจ hash ของทุกไฟล์ก่อนเขียน (ถ้าไม่ตรงจะไม่เขียนอะไรเลย), ไม่แตะไฟล์เกมต้นฉบับโดยไม่มี backup,
และไม่ทำงานขณะ `game_scarlett_master.exe` กำลังรัน

## ข้อจำกัดที่ต้องรู้
- repo นี้ไม่มีไฟล์ texture/audio ของเกม จึงยังไม่มีแพ็กจริงใน `D:\LnwZaTHSUB` — ทำได้เฉพาะเครื่องมือ/สเปก
- แพ็ก `audio` ที่ลบเสียงภาษาอื่นต้องทดสอบว่า subtitle/เสียงบรรยายยังทำงาน
- ห้ามใช้แพ็กเพื่อหลบเลี่ยง DRM หรือแจกจ่ายไฟล์เกม
