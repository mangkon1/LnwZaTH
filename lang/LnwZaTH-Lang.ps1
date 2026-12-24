# LnwZaTH language support (Thai / English).
# String tables: lang\en.psd1 and lang\th.psd1 (UTF-8 with BOM, so Windows PowerShell 5.1
# reads Thai). T <key> [args] returns the text in the current language, formatted with -f.
# Default language: Thai when the Windows UI language is Thai (th-*), else English; saved in
# LnwZaTH.ini as language=th|en.

$script:LnwLangDir = $PSScriptRoot
$script:LnwStrings = @{ en = @{}; th = @{} }
# Import-PowerShellDataFile refuses a table of more than 500 keys, so a language may be split:
# <lang>.psd1 (launcher text) plus <lang>-*.psd1 (e.g. th-catalog.psd1, settings labels), merged.
# A file that fails to load leaves the others in place (missing keys fall back to English).
foreach ($l in 'en', 'th') {
    $files = @(Join-Path $script:LnwLangDir "$l.psd1") + @(Get-ChildItem -LiteralPath $script:LnwLangDir -Filter "$l-*.psd1" -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { $_.FullName })
    foreach ($f in $files) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        try { $d = Import-PowerShellDataFile -LiteralPath $f; foreach ($k in $d.Keys) { $script:LnwStrings[$l][$k] = $d[$k] } } catch { }
    }
}
$script:LnwLang = $null

function Get-DefaultLanguage {
    try { if ([Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'th') { return 'th' } } catch { }
    try { if ((Get-WinUILanguageOverride) -like 'th*') { return 'th' } } catch { }
    return 'en'
}

function Set-LnwLanguage([string]$lang) {
    if ($lang -notin @('th', 'en')) { $lang = Get-DefaultLanguage }
    $script:LnwLang = $lang
    return $lang
}

function Get-LnwLanguage { if (-not $script:LnwLang) { [void](Set-LnwLanguage '') }; return $script:LnwLang }

function T {
    # (No named parameter for the values: a variable named $args is PowerShell's automatic argument list.)
    $Key = [string]$args[0]
    # "T 'key' $a, $b" passes one array argument (comma operator); flatten it.
    $vals = New-Object System.Collections.ArrayList
    foreach ($a in @($args | Select-Object -Skip 1)) {
        if ($a -is [array]) { foreach ($x in $a) { [void]$vals.Add($x) } } else { [void]$vals.Add($a) }
    }
    $s = $script:LnwStrings[(Get-LnwLanguage)][$Key]
    if ($null -eq $s) { $s = $script:LnwStrings['en'][$Key] }
    if ($null -eq $s) { return $Key }
    if ($vals.Count -gt 0) { return ($s -f $vals.ToArray()) }
    return $s
}

# Thai display label of a settings.ini key (English label from the catalog otherwise).
function Get-CatalogLabel([string]$key, [string]$english) {
    if ((Get-LnwLanguage) -eq 'th') { $t = $script:LnwStrings['th']['cat.' + $key]; if ($t) { return $t } }
    return $english
}

# Display text of a settings.ini value (common words only; numbers and ids stay as they are).
function Get-ValueLabel([string]$value) {
    if ((Get-LnwLanguage) -eq 'th' -and $value) { $t = $script:LnwStrings['th']['val.' + $value]; if ($t) { return $t } }
    return $value
}

# The UI font (Round 12b): IBM Plex Sans Thai (SIL OFL 1.1) bundled in assets\fonts, loaded for
# this process only through PrivateFontCollection (nothing is installed in Windows). Falls back to
# Leelawadee UI / Tahoma / Segoe UI when the bundled files are missing.
$script:LnwFontFamily = $null
$script:LnwPrivateFonts = $null
$script:LnwFontFamilies = @{}
$script:LnwBundledFont = $false
function Initialize-LnwFonts {
    if ($null -ne $script:LnwPrivateFonts) { return }
    try { Add-Type -AssemblyName System.Drawing } catch { }
    $script:LnwPrivateFonts = New-Object System.Drawing.Text.PrivateFontCollection
    $dir = Join-Path (Split-Path -Parent $script:LnwLangDir) 'assets\fonts'
    foreach ($f in 'IBMPlexSansThai-Regular.ttf', 'IBMPlexSansThai-Medium.ttf', 'IBMPlexSansThai-SemiBold.ttf', 'IBMPlexSansThai-Bold.ttf') {
        $path = Join-Path $dir $f
        if (Test-Path -LiteralPath $path) { try { $script:LnwPrivateFonts.AddFontFile($path) } catch { } }
    }
    foreach ($fam in $script:LnwPrivateFonts.Families) { $script:LnwFontFamilies[$fam.Name] = $fam }
    $script:LnwBundledFont = $script:LnwFontFamilies.ContainsKey('IBM Plex Sans Thai')
}
# A bundled family for WPF / WinForms, or $null when not bundled.
function Get-LnwBundledFamily([string]$weight = 'Regular') {
    Initialize-LnwFonts
    $name = switch ($weight) { 'Medium' { 'IBM Plex Sans Thai Medium' } 'SemiBold' { 'IBM Plex Sans Thai SemiBold' } default { 'IBM Plex Sans Thai' } }
    if ($script:LnwFontFamilies.ContainsKey($name)) { return $script:LnwFontFamilies[$name] }
    if ($script:LnwFontFamilies.ContainsKey('IBM Plex Sans Thai')) { return $script:LnwFontFamilies['IBM Plex Sans Thai'] }
    return $null
}
function Get-LnwFontFamily {
    if ($script:LnwFontFamily) { return $script:LnwFontFamily }
    Initialize-LnwFonts
    if ($script:LnwBundledFont) { $script:LnwFontFamily = 'IBM Plex Sans Thai'; return $script:LnwFontFamily }
    try {
        $names = @((New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name })
        foreach ($n in 'Leelawadee UI', 'Tahoma') { if ($names -contains $n) { $script:LnwFontFamily = $n; break } }
    } catch { }
    if (-not $script:LnwFontFamily) { $script:LnwFontFamily = 'Segoe UI' }
    return $script:LnwFontFamily
}
# WinForms font from the bundled family (weight: Regular | Medium | SemiBold | Bold), system fallback otherwise.
function New-LnwFont([double]$size, [string]$weight = 'Regular', [string]$fallbackFamily = '') {
    Initialize-LnwFonts
    $fam = $null; $style = [System.Drawing.FontStyle]::Regular
    if ($weight -eq 'Bold') {
        $fam = Get-LnwBundledFamily 'Regular'
        if ($fam -and $fam.IsStyleAvailable([System.Drawing.FontStyle]::Bold)) { $style = [System.Drawing.FontStyle]::Bold }
    } else { $fam = Get-LnwBundledFamily $weight }
    try {
        if ($fam) { return New-Object System.Drawing.Font($fam, [single]$size, $style, [System.Drawing.GraphicsUnit]::Point) }
    } catch { }
    if (-not $fallbackFamily) { $fallbackFamily = Get-LnwFontFamily }
    $fb = if ($weight -in 'SemiBold', 'Bold') { [System.Drawing.FontStyle]::Bold } else { [System.Drawing.FontStyle]::Regular }
    return New-Object System.Drawing.Font($fallbackFamily, [single]$size, $fb)
}
# WPF FontFamily: bundled file folder URI + family name, with system fallbacks.
function Get-LnwWpfFontFamily {
    Initialize-LnwFonts
    try {
        Add-Type -AssemblyName PresentationCore
        if ($script:LnwBundledFont) {
            $dir = (Resolve-Path -LiteralPath (Join-Path (Split-Path -Parent $script:LnwLangDir) 'assets\fonts')).Path
            $uri = New-Object System.Uri(($dir.TrimEnd('\') + '\'))
            return New-Object System.Windows.Media.FontFamily($uri, './#IBM Plex Sans Thai, Leelawadee UI, Segoe UI')
        }
    } catch { }
    return New-Object System.Windows.Media.FontFamily('Leelawadee UI, Segoe UI, Tahoma')
}
