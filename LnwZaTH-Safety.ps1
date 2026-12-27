<#
  LnwZaTH safety layer (optimization plan P0/P1): backups, atomic writes,
  transaction journal, rollback, audit log and the crash guard / safe mode.
  Dot-sourced by LnwZaTH.ps1. Every function is best-effort and never throws
  into the launcher: a failure here must not stop the game from starting.

  Files (all under the launcher folder, never committed):
    backups\ini\LnwZaTH-<time>-<hash8>.ini   copy of LnwZaTH.ini before a write
    backups\ini\<name>.sha256                 SHA-256 of that copy
    backups\perf\journal.jsonl                one line per system change (registry / power plan)
    backups\perf\state.json                   pending changes to restore after the game ends
    logs\perf-audit.log                        audit log (rotated at 1 MB, no secrets)
    logs\perf-guard.json                       crash guard state
#>

$script:LnwPerfRoot = $PSScriptRoot
if (-not $script:LnwPerfRoot) { $script:LnwPerfRoot = (Get-Location).Path }

function Get-LnwPerfPath([string]$rel) { return (Join-Path $script:LnwPerfRoot $rel) }

function New-LnwPerfDir([string]$rel) {
    $dir = Get-LnwPerfPath $rel
    if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    return $dir
}

function Get-LnwFileSha256([string]$path) {
    try {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
        return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    } catch { return '' }
}

# Removes anything that looks like a secret before it reaches a log.
function Protect-LnwLogText([string]$text) {
    if (-not $text) { return '' }
    $clean = [regex]::Replace($text, '(?i)(token|password|passwd|secret|api[_-]?key|authorization)\s*[=:]\s*\S+', '$1=[redacted]')
    $clean = [regex]::Replace($clean, '(?i)\b(gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})', '[redacted]')
    return $clean
}

function Write-LnwPerfAudit([string]$source, [string]$action, [string]$detail) {
    try {
        $dir = New-LnwPerfDir 'logs'
        $file = Join-Path $dir 'perf-audit.log'
        if ((Test-Path -LiteralPath $file) -and ((Get-Item -LiteralPath $file).Length -gt 1MB)) {
            $old = Join-Path $dir 'perf-audit.1.log'
            if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force }
            Move-Item -LiteralPath $file -Destination $old -Force
        }
        $line = "[{0}] {1} | {2} | {3}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $source, $action, (Protect-LnwLogText $detail)
        [IO.File]::AppendAllText($file, $line + "`r`n", (New-Object System.Text.UTF8Encoding($false)))
    } catch { }
}

# Writes text to a temp file in the same folder, then replaces the target.
function Write-LnwAtomicText([string]$path, [string]$text, [bool]$bom = $false) {
    $dir = Split-Path -Parent $path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    $tmp = $path + '.tmp-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    [IO.File]::WriteAllText($tmp, $text, (New-Object System.Text.UTF8Encoding($bom)))
    if (Test-Path -LiteralPath $path) {
        try { [IO.File]::Replace($tmp, $path, [NullString]::Value) }
        catch { Move-Item -LiteralPath $tmp -Destination $path -Force }
    } else {
        Move-Item -LiteralPath $tmp -Destination $path -Force
    }
}

# ---------------------------------------------------------------- ini backup
function Backup-LnwIni([string]$iniPath, [int]$keep = 20, [string]$reason = 'write') {
    try {
        if (-not (Test-Path -LiteralPath $iniPath -PathType Leaf)) { return $null }
        $dir = New-LnwPerfDir 'backups\ini'
        $hash = Get-LnwFileSha256 $iniPath
        $short = if ($hash.Length -ge 8) { $hash.Substring(0, 8) } else { 'nohash' }
        $name = 'LnwZaTH-{0}-{1}.ini' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff'), $short
        $dest = Join-Path $dir $name
        Copy-Item -LiteralPath $iniPath -Destination $dest -Force
        [IO.File]::WriteAllText($dest + '.sha256', $hash, (New-Object System.Text.UTF8Encoding($false)))
        $all = @(Get-ChildItem -LiteralPath $dir -Filter 'LnwZaTH-*.ini' -File | Sort-Object Name -Descending)
        if ($all.Count -gt $keep) {
            foreach ($extra in $all[$keep..($all.Count - 1)]) {
                Remove-Item -LiteralPath $extra.FullName -Force -ErrorAction SilentlyContinue
                Remove-Item -LiteralPath ($extra.FullName + '.sha256') -Force -ErrorAction SilentlyContinue
            }
        }
        Write-LnwPerfAudit 'ini' 'backup' ("{0} sha256={1} reason={2}" -f $name, $hash, $reason)
        return $dest
    } catch { return $null }
}

function Get-LnwIniBackups {
    $dir = Get-LnwPerfPath 'backups\ini'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    return @(Get-ChildItem -LiteralPath $dir -Filter 'LnwZaTH-*.ini' -File | Sort-Object Name -Descending)
}

# Restores an ini backup (newest by default) after checking its stored hash.
# The current ini is backed up first, so a restore can itself be undone.
function Restore-LnwIni([string]$iniPath, [string]$backup = '') {
    $list = @(Get-LnwIniBackups)
    if (-not $backup) {
        if ($list.Count -eq 0) { return @{ Ok = $false; Why = 'no backup' } }
        $backup = $list[0].FullName
    } elseif (-not [IO.Path]::IsPathRooted($backup)) {
        $backup = Join-Path (Get-LnwPerfPath 'backups\ini') $backup
    }
    if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { return @{ Ok = $false; Why = 'backup not found' } }
    $stored = ''
    if (Test-Path -LiteralPath ($backup + '.sha256')) { $stored = ([IO.File]::ReadAllText($backup + '.sha256')).Trim() }
    $actual = Get-LnwFileSha256 $backup
    if ($stored -and $stored -ne $actual) { return @{ Ok = $false; Why = 'backup hash mismatch' } }
    [void](Backup-LnwIni $iniPath 20 'before-restore')
    $tmp = $iniPath + '.restore-tmp'
    Copy-Item -LiteralPath $backup -Destination $tmp -Force
    if (Test-Path -LiteralPath $iniPath) {
        try { [IO.File]::Replace($tmp, $iniPath, [NullString]::Value) } catch { Move-Item -LiteralPath $tmp -Destination $iniPath -Force }
    } else { Move-Item -LiteralPath $tmp -Destination $iniPath -Force }
    $ok = ((Get-LnwFileSha256 $iniPath) -eq $actual)
    Write-LnwPerfAudit 'ini' 'restore' ("{0} ok={1}" -f (Split-Path -Leaf $backup), $ok)
    return @{ Ok = $ok; Why = ''; Backup = $backup }
}

# ---------------------------------------------------------------- journal
function Add-LnwPerfJournal($entry) {
    try {
        [void](New-LnwPerfDir 'backups\perf')
        $file = Get-LnwPerfPath 'backups\perf\journal.jsonl'
        $entry['time'] = (Get-Date).ToString('s')
        [IO.File]::AppendAllText($file, (($entry | ConvertTo-Json -Compress -Depth 5) + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
    } catch { }
}

function Read-LnwPerfState {
    $file = Get-LnwPerfPath 'backups\perf\state.json'
    if (-not (Test-Path -LiteralPath $file)) { return $null }
    try { return ([IO.File]::ReadAllText($file) | ConvertFrom-Json) } catch { return $null }
}

function Write-LnwPerfState($state) {
    [void](New-LnwPerfDir 'backups\perf')
    Write-LnwAtomicText (Get-LnwPerfPath 'backups\perf\state.json') ($state | ConvertTo-Json -Depth 6)
}

function Clear-LnwPerfState {
    $file = Get-LnwPerfPath 'backups\perf\state.json'
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }
}

# ---------------------------------------------------------------- crash guard
# State: consecutive = early crashes in a row; pending = a launch started and has
# not reported its end (the launcher or the PC stopped first); safe_mode = on/off.
function Read-LnwCrashGuard {
    $file = Get-LnwPerfPath 'logs\perf-guard.json'
    $guardState = @{ consecutive = 0; pending = $false; pending_started = ''; safe_mode = $false; reason = ''; last = '' }
    if (Test-Path -LiteralPath $file) {
        try {
            $json = [IO.File]::ReadAllText($file) | ConvertFrom-Json
            foreach ($nm in @('consecutive', 'pending', 'pending_started', 'safe_mode', 'reason', 'last')) {
                if ($null -ne $json.$nm) { $guardState[$nm] = $json.$nm }
            }
        } catch { }
    }
    $guardState['consecutive'] = [int]$guardState['consecutive']
    $guardState['pending'] = [bool]$guardState['pending']
    $guardState['safe_mode'] = [bool]$guardState['safe_mode']
    return $guardState
}

function Write-LnwCrashGuard($guardState) {
    try {
        [void](New-LnwPerfDir 'logs')
        Write-LnwAtomicText (Get-LnwPerfPath 'logs\perf-guard.json') ($guardState | ConvertTo-Json)
    } catch { }
}

# Called before a launch. A pending launch from last time counts as a crash.
# Returns the state plus Entered = $true when safe mode starts now.
function Start-LnwCrashGuardLaunch([bool]$enabled, [int]$threshold = 2) {
    $guardState = Read-LnwCrashGuard
    $entered = $false
    if ($enabled) {
        if ($guardState['pending']) {
            $guardState['consecutive'] = [int]$guardState['consecutive'] + 1
            $guardState['last'] = 'previous launch did not report its end'
        }
        if (-not $guardState['safe_mode'] -and [int]$guardState['consecutive'] -ge $threshold) {
            $guardState['safe_mode'] = $true
            $guardState['reason'] = ('{0} crashes in a row' -f $guardState['consecutive'])
            $entered = $true
        }
        $guardState['pending'] = $true
        $guardState['pending_started'] = (Get-Date).ToString('s')
        Write-LnwCrashGuard $guardState
        Write-LnwPerfAudit 'crash-guard' 'launch' ("consecutive={0} safe_mode={1}" -f $guardState['consecutive'], $guardState['safe_mode'])
    }
    return @{ State = $guardState; Entered = $entered; SafeMode = ([bool]$guardState['safe_mode'] -and $enabled) }
}

# Called after the game ends. $earlyCrash = the game ended with an error within
# the early window (default 5 minutes). A clean or long run resets the counter.
function Complete-LnwCrashGuardLaunch([bool]$enabled, [bool]$crashed, [double]$runSeconds, [int]$earlySeconds = 300) {
    if (-not $enabled) { return (Read-LnwCrashGuard) }
    $guardState = Read-LnwCrashGuard
    $guardState['pending'] = $false
    if ($crashed -and $runSeconds -lt $earlySeconds) {
        $guardState['consecutive'] = [int]$guardState['consecutive'] + 1
        $guardState['last'] = ('crash after {0:N0} s' -f $runSeconds)
    } else {
        $guardState['consecutive'] = 0
        $guardState['last'] = ('ended after {0:N0} s, exit ok={1}' -f $runSeconds, (-not $crashed))
    }
    Write-LnwCrashGuard $guardState
    Write-LnwPerfAudit 'crash-guard' 'end' ("crashed={0} seconds={1:N0} consecutive={2}" -f $crashed, $runSeconds, $guardState['consecutive'])
    return $guardState
}

# Leaves safe mode (user choice). Does not touch saves or game files.
function Reset-LnwCrashGuard {
    $guardState = @{ consecutive = 0; pending = $false; pending_started = ''; safe_mode = $false; reason = ''; last = 'reset by user' }
    Write-LnwCrashGuard $guardState
    Write-LnwPerfAudit 'crash-guard' 'reset' 'safe mode cleared by user'
    return $guardState
}

# ---------------------------------------------------------------- full safe mode (P5)
# Called once when safe mode starts: writes a readable log with the reason and state, keeps copies of
# the current ini / guard state / audit tail, and restores the newest ini backup when one exists and
# differs from the current file (the restore itself backs up the current ini first).
# Never deletes saves or game files.
function Invoke-LnwSafeModeRecovery([string]$iniPath, $guardState = $null) {
    $res = @{ IniRestored = $false; Backup = ''; LogFile = ''; Reason = '' }
    try {
        if (-not $guardState) { $guardState = Read-LnwCrashGuard }
        $res.Reason = [string]$guardState['reason']
        $dir = New-LnwPerfDir 'logs\safe-mode'
        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $logFile = Join-Path $dir ('safe-mode-{0}.txt' -f $stamp)
        $lines = New-Object System.Collections.ArrayList
        [void]$lines.Add('LnwZaTH safe mode (P5)')
        [void]$lines.Add(('time: ' + (Get-Date).ToString('s')))
        [void]$lines.Add(('reason: ' + $res.Reason))
        [void]$lines.Add(('consecutive early crashes: ' + [string]$guardState['consecutive']))
        [void]$lines.Add(('last: ' + [string]$guardState['last']))
        [void]$lines.Add('Actions: P1 tweaks are off for this launch; pending system changes are rolled back; newest ini backup is restored when it differs.')
        [void]$lines.Add('Saves and game files are never touched.')
        $bk = @(Get-LnwIniBackups)
        [void]$lines.Add(('ini backups available: ' + $bk.Count))
        if ($iniPath -and (Test-Path -LiteralPath $iniPath) -and $bk.Count -gt 0) {
            $curHash = Get-LnwFileSha256 $iniPath
            $newest = $bk[0].FullName
            $bh = Get-LnwFileSha256 $newest
            [void]$lines.Add('newest backup: ' + (Split-Path -Leaf $newest) + ' sha256=' + $bh)
            if ($curHash -ne $bh) {
                $rs = Restore-LnwIni $iniPath (Split-Path -Leaf $newest)
                $res.IniRestored = [bool]$rs.Ok
                if ($rs.Ok) { $res.Backup = [string]$rs.Backup; [void]$lines.Add('ini restored from: ' + (Split-Path -Leaf $newest)) }
                else { [void]$lines.Add('ini restore failed: ' + [string]$rs.Why) }
            } else { [void]$lines.Add('ini already equals the newest backup; nothing to restore') }
        }
        $audit = Get-LnwPerfPath 'logs\perf-audit.log'
        if (Test-Path -LiteralPath $audit) {
            try {
                $tail = @(Get-Content -LiteralPath $audit -Tail 30 -ErrorAction Stop)
                [void]$lines.Add('--- audit tail (redacted) ---')
                foreach ($t in $tail) { [void]$lines.Add((Protect-LnwLogText ([string]$t))) }
            } catch { }
        }
        [IO.File]::WriteAllLines($logFile, [string[]]$lines, (New-Object System.Text.UTF8Encoding($false)))
        $res.LogFile = $logFile
        Write-LnwPerfAudit 'safe-mode' 'recover' ('ini_restored={0} log={1}' -f $res.IniRestored, (Split-Path -Leaf $logFile))
    } catch { }
    return $res
}

# ---------------------------------------------------------------- diagnostics export (P5)
# Gathers environment, hardware fingerprint, perf settings, crash guard, last benchmark summary,
# recent logs and writes one text file with secrets and the user profile path redacted.
function Export-LnwDiagnostics([string]$Path, $cfg, $gpu, $cpu) {
    if (-not $Path) { $Path = Join-Path (Get-LnwPerfPath 'logs') ('diagnostics-{0}.txt' -f (Get-Date -Format 'yyyyMMdd_HHmmss')) }
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    $lines = New-Object System.Collections.ArrayList
    [void]$lines.Add('LnwZaTH diagnostics (P5)')
    [void]$lines.Add(('time: ' + (Get-Date).ToString('s')))
    [void]$lines.Add(('launcher version: ' + $(try { ([IO.File]::ReadAllText((Get-LnwPerfPath 'VERSION'))).Trim() } catch { 'unknown' })))
    [void]$lines.Add('')
    [void]$lines.Add('--- environment ---')
    if (Get-Command Get-LnwPerfEnvironment -ErrorAction SilentlyContinue) {
        try {
            $env0 = Get-LnwPerfEnvironment $gpu $cpu
            foreach ($k in $env0.Keys) { [void]$lines.Add(('{0}: {1}' -f $k, $env0[$k])) }
        } catch { [void]$lines.Add('environment: not available') }
    }
    if (Get-Command Get-LnwHardwareFingerprint -ErrorAction SilentlyContinue) {
        try {
            $fp = Get-LnwHardwareFingerprint $gpu $cpu
            [void]$lines.Add('')
            [void]$lines.Add('--- hardware fingerprint ---')
            foreach ($k in $fp.Keys) { if ($k -ne 'raw') { [void]$lines.Add(('{0}: {1}' -f $k, $fp[$k])) } }
        } catch { }
    }
    [void]$lines.Add('')
    [void]$lines.Add('--- [perf] settings (no personal paths) ---')
    try {
        $pr = Resolve-LnwPerfConfig $cfg @()
        foreach ($pk in $pr.Perf.Keys) { [void]$lines.Add(('{0}={1}' -f $pk, $pr.Perf[$pk])) }
        foreach ($w in $pr.Warnings) { [void]$lines.Add('warning: ' + $w) }
    } catch { [void]$lines.Add('perf settings: not available') }
    [void]$lines.Add('')
    [void]$lines.Add('--- crash guard ---')
    try { $gs = Read-LnwCrashGuard; [void]$lines.Add(($gs | ConvertTo-Json -Compress)) } catch { }
    if (Get-Command Get-LnwBudgetEstimate -ErrorAction SilentlyContinue) {
        try {
            $be = Get-LnwBudgetEstimate $cfg $gpu $cpu
            [void]$lines.Add('')
            [void]$lines.Add('--- budget estimate ---')
            [void]$lines.Add(('status: ' + $be.Status + ' | vram ' + $be.VramText + ' | ram ' + $be.RamText + ' | cpu ' + $be.CpuText))
        } catch { }
    }
    $bench = Get-LnwPerfPath 'docs\perf\raw\frames-summary.csv'
    if (Test-Path -LiteralPath $bench) {
        [void]$lines.Add('')
        [void]$lines.Add('--- last benchmark summary ---')
        try { foreach ($l in @(Get-Content -LiteralPath $bench -TotalCount 20)) { [void]$lines.Add([string]$l) } } catch { }
    }
    [void]$lines.Add('')
    [void]$lines.Add('--- recent logs (redacted) ---')
    $logFiles = @()
    $audioLog = Get-LnwPerfPath 'logs\perf-audit.log'
    if (Test-Path -LiteralPath $audioLog) { $logFiles += $audioLog }
    $updLog = Get-LnwPerfPath 'logs\updater.log'
    if (Test-Path -LiteralPath $updLog) { $logFiles += $updLog }
    $errLog = Get-LnwPerfPath 'logs\launcher-error.txt'
    if (Test-Path -LiteralPath $errLog) { $logFiles += $errLog }
    foreach ($lf in $logFiles) {
        [void]$lines.Add('## ' + (Split-Path -Leaf $lf))
        try { foreach ($t in @(Get-Content -LiteralPath $lf -Tail 40)) { [void]$lines.Add([string]$t) } } catch { }
    }
    $text = ($lines -join "`r`n") + "`r`n"
    $text = Protect-LnwLogText $text
    $userHome = [string]$env:USERPROFILE
    if ($userHome) { $text = $text.Replace($userHome, '%USERPROFILE%') }
    $home2 = $userHome.Replace('\', '/')
    if ($home2) { $text = $text.Replace($home2, '%USERPROFILE%') }
    [IO.File]::WriteAllText($Path, $text, (New-Object System.Text.UTF8Encoding($false)))
    $red = ($text -match '(?i)\[redacted\]|%USERPROFILE%')
    Write-LnwPerfAudit 'diagnostics' 'export' (Split-Path -Leaf $Path)
    return @{ Path = $Path; Redacted = [bool]$red }
}

