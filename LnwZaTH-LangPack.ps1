# LnwZaTH language packs (repo mangkon1/LnwZaTHSUB): catalog lookup, verified download,
# safe install and removal. ASCII only. Dot-sourced by LnwZaTH.ps1.
# Nothing here edits the game's original archives: verified packs are stored under
# <Root>\langpacks\<id>\ and a copy is staged under <game folder>\LnwZaTH_LangPacks\<id>\.

$script:LnwLpBaseUrl  = 'https://raw.githubusercontent.com/mangkon1/LnwZaTHSUB/main'
$script:LnwLpRepoSlug = 'mangkon1/LnwZaTHSUB'
$script:LnwLpStateDir = 'langpacks'
$script:LnwLpStageDir = 'LnwZaTH_LangPacks'
$script:LnwLpIdRx     = '^[a-z0-9][a-z0-9-]{1,31}$'
$script:LnwLpDirRx    = '^packs/[a-z0-9][a-z0-9-]{1,31}$'
$script:LnwLpRelRx    = '^packs/(index\.json|[a-z0-9][a-z0-9-]{1,31}/[A-Za-z0-9._-]{1,64})$'
$script:LnwLpLeafRx   = '^[A-Za-z0-9._-]{1,64}$'
$script:LnwLpSubIds   = @('original', 'th-l1', 'th-l2', 'th-l3')

function Get-LnwLpBytesHash([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $h = $sha.ComputeHash($Bytes) } finally { $sha.Dispose() }
    return (($h | ForEach-Object { $_.ToString('x2') }) -join '')
}

function Get-LnwLpFileHash([string]$Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::OpenRead($Path)
    try { $h = $sha.ComputeHash($fs) } finally { $fs.Dispose(); $sha.Dispose() }
    return (($h | ForEach-Object { $_.ToString('x2') }) -join '')
}

# Empty = pinned repository (HTTPS). https://... = another base URL. Else a local folder that
# holds packs\index.json (offline installs / tests).
function Get-LnwLpSourceBase([string]$Source) {
    $src = ''
    if ($Source) { $src = $Source.Trim() }
    if (-not $src) { return $script:LnwLpBaseUrl }
    if ($src -match '^(?i)https://') { return $src.TrimEnd('/') }
    if ($src -match '^(?i)http://') { throw 'lang_pack_source must be an https:// URL or a local folder' }
    if (Test-Path -LiteralPath $src -PathType Container) { return (Resolve-Path -LiteralPath $src).Path }
    throw ('lang_pack_source not found: ' + $src)
}

# Returns the raw bytes of one file below the pack root ('packs/index.json', 'packs/<id>/pack.json', ...).
function Get-LnwLpBytes([string]$Base, [string]$Rel) {
    if ($Rel -notmatch $script:LnwLpRelRx) { throw ('bad pack path: ' + $Rel) }
    if ($Base -match '^(?i)https://') {
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
        $wc = New-Object System.Net.WebClient
        try { $wc.Headers.Add('User-Agent', 'LnwZaTH'); return $wc.DownloadData(($Base + '/' + $Rel)) } finally { $wc.Dispose() }
    }
    $full = Join-Path $Base ($Rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { throw ('file missing at source: ' + $Rel) }
    return [IO.File]::ReadAllBytes($full)
}

function Get-LnwLpCatalog([string]$Source) {
    $base = Get-LnwLpSourceBase $Source
    $raw = [Text.Encoding]::UTF8.GetString((Get-LnwLpBytes $base 'packs/index.json'))
    $cat = $raw | ConvertFrom-Json
    if ($null -eq $cat -or [int]$cat.schema -ne 1) { throw 'unsupported language pack catalog (schema)' }
    return @{ Base = $base; Catalog = $cat }
}

function Get-LnwLpInstalledPath([string]$Root) { return (Join-Path (Join-Path $Root $script:LnwLpStateDir) 'installed.json') }

# Returns an ordered map pack id -> entry (id, kind, level, name, version, entries, installedAt, staged).
function Read-LnwLpInstalled([string]$Root) {
    $map = [ordered]@{}
    $path = Get-LnwLpInstalledPath $Root
    if (-not (Test-Path -LiteralPath $path)) { return $map }
    try {
        $doc = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | ConvertFrom-Json
        foreach ($p in @($doc.packs)) { if ($p -and ([string]$p.id -match $script:LnwLpIdRx)) { $map[[string]$p.id] = $p } }
    } catch { }
    return $map
}

function Write-LnwLpInstalled([string]$Root, $Map) {
    $dir = Join-Path $Root $script:LnwLpStateDir
    if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    $items = @(); foreach ($k in $Map.Keys) { $items += $Map[$k] }
    $doc = [ordered]@{ schema = 1; repo = $script:LnwLpRepoSlug; packs = $items }
    $json = ($doc | ConvertTo-Json -Depth 6) + "`r`n"
    [IO.File]::WriteAllText((Join-Path $dir 'installed.json'), $json, (New-Object System.Text.UTF8Encoding($false)))
}

# Downloads (or reuses the cached copy of) one pack, checks size + SHA-256 against the catalog
# and the manifest, stores it under <Root>\langpacks\<id>\ and stages it to the game folder.
function Install-LnwLpPack {
    param([string]$Root, [string]$GameDir = '', [string]$PackId, [string]$Source = '')
    if ($PackId -notmatch $script:LnwLpIdRx) { throw ('bad pack id: ' + $PackId) }
    $got = Get-LnwLpCatalog $Source
    $base = [string]$got.Base; $cat = $got.Catalog
    $ent = $null
    foreach ($p in @($cat.packs)) { if ([string]$p.id -eq $PackId) { $ent = $p; break } }
    if ($null -eq $ent) { throw ('pack not in catalog: ' + $PackId) }
    $packRel = [string]$ent.path
    # the catalog names the pack folder: packs\<id> (same id as the entry, never anything else)
    if ($packRel -notmatch $script:LnwLpDirRx -or $packRel -ne ('packs/' + $PackId)) { throw ('bad catalog path: ' + $packRel) }

    $stateRoot = Join-Path $Root $script:LnwLpStateDir
    $stateDir = Join-Path $stateRoot $PackId
    if (-not (Test-Path -LiteralPath $stateDir)) { [void](New-Item -ItemType Directory -Path $stateDir -Force) }

    # 1) manifest packs/<id>/pack.json
    $manRel = $packRel + '/pack.json'
    $manBytes = Get-LnwLpBytes $base $manRel
    if ([int64]$ent.manifestSize -gt 0 -and $manBytes.Length -ne [int64]$ent.manifestSize) { throw ('pack.json size mismatch: ' + $PackId) }
    $manSha = ([string]$ent.manifestSha256).ToLowerInvariant()
    if ($manSha -and (Get-LnwLpBytesHash $manBytes) -ne $manSha) { throw ('pack.json sha256 mismatch: ' + $PackId) }
    $meta = ([Text.Encoding]::UTF8.GetString($manBytes)) | ConvertFrom-Json
    if ([string]$meta.id -ne $PackId) { throw ('pack.json id mismatch: ' + $PackId) }
    if ([string]$meta.kind -ne [string]$ent.kind) { throw ('pack.json kind mismatch: ' + $PackId) }
    if ($meta.containsOriginalText -ne $false) { throw ('pack.json is not marked Thai-only: ' + $PackId) }
    [IO.File]::WriteAllBytes((Join-Path $stateDir 'pack.json'), $manBytes)

    # 2) overlay file(s) listed in the catalog, each pinned by size + sha256
    $leaves = New-Object System.Collections.ArrayList
    foreach ($f in @($ent.files)) {
        $rel = [string]$f.path
        if ($rel -notmatch $script:LnwLpRelRx) { throw ('bad catalog file path: ' + $rel) }
        if (-not $rel.StartsWith($packRel + '/')) { throw ('catalog file outside pack folder: ' + $rel) }
        $leaf = Split-Path -Leaf $rel
        if ($leaf -notmatch $script:LnwLpLeafRx) { throw ('bad file name: ' + $leaf) }
        $wantSize = [int64]$f.size
        $wantSha = ([string]$f.sha256).ToLowerInvariant()
        $dest = Join-Path $stateDir $leaf
        $okCached = $false
        if (Test-Path -LiteralPath $dest -PathType Leaf) {
            $fi = Get-Item -LiteralPath $dest
            if ($fi.Length -eq $wantSize -and (Get-LnwLpFileHash $dest) -eq $wantSha) { $okCached = $true }
        }
        if (-not $okCached) {
            $bytes = Get-LnwLpBytes $base $rel
            if ($bytes.Length -ne $wantSize) { throw ('size mismatch for ' + $rel) }
            if ((Get-LnwLpBytesHash $bytes) -ne $wantSha) { throw ('sha256 mismatch for ' + $rel) }
            [IO.File]::WriteAllBytes($dest, $bytes)
        }
        # re-hash from disk: the file that will be used is the file that was verified
        $fi2 = Get-Item -LiteralPath $dest
        if ($fi2.Length -ne $wantSize -or (Get-LnwLpFileHash $dest) -ne $wantSha) { throw ('stored file failed re-check: ' + $leaf) }
        [void]$leaves.Add($leaf)
    }
    if ($leaves.Count -eq 0) { throw ('catalog lists no files for ' + $PackId) }

    # 3) stage a copy for the game folder (only our own sub folder; original files are never touched)
    $staged = $false
    if ($GameDir -and (Test-Path -LiteralPath $GameDir -PathType Container)) {
        $stageRoot = Join-Path $GameDir $script:LnwLpStageDir
        $stageDir = Join-Path $stageRoot $PackId
        if (-not (Test-Path -LiteralPath $stageDir)) { [void](New-Item -ItemType Directory -Path $stageDir -Force) }
        Copy-Item -LiteralPath (Join-Path $stateDir 'pack.json') -Destination (Join-Path $stageDir 'pack.json') -Force
        foreach ($leaf in $leaves) { Copy-Item -LiteralPath (Join-Path $stateDir $leaf) -Destination (Join-Path $stageDir $leaf) -Force }
        $staged = $true
    }

    # 4) installed.json
    $inst = Read-LnwLpInstalled $Root
    $inst[$PackId] = [pscustomobject][ordered]@{
        id          = $PackId
        kind        = [string]$ent.kind
        level       = [int]$ent.level
        name        = [string]$ent.name
        version     = [string]$ent.version
        entries     = [int]$ent.entries
        installedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        staged      = $staged
    }
    Write-LnwLpInstalled $Root $inst
    return [pscustomobject]@{ Id = $PackId; Version = [string]$ent.version; Entries = [int]$ent.entries; Staged = $staged }
}

# Deletes only <Root>\langpacks and <game folder>\LnwZaTH_LangPacks. Returns how many packs were recorded.
function Remove-LnwLpPacks {
    param([string]$Root, [string]$GameDir = '')
    $inst = Read-LnwLpInstalled $Root
    $count = @($inst.Keys).Count
    $stateRoot = Join-Path $Root $script:LnwLpStateDir
    if (Test-Path -LiteralPath $stateRoot) { Remove-Item -LiteralPath $stateRoot -Recurse -Force }
    if ($GameDir) {
        $stageRoot = Join-Path $GameDir $script:LnwLpStageDir
        if ((Split-Path -Leaf $stageRoot) -eq $script:LnwLpStageDir -and (Test-Path -LiteralPath $stageRoot)) { Remove-Item -LiteralPath $stageRoot -Recurse -Force }
    }
    return $count
}

# Effective menu language: auto follows the launcher language (Thai Windows -> th, else en).
function Get-LnwLpEffectiveMenu($Cfg) {
    $m = [string]$Cfg['menu_lang']
    if ($m -eq 'th' -or $m -eq 'en') { return $m }
    return (Get-LnwLanguage)
}

# Pack ids the current selection needs: Thai menu -> th-menu; Thai subtitles -> th-sub-lN + th-story-lN.
function Get-LnwLpNeededIds($Cfg) {
    $ids = New-Object System.Collections.ArrayList
    if ((Get-LnwLpEffectiveMenu $Cfg) -eq 'th') { [void]$ids.Add('th-menu') }
    $sub = [string]$Cfg['sub_lang']
    if ($sub -in @('th-l1', 'th-l2', 'th-l3')) {
        $lvl = $sub.Substring(3)
        [void]$ids.Add('th-sub-' + $lvl)
        [void]$ids.Add('th-story-' + $lvl)
    }
    return [string[]]$ids.ToArray()
}

# Fetches and installs every pack the current selection needs. Never throws: the result tells
# what happened (Ok, Ids installed, Error text, None = nothing to load for this selection).
function Invoke-LnwLpLoad {
    param($Cfg, [string]$Root, [scriptblock]$OnStatus = $null)
    $ids = @(Get-LnwLpNeededIds $Cfg)
    if ($ids.Count -eq 0) { return @{ Ok = $true; Ids = @(); Error = ''; None = $true } }
    $src = [string]$Cfg['lang_pack_source']
    $gameDir = [string]$Cfg['game_dir']
    $done = New-Object System.Collections.ArrayList
    foreach ($id in $ids) {
        if ($OnStatus) { try { & $OnStatus $id } catch { } }
        try {
            [void](Install-LnwLpPack -Root $Root -GameDir $gameDir -PackId $id -Source $src)
            [void]$done.Add($id)
        } catch {
            return @{ Ok = $false; Ids = [string[]]$done.ToArray(); Error = $_.Exception.Message; None = $false }
        }
    }
    return @{ Ok = $true; Ids = [string[]]$done.ToArray(); Error = ''; None = $false }
}
