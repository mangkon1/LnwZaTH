# LnwZaTH "Import game" check (included by LnwZaTH.ps1).
# Checks an existing game folder that the user already has; it never downloads anything.
# Returns a list of rows: Key, State ('pass' | 'fail' | 'warn' | 'info'), Required (bool), Text.
# The folder is saved as the game folder only when every required row passes.

$script:TtdbGraphicsRel = 'data\ttdb\graphics\ttdb_graphics.ttpf'
$script:TtdbGraphicsSize = 34411776
$script:ExpectedRpf = @('appdata0.rpf', 'common.rpf', 'levels.rpf')

function New-ImportRow([string]$key, [string]$state, [bool]$required, [string]$text) {
    return [pscustomobject]@{ Key = $key; State = $state; Required = $required; Text = $text }
}

function Format-GiB([double]$bytes) { return ('{0:0.#}' -f ($bytes / 1GB)) }

# Drive of a path: letter (D) or UNC root; plus free bytes and the physical disk behind it.
function Get-PathDriveInfo([string]$path) {
    $r = @{ Root = ''; Letter = ''; Free = [double]::NaN; Media = 'unknown'; Bus = ''; Name = ''; Network = $false }
    try {
        $full = [IO.Path]::GetFullPath($path)
        $driveRoot = [IO.Path]::GetPathRoot($full)
        $r.Root = $driveRoot
        if ($driveRoot -like '\\*') { $r.Network = $true; return $r }
        $r.Letter = $driveRoot.Substring(0, 1).ToUpperInvariant()
        try { $r.Free = [double](New-Object IO.DriveInfo($driveRoot)).AvailableFreeSpace } catch { }
        try {
            $disk = Get-Partition -DriveLetter $r.Letter -ErrorAction Stop | Get-Disk -ErrorAction Stop
            $pd = @(Get-PhysicalDisk -ErrorAction Stop | Where-Object { [string]$_.DeviceId -eq [string]$disk.Number }) | Select-Object -First 1
            if ($pd) {
                $r.Bus = [string]$pd.BusType; $r.Name = [string]$pd.FriendlyName
                if ($r.Bus -eq 'NVMe') { $r.Media = 'nvme' }
                elseif ([string]$pd.MediaType -eq 'SSD') { $r.Media = 'ssd' }
                elseif ([string]$pd.MediaType -eq 'HDD') { $r.Media = 'hdd' }
            }
        } catch { }
    } catch { }
    return $r
}

function Test-PathReadable([string]$dir) {
    try { [void][IO.Directory]::GetFileSystemEntries($dir) ; return $true } catch { return $false }
}

function Test-CanCreateFile([string]$dir) {
    $probe = Join-Path $dir ('.lnwzath-write-test-' + [guid]::NewGuid().ToString('N'))
    try {
        $fs = [IO.File]::Open($probe, 'CreateNew', 'Write', 'None'); $fs.Close()
        Remove-Item -LiteralPath $probe -Force
        return $true
    } catch {
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
        return $false
    }
}

# OneDrive / other sync clients: path under a known sync root, or cloud-file attributes
# (Offline 0x1000, RecallOnOpen 0x40000, RecallOnDataAccess 0x400000, Pinned 0x80000, Unpinned 0x100000).
function Get-SyncFolderInfo([string]$dir) {
    $roots = @()
    foreach ($v in 'OneDrive', 'OneDriveConsumer', 'OneDriveCommercial') { $p = [Environment]::GetEnvironmentVariable($v); if ($p) { $roots += $p.TrimEnd('\') } }
    foreach ($n in 'Dropbox', 'Google Drive', 'GoogleDrive', 'iCloudDrive', 'iCloud Drive') {
        if (-not $env:USERPROFILE) { break }
        $p = Join-Path $env:USERPROFILE $n; if (Test-Path -LiteralPath $p) { $roots += $p }
    }
    $full = try { [IO.Path]::GetFullPath($dir).TrimEnd('\') } catch { $dir }
    foreach ($r in $roots) {
        if ($full -ieq $r -or $full.StartsWith($r + '\', [StringComparison]::OrdinalIgnoreCase)) {
            return [pscustomobject]@{ Synced = $true; Root = $r; CloudFiles = 0 }
        }
    }
    $cloud = 0
    try {
        foreach ($f in [IO.Directory]::EnumerateFileSystemEntries($dir)) {
            $a = [int][IO.File]::GetAttributes($f)
            if ($a -band (0x1000 -bor 0x40000 -bor 0x400000)) { $cloud++ }
        }
    } catch { }
    return [pscustomobject]@{ Synced = ($cloud -gt 0); Root = $(if ($cloud -gt 0) { 'cloud files' } else { '' }); CloudFiles = $cloud }
}

function Test-ImportGame([string]$dir) {
    $rows = New-Object System.Collections.Generic.List[object]
    $dir = if ($dir) { $dir.Trim().TrimEnd('\') } else { '' }
    if (-not $dir -or -not (Test-Path -LiteralPath $dir -PathType Container)) {
        $rows.Add((New-ImportRow 'folder' 'fail' $true (T 'imp.folder_missing' $dir)))
        return $rows
    }
    $rows.Add((New-ImportRow 'folder' 'pass' $true (T 'imp.folder_ok' $dir)))

    # 1. The game executable.
    if (Test-Path -LiteralPath (Join-Path $dir $GameExeName) -PathType Leaf) {
        $rows.Add((New-ImportRow 'exe' 'pass' $true (T 'imp.exe_ok' $GameExeName)))
    } else {
        $rows.Add((New-ImportRow 'exe' 'fail' $true (T 'imp.exe_missing' $GameExeName)))
    }

    # 2. .rpf archives (in the folder and in data\).
    $rpf = @()
    foreach ($d in @($dir, (Join-Path $dir 'data'))) {
        if (Test-Path -LiteralPath $d -PathType Container) { $rpf += @(Get-ChildItem -LiteralPath $d -Filter '*.rpf' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) }
    }
    $rpf = @($rpf | Sort-Object -Unique)
    if ($rpf.Count -eq 0) {
        $rows.Add((New-ImportRow 'rpf' 'fail' $true (T 'imp.rpf_missing')))
    } else {
        $rows.Add((New-ImportRow 'rpf' 'pass' $true (T 'imp.rpf_ok' $rpf.Count)))
        $miss = @($script:ExpectedRpf | Where-Object { $rpf -notcontains $_ })
        if ($miss.Count -gt 0 -and $miss.Count -lt $script:ExpectedRpf.Count) { $rows.Add((New-ImportRow 'rpf_named' 'warn' $false (T 'imp.rpf_some_missing' ($miss -join ', ')))) }
    }

    # 3. data\ttdb\graphics\ttdb_graphics.ttpf (exact size 34,411,776 bytes in a complete folder).
    $ttpf = Join-Path $dir $script:TtdbGraphicsRel
    if (Test-Path -LiteralPath $ttpf -PathType Leaf) {
        $size = (Get-Item -LiteralPath $ttpf).Length
        if ($size -eq $script:TtdbGraphicsSize) { $rows.Add((New-ImportRow 'ttpf' 'pass' $true (T 'imp.ttpf_ok' $script:TtdbGraphicsRel))) }
        else { $rows.Add((New-ImportRow 'ttpf' 'warn' $false (T 'imp.ttpf_size' $script:TtdbGraphicsRel $size $script:TtdbGraphicsSize))) }
    } else {
        $rows.Add((New-ImportRow 'ttpf' 'fail' $true (T 'imp.ttpf_missing' $script:TtdbGraphicsRel)))
    }

    # 4. Title id from MicrosoftGame.config.
    $manifest = Join-Path $dir 'MicrosoftGame.config'
    $ids = @()
    if (Test-Path -LiteralPath $manifest -PathType Leaf) {
        try {
            foreach ($m in [regex]::Matches([IO.File]::ReadAllText($manifest), '<TitleId>\s*(?:0x)?([0-9A-Fa-f]{1,8})\s*</TitleId>')) {
                $ids += ('{0:X8}' -f [Convert]::ToUInt32($m.Groups[1].Value, 16))
            }
        } catch { }
    }
    $ids = @($ids | Sort-Object -Unique)
    if ($ids.Count -eq 0) {
        $rows.Add((New-ImportRow 'title' 'warn' $false (T 'imp.title_none' $DefaultTitleId)))
    } elseif ($ids -contains $DefaultTitleId) {
        $others = @($ids | Where-Object { $_ -ne $DefaultTitleId })
        $txt = T 'imp.title_ok' $DefaultTitleId
        if ($others.Count) { $txt += '  ' + (T 'imp.title_others' ($others -join ', ')) }
        $rows.Add((New-ImportRow 'title' 'pass' $true $txt))
    } else {
        $rows.Add((New-ImportRow 'title' 'fail' $true (T 'imp.title_other' ($ids -join ', ') $DefaultTitleId)))
    }

    # 5. Disk: free space and SSD / NVMe / HDD (warnings only).
    $gd = Get-PathDriveInfo $dir
    if ($gd.Network) {
        $rows.Add((New-ImportRow 'disk' 'warn' $false (T 'imp.disk_network' $gd.Root)))
    } else {
        $free = if ([double]::IsNaN($gd.Free)) { '?' } else { Format-GiB $gd.Free }
        $media = switch ($gd.Media) { 'nvme' { T 'imp.media_nvme' } 'ssd' { T 'imp.media_ssd' } 'hdd' { T 'imp.media_hdd' } default { T 'imp.media_unknown' } }
        $state = if ($gd.Media -eq 'hdd' -or $gd.Bus -eq 'USB') { 'warn' } else { 'info' }
        $rows.Add((New-ImportRow 'disk' $state $false (T 'imp.disk' $gd.Letter $media $(if ($gd.Name) { ' (' + $gd.Name + ')' } else { '' }) $free)))
        if ($gd.Media -eq 'hdd') { $rows.Add((New-ImportRow 'disk_hdd' 'warn' $false (T 'imp.disk_hdd'))) }
        if ($gd.Bus -eq 'USB') { $rows.Add((New-ImportRow 'disk_usb' 'warn' $false (T 'imp.disk_usb'))) }
        $ld = Get-PathDriveInfo $Root
        if (-not $ld.Network -and $ld.Letter -and $ld.Letter -ne $gd.Letter -and -not [double]::IsNaN($ld.Free)) {
            $rows.Add((New-ImportRow 'disk_lnw' 'info' $false (T 'imp.disk_lnw' $ld.Letter (Format-GiB $ld.Free))))
        }
    }

    # 6. Path issues.
    if ($dir -match '[^\x20-\x7E]') { $rows.Add((New-ImportRow 'path_ascii' 'warn' $false (T 'imp.path_nonascii'))) }
    else { $rows.Add((New-ImportRow 'path_ascii' 'pass' $false (T 'imp.path_ascii_ok'))) }
    if ($dir.Length -gt 120) { $rows.Add((New-ImportRow 'path_len' 'warn' $false (T 'imp.path_long' $dir.Length))) }

    if (Test-PathReadable $dir) { $rows.Add((New-ImportRow 'perm_read' 'pass' $true (T 'imp.read_ok'))) }
    else { $rows.Add((New-ImportRow 'perm_read' 'fail' $true (T 'imp.read_fail'))) }
    if (Test-CanCreateFile $dir) { $rows.Add((New-ImportRow 'perm_write' 'pass' $false (T 'imp.write_ok'))) }
    else { $rows.Add((New-ImportRow 'perm_write' 'warn' $false (T 'imp.write_fail'))) }

    $sync = Get-SyncFolderInfo $dir
    if ($sync.Synced) { $rows.Add((New-ImportRow 'sync' 'warn' $false (T 'imp.sync' $sync.Root))) }
    else { $rows.Add((New-ImportRow 'sync' 'pass' $false (T 'imp.sync_ok'))) }
    return $rows
}

function Test-ImportPassed($rows) {
    return (@($rows | Where-Object { $_.Required -and $_.State -eq 'fail' }).Count -eq 0)
}

function Format-ImportRows($rows) {
    $out = @()
    foreach ($r in $rows) {
        $mark = switch ($r.State) { 'pass' { [string][char]0x2714 } 'fail' { [string][char]0x2716 } 'warn' { [string][char]0x26A0 } default { [string][char]0x2022 } }
        $req = if ($r.Required) { T 'imp.required' } else { '' }
        $out += ('{0}  {1}{2}' -f $mark, $r.Text, $req)
    }
    return $out
}
