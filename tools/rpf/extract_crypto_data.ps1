# extract_crypto_data.ps1 - pull the RPF9 archive cipher tables and per-family key
# schedules out of the game executable (read-only) so external tools can open the
# game's .rpf archives without any runtime patching or process-memory access.
#
# What it finds and writes (default output folder D:\tmp\rpf-tools\data):
#   keys.bin        n x 0x10F4 bytes: 4-byte family tag + 60 round-key words (0xF0)
#                   + 16 x 256 byte output S-boxes (0x1000). 22 blobs are written.
#   tables_candX.bin structurally valid 0x5000-byte cipher table candidates.
#                   Candidate 0 is the one the archives use; copy it to tables.bin
#                   (forge9 expects tables.bin next to keys.bin).
#
# The executable path is never printed and is not hard-coded: the game folder is
# read from LnwZaTH.ini (game_dir=) and the executable file name from
# LnwZaTH.ps1 ($GameExeName = '...'), or pass -GameDir / -ExeName yourself.
# The game folder and everything in it are opened read-only.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File extract_crypto_data.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File extract_crypto_data.ps1 -OutDir D:\tmp\out
[CmdletBinding()]
param(
    [string]$GameDir = '',
    [string]$ExeName = '',
    [string]$OutDir = 'D:\tmp\rpf-tools\data'
)
$ErrorActionPreference = 'Stop'

$ToolsDir = $PSScriptRoot
$LauncherDir = Split-Path -Parent (Split-Path -Parent $ToolsDir)

if ($GameDir -eq '') {
    $iniPath = Join-Path $LauncherDir 'LnwZaTH.ini'
    if (-not (Test-Path -LiteralPath $iniPath)) { throw ('LnwZaTH.ini not found next to the launcher: ' + $iniPath) }
    $iniLine = Get-Content -LiteralPath $iniPath | Where-Object { $_ -match '^game_dir=' } | Select-Object -First 1
    if (-not $iniLine) { throw 'game_dir= is not set in LnwZaTH.ini; pass -GameDir' }
    $GameDir = ($iniLine -replace '^game_dir=', '').Trim()
    if ($GameDir -eq '') { throw 'game_dir= is empty in LnwZaTH.ini; pass -GameDir' }
}
if ($ExeName -eq '') {
    $mainPs1 = Join-Path $LauncherDir 'LnwZaTH.ps1'
    if (-not (Test-Path -LiteralPath $mainPs1)) { throw ('LnwZaTH.ps1 not found: ' + $mainPs1) }
    $mainLine = Get-Content -LiteralPath $mainPs1 | Where-Object { $_ -match '\$GameExeName\s*=\s*''([^'']+)''' } | Select-Object -First 1
    if (-not $mainLine) { throw 'could not read $GameExeName from LnwZaTH.ps1; pass -ExeName' }
    $null = $mainLine -match '\$GameExeName\s*=\s*''([^'']+)'''
    $ExeName = $Matches[1]
}

$ExePath = Join-Path $GameDir $ExeName
if (-not (Test-Path -LiteralPath $ExePath)) { throw ('game executable not found in the game folder: ' + $ExeName) }
[void](New-Item -ItemType Directory -Path $OutDir -Force)

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;

public static class RpfKeyScan
{
    public static byte[] Load(string path) { return File.ReadAllBytes(path); }

    public static long[] FindAll(byte[] hay, byte b0, byte b1, byte b2, byte b3)
    {
        var res = new List<long>();
        int limit = hay.Length - 4;
        for (int i = 0; i <= limit; i++)
        {
            if (hay[i] == b0 && hay[i + 1] == b1 && hay[i + 2] == b2 && hay[i + 3] == b3) res.Add(i);
        }
        return res.ToArray();
    }

    public static bool IsPerm(byte[] d, int off, int len)
    {
        bool[] seen = new bool[256];
        for (int j = 0; j < len; j++) { byte v = d[off + j]; if (seen[v]) return false; seen[v] = true; }
        return true;
    }

    public static long[] FindTableBlocks(byte[] d)
    {
        var res = new List<long>();
        int n = d.Length;
        long[] p = new long[n + 1];
        long[] pq = new long[n + 1];
        long s = 0, sq = 0;
        for (int i = 0; i < n; i++) { int v = d[i]; s += v; sq += (long)v * v; p[i + 1] = s; pq[i + 1] = sq; }
        const long targetSum = 255L * 256 / 2;
        const long targetSq = 255L * 256 * 511 / 6;
        int limit = n - 0x5000;
        for (int i = 0; i <= limit; i++)
        {
            if (p[i + 256] - p[i] != targetSum) continue;
            if (pq[i + 256] - pq[i] != targetSq) continue;
            if (!IsPerm(d, i, 256)) continue;
            bool ok = true;
            for (int t = 1; t < 16 && ok; t++) if (!IsPerm(d, i + t * 0x100, 256)) ok = false;
            if (!ok) continue;
            for (int t = 0; t < 16 && ok; t++)
            {
                int b = i + 0x1000 + t * 0x400;
                var seenU = new HashSet<uint>();
                bool[][] lane = new bool[4][];
                for (int k = 0; k < 4; k++) lane[k] = new bool[256];
                for (int j = 0; j < 256 && ok; j++)
                {
                    int q = b + j * 4;
                    uint u = (uint)d[q] | ((uint)d[q + 1] << 8) | ((uint)d[q + 2] << 16) | ((uint)d[q + 3] << 24);
                    if (!seenU.Add(u)) { ok = false; break; }
                    for (int k = 0; k < 4; k++) { byte bv = d[q + k]; if (lane[k][bv]) { ok = false; break; } lane[k][bv] = true; }
                }
            }
            if (ok) res.Add(i);
        }
        return res.ToArray();
    }
}
'@

$bytes = [RpfKeyScan]::Load($ExePath)
Write-Output ("exe size = {0} (0x{0:X})" -f $bytes.Length)

# Cipher families the archives of this build use (4-byte tags at the start of each key blob).
$fams = [ordered]@{
    '8E9B3B4E' = @([byte]0x8E, [byte]0x9B, [byte]0x3B, [byte]0x4E)
    '7E533141' = @([byte]0x7E, [byte]0x53, [byte]0x31, [byte]0x41)
    '5DCE1827' = @([byte]0x5D, [byte]0xCE, [byte]0x18, [byte]0x27)
    '504F865E' = @([byte]0x50, [byte]0x4F, [byte]0x86, [byte]0x5E)
    '44AB246F' = @([byte]0x44, [byte]0xAB, [byte]0x24, [byte]0x6F)
    'FB4BF43F' = @([byte]0xFB, [byte]0x4B, [byte]0xF4, [byte]0x3F)
    'AA38AA57' = @([byte]0xAA, [byte]0x38, [byte]0xAA, [byte]0x57)
}
$allHits = New-Object System.Collections.Generic.List[object]
foreach ($fam in $fams.Keys) {
    $pat = [byte[]]$fams[$fam]
    $posList = [RpfKeyScan]::FindAll($bytes, $pat[0], $pat[1], $pat[2], $pat[3])
    Write-Output ("family {0}: {1} hit(s): {2}" -f $fam, $posList.Count, (($posList | Select-Object -First 40 | ForEach-Object { '0x{0:X}' -f $_ }) -join ' '))
    foreach ($off0 in $posList) { if ($off0 -gt 0x1000000 -and $off0 -lt 0x8000000) { $allHits.Add([pscustomobject]@{ Off = $off0; Fam = $fam }) } }
}
$sorted = @($allHits | Sort-Object Off)
Write-Output ('hits in 0x1000000..0x8000000: ' + (($sorted | ForEach-Object { '0x{0:X}({1})' -f $_.Off, $_.Fam }) -join ' '))

# Group hits into dense clusters (gap > 0x20000 starts a new cluster); the key table is the largest cluster.
$tableStart = $null; $bestCount = 0
$group = New-Object System.Collections.Generic.List[object]
$lastOff = -1000000
foreach ($hit in $sorted) {
    if (($hit.Off - $lastOff) -gt 0x20000) { $group = New-Object System.Collections.Generic.List[object] }
    $group.Add($hit); $lastOff = $hit.Off
    if ($group.Count -gt $bestCount) { $bestCount = $group.Count; $tableStart = [long]$group[0].Off }
}
if ($null -eq $tableStart) { throw 'key table start not found' }
Write-Output ("key table start = 0x{0:X} ({0})" -f $tableStart)

# The key table is 22 blobs of 0x1100 bytes; after the first one the blob starts 0x20 bytes in.
$blobs = New-Object System.Collections.Generic.List[byte]
$allValid = $true
for ($i = 0; $i -lt 22; $i++) {
    $off = [int]($tableStart + $i * 0x1100 + $(if ($i -ge 1) { 0x20 } else { 0 }))
    $fam = '{0:X2}{1:X2}{2:X2}{3:X2}' -f $bytes[$off], $bytes[$off + 1], $bytes[$off + 2], $bytes[$off + 3]
    $permOk = $true
    for ($t = 0; $t -lt 16 -and $permOk; $t++) { if (-not [RpfKeyScan]::IsPerm($bytes, $off + 0xF4 + $t * 0x100, 256)) { $permOk = $false } }
    $known = $fams.Contains($fam)
    Write-Output ("key[{0}] at 0x{1:X} family={2} known={3} outSboxPerm={4}" -f $i, $off, $fam, $known, $permOk)
    if (-not $known -or -not $permOk) { $allValid = $false }
    $tmp = New-Object 'byte[]' 0x10F4
    [Array]::Copy($bytes, $off, $tmp, 0, 0x10F4)
    $blobs.AddRange($tmp)
}
if (-not $allValid) { Write-Output 'WARNING: key table validation failed' }
[IO.File]::WriteAllBytes((Join-Path $OutDir 'keys.bin'), $blobs.ToArray())
Write-Output ("keys.bin written: {0} bytes" -f $blobs.Count)

$tblCands = [RpfKeyScan]::FindTableBlocks($bytes)
Write-Output ("candidate table blocks: {0}" -f $tblCands.Count)
$candIdx = 0
foreach ($candOff in $tblCands) {
    Write-Output ("cand[{0}] file offset 0x{1:X} ({1})" -f $candIdx, $candOff)
    $slice = New-Object 'byte[]' 0x5000
    [Array]::Copy($bytes, [int]$candOff, $slice, 0, 0x5000)
    [IO.File]::WriteAllBytes((Join-Path $OutDir ("tables_cand{0}.bin" -f $candIdx)), $slice)
    $candIdx++
}
Write-Output ('next: copy ' + (Join-Path $OutDir 'tables_cand0.bin') + ' to tables.bin (the archives use candidate 0)')
Write-Output 'SCAN DONE'
