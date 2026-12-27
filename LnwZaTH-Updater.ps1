<#
  LnwZaTH launcher self-update (Windows PowerShell 5.1+).
  On startup the launcher asks GitHub whether mangkon1/LnwZaTH has a newer commit on the
  configured branch. When it has, a notice is shown and the launcher updates itself right
  away (no confirmation), then restarts. User settings, backups and logs are never touched.
  Any network, download or extraction problem is logged and the current version keeps running.
  Skip with -NoAutoUpdate or the environment variable LNWZATH_NO_AUTO_UPDATE=1.
#>

# ---------------------------------------------------------------- one place to configure
$script:LnwUpdRepo        = 'mangkon1/LnwZaTH'
$script:LnwUpdBranch      = 'lnwzath-rx9060xt'
$script:LnwUpdTimeoutSec  = 5
$script:LnwUpdApiBase     = 'https://api.github.com'
$script:LnwUpdArchiveBase = 'https://github.com'
$script:LnwUpdStateName   = '.lnwzath-version.json'
# Top-level folders that hold user data or runtime output: never written by an update.
$script:LnwUpdKeepDirs    = @('backups', 'logs', 'data', 'cache', 'cache.prev', 'bin', 'mods', '.git')

function Write-LnwUpdateLog([string]$Root, [string]$Message) {
    try {
        $dir = Join-Path $Root 'logs'
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        $line = "{0} {1}`r`n" -f (Get-Date -Format 's'), $Message
        [IO.File]::AppendAllText((Join-Path $dir 'updater.log'), $line, (New-Object System.Text.UTF8Encoding($true)))
    } catch { }
}

function Enable-LnwUpdateTls {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    } catch { }
}

# GET text with a hard timeout. Returns $null on any failure (offline, 404, rate limit, timeout).
function Get-LnwUpdateText([string]$Url, [int]$TimeoutSec) {
    try {
        Enable-LnwUpdateTls
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Method = 'GET'
        $req.UserAgent = 'LnwZaTH-Updater'
        $req.Accept = 'application/vnd.github+json'
        $req.Timeout = [Math]::Max(1, $TimeoutSec) * 1000
        $req.ReadWriteTimeout = [Math]::Max(1, $TimeoutSec) * 1000
        $resp = $req.GetResponse()
        try {
            $reader = New-Object System.IO.StreamReader($resp.GetResponseStream())
            try { return $reader.ReadToEnd() } finally { $reader.Close() }
        } finally { $resp.Close() }
    } catch { return $null }
}

function Save-LnwUpdateFile([string]$Url, [string]$Path, [int]$TimeoutSec) {
    try {
        Enable-LnwUpdateTls
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Method = 'GET'
        $req.UserAgent = 'LnwZaTH-Updater'
        $req.AllowAutoRedirect = $true
        # The archive download may be slower than the version check.
        $req.Timeout = [Math]::Max(1, $TimeoutSec) * 1000
        $req.ReadWriteTimeout = [Math]::Max(4, $TimeoutSec) * 6000
        $resp = $req.GetResponse()
        try {
            $inStream = $resp.GetResponseStream()
            $outStream = [IO.File]::Create($Path)
            try { $inStream.CopyTo($outStream) } finally { $outStream.Close() }
        } finally { $resp.Close() }
        return ((Test-Path -LiteralPath $Path) -and ((Get-Item -LiteralPath $Path).Length -gt 0))
    } catch { return $false }
}

# Latest commit of the branch: sha + committer date. $null when GitHub cannot be reached.
function Get-LnwUpdateRemote([string]$Repo, [string]$Branch, [int]$TimeoutSec, [string]$ApiBase) {
    if (-not $ApiBase) { $ApiBase = $script:LnwUpdApiBase }
    $url = '{0}/repos/{1}/commits/{2}' -f $ApiBase.TrimEnd('/'), $Repo, $Branch
    $text = Get-LnwUpdateText $url $TimeoutSec
    if (-not $text) { return $null }
    try {
        $obj = $text | ConvertFrom-Json
        $sha = [string]$obj.sha
        if ($sha -notmatch '^[0-9a-fA-F]{7,40}$') { return $null }
        $when = ''
        try { $when = ([datetime]$obj.commit.committer.date).ToUniversalTime().ToString('o') } catch { $when = [string]$obj.commit.committer.date }
        return @{ Sha = $sha.ToLowerInvariant(); Date = $when }
    } catch { return $null }
}

# Latest stable release, or $null (prereleases are not returned by /releases/latest).
function Get-LnwUpdateRelease([string]$Repo, [int]$TimeoutSec, [string]$ApiBase) {
    if (-not $ApiBase) { $ApiBase = $script:LnwUpdApiBase }
    $text = Get-LnwUpdateText ('{0}/repos/{1}/releases/latest' -f $ApiBase.TrimEnd('/'), $Repo) $TimeoutSec
    if (-not $text) { return $null }
    try {
        $obj = $text | ConvertFrom-Json
        if (-not $obj.tag_name) { return $null }
        return @{ Tag = [string]$obj.tag_name; Published = [string]$obj.published_at }
    } catch { return $null }
}

function Read-LnwUpdateState([string]$Root) {
    $path = Join-Path $Root $script:LnwUpdStateName
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try {
        $obj = [IO.File]::ReadAllText($path) | ConvertFrom-Json
        return @{ Sha = ([string]$obj.sha).ToLowerInvariant(); Version = [string]$obj.version; Date = [string]$obj.commitDate; Branch = [string]$obj.branch }
    } catch { return $null }
}

function Write-LnwUpdateState([string]$Root, [string]$Sha, [string]$Version, [string]$Date, [string]$Branch) {
    $path = Join-Path $Root $script:LnwUpdStateName
    $obj = [ordered]@{ repo = $script:LnwUpdRepo; branch = $Branch; sha = $Sha; version = $Version; commitDate = $Date; updatedAt = (Get-Date).ToUniversalTime().ToString('o') }
    $tmp = $path + '.tmp'
    [IO.File]::WriteAllText($tmp, ($obj | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
    Move-Item -LiteralPath $tmp -Destination $path -Force
}

function Read-LnwUpdateVersion([string]$Root) {
    $path = Join-Path $Root 'VERSION'
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    try { return ([IO.File]::ReadAllText($path)).Trim() } catch { return '' }
}

# 1 when Left is newer, -1 when older, 0 when equal. Dotted numbers compare numerically.
function Compare-LnwUpdateVersion([string]$Left, [string]$Right) {
    $lv = $Left.Trim().TrimStart('v', 'V'); $rv = $Right.Trim().TrimStart('v', 'V')
    if ($lv -eq $rv) { return 0 }
    if ($lv -eq '') { return -1 }
    if ($rv -eq '') { return 1 }
    $la = @($lv -split '[.\-+_]'); $ra = @($rv -split '[.\-+_]')
    $n = [Math]::Max($la.Count, $ra.Count)
    for ($idx = 0; $idx -lt $n; $idx++) {
        $lp = '0'; if ($idx -lt $la.Count) { $lp = $la[$idx] }
        $rp = '0'; if ($idx -lt $ra.Count) { $rp = $ra[$idx] }
        $ln = 0; $rn = 0
        if ([int]::TryParse($lp, [ref]$ln) -and [int]::TryParse($rp, [ref]$rn)) {
            if ($ln -gt $rn) { return 1 }
            if ($ln -lt $rn) { return -1 }
        } else {
            $cmp = [string]::Compare($lp, $rp, [StringComparison]::OrdinalIgnoreCase)
            if ($cmp -gt 0) { return 1 }
            if ($cmp -lt 0) { return -1 }
        }
    }
    return 0
}

function ConvertTo-LnwUpdateDate([string]$Text) {
    if (-not $Text) { return $null }
    try { return ([datetime]$Text).ToUniversalTime() } catch { return $null }
}

# Decide whether the remote commit should be installed.
# Known = $false means this copy has never recorded which commit it is.
function Test-LnwUpdateNeeded([string]$LocalVersion, [string]$RemoteVersion, [string]$LocalSha, [string]$RemoteSha, [string]$LocalDate, [string]$RemoteDate, [bool]$Known) {
    $vcmp = 0
    if ($LocalVersion -or $RemoteVersion) { $vcmp = Compare-LnwUpdateVersion $RemoteVersion $LocalVersion }
    if ($vcmp -lt 0) { return $false }   # remote VERSION is older: never downgrade
    if ($vcmp -gt 0) { return $true }
    if (-not $Known -or -not $LocalSha) { return $false }  # same VERSION, unknown commit: record a baseline only
    if ($LocalSha -eq $RemoteSha) { return $false }
    $ld = ConvertTo-LnwUpdateDate $LocalDate
    $rd = ConvertTo-LnwUpdateDate $RemoteDate
    if ($ld -and $rd -and $rd -lt $ld) { return $false }   # remote commit is older than this copy
    return $true
}

# Local commit of a git checkout, or $null. Also reports the branch and whether it is dirty.
function Get-LnwUpdateGitInfo([string]$Root) {
    if (-not (Test-Path -LiteralPath (Join-Path $Root '.git'))) { return $null }
    $gitCmd = Get-Command git -ErrorAction SilentlyContinue
    if (-not $gitCmd) { return $null }
    try {
        $sha = (& git -C $Root rev-parse HEAD 2>$null | Out-String).Trim()
        if ($sha -notmatch '^[0-9a-fA-F]{40}$') { return $null }
        $branch = (& git -C $Root rev-parse --abbrev-ref HEAD 2>$null | Out-String).Trim()
        $dirty = ((& git -C $Root status --porcelain 2>$null | Out-String).Trim().Length -gt 0)
        $when = (& git -C $Root log -1 --format=%cI 2>$null | Out-String).Trim()
        return @{ Sha = $sha.ToLowerInvariant(); Branch = $branch; Dirty = $dirty; Date = $when }
    } catch { return $null }
}

function Test-LnwUpdateKeep([string]$Rel) {
    $norm = $Rel -replace '/', '\'
    $parts = @($norm -split '\\')
    if ($script:LnwUpdKeepDirs -contains $parts[0].ToLowerInvariant()) { return $true }
    $leaf = $parts[$parts.Count - 1]
    if ($leaf -ieq $script:LnwUpdStateName) { return $true }
    if ($leaf -like '*.log') { return $true }
    # User settings (LnwZaTH.ini, controls.ini, ...) stay; only the shipped default is updated.
    if ($leaf -like '*.ini' -and $leaf -ine 'LnwZaTH.default.ini') { return $true }
    return $false
}

# Extract a repo archive and copy it over Root. Returns @{ Ok; Changed; Backup; Why }.
# Files are staged first, current files are backed up, then each file is swapped in.
function Install-LnwUpdateArchive([string]$ZipPath, [string]$Root, [string]$WorkDir) {
    $result = @{ Ok = $false; Changed = 0; Backup = ''; Why = '' }
    $stage = Join-Path $WorkDir 'stage'
    $backup = Join-Path $Root ('backups\updater-' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
    $replaced = New-Object System.Collections.ArrayList
    $created = New-Object System.Collections.ArrayList
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
        New-Item -ItemType Directory -Force -Path $stage | Out-Null
        $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
        try {
            $sep = [string][IO.Path]::DirectorySeparatorChar
            $stageFull = [IO.Path]::GetFullPath($stage).TrimEnd('\', '/') + $sep
            foreach ($entry in $zip.Entries) {
                $name = $entry.FullName.Replace('/', $sep).Replace('\', $sep)
                if ($name -match '(^|[\\/])\.\.([\\/]|$)' -or [IO.Path]::IsPathRooted($name) -or $name.Contains(':')) { throw ('unsafe path in archive: ' + $entry.FullName) }
                $target = [IO.Path]::GetFullPath((Join-Path $stage $name))
                if (-not $target.StartsWith($stageFull, [StringComparison]::Ordinal)) { throw ('unsafe path in archive: ' + $entry.FullName) }
                if ($entry.FullName.EndsWith('/')) { New-Item -ItemType Directory -Force -Path $target | Out-Null; continue }
                $parent = Split-Path -Parent $target
                if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
                [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
            }
        } finally { $zip.Dispose() }

        # GitHub archives have one top folder (LnwZaTH-<branch>); accept a flat archive too.
        $srcRoot = $stage
        if (-not (Test-Path -LiteralPath (Join-Path $stage 'LnwZaTH.ps1'))) {
            $tops = @(Get-ChildItem -LiteralPath $stage -Directory)
            if ($tops.Count -eq 1 -and (Test-Path -LiteralPath (Join-Path $tops[0].FullName 'LnwZaTH.ps1'))) { $srcRoot = $tops[0].FullName }
            else { throw 'archive does not contain LnwZaTH.ps1' }
        }

        $srcFull = [IO.Path]::GetFullPath($srcRoot).TrimEnd('\', '/')
        $files = @(Get-ChildItem -LiteralPath $srcRoot -Recurse -File -Force)
        $plan = New-Object System.Collections.ArrayList
        foreach ($item in $files) {
            $rel = $item.FullName.Substring($srcFull.Length).TrimStart('\', '/')
            if (Test-LnwUpdateKeep $rel) { continue }
            [void]$plan.Add(@{ Rel = $rel; Src = $item.FullName })
        }
        if ($plan.Count -eq 0) { throw 'archive has no launcher files' }

        foreach ($step in $plan) {
            $dest = Join-Path $Root ($step.Rel -replace '[\\/]', [IO.Path]::DirectorySeparatorChar)
            $destDir = Split-Path -Parent $dest
            if (-not (Test-Path -LiteralPath $destDir)) { New-Item -ItemType Directory -Force -Path $destDir | Out-Null }
            $tmpDest = $dest + '.lnwupd'
            Copy-Item -LiteralPath $step.Src -Destination $tmpDest -Force
            if (Test-Path -LiteralPath $dest) {
                $bk = Join-Path $backup ($step.Rel -replace '[\\/]', [IO.Path]::DirectorySeparatorChar)
                $bkDir = Split-Path -Parent $bk
                if (-not (Test-Path -LiteralPath $bkDir)) { New-Item -ItemType Directory -Force -Path $bkDir | Out-Null }
                Copy-Item -LiteralPath $dest -Destination $bk -Force
                [void]$replaced.Add(@{ Dest = $dest; Backup = $bk })
                Remove-Item -LiteralPath $dest -Force
            } else {
                [void]$created.Add($dest)
            }
            Move-Item -LiteralPath $tmpDest -Destination $dest -Force
            $result.Changed = $result.Changed + 1
        }
        if (Test-Path -LiteralPath $backup) { $result.Backup = $backup }
        $result.Ok = $true
        return $result
    } catch {
        $result.Why = $_.Exception.Message
        # Put the previous files back so a failed update leaves the launcher as it was.
        foreach ($newFile in $created) { try { if (Test-Path -LiteralPath $newFile) { Remove-Item -LiteralPath $newFile -Force } } catch { } }
        foreach ($old in $replaced) {
            try {
                if (Test-Path -LiteralPath $old.Backup) {
                    if (Test-Path -LiteralPath $old.Dest) { Remove-Item -LiteralPath $old.Dest -Force }
                    Copy-Item -LiteralPath $old.Backup -Destination $old.Dest -Force
                }
            } catch { }
        }
        Get-ChildItem -LiteralPath $Root -Recurse -File -Filter '*.lnwupd' -ErrorAction SilentlyContinue | ForEach-Object { try { Remove-Item -LiteralPath $_.FullName -Force } catch { } }
        return $result
    }
}

# Visible notice, no buttons and no waiting for an answer. Falls back to the console.
function Show-LnwUpdateNotice([string]$Text) {
    Write-Host $Text -ForegroundColor Cyan
    try {
        Add-Type -AssemblyName PresentationFramework -ErrorAction Stop
        $win = New-Object System.Windows.Window
        $win.Title = 'LnwZaTH'
        $win.Width = 480; $win.Height = 160
        $win.WindowStartupLocation = 'CenterScreen'
        $win.Topmost = $true
        $win.ResizeMode = 'NoResize'
        $win.WindowStyle = 'ToolWindow'
        $win.Background = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromRgb(40, 16, 48))
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.Text = $Text
        $tb.TextWrapping = 'Wrap'
        $tb.Margin = New-Object System.Windows.Thickness 20
        $tb.FontSize = 17
        $tb.Foreground = [System.Windows.Media.Brushes]::White
        $tb.VerticalAlignment = 'Center'
        $win.Content = $tb
        $win.Show()
        try { $win.Dispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Render) } catch { }
        return $win
    } catch { return $null }
}

function Close-LnwUpdateNotice($Notice) {
    if ($Notice) { try { $Notice.Close() } catch { } }
}

function Get-LnwUpdateNoticeText([string]$Language) {
    $th = "พบ LnwZaTH เวอร์ชันใหม่ กำลังอัปเดตอัตโนมัติ กรุณารอสักครู่..."
    $en = "A new LnwZaTH version was found. Updating automatically now, please wait..."
    if ($Language -eq 'en') { return ($en + "`r`n" + $th) }
    return ($th + "`r`n" + $en)
}

# Restart the updated launcher with the same arguments. Returns $true when the new process started.
function Restart-LnwUpdateLauncher([string]$Root, [string[]]$LauncherArgs) {
    try {
        $exe = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        if (-not $exe -or -not (Test-Path -LiteralPath $exe)) { $exe = 'powershell.exe' }
        $script = Join-Path $Root 'LnwZaTH.ps1'
        $parts = New-Object System.Collections.ArrayList
        foreach ($piece in @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-File', $script)) { [void]$parts.Add('"' + $piece + '"') }
        foreach ($piece in @($LauncherArgs)) {
            if ($null -eq $piece -or [string]$piece -eq '') { continue }
            [void]$parts.Add('"' + ([string]$piece -replace '"', '\"') + '"')
        }
        $env:LNWZATH_UPDATED = '1'
        [void](Start-Process -FilePath $exe -ArgumentList ($parts -join ' ') -WorkingDirectory $Root -PassThru)
        return $true
    } catch { return $false }
}

<#
  Startup entry. Returns 'restart' when the launcher was updated and relaunched (caller exits),
  otherwise 'continue'. Never throws.
#>
function Invoke-LnwZaTHAutoUpdate {
    param(
        [string]$Root,
        [switch]$NoAutoUpdate,
        [string[]]$LauncherArgs = @(),
        [string]$Language = 'th',
        [string]$Repo = '',
        [string]$Branch = '',
        [int]$TimeoutSec = 0,
        [string]$ApiBase = '',
        [string]$ArchiveBase = '',
        [switch]$NoNotice,
        [switch]$NoRestart
    )
    try {
        if (-not $Root) { return 'continue' }
        if ($NoAutoUpdate -or $env:LNWZATH_NO_AUTO_UPDATE -eq '1') { return 'continue' }
        if ($env:LNWZATH_UPDATED -eq '1') { $env:LNWZATH_UPDATED = ''; return 'continue' }
        if (-not $Repo) { $Repo = $script:LnwUpdRepo }
        if (-not $Branch) { $Branch = $script:LnwUpdBranch }
        if ($TimeoutSec -le 0) { $TimeoutSec = $script:LnwUpdTimeoutSec }
        if (-not $ArchiveBase) { $ArchiveBase = $script:LnwUpdArchiveBase }

        $gitInfo = Get-LnwUpdateGitInfo $Root
        if ($gitInfo) {
            if ($gitInfo.Branch -and $gitInfo.Branch -ne $Branch) {
                Write-LnwUpdateLog $Root ("skip: git checkout on branch " + $gitInfo.Branch)
                return 'continue'
            }
            if ($gitInfo.Dirty) { Write-LnwUpdateLog $Root 'skip: git checkout has local changes'; return 'continue' }
        }

        $remote = Get-LnwUpdateRemote $Repo $Branch $TimeoutSec $ApiBase
        if (-not $remote) { Write-LnwUpdateLog $Root 'check skipped: GitHub not reachable'; return 'continue' }

        # Optional: note the latest stable release in the log (the branch commit decides the update).
        $rel = Get-LnwUpdateRelease $Repo $TimeoutSec $ApiBase
        if ($rel) { Write-LnwUpdateLog $Root ('latest release: ' + $rel.Tag) }

        $state = Read-LnwUpdateState $Root
        $localSha = ''; $localDate = ''; $known = $false
        if ($state -and $state.Sha) { $localSha = $state.Sha; $localDate = $state.Date; $known = $true }
        if ($gitInfo) { $localSha = $gitInfo.Sha; $localDate = $gitInfo.Date; $known = $true }
        $localVersion = Read-LnwUpdateVersion $Root
        $remoteVersion = ''
        if ($localVersion) {
            $rawBase = 'https://raw.githubusercontent.com'
            if ($ApiBase -and $ApiBase -ne $script:LnwUpdApiBase) { $rawBase = $ApiBase }
            $vt = Get-LnwUpdateText ('{0}/{1}/{2}/VERSION' -f $rawBase.TrimEnd('/'), $Repo, $Branch) $TimeoutSec
            if ($vt) { $remoteVersion = $vt.Trim() }
        }

        if (-not $known -and -not $gitInfo) {
            # A zip copy that never recorded its commit: install the branch once, then remember it.
            $needed = $true
            if ($localVersion -and $remoteVersion -and (Compare-LnwUpdateVersion $remoteVersion $localVersion) -lt 0) { $needed = $false }
        } else {
            $needed = Test-LnwUpdateNeeded $localVersion $remoteVersion $localSha $remote.Sha $localDate $remote.Date $known
        }
        if (-not $needed) { return 'continue' }

        $notice = $null
        if (-not $NoNotice) { $notice = Show-LnwUpdateNotice (Get-LnwUpdateNoticeText $Language) }
        Write-LnwUpdateLog $Root ("update found: " + $localSha + " -> " + $remote.Sha)

        $work = Join-Path ([IO.Path]::GetTempPath()) ('lnwzath-update-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force -Path $work | Out-Null
        $outcome = 'continue'
        try {
            $zipPath = Join-Path $work 'update.zip'
            $zipUrl = '{0}/{1}/archive/{2}.zip' -f $ArchiveBase.TrimEnd('/'), $Repo, $remote.Sha
            if (-not (Save-LnwUpdateFile $zipUrl $zipPath $TimeoutSec)) {
                Write-LnwUpdateLog $Root 'update failed: download'
            } else {
                $inst = Install-LnwUpdateArchive $zipPath $Root $work
                if (-not $inst.Ok) { Write-LnwUpdateLog $Root ('update failed: ' + $inst.Why) }
                else {
                    try { Write-LnwUpdateState $Root $remote.Sha (Read-LnwUpdateVersion $Root) $remote.Date $Branch }
                    catch { Write-LnwUpdateLog $Root 'update installed but state file not written' }
                    Write-LnwUpdateLog $Root ("updated {0} files, backup: {1}" -f $inst.Changed, $inst.Backup)
                    $outcome = 'updated'
                }
            }
        } finally {
            try { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue } catch { }
            Close-LnwUpdateNotice $notice
        }
        if ($outcome -ne 'updated') { return 'continue' }
        if ($NoRestart) { return 'updated' }
        if (Restart-LnwUpdateLauncher $Root $LauncherArgs) { return 'restart' }
        Write-LnwUpdateLog $Root 'updated, but restart failed; continuing with the files already loaded'
        return 'continue'
    } catch {
        try { Write-LnwUpdateLog $Root ('update error: ' + $_.Exception.Message) } catch { }
        return 'continue'
    }
}
