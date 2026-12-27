<#
  LnwZaTH P0/P1 rollback. Restores registry values and the power plan changed by
  the [perf] tweaks, and optionally the newest LnwZaTH.ini backup.

    .\tools\perf\Rollback-LnwZaTH-Perf.ps1            system changes only
    .\tools\perf\Rollback-LnwZaTH-Perf.ps1 -Ini       also restore the newest ini backup
    .\tools\perf\Rollback-LnwZaTH-Perf.ps1 -IniBackup LnwZaTH-20261227_120000_000-abcd1234.ini

  Never touches saves or game files.
#>
[CmdletBinding()]
param([switch]$Ini, [string]$IniBackup = '')
$ErrorActionPreference = 'Stop'
$perfRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:LnwPerfRoot = $perfRoot
. (Join-Path $perfRoot 'LnwZaTH-Safety.ps1')
. (Join-Path $perfRoot 'LnwZaTH-Perf-Apply.ps1')
$res = Restore-LnwPerfChanges -why 'rollback-script'
Write-Host ('system changes: restored {0}, failed {1}, left {2}' -f $res.Restored, $res.Failed, $res.Left)
if ($Ini -or $IniBackup) {
    $r = Restore-LnwIni (Join-Path $perfRoot 'LnwZaTH.ini') $IniBackup
    if ($r.Ok) { Write-Host ('ini restored from ' + $r.Backup) } else { Write-Host ('ini restore failed: ' + $r.Why); exit 1 }
}
if ($res.Failed -gt 0) { exit 1 }
