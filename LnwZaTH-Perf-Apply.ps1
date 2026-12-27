<#
  LnwZaTH performance apply layer (optimization plan P1). Dot-sourced by
  LnwZaTH.ps1 after LnwZaTH-Perf.ps1.

  Every change records the previous value (or that the value did not exist)
  in backups\perf\journal.jsonl and in backups\perf\state.json before it is
  made, and Restore-LnwPerfChanges puts the previous state back: after the game
  ends, at the next start if the launcher stopped first, or with -PerfRollback.
  Nothing here needs admin. HAGS and the NVIDIA profile are checklists only.
#>

$script:LnwGpuPrefKey = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
$script:LnwGameDvrValues = @(
    @{ Path = 'HKCU:\System\GameConfigStore'; Name = 'GameDVR_Enabled'; Off = 0; Kind = 'DWord' },
    @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name = 'AppCaptureEnabled'; Off = 0; Kind = 'DWord' }
)
$script:LnwHighPerfScheme = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'

# ---------------------------------------------------------------- registry helpers
function Read-LnwRegValue([string]$path, [string]$name) {
    try {
        if (-not (Test-Path -LiteralPath $path)) { return @{ Exists = $false; Value = $null; Kind = '' } }
        $key = Get-Item -LiteralPath $path
        if ($key.GetValueNames() -notcontains $name) { return @{ Exists = $false; Value = $null; Kind = '' } }
        return @{ Exists = $true; Value = $key.GetValue($name); Kind = [string]$key.GetValueKind($name) }
    } catch { return @{ Exists = $false; Value = $null; Kind = '' } }
}

function Write-LnwRegValue([string]$path, [string]$name, $value, [string]$kind) {
    if (-not (Test-Path -LiteralPath $path)) { [void](New-Item -Path $path -Force) }
    $rk = if ($kind) { $kind } else { 'String' }
    [void](New-ItemProperty -LiteralPath $path -Name $name -Value $value -PropertyType $rk -Force)
}

function Restore-LnwRegValue($change) {
    if ([bool]$change.existed) {
        $val = $change.old
        if ([string]$change.kind -eq 'DWord') { $val = [int]$change.old }
        Write-LnwRegValue $change.path $change.name $val ([string]$change.kind)
    } else {
        if (Test-Path -LiteralPath $change.path) { Remove-ItemProperty -LiteralPath $change.path -Name $change.name -ErrorAction SilentlyContinue }
    }
}

# ---------------------------------------------------------------- power plan helpers
function Get-LnwActivePowerScheme {
    try {
        $txt = (& powercfg.exe /getactivescheme 2>&1 | Out-String)
        $mt = [regex]::Match($txt, '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})')
        if ($mt.Success) { return $mt.Groups[1].Value.ToLowerInvariant() }
    } catch { }
    return ''
}

function Test-LnwPowerScheme([string]$guid) {
    try {
        $txt = (& powercfg.exe /list 2>&1 | Out-String)
        return ($txt -match [regex]::Escape($guid))
    } catch { return $false }
}

# ---------------------------------------------------------------- pending state
function Get-LnwPendingChanges {
    $st = Read-LnwPerfState
    if (-not $st -or -not $st.changes) { return @() }
    return @($st.changes)
}

function Save-LnwPendingChanges([array]$changes) {
    if (@($changes).Count -eq 0) { Clear-LnwPerfState; return }
    Write-LnwPerfState @{ schema = 'lnwzath-perf-state-1'; saved = (Get-Date).ToString('s'); changes = @($changes) }
}

function Add-LnwPendingChange($change) {
    $list = @(Get-LnwPendingChanges)
    # Keep the first "before" value if the same value is changed twice.
    $same = @($list | Where-Object { $_.kind_of_change -eq $change.kind_of_change -and $_.path -eq $change.path -and $_.name -eq $change.name })
    if ($same.Count -eq 0) { $list += $change }
    Save-LnwPendingChanges $list
    Add-LnwPerfJournal @{ kind = $change.kind_of_change; path = $change.path; name = $change.name; before = $change.old; existed = $change.existed; after = $change.new; status = 'applied' }
}

# ---------------------------------------------------------------- dGPU preference
# dgpu_preference=force: GpuPreference=2 for the engine exe only, plus
# SwapEffectUpgradeEnable=1 when swap_effect_upgrade=on. The old value is kept.
function Set-LnwDgpuPreference([string]$exe, $perf) {
    if ([string]$perf['dgpu_preference'] -ne 'force') { return 'unchanged' }
    try {
        $before = Read-LnwRegValue $script:LnwGpuPrefKey $exe
        $want = 'GpuPreference=2;'
        if ([string]$perf['swap_effect_upgrade'] -eq 'on') { $want += 'SwapEffectUpgradeEnable=1;' }
        if ($before.Exists -and [string]$before.Value -eq $want) { return 'already set' }
        Add-LnwPendingChange @{ kind_of_change = 'registry'; path = $script:LnwGpuPrefKey; name = $exe; existed = [bool]$before.Exists; old = $before.Value; kind = $before.Kind; new = $want; restore_when = 'rollback' }
        Write-LnwRegValue $script:LnwGpuPrefKey $exe $want 'String'
        Write-LnwPerfAudit 'dgpu' 'force' ("{0} before={1}" -f (Split-Path -Leaf $exe), $(if ($before.Exists) { $before.Value } else { '(absent)' }))
        return 'forced'
    } catch { Write-LnwPerfAudit 'dgpu' 'failed' $_.Exception.Message; return 'failed' }
}

# ---------------------------------------------------------------- Game Bar / DVR
function Set-LnwGameDvrOff($perf) {
    if ([string]$perf['game_dvr'] -ne 'off') { return 'unchanged' }
    $done = 0
    foreach ($item in $script:LnwGameDvrValues) {
        try {
            $before = Read-LnwRegValue $item.Path $item.Name
            if ($before.Exists -and [int]$before.Value -eq [int]$item.Off) { continue }
            Add-LnwPendingChange @{ kind_of_change = 'registry'; path = $item.Path; name = $item.Name; existed = [bool]$before.Exists; old = $before.Value; kind = $(if ($before.Kind) { $before.Kind } else { $item.Kind }); new = $item.Off; restore_when = 'game-exit' }
            Write-LnwRegValue $item.Path $item.Name ([int]$item.Off) $item.Kind
            $done++
        } catch { Write-LnwPerfAudit 'game-dvr' 'failed' $_.Exception.Message }
    }
    Write-LnwPerfAudit 'game-dvr' 'off' ("changed={0}; restored when the game ends or with rollback" -f $done)
    return ('off ({0} values)' -f $done)
}

# ---------------------------------------------------------------- power plan
function Set-LnwPowerPlanHigh($perf) {
    if ([string]$perf['power_plan_mode'] -ne 'high_performance') { return 'unchanged' }
    $prev = Get-LnwActivePowerScheme
    if (-not $prev) { return 'unknown active plan' }
    if ($prev -eq $script:LnwHighPerfScheme) { return 'already high performance' }
    if (-not (Test-LnwPowerScheme $script:LnwHighPerfScheme)) { return 'high performance plan not present (not created)' }
    try {
        Add-LnwPendingChange @{ kind_of_change = 'power'; path = 'powercfg'; name = 'active'; existed = $true; old = $prev; kind = ''; new = $script:LnwHighPerfScheme; restore_when = 'game-exit' }
        & powercfg.exe /setactive $script:LnwHighPerfScheme 2>&1 | Out-Null
        $now = Get-LnwActivePowerScheme
        Write-LnwPerfAudit 'power' 'high_performance' ("before={0} now={1}" -f $prev, $now)
        if ($now -eq $script:LnwHighPerfScheme) { return 'high performance' }
        return 'failed'
    } catch { return 'failed' }
}

# ---------------------------------------------------------------- restore
# -OnlyGameExit restores only changes marked game-exit (the power plan).
# Otherwise every pending change is restored (rollback).
function Restore-LnwPerfChanges([switch]$OnlyGameExit, [string]$why = 'rollback') {
    $list = @(Get-LnwPendingChanges)
    if ($list.Count -eq 0) { return @{ Restored = 0; Failed = 0; Left = 0 } }
    $left = @(); $okCount = 0; $badCount = 0
    foreach ($change in $list) {
        if ($OnlyGameExit -and [string]$change.restore_when -ne 'game-exit') { $left += $change; continue }
        try {
            $restoreOk = $true
            if ([string]$change.kind_of_change -eq 'power') {
                if ($change.old) {
                    & powercfg.exe /setactive ([string]$change.old) 2>&1 | Out-Null
                    $nowBack = Get-LnwActivePowerScheme
                    if ($nowBack -and $nowBack -ne ([string]$change.old).ToLowerInvariant()) { $restoreOk = $false }
                } else { $restoreOk = $false }
            } else {
                Restore-LnwRegValue $change
                if ($change.existed) {
                    $chk = Read-LnwRegValue ([string]$change.path) ([string]$change.name)
                    if (-not $chk.Exists) { $restoreOk = $false }
                } else {
                    $chk = Read-LnwRegValue ([string]$change.path) ([string]$change.name)
                    if ($chk.Exists) { $restoreOk = $false }
                }
            }
            if ($restoreOk) {
                $okCount++
                Add-LnwPerfJournal @{ kind = $change.kind_of_change; path = $change.path; name = $change.name; before = $change.new; after = $change.old; status = ('restored:' + $why) }
            } else {
                $badCount++
                $left += $change
                Add-LnwPerfJournal @{ kind = $change.kind_of_change; path = $change.path; name = $change.name; status = ('restore-not-verified:' + $why) }
            }
        } catch {
            $badCount++
            $left += $change
            Add-LnwPerfJournal @{ kind = $change.kind_of_change; path = $change.path; name = $change.name; status = ('restore-failed:' + $_.Exception.Message) }
        }
    }
    Save-LnwPendingChanges $left
    Write-LnwPerfAudit 'restore' $why ("restored={0} failed={1} left={2}" -f $okCount, $badCount, @($left).Count)
    return @{ Restored = $okCount; Failed = $badCount; Left = @($left).Count }
}

# ---------------------------------------------------------------- process placement
$script:LnwPerfNative = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class LnwPerfNative {
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetLogicalProcessorInformationEx(int relation, IntPtr buffer, ref int length);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetProcessInformation(IntPtr proc, int cls, ref POWER_THROTTLING state, int size);
    [StructLayout(LayoutKind.Sequential)]
    struct POWER_THROTTLING { public uint Version; public uint ControlMask; public uint StateMask; }

    static byte[] Read(int relation) {
        int len = 0;
        GetLogicalProcessorInformationEx(relation, IntPtr.Zero, ref len);
        if (len <= 0) return null;
        IntPtr buf = Marshal.AllocHGlobal(len);
        try {
            if (!GetLogicalProcessorInformationEx(relation, buf, ref len)) return null;
            byte[] data = new byte[len];
            Marshal.Copy(buf, data, 0, len);
            return data;
        } finally { Marshal.FreeHGlobal(buf); }
    }

    // Logical processor mask of the cores with the highest efficiency class
    // (the P-cores on an Intel hybrid CPU). 0 when there is only one class.
    public static ulong PerformanceCoreMask() {
        byte[] d = Read(0);
        if (d == null) return 0;
        int top = 0, low = 255;
        for (int at = 0; at + 8 <= d.Length; ) {
            int size = BitConverter.ToInt32(d, at + 4);
            if (size <= 0) break;
            int eff = d[at + 9];
            if (eff > top) top = eff;
            if (eff < low) low = eff;
            at += size;
        }
        if (top == low) return 0;
        ulong mask = 0;
        for (int at = 0; at + 8 <= d.Length; ) {
            int size = BitConverter.ToInt32(d, at + 4);
            if (size <= 0) break;
            if (d[at + 9] == top) mask |= BitConverter.ToUInt64(d, at + 32);
            at += size;
        }
        return mask;
    }

    // Mask of the L3 cache with the most bytes (the CCD with the large L3 on an
    // X3D CPU). 0 when there is one L3 or all L3 caches have the same size.
    public static ulong LargestL3Mask() {
        byte[] d = Read(2);
        if (d == null) return 0;
        var masks = new List<ulong>();
        var sizes = new List<uint>();
        for (int at = 0; at + 8 <= d.Length; ) {
            int size = BitConverter.ToInt32(d, at + 4);
            if (size <= 0) break;
            int level = d[at + 8];
            if (level == 3) {
                sizes.Add(BitConverter.ToUInt32(d, at + 12));
                masks.Add(BitConverter.ToUInt64(d, at + 40));
            }
            at += size;
        }
        if (masks.Count < 2) return 0;
        int best = 0;
        bool tie = false;
        for (int i = 1; i < masks.Count; i++) {
            if (sizes[i] > sizes[best]) { best = i; tie = false; }
            else if (sizes[i] == sizes[best]) { tie = true; }
        }
        if (tie) return 0;
        return masks[best];
    }

    // Turns off execution-speed throttling (EcoQoS) for a process. The process
    // handle needs PROCESS_SET_INFORMATION, which the starter of the process has.
    public static bool DisablePowerThrottling(IntPtr proc) {
        POWER_THROTTLING st = new POWER_THROTTLING();
        st.Version = 1;
        st.ControlMask = 0x1;
        st.StateMask = 0;
        return SetProcessInformation(proc, 4, ref st, Marshal.SizeOf(typeof(POWER_THROTTLING)));
    }
}
'@

function Initialize-LnwPerfNative {
    if (-not ('LnwPerfNative' -as [type])) { Add-Type -TypeDefinition $script:LnwPerfNative }
}

# Returns the affinity mask for the mode, or 0 = leave the process as it is.
function Get-LnwAffinityMask([string]$mode, $cpu) {
    if ($mode -eq 'off' -or -not $mode) { return [uint64]0 }
    try { Initialize-LnwPerfNative } catch { return [uint64]0 }
    $isAmd = ($cpu -and (([string]$cpu.Vendor -match 'AMD') -or ([string]$cpu.Name -match 'AMD|Ryzen')))
    try {
        if ($mode -eq 'pcore_main' -or ($mode -eq 'auto' -and -not $isAmd)) {
            $mk = [LnwPerfNative]::PerformanceCoreMask()
            if ($mk -ne 0) { return [uint64]$mk }
            if ($mode -eq 'pcore_main') { return [uint64]0 }
        }
        if ($mode -eq 'x3d_ccd' -or ($mode -eq 'auto' -and $isAmd)) {
            return [uint64][LnwPerfNative]::LargestL3Mask()
        }
    } catch { }
    return [uint64]0
}

# ---------------------------------------------------------------- launch hooks
# Before the engine starts: system changes (each one recorded first).
function Invoke-LnwPerfBeforeLaunch($perf, [string]$exe, [bool]$dryRun) {
    $report = [ordered]@{}
    if ($dryRun) {
        $report['dry_run'] = 'no system change in -DryRun'
        return $report
    }
    # Changes left by a launcher that stopped before the game ended.
    $stale = @(Get-LnwPendingChanges)
    if ($stale.Count -gt 0) {
        $rr = Restore-LnwPerfChanges -why 'stale-before-launch'
        $report['stale_restored'] = $rr.Restored
    }
    $report['dgpu'] = Set-LnwDgpuPreference $exe $perf
    $report['game_dvr'] = Set-LnwGameDvrOff $perf
    $report['power_plan'] = Set-LnwPowerPlanHigh $perf
    return $report
}

# After the engine process object exists: affinity and power throttling.
function Set-LnwPerfProcess($proc, $perf, $cpu) {
    $report = [ordered]@{}
    if (-not $proc) { return $report }
    $mode = [string]$perf['affinity_mode']
    if ($mode -ne 'off') {
        $mask = Get-LnwAffinityMask $mode $cpu
        if ($mask -ne 0) {
            try { $proc.ProcessorAffinity = [IntPtr][int64]$mask; $report['affinity'] = ('{0} mask=0x{1:X}' -f $mode, $mask) }
            catch { $report['affinity'] = 'failed: ' + $_.Exception.Message }
        } else { $report['affinity'] = ('{0}: no matching cores found, unchanged' -f $mode) }
    }
    if ([string]$perf['power_throttling'] -eq 'off') {
        try {
            Initialize-LnwPerfNative
            $okPt = [LnwPerfNative]::DisablePowerThrottling($proc.Handle)
            $report['power_throttling'] = $(if ($okPt) { 'off' } else { 'failed' })
        } catch { $report['power_throttling'] = 'failed: ' + $_.Exception.Message }
    }
    foreach ($key in $report.Keys) { Write-LnwPerfAudit 'process' $key ([string]$report[$key]) }
    return $report
}

# ---------------------------------------------------------------- read-only checks
# Resizable BAR: only reports what a tool says. Never guesses.
function Get-LnwResizableBar($gpu) {
    $result = @{ State = 'unknown'; Source = '' ; Detail = '' }
    try {
        if ($gpu -and $gpu.IsNvidia) {
            $smi = Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue
            if ($smi) {
                $txt = (& $smi.Source -q 2>&1 | Out-String)
                $mt = [regex]::Match($txt, '(?im)Resizable BAR\s*:\s*(\w+)')
                if ($mt.Success) {
                    $word = $mt.Groups[1].Value.ToLowerInvariant()
                    if ($word -in @('yes', 'enabled', 'on')) { $result.State = 'on' }
                    elseif ($word -in @('no', 'disabled', 'off')) { $result.State = 'off' }
                    $result.Source = 'nvidia-smi -q'
                }
            }
        }
    } catch { }
    if ($result.State -eq 'unknown') { $result.Detail = 'not reported by a tool; check the BIOS / GPU-Z / driver panel' }
    return $result
}

function Get-LnwHagsState {
    try {
        $hv = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -ErrorAction Stop).HwSchMode
        if ([int]$hv -eq 2) { return 'on' }
        if ([int]$hv -eq 1) { return 'off' }
        return ('value ' + $hv)
    } catch { return 'unknown' }
}
