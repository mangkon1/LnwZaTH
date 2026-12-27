# LnwZaTH runtime pre-flight (included by LnwZaTH.ps1).
# Before a launch the launcher checks the runtime components this PC needs for the chosen
# settings (DLSS upscaler / DLSS frame generation models, Streamline when selected, FSR, SDL3)
# and the game folder's key files. Components that are missing can be fetched automatically
# from their official HTTPS sources, verified against pinned SHA-256 hashes and moved into
# place without ever overwriting a file that is already there.
#  - Only runtime components are fetched here. The game itself is never downloaded.
#  - HTTPS only, size caps, timeouts, no redirects off HTTPS.
#  - Every download is staged next to its target (*.lnwzath-*.part) and only moved into
#    place after its SHA-256 matches the pin. A file that exists with a different hash is
#    reported (mismatch) and left alone; replace it by hand or with "Import local DLLs".
#  - Results go to logs\runtimes.log.

$script:LnwRuntimeMaxDownloadMB = 512
$script:LnwRuntimeMaxMemberMB = 192
$script:LnwRuntimeHashCache = @{}

# Official sources and pinned SHA-256 hashes (verified 2026-12).
# Kind 'files': each member is fetched from BaseUrl + '/' + Name.
# Kind 'archive': one zip is fetched, its archive hash checked, then only the listed members
# are extracted (InArchive = path inside the zip) and each one is checked against its own hash.
$script:LnwRuntimePackages = @(
    @{
        Id = 'dlss'; TitleKey = 'prep.pkg_dlss'; Folder = 'bin\dlss'; Kind = 'files'
        BaseUrl = 'https://github.com/NVIDIA/DLSS/raw/9981c6350dc58c0ce21f024fd65e31e851c31689/lib/Windows_x86_64/rel'
        Members = @(
            @{ Name = 'nvngx_dlss.dll'; InArchive = ''; Sha256 = 'd00b5b0ab29c3ca101b70c3a5ecb3a01b7ef33766a3383a28a18623083e6123e'; Bytes = 58956912 }
        )
    },
    @{
        Id = 'dlss-fg'; TitleKey = 'prep.pkg_dlss_fg'; Folder = 'bin\dlss'; Kind = 'files'
        BaseUrl = 'https://github.com/NVIDIA/DLSS/raw/9981c6350dc58c0ce21f024fd65e31e851c31689/lib/Windows_x86_64/rel'
        Members = @(
            @{ Name = 'nvngx_dlssg.dll'; InArchive = ''; Sha256 = '8d59d49b36410dd6b62fef2503a5871d347415bd85d943fa0848563a95dd50c7'; Bytes = 7506544 }
        )
    },
    @{
        Id = 'streamline'; TitleKey = 'prep.pkg_streamline'; Folder = 'bin\dlss'; Kind = 'archive'
        ArchiveUrl = 'https://github.com/NVIDIA-RTX/Streamline/releases/download/v2.14.16/streamline-sdk-v2.14.16.zip'
        ArchiveSha256 = '32041e51db0cab709a271b72a352281b690c2abbd669a827809401a5dd23956b'
        ArchiveBytes = 276016170
        Members = @(
            @{ Name = 'nvngx_dlssg.dll'; InArchive = 'bin/x64/nvngx_dlssg.dll'; Sha256 = '8d59d49b36410dd6b62fef2503a5871d347415bd85d943fa0848563a95dd50c7'; Bytes = 7506544 }
            @{ Name = 'sl.interposer.dll'; InArchive = 'bin/x64/sl.interposer.dll'; Sha256 = 'b1d7395aebd7b9722841d64dcf7433680020b6a8e421f851c16d5ba0c2182edf'; Bytes = 652928 }
            @{ Name = 'sl.common.dll'; InArchive = 'bin/x64/sl.common.dll'; Sha256 = '38eea3b4209afc455636ea372b5933d65fcc13becec6c84d101dcfc4d8648f75'; Bytes = 843904 }
            @{ Name = 'sl.dlss_g.dll'; InArchive = 'bin/x64/sl.dlss_g.dll'; Sha256 = '3ed9538df724993bea8a050195a6a78b9c8c8a566d5b05ade477aab3c390e90f'; Bytes = 637056 }
            @{ Name = 'sl.reflex.dll'; InArchive = 'bin/x64/sl.reflex.dll'; Sha256 = '443577e869352436ff7ec8f4d9c90418d3e95368436ce219261e0f4f07a38122'; Bytes = 388736 }
            @{ Name = 'sl.pcl.dll'; InArchive = 'bin/x64/sl.pcl.dll'; Sha256 = '5698c38e722318681f215c9fe68e45b9bedd51378acc699d8eee26e961e57770'; Bytes = 360064 }
        )
    },
    @{
        Id = 'fsr'; TitleKey = 'prep.pkg_fsr'; Folder = 'bin\fsr'; Kind = 'files'
        BaseUrl = 'https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/raw/7539ae8b6568ad29ed78a753404351daf3b5cca7/Kits/FidelityFX/signedbin'
        Members = @(
            @{ Name = 'amd_fidelityfx_loader_dx12.dll'; InArchive = ''; Sha256 = 'e2191d3c0828be45eb8affd4e3ec0378f2293adc345b772a7170edcf3b021ecb'; Bytes = 39184 }
            @{ Name = 'amd_fidelityfx_upscaler_dx12.dll'; InArchive = ''; Sha256 = 'aad4fccccb29084a655f9a4f9f613bd22c8c03fb4a0f8840148cc6543b4ccace'; Bytes = 57664272 }
            @{ Name = 'amd_fidelityfx_framegeneration_dx12.dll'; InArchive = ''; Sha256 = 'e6843252f58b0341a0d80f6a20bc0d840643ee95bc48c22cac08745344577bb6'; Bytes = 29679376 }
        )
    },
    @{
        Id = 'sdl'; TitleKey = 'prep.pkg_sdl'; Folder = 'bin'; Kind = 'archive'
        ArchiveUrl = 'https://github.com/libsdl-org/SDL/releases/download/release-3.4.22/SDL3-3.4.22-win32-x64.zip'
        ArchiveSha256 = '274a51d063f1e66dc4a529af80e52e5f9de382be3f045b84f0560d76b277f417'
        ArchiveBytes = 1168379
        Members = @(
            @{ Name = 'SDL3.dll'; InArchive = 'SDL3.dll'; Sha256 = '6cffcf8abea2d0368ac7685e1e9bdf02a4f8d02bc33f623801f5898de70c9aa1'; Bytes = 2876416 }
        )
    }
)
$script:LnwRuntimePackageMap = @{}
foreach ($pkgDef in $script:LnwRuntimePackages) { $script:LnwRuntimePackageMap[[string]$pkgDef.Id] = $pkgDef }

function Get-RuntimePackage([string]$Id) {
    if ($script:LnwRuntimePackageMap.ContainsKey($Id)) { return $script:LnwRuntimePackageMap[$Id] }
    return $null
}

function Get-RuntimeMemberPath($Pkg, $Member) {
    $sub = [string]$Pkg.Folder
    if ($Member.ContainsKey('Folder')) { $sub = [string]$Member.Folder }
    if ($sub) { return (Join-Path (Join-Path $Root $sub) ([string]$Member.Name)) }
    return (Join-Path $Root ([string]$Member.Name))
}

# What the engine will actually try to use for the current settings (ignores what is on disk),
# so the pre-flight asks for the right vendor's files before any fallback happens.
function Test-RuntimeStreamlineWanted($Cfg) {
    if (-not $Cfg) { return $false }
    try {
        if ([string]$Cfg['env.LARP_FG_BACKEND'] -eq 'streamline') { return $true }
        if ([string]$Cfg['env.LARP_STREAMLINE_DIR']) { return $true }
    } catch { }
    return $false
}

function Get-IntendedUpscaler($Preset, $Gpu) {
    $want = [string]$Preset.Upscaler
    $rtx = $Gpu.IsNvidia -and $Gpu.Arch -in 'turing', 'ampere', 'ada', 'blackwell', 'nvidia'
    if ($want -eq 'auto') { $want = if ($rtx) { 'dlss' } else { 'fsr' } }
    if ($want -eq 'dlss' -and -not $rtx) { return 'fsr' }
    return $want
}

function Get-IntendedGenerator($Plan, $Cfg, $Gpu) {
    if ($null -eq $Plan -or [int]$Plan.Multiplier -le 1) { return '' }
    $engine = [string]$Cfg['fg_engine']
    $nvFg = [bool]($Gpu.IsNvidia -and $Gpu.Arch -in 'ada', 'blackwell')
    if ($engine -eq 'dlss') { if ($nvFg) { return 'dlss' } else { return 'fsr' } }
    if ($engine -in 'fsr', 'mvfg') { return $engine }
    if ([int]$Plan.Multiplier -le 2) { if ($nvFg) { return 'dlss' } else { return 'fsr' } }
    return 'mvfg'
}

function Get-RuntimeSelectionFor([string]$Upscaler, [string]$Generator, $Cfg) {
    $ids = New-Object System.Collections.ArrayList
    $stream = Test-RuntimeStreamlineWanted $Cfg
    if ($Upscaler -eq 'dlss') { [void]$ids.Add('dlss') }
    if ($Generator -eq 'dlss' -and -not $stream) { [void]$ids.Add('dlss-fg') }
    if ($stream) { [void]$ids.Add('streamline') }
    if ($Upscaler -eq 'fsr' -or $Generator -eq 'fsr') { [void]$ids.Add('fsr') }
    if (-not (Test-Path -LiteralPath (Join-Path $Root 'bin\SDL3.dll'))) { [void]$ids.Add('sdl') }
    return @($ids.ToArray())
}

function Get-DefaultRuntimeSelection($Gpu) {
    $ids = New-Object System.Collections.ArrayList
    if ($Gpu.IsNvidia) {
        [void]$ids.Add('dlss')
        if ($Gpu.Arch -in 'ada', 'blackwell') { [void]$ids.Add('dlss-fg') }
    } else {
        [void]$ids.Add('fsr')
    }
    if (-not (Test-Path -LiteralPath (Join-Path $Root 'bin\SDL3.dll'))) { [void]$ids.Add('sdl') }
    return @($ids.ToArray())
}

# Preset, upscaler, generator and runtime ids the current launcher settings will ask for.
# Uses the same helpers as Start-Game but looks at the card, not at the files on disk.
function Get-IntendedPreparation($Cfg, $Gpu, $Guard, $Cpu) {
    $rp = Resolve-Preset ([string]$Cfg['preset']) $Gpu $Guard
    $presetKey = $rp.Key
    $preset = $Presets[$presetKey]
    $ups = Get-IntendedUpscaler $preset $Gpu
    $maxFps = [string]$Cfg['max_fps']; $mode = [string]$Cfg['fps_mode']; $fg = [string]$Cfg['frame_generation']; $engine = [string]$Cfg['fg_engine']
    $plan = Get-FpsPlan $maxFps $mode $fg $engine $presetKey
    $assist = Get-CpuAssist $Cfg $Cpu $Gpu
    $ap = Get-AssistPlan $assist $maxFps $mode $fg $engine $presetKey
    if ($ap) { $plan = $ap }
    $gen = Get-IntendedGenerator $plan $Cfg $Gpu
    $ids = Get-RuntimeSelectionFor $ups $gen $Cfg
    return @{ PresetKey = $presetKey; Upscaler = $ups; Generator = $gen; Multiplier = [int]$plan.Multiplier; Plan = $plan; Ids = @($ids) }
}

# Key files of the game folder (read-only: nothing is created in the folder).
function Get-RuntimeGameIssues([string]$GameDir) {
    $out = @()
    if (-not $GameDir) { return @() }
    try {
        if (-not (Test-Path -LiteralPath $GameDir -PathType Container)) { return @() }
        if (-not (Test-Path -LiteralPath (Join-Path $GameDir $GameExeName) -PathType Leaf)) { $out += (T 'imp.exe_missing' $GameExeName) }
        $rpf = @()
        foreach ($d in @($GameDir, (Join-Path $GameDir 'data'))) {
            if (Test-Path -LiteralPath $d -PathType Container) { $rpf += @(Get-ChildItem -LiteralPath $d -Filter '*.rpf' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) }
        }
        if ($rpf.Count -eq 0) { $out += (T 'imp.rpf_missing') }
        $rel = if ($script:TtdbGraphicsRel) { [string]$script:TtdbGraphicsRel } else { 'data\ttdb\graphics\ttdb_graphics.ttpf' }
        if (-not (Test-Path -LiteralPath (Join-Path $GameDir $rel) -PathType Leaf)) { $out += (T 'imp.ttpf_missing' $rel) }
    } catch { }
    return @($out)
}

function Write-RuntimeLog([string]$Line) {
    try {
        $dir = Join-Path $Root 'logs'
        if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
        $enc = New-Object System.Text.UTF8Encoding($false)
        $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        [IO.File]::AppendAllText((Join-Path $dir 'runtimes.log'), ("[{0}] {1}`r`n" -f $stamp, $Line), $enc)
    } catch { }
}

# SHA-256 of a file against its pin. Results are memoized per process by path, length and write time.
function Test-RuntimeFileHash([string]$Path, [string]$Sha256) {
    try {
        $fi = New-Object System.IO.FileInfo($Path)
        if (-not $fi.Exists) { return $false }
        $want = $Sha256.ToLowerInvariant()
        $key = '{0}|{1}|{2}' -f $fi.FullName.ToLowerInvariant(), $fi.Length, $fi.LastWriteTimeUtc.Ticks
        if ($script:LnwRuntimeHashCache.ContainsKey($key)) { return ($script:LnwRuntimeHashCache[$key] -eq $want) }
        # P1: reuse the hash saved on disk while path, size and write time are unchanged
        # (sha_cache_enabled=on). The result is still compared with the pinned hash.
        if (Get-Command Get-LnwSha256Cached -ErrorAction SilentlyContinue) { $got = Get-LnwSha256Cached $fi.FullName }
        else { $got = (Get-FileHash -LiteralPath $fi.FullName -Algorithm SHA256).Hash.ToLowerInvariant() }
        $script:LnwRuntimeHashCache[$key] = $got
        return ($got -eq $want)
    } catch { return $false }
}

# State of the selected runtime packages: ok | missing | mismatch.
# Full mode checks lengths and SHA-256 hashes; -Quick checks presence and length only (UI refresh).
function Get-RuntimeStatus([string[]]$Ids, [switch]$Quick) {
    if (-not $Ids -or $Ids.Count -eq 0) { $Ids = [string[]]@($script:LnwRuntimePackages | ForEach-Object { [string]$_.Id }) }
    $out = New-Object System.Collections.ArrayList
    foreach ($id in $Ids) {
        $pkg = Get-RuntimePackage ([string]$id)
        if (-not $pkg) { continue }
        $miss = New-Object System.Collections.ArrayList
        $bad = New-Object System.Collections.ArrayList
        $members = New-Object System.Collections.ArrayList
        $present = 0
        foreach ($mb in @($pkg.Members)) {
            $fp = Get-RuntimeMemberPath $pkg $mb
            $st = 'ok'
            if (-not (Test-Path -LiteralPath $fp -PathType Leaf)) { $st = 'missing' }
            else {
                $fi = New-Object System.IO.FileInfo($fp)
                if ([int64]$mb.Bytes -gt 0 -and $fi.Length -ne [int64]$mb.Bytes) { $st = 'mismatch' }
                elseif (-not $Quick -and -not (Test-RuntimeFileHash $fp ([string]$mb.Sha256))) { $st = 'mismatch' }
            }
            if ($st -eq 'ok') { $present++ } elseif ($st -eq 'missing') { [void]$miss.Add([string]$mb.Name) } else { [void]$bad.Add([string]$mb.Name) }
            [void]$members.Add(@{ Name = [string]$mb.Name; Path = $fp; State = $st })
        }
        $state = if ($miss.Count -gt 0) { 'missing' } elseif ($bad.Count -gt 0) { 'mismatch' } else { 'ok' }
        [void]$out.Add([pscustomobject]@{
                Id = [string]$pkg.Id; TitleKey = [string]$pkg.TitleKey; Title = (T ([string]$pkg.TitleKey)); Folder = [string]$pkg.Folder
                State = $state; Missing = @($miss.ToArray()); Mismatched = @($bad.ToArray()); Present = $present; Total = @($pkg.Members).Count
                Members = @($members.ToArray())
            })
    }
    return @($out.ToArray())
}

function Get-RuntimeQuickStatus([string[]]$Ids) { return @(Get-RuntimeStatus -Ids $Ids -Quick) }

function Get-RuntimePackagesSummary($States) {
    $parts = @()
    foreach ($st in @($States)) {
        if (-not $st) { continue }
        $k = switch ([string]$st.State) { 'ok' { 'prep.state_ok' } 'missing' { 'prep.state_missing' } default { 'prep.state_mismatch' } }
        $parts += ('{0}: {1}' -f $st.Title, (T $k))
    }
    return ($parts -join ' / ')
}

function Get-RuntimeErrorInfo($ErrorObject) {
    $ex = $ErrorObject
    if ($ex -is [System.Management.Automation.ErrorRecord]) { $ex = $ex.Exception }
    while ($ex -is [System.Management.Automation.MethodInvocationException] -and $ex.InnerException) { $ex = $ex.InnerException }
    if ($ex -is [System.Net.WebException]) {
        $st = $ex.Status
        if ($st -eq [System.Net.WebExceptionStatus]::Timeout) { return @{ Code = 'timeout'; Arg = '' } }
        if ($st -eq [System.Net.WebExceptionStatus]::NameResolutionFailure) { return @{ Code = 'dns'; Arg = '' } }
        if ($st -eq [System.Net.WebExceptionStatus]::ConnectFailure) { return @{ Code = 'connect'; Arg = '' } }
        if ($st -eq [System.Net.WebExceptionStatus]::TrustFailure -or $st -eq [System.Net.WebExceptionStatus]::SecureChannelFailure) { return @{ Code = 'tls'; Arg = '' } }
        if ($st -eq [System.Net.WebExceptionStatus]::ProtocolError) {
            $code = ''
            try { if ($ex.Response) { $code = [string][int]$ex.Response.StatusCode } } catch { }
            return @{ Code = 'http'; Arg = $code }
        }
        return @{ Code = 'connect'; Arg = '' }
    }
    if ($ex -is [System.UnauthorizedAccessException]) { return @{ Code = 'disk'; Arg = '' } }
    if ($ex -is [System.IO.IOException]) { return @{ Code = 'disk'; Arg = '' } }
    $msg = ''
    if ($ex) { $msg = [string]$ex.Message }
    return @{ Code = 'other'; Arg = $msg }
}

function Format-RuntimeError($Info) {
    $code = [string]$Info.Code
    if ($code -eq 'http') { return (T 'prep.err_http' ([string]$Info.Arg)) }
    if ($code -eq 'other') { return (T 'prep.err_other' ([string]$Info.Arg)) }
    $k = 'prep.err_' + $code
    $s = T $k
    if ($s -eq $k) { return (T 'prep.err_other' ([string]$Info.Arg)) }
    return $s
}

# One HTTPS GET into DestPath (a temporary file). Returns @{ Ok; Code; Arg; Bytes }.
# MaxBytes caps both the announced Content-Length and the bytes actually written.
function Invoke-RuntimeHttpDownload([string]$Url, [string]$DestPath, [int64]$MaxBytes, [int]$TimeoutMs, [int]$ReadTimeoutMs, [scriptblock]$OnProgress, [string]$Label, [string]$FileName) {
    $res = @{ Ok = $false; Code = 'other'; Arg = ''; Bytes = [int64]0 }
    $resp = $null; $inStream = $null; $outStream = $null
    try {
        if ($Url -notmatch '^https://') { $res.Code = 'tls'; $res.Arg = 'https'; return $res }
        try { [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12 } catch { }
        $req = [System.Net.WebRequest]::Create($Url)
        $req.Method = 'GET'
        $req.UserAgent = 'LnwZaTH/1.0'
        $req.AllowAutoRedirect = $true
        $req.MaximumAutomaticRedirections = 6
        $req.Timeout = $TimeoutMs
        $req.ReadWriteTimeout = $ReadTimeoutMs
        $resp = [System.Net.HttpWebResponse]$req.GetResponse()
        if ($resp.ResponseUri -and $resp.ResponseUri.Scheme -ne 'https') { $res.Code = 'tls'; $res.Arg = 'redirect'; return $res }
        $total = [int64]$resp.ContentLength
        if ($total -gt $MaxBytes) { $res.Code = 'size'; $res.Arg = ''; return $res }
        $inStream = $resp.GetResponseStream()
        $dir = Split-Path -Parent $DestPath
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
        $outStream = [System.IO.File]::Create($DestPath)
        $buf = New-Object byte[] 131072
        $done = [int64]0
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $lastMs = -1000
        while ($true) {
            $n = $inStream.Read($buf, 0, $buf.Length)
            if ($n -le 0) { break }
            $done += $n
            if ($done -gt $MaxBytes) { $res.Code = 'size'; return $res }
            $outStream.Write($buf, 0, $n)
            if ($OnProgress -and ($sw.ElapsedMilliseconds - $lastMs) -ge 120) {
                $lastMs = $sw.ElapsedMilliseconds
                $pct = if ($total -gt 0) { [int][math]::Min(100, [math]::Floor($done * 100.0 / $total)) } else { -1 }
                try { $null = & $OnProgress @{ Phase = 'download'; Title = $Label; File = $FileName; Done = $done; Total = $total; Percent = $pct } } catch { }
            }
        }
        $outStream.Close(); $outStream = $null
        $inStream.Close(); $inStream = $null
        $resp.Close(); $resp = $null
        if ($total -gt 0 -and $done -ne $total) { $res.Code = 'connect'; return $res }
        $res.Ok = $true; $res.Bytes = $done
        return $res
    } catch {
        $ei = Get-RuntimeErrorInfo $_
        $res.Code = $ei.Code; $res.Arg = $ei.Arg
        return $res
    } finally {
        if ($outStream) { try { $outStream.Close() } catch { } }
        if ($inStream) { try { $inStream.Close() } catch { } }
        if ($resp) { try { $resp.Close() } catch { } }
        if (-not $res.Ok) { try { if ([IO.File]::Exists($DestPath)) { [IO.File]::Delete($DestPath) } } catch { } }
    }
}

# Extracts one zip entry into DestPath (temporary file) with a size cap.
function Expand-RuntimeZipMember($Entry, [string]$DestPath, [int64]$MaxBytes) {
    $res = @{ Ok = $false; Code = 'archive'; Arg = ''; Bytes = [int64]0 }
    $inS = $null; $outS = $null
    try {
        if ([int64]$Entry.Length -gt $MaxBytes) { $res.Code = 'size'; return $res }
        $inS = $Entry.Open()
        $dir = Split-Path -Parent $DestPath
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
        $outS = [System.IO.File]::Create($DestPath)
        $buf = New-Object byte[] 131072
        $done = [int64]0
        while ($true) {
            $n = $inS.Read($buf, 0, $buf.Length)
            if ($n -le 0) { break }
            $done += $n
            if ($done -gt $MaxBytes) { $res.Code = 'size'; return $res }
            $outS.Write($buf, 0, $n)
        }
        $res.Ok = $true; $res.Bytes = $done
        return $res
    } catch {
        $res.Code = 'archive'; $res.Arg = ''
        return $res
    } finally {
        if ($outS) { try { $outS.Close() } catch { } }
        if ($inS) { try { $inS.Close() } catch { } }
        if (-not $res.Ok) { try { if ([IO.File]::Exists($DestPath)) { [IO.File]::Delete($DestPath) } } catch { } }
    }
}

# Pre-flight: check the selected runtime packages (and, when given, the game folder's key
# files) and fetch what is missing. Returns an object:
#   Ok              no failure and nothing required is still missing (mismatched files do not block)
#   Packages        full status per selected package (after the run)
#   Installed       file names installed by this run; InstalledTitles = their package titles
#   Failed          @{ Id; TitleKey; Title; Code; Arg; Message } per failed package
#   Missing / Mismatched  titles still missing / with a different hash
#   Summary         one line, e.g. "DLSS upscaler: OK / FSR: missing"; GameIssues = text rows
function Invoke-RuntimePreflight {
    param(
        [string[]]$Ids,
        $Cfg,
        [switch]$Manual,
        [switch]$CheckOnly,
        [scriptblock]$OnProgress,
        [string]$GameDir
    )
    $selIds = @($Ids | Where-Object { $_ })
    if ($selIds.Count -eq 0) {
        if ($script:gpu) { $selIds = @(Get-DefaultRuntimeSelection $script:gpu) } else { $selIds = @($script:LnwRuntimePackages | ForEach-Object { [string]$_.Id }) }
    }
    $gameIssues = @()
    if ($GameDir) { $gameIssues = @(Get-RuntimeGameIssues $GameDir) }
    $emit = { param($Info) if ($OnProgress) { try { $null = & $OnProgress $Info } catch { } } }
    & $emit @{ Phase = 'check'; Title = '' }

    if ($CheckOnly) {
        $chk = @(Get-RuntimeStatus -Ids $selIds)
        $missT = @($chk | Where-Object { $_.State -eq 'missing' } | ForEach-Object { $_.Title })
        $badT = @($chk | Where-Object { $_.State -eq 'mismatch' } | ForEach-Object { $_.Title })
        $sumC = Get-RuntimePackagesSummary $chk
        if (-not $OnProgress) {
            Write-Host (T 'row.prep' $sumC)
            foreach ($gi in $gameIssues) { Write-Host (T 'warn.prefix' $gi) -ForegroundColor Yellow }
        }
        return [pscustomobject]@{
            Ok = ($missT.Count -eq 0); CheckOnly = $true; Manual = [bool]$Manual; Packages = $chk
            Installed = @(); InstalledTitles = @(); InstalledCount = 0; Failed = @()
            Missing = $missT; Mismatched = $badT; Summary = $sumC; GameIssues = $gameIssues
        }
    }

    $timeoutMs = if ($Manual) { 15000 } else { 10000 }
    $readMs = if ($Manual) { 90000 } else { 45000 }
    $deadlineMs = if ($Manual) { 900000 } else { 300000 }
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $installedNames = New-Object System.Collections.ArrayList
    $installedTitles = New-Object System.Collections.ArrayList
    $failed = New-Object System.Collections.ArrayList
    $maxArchive = [int64]$script:LnwRuntimeMaxDownloadMB * 1MB
    $maxMember = [int64]$script:LnwRuntimeMaxMemberMB * 1MB

    foreach ($id in $selIds) {
        $pkg = Get-RuntimePackage ([string]$id)
        if (-not $pkg) { continue }
        $title = T ([string]$pkg.TitleKey)
        $st = @(Get-RuntimeStatus -Ids @([string]$pkg.Id))[0]
        if ($st.State -ne 'missing') { continue }
        $missingNames = @($st.Missing)
        $targets = @(@($pkg.Members) | Where-Object { $missingNames -contains [string]$_.Name })
        if ($targets.Count -eq 0) { continue }
        & $emit @{ Phase = 'start'; Id = [string]$pkg.Id; Title = $title }
        if (-not $OnProgress) { Write-Host (T 'prep.fetching' $title) }
        Write-RuntimeLog ('start {0} ({1} missing)' -f $pkg.Id, $targets.Count)
        $staged = New-Object System.Collections.ArrayList
        $pkgFail = $null
        $okPkg = $true

        if ([string]$pkg.Kind -eq 'files') {
            foreach ($mb in $targets) {
                if ($sw.ElapsedMilliseconds -gt $deadlineMs) { $pkgFail = @{ Code = 'deadline'; Arg = '' }; $okPkg = $false; break }
                if ([int64]$mb.Bytes -gt $maxMember) { $pkgFail = @{ Code = 'size'; Arg = [string]$mb.Name }; $okPkg = $false; break }
                $dest = Get-RuntimeMemberPath $pkg $mb
                $dir = Split-Path -Parent $dest
                if ($dir -and -not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
                $tmp = $dest + '.lnwzath-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.part'
                $url = ([string]$pkg.BaseUrl).TrimEnd('/') + '/' + [string]$mb.Name
                $dl = Invoke-RuntimeHttpDownload -Url $url -DestPath $tmp -MaxBytes ([int64]$mb.Bytes) -TimeoutMs $timeoutMs -ReadTimeoutMs $readMs -OnProgress $OnProgress -Label $title -FileName ([string]$mb.Name)
                if (-not $dl.Ok) {
                    try { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } } catch { }
                    $pkgFail = @{ Code = $dl.Code; Arg = $dl.Arg }; $okPkg = $false; break
                }
                & $emit @{ Phase = 'verify'; Id = [string]$pkg.Id; Title = $title; File = [string]$mb.Name }
                if (-not (Test-RuntimeFileHash $tmp ([string]$mb.Sha256))) {
                    try { [IO.File]::Delete($tmp) } catch { }
                    $pkgFail = @{ Code = 'verify'; Arg = [string]$mb.Name }; $okPkg = $false; break
                }
                [void]$staged.Add(@{ Tmp = $tmp; Dest = $dest; Name = [string]$mb.Name })
            }
        } else {
            if ($sw.ElapsedMilliseconds -gt $deadlineMs) { $pkgFail = @{ Code = 'deadline'; Arg = '' }; $okPkg = $false }
            elseif ([int64]$pkg.ArchiveBytes -gt $maxArchive) { $pkgFail = @{ Code = 'size'; Arg = '' }; $okPkg = $false }
            else {
                $stageDir = Join-Path $Root ([string]$pkg.Folder)
                if (-not (Test-Path -LiteralPath $stageDir)) { [void](New-Item -ItemType Directory -Path $stageDir -Force) }
                $zipTmp = Join-Path $stageDir ('.lnwzath-' + [string]$pkg.Id + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.zip')
                try {
                    $dl = Invoke-RuntimeHttpDownload -Url ([string]$pkg.ArchiveUrl) -DestPath $zipTmp -MaxBytes ([int64]$pkg.ArchiveBytes) -TimeoutMs $timeoutMs -ReadTimeoutMs $readMs -OnProgress $OnProgress -Label $title -FileName ([string]$pkg.Id + '.zip')
                    if (-not $dl.Ok) { $pkgFail = @{ Code = $dl.Code; Arg = $dl.Arg }; $okPkg = $false }
                    else {
                        & $emit @{ Phase = 'verify'; Id = [string]$pkg.Id; Title = $title; File = ([string]$pkg.Id + '.zip') }
                        if (-not (Test-RuntimeFileHash $zipTmp ([string]$pkg.ArchiveSha256))) { $pkgFail = @{ Code = 'verify'; Arg = ([string]$pkg.Id + '.zip') }; $okPkg = $false }
                        else {
                            $zip = $null
                            try {
                                Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
                                $zip = [System.IO.Compression.ZipFile]::OpenRead($zipTmp)
                                foreach ($mb in $targets) {
                                    if ($sw.ElapsedMilliseconds -gt $deadlineMs) { $pkgFail = @{ Code = 'deadline'; Arg = '' }; $okPkg = $false; break }
                                    if ([int64]$mb.Bytes -gt $maxMember) { $pkgFail = @{ Code = 'size'; Arg = [string]$mb.Name }; $okPkg = $false; break }
                                    $wantName = ([string]$mb.InArchive).Replace('\', '/')
                                    $entry = $null
                                    foreach ($e in $zip.Entries) { if (($e.FullName.Replace('\', '/')) -ieq $wantName) { $entry = $e; break } }
                                    if (-not $entry) { $pkgFail = @{ Code = 'archive'; Arg = [string]$mb.Name }; $okPkg = $false; break }
                                    $dest = Get-RuntimeMemberPath $pkg $mb
                                    $dir = Split-Path -Parent $dest
                                    if ($dir -and -not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
                                    $tmp = $dest + '.lnwzath-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.part'
                                    & $emit @{ Phase = 'extract'; Id = [string]$pkg.Id; Title = $title; File = [string]$mb.Name }
                                    $ex = Expand-RuntimeZipMember $entry $tmp ([int64]$mb.Bytes)
                                    if (-not $ex.Ok) { $pkgFail = @{ Code = $ex.Code; Arg = [string]$mb.Name }; $okPkg = $false; break }
                                    if (-not (Test-RuntimeFileHash $tmp ([string]$mb.Sha256))) {
                                        try { [IO.File]::Delete($tmp) } catch { }
                                        $pkgFail = @{ Code = 'verify'; Arg = [string]$mb.Name }; $okPkg = $false; break
                                    }
                                    [void]$staged.Add(@{ Tmp = $tmp; Dest = $dest; Name = [string]$mb.Name })
                                }
                            } catch {
                                $pkgFail = @{ Code = 'archive'; Arg = '' }; $okPkg = $false
                            } finally {
                                if ($zip) { try { $zip.Dispose() } catch { } }
                            }
                        }
                    }
                } finally {
                    try { if ([IO.File]::Exists($zipTmp)) { [IO.File]::Delete($zipTmp) } } catch { }
                }
            }
        }

        # Move verified files into place: never overwrite a file that exists (noclobber).
        if ($okPkg -and $staged.Count -gt 0) {
            foreach ($it in $staged) {
                try {
                    if ([IO.File]::Exists($it.Dest)) { [IO.File]::Delete($it.Tmp) }
                    else { [IO.File]::Move($it.Tmp, $it.Dest) }
                } catch {
                    $pkgFail = @{ Code = 'disk'; Arg = [string]$it.Name }; $okPkg = $false
                }
            }
        }
        if (-not $okPkg) {
            foreach ($it in $staged) { try { if ([IO.File]::Exists($it.Tmp)) { [IO.File]::Delete($it.Tmp) } } catch { } }
        }

        $st2 = @(Get-RuntimeStatus -Ids @([string]$pkg.Id))[0]
        if ($okPkg -and $st2.State -ne 'missing') {
            $doneNames = @($targets | ForEach-Object { [string]$_.Name })
            foreach ($nm in $doneNames) { [void]$installedNames.Add($nm) }
            [void]$installedTitles.Add($title)
            Write-RuntimeLog ('installed {0}: {1}' -f $pkg.Id, ($doneNames -join ', '))
            & $emit @{ Phase = 'installed'; Id = [string]$pkg.Id; Title = $title; Files = $doneNames }
            if (-not $OnProgress) { Write-Host (T 'prep.installed' $doneNames.Count ($doneNames -join ', ')) -ForegroundColor Green }
        } else {
            if (-not $pkgFail) { $pkgFail = @{ Code = 'verify'; Arg = '' } }
            $msg = Format-RuntimeError $pkgFail
            [void]$failed.Add(@{ Id = [string]$pkg.Id; TitleKey = [string]$pkg.TitleKey; Title = $title; Code = [string]$pkgFail.Code; Arg = [string]$pkgFail.Arg; Message = $msg })
            Write-RuntimeLog ('failed {0}: {1} {2}' -f $pkg.Id, $pkgFail.Code, $pkgFail.Arg)
            & $emit @{ Phase = 'failed'; Id = [string]$pkg.Id; Title = $title; Code = [string]$pkgFail.Code; Message = $msg }
            if (-not $OnProgress) { Write-Host (T 'prep.failed' $title $msg) -ForegroundColor Yellow }
        }
    }

    $final = @(Get-RuntimeStatus -Ids $selIds)
    $remainingMissing = @($final | Where-Object { $_.State -eq 'missing' } | ForEach-Object { $_.Title })
    $mismatchedTitles = @($final | Where-Object { $_.State -eq 'mismatch' } | ForEach-Object { $_.Title })
    $summary = Get-RuntimePackagesSummary $final
    $ok = ($failed.Count -eq 0 -and $remainingMissing.Count -eq 0)
    & $emit @{ Phase = 'done'; Ok = $ok; Summary = $summary }
    if (-not $OnProgress) { Write-Host (T 'row.prep' $summary) }
    return [pscustomobject]@{
        Ok = $ok; CheckOnly = $false; Manual = [bool]$Manual; Packages = $final
        Installed = @($installedNames.ToArray()); InstalledTitles = @($installedTitles.ToArray()); InstalledCount = $installedNames.Count
        Failed = @($failed.ToArray()); Missing = $remainingMissing; Mismatched = $mismatchedTitles
        Summary = $summary; GameIssues = $gameIssues
    }
}
