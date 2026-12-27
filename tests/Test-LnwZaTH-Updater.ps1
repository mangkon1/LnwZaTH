<#
  Self-update tests: version comparison, offline/timeout fallback, archive install with
  user settings preserved, and -NoAutoUpdate. Uses a local mock server and a local zip only.
    pwsh -NoProfile -File tests\Test-LnwZaTH-Updater.ps1
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Assert-True([bool]$cond, [string]$name) {
    if ($cond) { $script:pass++; Write-Host "PASS $name" } else { $script:fail++; Write-Host "FAIL $name" -ForegroundColor Red }
}

$errs = $null
[void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'LnwZaTH-Updater.ps1'), [ref]$null, [ref]$errs)
Assert-True ($errs.Count -eq 0) 'parse LnwZaTH-Updater.ps1'
. (Join-Path $repo 'LnwZaTH-Updater.ps1')

$main = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH.ps1'))
Assert-True ($main -match '\[switch\]\$NoAutoUpdate') 'launcher declares -NoAutoUpdate'
Assert-True ($main -match 'LnwZaTH-Updater\.ps1') 'launcher loads the updater'
Assert-True ($main -match "Invoke-LnwZaTHAutoUpdate[^\r\n]*-eq 'restart'\) \{ exit 0 \}") 'launcher exits after a restart'
Assert-True ($script:LnwUpdRepo -eq 'mangkon1/LnwZaTH') 'default repo is mangkon1/LnwZaTH'
Assert-True ($script:LnwUpdBranch -eq 'lnwzath-rx9060xt') 'default branch is lnwzath-rx9060xt'
Assert-True ($script:LnwUpdTimeoutSec -ge 3 -and $script:LnwUpdTimeoutSec -le 6) 'check timeout is a few seconds'
$defIniText = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH.default.ini'))
$updText0 = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH-Updater.ps1'))
Assert-True ($defIniText -match '(?m)^auto_update=off') 'auto_update is off by default in the default ini'
Assert-True ($main -match "auto_update'\] -eq 'on'") 'launcher only runs auto update when auto_update=on or -AutoUpdate'
Assert-True ($main -match '\$toolCmd = ' -and $main -match '-not \$toolCmd -and -not \$NoAutoUpdate') 'auto update is skipped for tool commands and -NoAutoUpdate'
Assert-True ($updText0 -match 'Get-LnwUpdateTree') 'updater verifies the commit tree'
Assert-True ($updText0 -match 'Get-LnwGitBlobSha1') 'updater checks git blob hashes'
Assert-True ($updText0 -match 'Confirm-LnwUpdateInstall') 'updater asks for confirmation'
$updText = [IO.File]::ReadAllText((Join-Path $repo 'LnwZaTH-Updater.ps1'))
Assert-True ($updText -match 'Tls12') 'TLS 1.2 enabled'
Assert-True ($updText -notmatch '\?\?') 'no PS7 null-coalescing operator'
Assert-True (Test-Path -LiteralPath (Join-Path $repo 'VERSION')) 'VERSION file exists'

# ---- version comparison
Assert-True ((Compare-LnwUpdateVersion '1.2.0' '1.1.9') -eq 1) 'version 1.2.0 > 1.1.9'
Assert-True ((Compare-LnwUpdateVersion '1.10.0' '1.9.0') -eq 1) 'version 1.10.0 > 1.9.0 (numeric)'
Assert-True ((Compare-LnwUpdateVersion '1.0' '1.0.0') -eq 0) 'version 1.0 = 1.0.0'
Assert-True ((Compare-LnwUpdateVersion 'v2.0' '2.0.1') -eq -1) 'version v2.0 < 2.0.1'
Assert-True ((Compare-LnwUpdateVersion '1.1.0' '1.1.0') -eq 0) 'version equal'

$shaA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
$shaB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
Assert-True (-not (Test-LnwUpdateNeeded '1.0' '1.0' $shaA $shaA '2026-01-01' '2026-01-01' $true)) 'same sha: no update'
Assert-True (Test-LnwUpdateNeeded '1.0' '1.0' $shaA $shaB '2026-01-01' '2026-02-01' $true) 'different sha, newer remote date: update'
Assert-True (-not (Test-LnwUpdateNeeded '1.0' '1.0' $shaA $shaB '2026-03-01' '2026-02-01' $true)) 'different sha, older remote date: no downgrade'
Assert-True (Test-LnwUpdateNeeded '1.0' '1.1' $shaA $shaA '2026-01-01' '2026-01-01' $true) 'newer remote VERSION: update'
Assert-True (-not (Test-LnwUpdateNeeded '1.2' '1.1' $shaA $shaB '2026-01-01' '2026-02-01' $true)) 'older remote VERSION: no downgrade'
Assert-True (-not (Test-LnwUpdateNeeded '1.0' '1.0' '' $shaB '' '2026-02-01' $false)) 'unknown commit, same VERSION: baseline only'

# ---- keep rules
Assert-True (Test-LnwUpdateKeep 'LnwZaTH.ini') 'keep LnwZaTH.ini'
Assert-True (Test-LnwUpdateKeep 'controls.ini') 'keep controls.ini'
Assert-True (-not (Test-LnwUpdateKeep 'LnwZaTH.default.ini')) 'shipped default ini is updated'
Assert-True (Test-LnwUpdateKeep 'backups/x/LnwZaTH.ini') 'keep backups folder'
Assert-True (Test-LnwUpdateKeep 'logs/updater.log') 'keep logs folder'
Assert-True (Test-LnwUpdateKeep 'bin/LnwZaTH.exe') 'keep bin folder'
Assert-True (Test-LnwUpdateKeep '.lnwzath-version.json') 'keep state file'
Assert-True (-not (Test-LnwUpdateKeep 'LnwZaTH.ps1')) 'launcher script is updated'
Assert-True (-not (Test-LnwUpdateKeep 'assets/lnwzath-poster.jpg')) 'assets are updated'

# ---- mock archive
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('lnwzath-updtest-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
function New-MockZip([string]$zipPath, [hashtable]$files) {
    if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
    $zip = [System.IO.Compression.ZipFile]::Open($zipPath, 'Create')
    try {
        foreach ($k in $files.Keys) {
            $entry = $zip.CreateEntry($k)
            $w = New-Object IO.StreamWriter($entry.Open())
            try { $w.Write([string]$files[$k]) } finally { $w.Close() }
        }
    } finally { $zip.Dispose() }
}
function New-MockRoot([string]$name) {
    $root = Join-Path $tmp $name
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    [IO.File]::WriteAllText((Join-Path $root 'LnwZaTH.ps1'), 'old launcher')
    [IO.File]::WriteAllText((Join-Path $root 'LnwZaTH.ini'), 'user settings')
    [IO.File]::WriteAllText((Join-Path $root 'controls.ini'), 'user controls')
    [IO.File]::WriteAllText((Join-Path $root 'LnwZaTH.default.ini'), 'old default')
    New-Item -ItemType Directory -Force -Path (Join-Path $root 'backups') | Out-Null
    [IO.File]::WriteAllText((Join-Path $root 'backups/keep.txt'), 'user backup')
    New-Item -ItemType Directory -Force -Path (Join-Path $root 'logs') | Out-Null
    [IO.File]::WriteAllText((Join-Path $root 'logs/run.log'), 'user log')
    return $root
}

$zipOk = Join-Path $tmp 'ok.zip'
New-MockZip $zipOk @{
    'LnwZaTH-main/LnwZaTH.ps1' = 'new launcher'
    'LnwZaTH-main/LnwZaTH-Updater.ps1' = 'new updater'
    'LnwZaTH-main/LnwZaTH.ini' = 'archive ini must not win'
    'LnwZaTH-main/controls.ini' = 'archive controls must not win'
    'LnwZaTH-main/LnwZaTH.default.ini' = 'new default'
    'LnwZaTH-main/backups/keep.txt' = 'archive backup must not win'
    'LnwZaTH-main/logs/run.log' = 'archive log must not win'
    'LnwZaTH-main/assets/new.txt' = 'asset'
}
$root1 = New-MockRoot 'install1'
$work1 = Join-Path $tmp 'work1'
$inst = Install-LnwUpdateArchive $zipOk $root1 $work1
Assert-True $inst.Ok ('archive installs: ' + $inst.Why)
Assert-True (([IO.File]::ReadAllText((Join-Path $root1 'LnwZaTH.ps1'))) -eq 'new launcher') 'launcher file replaced'
Assert-True (([IO.File]::ReadAllText((Join-Path $root1 'LnwZaTH-Updater.ps1'))) -eq 'new updater') 'new file added'
Assert-True (([IO.File]::ReadAllText((Join-Path $root1 'LnwZaTH.default.ini'))) -eq 'new default') 'default ini replaced'
Assert-True (([IO.File]::ReadAllText((Join-Path $root1 'LnwZaTH.ini'))) -eq 'user settings') 'user LnwZaTH.ini preserved'
Assert-True (([IO.File]::ReadAllText((Join-Path $root1 'controls.ini'))) -eq 'user controls') 'user controls.ini preserved'
Assert-True (([IO.File]::ReadAllText((Join-Path $root1 'backups/keep.txt'))) -eq 'user backup') 'backups preserved'
Assert-True (([IO.File]::ReadAllText((Join-Path $root1 'logs/run.log'))) -eq 'user log') 'logs preserved'
Assert-True (([IO.File]::ReadAllText((Join-Path $root1 'assets/new.txt'))) -eq 'asset') 'nested asset installed'
$bkOld = @(Get-ChildItem -LiteralPath (Join-Path $root1 'backups') -Directory -Filter 'updater-*')
Assert-True ($bkOld.Count -eq 1) 'previous launcher files backed up'
if ($bkOld.Count -eq 1) { Assert-True (([IO.File]::ReadAllText((Join-Path $bkOld[0].FullName 'LnwZaTH.ps1'))) -eq 'old launcher') 'backup holds the old launcher' }
Assert-True (@(Get-ChildItem -LiteralPath $root1 -Recurse -File -Filter '*.lnwupd').Count -eq 0) 'no temp swap files left'

# unsafe archive is rejected and nothing changes
$zipBad = Join-Path $tmp 'bad.zip'
New-MockZip $zipBad @{ 'LnwZaTH-x/LnwZaTH.ps1' = 'evil'; '../escape.txt' = 'escape' }
$root2 = New-MockRoot 'install2'
$bad = Install-LnwUpdateArchive $zipBad $root2 (Join-Path $tmp 'work2')
Assert-True (-not $bad.Ok) 'zip-slip archive rejected'
Assert-True (([IO.File]::ReadAllText((Join-Path $root2 'LnwZaTH.ps1'))) -eq 'old launcher') 'rejected archive leaves launcher unchanged'
Assert-True (-not (Test-Path -LiteralPath (Join-Path $tmp 'escape.txt'))) 'zip-slip file not written'

$zipNoLauncher = Join-Path $tmp 'nolauncher.zip'
New-MockZip $zipNoLauncher @{ 'readme.txt' = 'x'; 'other/readme.txt' = 'y' }
$nl = Install-LnwUpdateArchive $zipNoLauncher $root2 (Join-Path $tmp 'work3')
Assert-True (-not $nl.Ok) 'archive without LnwZaTH.ps1 rejected'

$notZip = Join-Path $tmp 'notzip.zip'
[IO.File]::WriteAllText($notZip, 'not a zip')
$nz = Install-LnwUpdateArchive $notZip $root2 (Join-Path $tmp 'work4')
Assert-True (-not $nz.Ok) 'corrupt zip rejected'
Assert-True (([IO.File]::ReadAllText((Join-Path $root2 'LnwZaTH.ps1'))) -eq 'old launcher') 'corrupt zip leaves launcher unchanged'

# ---- offline / timeout
$sw = [Diagnostics.Stopwatch]::StartNew()
$off = Get-LnwUpdateRemote 'mangkon1/LnwZaTH' 'lnwzath-rx9060xt' 2 'http://127.0.0.1:9'
$sw.Stop()
Assert-True ($null -eq $off) 'unreachable GitHub returns null'
Assert-True ($sw.Elapsed.TotalSeconds -lt 10) ('unreachable check returns quickly (' + [int]$sw.Elapsed.TotalMilliseconds + ' ms)')

$root3 = New-MockRoot 'install3'
# opt-in: without -AutoUpdate (and without auto_update=on) nothing touches the network
$sw.Restart()
$resOff = Invoke-LnwZaTHAutoUpdate -Root $root3 -ApiBase 'http://10.255.255.1:9' -TimeoutSec 5 -NoNotice -NoRestart
$sw.Stop()
Assert-True ($resOff -eq 'continue' -and $sw.Elapsed.TotalSeconds -lt 1.5) 'auto update is off by default (no network)'
Assert-True (-not (Test-Path -LiteralPath (Join-Path $root3 'logs/updater.log'))) 'off by default writes no updater log'
$sw.Restart()
$res = Invoke-LnwZaTHAutoUpdate -Root $root3 -AutoUpdate -ApiBase 'http://127.0.0.1:9' -ArchiveBase 'http://127.0.0.1:9' -TimeoutSec 2 -NoNotice -NoRestart
$sw.Stop()
Assert-True ($res -eq 'continue') 'offline startup continues'
Assert-True ($sw.Elapsed.TotalSeconds -lt 12) 'offline startup does not hang'
Assert-True (([IO.File]::ReadAllText((Join-Path $root3 'LnwZaTH.ps1'))) -eq 'old launcher') 'offline startup keeps current files'
Assert-True (([IO.File]::ReadAllText((Join-Path $root3 'LnwZaTH.ini'))) -eq 'user settings') 'offline startup keeps settings'

# ---- -NoAutoUpdate bypass: must not contact the network at all
$root4 = New-MockRoot 'install4'
$sw.Restart()
$res = Invoke-LnwZaTHAutoUpdate -Root $root4 -NoAutoUpdate -ApiBase 'http://10.255.255.1:9' -TimeoutSec 5 -NoNotice -NoRestart
$sw.Stop()
Assert-True ($res -eq 'continue') '-NoAutoUpdate continues'
Assert-True ($sw.Elapsed.TotalSeconds -lt 1.5) ('-NoAutoUpdate skips the network (' + [int]$sw.Elapsed.TotalMilliseconds + ' ms)')
Assert-True (-not (Test-Path -LiteralPath (Join-Path $root4 'logs/updater.log'))) '-NoAutoUpdate writes no updater log'
$env:LNWZATH_NO_AUTO_UPDATE = '1'
$sw.Restart()
$res = Invoke-LnwZaTHAutoUpdate -Root $root4 -AutoUpdate -ApiBase 'http://10.255.255.1:9' -TimeoutSec 5 -NoNotice -NoRestart
$sw.Stop()
$env:LNWZATH_NO_AUTO_UPDATE = ''
Assert-True ($res -eq 'continue' -and $sw.Elapsed.TotalSeconds -lt 1.5) 'LNWZATH_NO_AUTO_UPDATE=1 skips the check'

# ---- tree verification helper: blob hash of the mock contents
function New-TempTextFile([string]$path, [string]$text) {
    $w = New-Object IO.StreamWriter($path)
    try { $w.Write($text) } finally { $w.Close() }
}
$mockContents = [ordered]@{ 'LnwZaTH.ps1' = 'new launcher'; 'LnwZaTH-Updater.ps1' = 'new updater'; 'LnwZaTH.default.ini' = 'new default'; 'assets/new.txt' = 'asset' }
$treeList = @()
foreach ($k in $mockContents.Keys) {
    $tf = Join-Path $tmp ('blob-' + ($k -replace '[\\/]', '_'))
    New-TempTextFile $tf $mockContents[$k]
    $treeList += [ordered]@{ path = $k; type = 'blob'; sha = (Get-LnwGitBlobSha1 $tf) }
}
$treeJson = ([ordered]@{ sha = 'cccccccccccccccccccccccccccccccccccccccc'; truncated = $false; tree = $treeList } | ConvertTo-Json -Depth 5)
$badBlob = @{}
foreach ($te in $treeList) { $badBlob[$te.path] = $te.sha }
$badBlob['LnwZaTH.ps1'] = '0000000000000000000000000000000000000000'
$tamperRoot = New-MockRoot 'tamper'
$tamperRes = Install-LnwUpdateArchive $zipOk $tamperRoot (Join-Path $tmp 'workTamper') $badBlob $null
Assert-True (-not $tamperRes.Ok -and $tamperRes.Why -like 'hash mismatch*') ('blob hash mismatch is rejected (' + $tamperRes.Why + ')')
Assert-True (([IO.File]::ReadAllText((Join-Path $tamperRoot 'LnwZaTH.ps1'))) -eq 'old launcher') 'rejected hash leaves launcher unchanged'

# ---- offline package import
$manifestMap = [ordered]@{}
foreach ($k in $mockContents.Keys) {
    $tf = Join-Path $tmp ('sha-' + ($k -replace '[\\/]', '_'))
    New-TempTextFile $tf $mockContents[$k]
    $manifestMap[$k] = (Get-FileHash -LiteralPath $tf -Algorithm SHA256).Hash.ToLowerInvariant()
}
$manifestJson = ([ordered]@{ schema = 'lnwzath-update-manifest-1'; files = $manifestMap } | ConvertTo-Json -Depth 5)
$zipOffline = Join-Path $tmp 'offline.zip'
New-MockZip $zipOffline @{
    'LnwZaTH-x/LnwZaTH.ps1' = 'new launcher'
    'LnwZaTH-x/LnwZaTH-Updater.ps1' = 'new updater'
    'LnwZaTH-x/LnwZaTH.default.ini' = 'new default'
    'LnwZaTH-x/assets/new.txt' = 'asset'
    'LnwZaTH-x/lnwzath-update-manifest.json' = $manifestJson
}
$offSha = (Get-FileHash -LiteralPath $zipOffline -Algorithm SHA256).Hash.ToLowerInvariant()
$rootO = New-MockRoot 'offline1'
$ro = Import-LnwOfflineUpdate -ZipPath $zipOffline -Root $rootO -ExpectedSha256 'deadbeef' -NoRestart
Assert-True ($ro -eq 'continue' -and ([IO.File]::ReadAllText((Join-Path $rootO 'LnwZaTH.ps1'))) -eq 'old launcher') 'offline import rejects a wrong package sha256'
$ro2 = Import-LnwOfflineUpdate -ZipPath $zipOffline -Root $rootO -ExpectedSha256 $offSha -NoRestart
Assert-True ($ro2 -eq 'updated') ('offline import with matching sha256 works (' + $ro2 + ')')
Assert-True (([IO.File]::ReadAllText((Join-Path $rootO 'LnwZaTH.ps1'))) -eq 'new launcher') 'offline import replaced launcher'
Assert-True (([IO.File]::ReadAllText((Join-Path $rootO 'LnwZaTH.ini'))) -eq 'user settings') 'offline import kept user ini'
$rootO2 = New-MockRoot 'offline2'
$zipTamper = Join-Path $tmp 'offline-tamper.zip'
New-MockZip $zipTamper @{
    'LnwZaTH-x/LnwZaTH.ps1' = 'EVIL launcher'
    'LnwZaTH-x/lnwzath-update-manifest.json' = $manifestJson
}
$tsha = (Get-FileHash -LiteralPath $zipTamper -Algorithm SHA256).Hash.ToLowerInvariant()
$rot = Import-LnwOfflineUpdate -ZipPath $zipTamper -Root $rootO2 -ExpectedSha256 $tsha -NoRestart
Assert-True ($rot -eq 'continue' -and ([IO.File]::ReadAllText((Join-Path $rootO2 'LnwZaTH.ps1'))) -eq 'old launcher') 'offline import rejects a file that fails the manifest'

# ---- local mock GitHub: newer commit -> download, install, record state
$listener = $null
$port = 0
try {
    $probe = New-Object System.Net.Sockets.TcpListener ([System.Net.IPAddress]::Loopback), 0
    $probe.Start(); $port = ([System.Net.IPEndPoint]$probe.LocalEndpoint).Port; $probe.Stop()
    $listener = [System.Net.HttpListener]::new()
    $listener.Prefixes.Add("http://127.0.0.1:$port/")
    $listener.Start()
} catch { $listener = $null }

if ($listener) {
    $remoteSha = 'cccccccccccccccccccccccccccccccccccccccc'
    $zipBytes = [IO.File]::ReadAllBytes($zipOk)
    $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript({
        param($lst, $sha, $bytes, $tree)
        $served = 0
        while ($lst.IsListening -and $served -lt 40) {
            try { $ctx = $lst.GetContext() } catch { break }
            $path = $ctx.Request.Url.AbsolutePath
            $served++
            if ($path -like '/repos/*/commits/*') {
                $body = [Text.Encoding]::UTF8.GetBytes('{"sha":"' + $sha + '","commit":{"committer":{"date":"2026-12-27T10:00:00Z"}}}')
            } elseif ($path -like '/repos/*/git/trees/*') {
                $body = [Text.Encoding]::UTF8.GetBytes($tree)
            } elseif ($path -like '*/archive/*' -and $path -notlike '/missing/*') {
                $body = $bytes
            } elseif ($path -like '*/VERSION') {
                $body = [Text.Encoding]::UTF8.GetBytes('1.1.0')
            } else {
                $ctx.Response.StatusCode = 404
                $body = [byte[]]@()
            }
            $ctx.Response.OutputStream.Write($body, 0, $body.Length)
            $ctx.Response.Close()
        }
    }).AddArgument($listener).AddArgument($remoteSha).AddArgument($zipBytes).AddArgument($treeJson)
    $handle = $ps.BeginInvoke()

    $base = "http://127.0.0.1:$port"
    $root5 = New-MockRoot 'install5'
    [IO.File]::WriteAllText((Join-Path $root5 'VERSION'), '1.1.0')
    Write-LnwUpdateState $root5 'dddddddddddddddddddddddddddddddddddddddd' '1.1.0' '2026-12-01T00:00:00Z' 'lnwzath-rx9060xt'
    # confirmation: a No answer (or no dialog) leaves everything alone
    $script:LnwUpdConfirmHandler = { param($t) return $false }
    $resNo = Invoke-LnwZaTHAutoUpdate -Root $root5 -AutoUpdate -ApiBase $base -ArchiveBase $base -TimeoutSec 5 -NoNotice -NoRestart
    Assert-True ($resNo -eq 'continue' -and ([IO.File]::ReadAllText((Join-Path $root5 'LnwZaTH.ps1'))) -eq 'old launcher') 'declining the confirmation keeps the current files'
    $confirmSeen = ''
    $script:LnwUpdConfirmHandler = { param($t) $script:LnwTestConfirmText = $t; return $true }
    $res = Invoke-LnwZaTHAutoUpdate -Root $root5 -AutoUpdate -ApiBase $base -ArchiveBase $base -TimeoutSec 5 -NoNotice -NoRestart
    $script:LnwUpdConfirmHandler = $null
    Assert-True ($script:LnwTestConfirmText -like '*ccccccc*') 'confirmation text names the new commit'
    Assert-True ($res -eq 'updated') ('newer commit is installed (result ' + $res + ')')
    Assert-True (([IO.File]::ReadAllText((Join-Path $root5 'LnwZaTH.ps1'))) -eq 'new launcher') 'mock update replaced launcher'
    Assert-True (([IO.File]::ReadAllText((Join-Path $root5 'LnwZaTH.ini'))) -eq 'user settings') 'mock update preserved LnwZaTH.ini'
    Assert-True (([IO.File]::ReadAllText((Join-Path $root5 'controls.ini'))) -eq 'user controls') 'mock update preserved controls.ini'
    $st = Read-LnwUpdateState $root5
    Assert-True ($st -and $st.Sha -eq $remoteSha) 'state file records the new commit'

    [IO.File]::WriteAllText((Join-Path $root5 'LnwZaTH.ps1'), 'after update marker')
    $res2 = Invoke-LnwZaTHAutoUpdate -Root $root5 -AutoUpdate -AssumeYes -ApiBase $base -ArchiveBase $base -TimeoutSec 5 -NoNotice -NoRestart
    Assert-True ($res2 -eq 'continue') 'second start with same commit does not update again'
    Assert-True (([IO.File]::ReadAllText((Join-Path $root5 'LnwZaTH.ps1'))) -eq 'after update marker') 'up-to-date start leaves files alone'

    $root6 = New-MockRoot 'install6'
    Write-LnwUpdateState $root6 'dddddddddddddddddddddddddddddddddddddddd' '' '2026-12-01T00:00:00Z' 'lnwzath-rx9060xt'
    $res3 = Invoke-LnwZaTHAutoUpdate -Root $root6 -AutoUpdate -AssumeYes -ApiBase $base -ArchiveBase ($base + '/missing') -TimeoutSec 5 -NoNotice -NoRestart
    Assert-True ($res3 -eq 'continue') 'failed download continues'
    Assert-True (([IO.File]::ReadAllText((Join-Path $root6 'LnwZaTH.ps1'))) -eq 'old launcher') 'failed download keeps current launcher'
    $st6 = Read-LnwUpdateState $root6
    Assert-True ($st6.Sha -ne $remoteSha) 'failed download does not record the new commit'

    try { $listener.Stop(); $listener.Close() } catch { }
    try { $ps.Stop(); $rs.Close() } catch { }
} else {
    Write-Host 'SKIP local mock server (HttpListener unavailable)'
}

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("RESULT pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
