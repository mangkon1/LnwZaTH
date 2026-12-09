<#
  LnwZaTH: the game's data\<title id>\settings.ini, read and written without
  losing anything. Dot-sourced by LnwZaTH.ps1.

  - Every line is kept as it is (comments, blank lines, order, spacing, inline
    comments, line endings, encoding); only the value part of a changed key is
    replaced. A key that is not in the file yet is added to its section.
  - settings.ini.original : the file as it was before LnwZaTH first wrote it
    (made once; an older settings.ini.lnwzath-backup is renamed to it).
  - lnwzath-backups\settings-<time>.ini : a copy taken before every write
    (the newest settings_backup_keep are kept). "Undo last change" puts the
    newest one back and removes it, so pressing it again goes further back.
#>

$OriginalMissingMark = '; LnwZaTH: there was no settings.ini before the first change.'

function Read-SettingsCatalog([string]$path) {
    $cat = [ordered]@{}
    if (-not (Test-Path -LiteralPath $path)) { return $cat }
    foreach ($line in [IO.File]::ReadAllLines($path)) {
        if ($line.StartsWith(';') -or $line.Trim() -eq '') { continue }
        $f = $line.Split('|')
        if ($f.Count -lt 6) { continue }
        $values = if ($f[3]) { @($f[3].Split(',')) } else { @() }
        $cat[$f[1]] = [pscustomobject]@{ Section = $f[0]; Key = $f[1]; Label = $f[2]; Values = $values; Env = $f[4]; About = ($f[5..($f.Count - 1)] -join '|') }
    }
    return $cat
}

# A parsed file: its lines, newline, encoding, whether it ended with a newline.
function Read-SettingsFile([string]$file) {
    $doc = [pscustomobject]@{ Path = $file; Exists = $false; Lines = (New-Object System.Collections.Generic.List[string]); NewLine = "`r`n"; Encoding = (New-Object System.Text.UTF8Encoding($false)); TrailingNewLine = $true }
    if (-not (Test-Path -LiteralPath $file)) { return $doc }
    $bytes = [IO.File]::ReadAllBytes($file)
    $doc.Exists = $true
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $doc.Encoding = New-Object System.Text.UTF8Encoding($true); $text = [Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3) }
    elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) { $doc.Encoding = New-Object System.Text.UnicodeEncoding($false, $true); $text = [Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2) }
    elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) { $doc.Encoding = New-Object System.Text.UnicodeEncoding($true, $true); $text = [Text.Encoding]::BigEndianUnicode.GetString($bytes, 2, $bytes.Length - 2) }
    else { $text = [Text.Encoding]::UTF8.GetString($bytes) }
    if ($text.Contains("`r`n")) { $doc.NewLine = "`r`n" } elseif ($text.Contains("`n")) { $doc.NewLine = "`n" }
    $doc.TrailingNewLine = ($text.Length -eq 0 -or $text.EndsWith("`n"))
    $parts = $text -split "`r?`n"
    $count = $parts.Count; if ($doc.TrailingNewLine -and $count -gt 0) { $count-- }
    for ($i = 0; $i -lt $count; $i++) { $doc.Lines.Add($parts[$i]) }
    return $doc
}

function Get-SettingsText($doc) {
    $t = ($doc.Lines -join $doc.NewLine)
    if ($doc.TrailingNewLine -and $doc.Lines.Count -gt 0) { $t += $doc.NewLine }
    return $t
}

# key = value  [; comment]   ->  prefix, value, suffix (value never holds ; or #).
$SettingLine = '^(?<pre>\s*(?<key>[A-Za-z0-9_.\-]+)\s*=[ \t]*)(?<val>[^;#]*?)(?<post>\s*(?:[;#].*)?)$'

# Entries: key -> @{ Value; Section; Line } (the last line of a key wins, as when read twice).
function Get-SettingsEntries($doc) {
    $map = [ordered]@{}; $section = ''
    for ($i = 0; $i -lt $doc.Lines.Count; $i++) {
        $l = $doc.Lines[$i]
        if ($l -match '^\s*\[(?<s>[^\]]+)\]\s*$') { $section = $Matches['s'].Trim().ToLowerInvariant(); continue }
        $t = $l.TrimStart(); $t = $t.TrimStart([char]0xFEFF)
        if ($t.StartsWith(';') -or $t.StartsWith('#')) { continue }
        $m = [regex]::Match($l.TrimStart([char]0xFEFF), $SettingLine)
        if ($m.Success) { $map[$m.Groups['key'].Value] = [pscustomobject]@{ Value = $m.Groups['val'].Value.Trim(); Section = $section; Line = $i } }
    }
    return $map
}

# Sets key to value in the parsed file (every line of that key); adds it to
# $section when missing. $null removes the key's lines.
function Set-SettingValue($doc, [string]$key, $value, [string]$section = 'picture') {
    $hit = $false
    for ($i = $doc.Lines.Count - 1; $i -ge 0; $i--) {
        $m = [regex]::Match($doc.Lines[$i], $SettingLine)
        if (-not $m.Success -or $m.Groups['key'].Value -ne $key) { continue }
        $t = $doc.Lines[$i].TrimStart(); if ($t.StartsWith(';') -or $t.StartsWith('#')) { continue }
        $hit = $true
        if ($null -eq $value) { $doc.Lines.RemoveAt($i) }
        else { $doc.Lines[$i] = $m.Groups['pre'].Value + $value + $m.Groups['post'].Value }
    }
    if ($hit -or $null -eq $value) { return }
    if (-not $section) { $section = 'picture' }
    # After the last line of the section, or a new section at the end.
    $in = $false; $at = -1
    for ($i = 0; $i -lt $doc.Lines.Count; $i++) {
        if ($doc.Lines[$i] -match '^\s*\[(?<s>[^\]]+)\]\s*$') { $in = ($Matches['s'].Trim() -ieq $section); if ($in) { $at = $i + 1 }; continue }
        if ($in -and $doc.Lines[$i].Trim() -ne '') { $at = $i + 1 }
    }
    if ($at -lt 0) {
        if ($doc.Lines.Count -gt 0 -and $doc.Lines[$doc.Lines.Count - 1].Trim() -ne '') { $doc.Lines.Add('') }
        $doc.Lines.Add("[$section]"); $at = $doc.Lines.Count
    }
    $doc.Lines.Insert($at, "$key = $value")
}

function Get-BackupDir([string]$file) { return (Join-Path (Split-Path -Parent $file) 'lnwzath-backups') }

# The one-time original copy (and the older backup name moved to it).
function Save-OriginalSettings([string]$file) {
    $orig = $file + '.original'
    if (Test-Path -LiteralPath $orig) { return }
    $old = $file + '.lnwzath-backup'
    if (Test-Path -LiteralPath $old) { Move-Item -LiteralPath $old -Destination $orig; return }
    $dir = Split-Path -Parent $file
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (Test-Path -LiteralPath $file) { Copy-Item -LiteralPath $file -Destination $orig }
    else { [IO.File]::WriteAllText($orig, $OriginalMissingMark + "`r`n") }
}

function Save-SettingsBackup([string]$file, [int]$keep) {
    if (-not (Test-Path -LiteralPath $file)) { return }
    $dir = Get-BackupDir $file
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Copy-Item -LiteralPath $file -Destination (Join-Path $dir ('settings-{0}.ini' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff')))
    Get-ChildItem -LiteralPath $dir -Filter 'settings-*.ini' -File | Sort-Object Name -Descending | Select-Object -Skip ([math]::Max(1, $keep)) |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue }
}

# Writes the parsed file whole (beside, then moved over), after the original
# copy and a timestamped backup. Returns $false when nothing changed.
function Save-SettingsFile($doc, [int]$keep = 20) {
    $text = Get-SettingsText $doc
    if (Test-Path -LiteralPath $doc.Path) {
        $now = Get-SettingsText (Read-SettingsFile $doc.Path)
        if ($now -ceq $text) { return $false }
    }
    Save-OriginalSettings $doc.Path
    Save-SettingsBackup $doc.Path $keep
    $tmp = $doc.Path + '.tmp'
    [IO.File]::WriteAllText($tmp, $text, $doc.Encoding)
    Move-Item -LiteralPath $tmp -Destination $doc.Path -Force
    return $true
}

# Sets several keys at once ($values: key -> value, $null removes); returns the keys changed.
function Update-GameSettings([string]$file, $values, $catalog, [int]$keep = 20) {
    $doc = Read-SettingsFile $file
    $before = Get-SettingsEntries $doc
    $changed = @()
    foreach ($k in $values.Keys) {
        $v = $values[$k]
        $old = if ($before.Contains($k)) { $before[$k].Value } else { $null }
        if ($old -ceq $v) { continue }
        $section = if ($catalog -and $catalog.Contains($k)) { $catalog[$k].Section } elseif ($before.Contains($k)) { $before[$k].Section } else { 'picture' }
        Set-SettingValue $doc $k $v $section
        $changed += $k
    }
    if ($changed.Count -gt 0) { [void](Save-SettingsFile $doc $keep) }
    return , $changed
}

function Get-OriginalEntries([string]$file) {
    $orig = $file + '.original'
    if (-not (Test-Path -LiteralPath $orig)) { $orig = $file + '.lnwzath-backup' }
    if (-not (Test-Path -LiteralPath $orig)) { return $null }
    return (Get-SettingsEntries (Read-SettingsFile $orig))
}

function Test-OriginalWasMissing([string]$file) {
    $orig = $file + '.original'
    if (-not (Test-Path -LiteralPath $orig)) { return $false }
    $first = [IO.File]::ReadAllLines($orig) | Select-Object -First 1
    return ($first -eq $OriginalMissingMark)
}

# Restore original (all): the file exactly as it was before LnwZaTH's first write.
function Restore-OriginalSettings([string]$file, [int]$keep = 20) {
    $orig = $file + '.original'
    if (-not (Test-Path -LiteralPath $orig)) { $orig = $file + '.lnwzath-backup' }
    if (-not (Test-Path -LiteralPath $orig)) { return 'There is no original copy yet: LnwZaTH has not changed settings.ini.' }
    Save-SettingsBackup $file $keep
    if (Test-OriginalWasMissing $file) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
        return 'Restored: settings.ini removed (there was none before). The game writes a fresh one at its next start.'
    }
    Copy-Item -LiteralPath $orig -Destination $file -Force
    return 'Restored settings.ini to the original copy (the current one was backed up first).'
}

# Undo last change: the newest timestamped backup back in place, then that backup removed.
function Undo-LastSettingsChange([string]$file) {
    $dir = Get-BackupDir $file
    $last = if (Test-Path -LiteralPath $dir) { Get-ChildItem -LiteralPath $dir -Filter 'settings-*.ini' -File | Sort-Object Name -Descending | Select-Object -First 1 } else { $null }
    if (-not $last) { return 'Nothing to undo: no backup in lnwzath-backups\.' }
    Copy-Item -LiteralPath $last.FullName -Destination $file -Force
    Remove-Item -LiteralPath $last.FullName -Force
    return ('Undone: settings.ini is back to the copy from {0}.' -f $last.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'))
}
