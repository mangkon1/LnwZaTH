# po_set.ps1 - set msgstr for selected entries of a vicerpf PO file from a UTF-8 TSV
# TSV columns: table<TAB>hash<TAB>new text      (table = <name64>.zldbmt, hash = 0xXXXXXXXX)
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File po_set.ps1 -InPo in.po -Tsv edits.tsv -OutPo out.po
param(
    [Parameter(Mandatory = $true)][string]$InPo,
    [Parameter(Mandatory = $true)][string]$Tsv,
    [Parameter(Mandatory = $true)][string]$OutPo
)
$ErrorActionPreference = 'Stop'

$map = New-Object 'System.Collections.Generic.Dictionary[string,string]'
foreach ($raw in [IO.File]::ReadAllLines($Tsv, [Text.Encoding]::UTF8)) {
    $line = $raw.TrimEnd("`r")
    if ($line.Length -eq 0 -or $line.StartsWith('#')) { continue }
    $parts = $line.Split("`t")
    if ($parts.Length -lt 3) { throw ("bad TSV row: " + $line) }
    $hex = $parts[1]
    if ($hex.StartsWith('0x')) { $hex = '0x' + $hex.Substring(2).ToUpperInvariant() }
    $key = $parts[0] + '/' + $hex
    $map[$key] = $parts[2]
}
if ($map.Count -eq 0) { throw 'no edits in TSV' }

function ConvertTo-PoString([string]$text) {
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $text.ToCharArray()) {
        switch ($ch) {
            '"' { [void]$sb.Append('\"') }
            '\' { [void]$sb.Append('\\') }
            "`n" { [void]$sb.Append('\n') }
            "`r" { [void]$sb.Append('\r') }
            "`t" { [void]$sb.Append('\t') }
            default { [void]$sb.Append($ch) }
        }
    }
    return $sb.ToString()
}

$lines = [IO.File]::ReadAllLines($InPo, [Text.Encoding]::UTF8)
$done = New-Object 'System.Collections.Generic.HashSet[string]'
$curKey = $null
$inMsgstr = $false
for ($i = 0; $i -lt $lines.Length; $i++) {
    $ln = $lines[$i]
    if ($ln.StartsWith('msgctxt "')) {
        $curKey = $ln.Substring(9).TrimEnd('"')
        $inMsgstr = $false
        continue
    }
    if ($ln.StartsWith('msgid ')) { $inMsgstr = $false; continue }
    if ($ln.StartsWith('msgstr ')) {
        if ($null -ne $curKey -and $map.ContainsKey($curKey)) {
            if ($i + 1 -lt $lines.Length -and $lines[$i + 1].StartsWith('"')) { throw ("multi-line msgstr on a patched key (line " + ($i + 1) + ")") }
            $lines[$i] = 'msgstr "' + (ConvertTo-PoString $map[$curKey]) + '"'
            [void]$done.Add($curKey)
        }
        $inMsgstr = $true
        continue
    }
    if ($ln.Length -eq 0) { $curKey = $null; $inMsgstr = $false; continue }
    # continuation lines of a multi-line msgid/msgstr (the PO header has them) are left as they are
}
foreach ($k in $map.Keys) {
    if (-not $done.Contains($k)) { throw ("key not found in PO: " + $k) }
}
[IO.File]::WriteAllLines($OutPo, $lines, (New-Object System.Text.UTF8Encoding($false)))
Write-Output ("patched {0} entr(y/ies) -> {1}" -f $done.Count, $OutPo)
