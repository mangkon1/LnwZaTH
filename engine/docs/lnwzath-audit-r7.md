# LnwZaTH launcher audit, round 7

Scope: `LnwZaTH.ps1`, `LnwZaTH-System.ps1`, `LnwZaTH-Settings.ps1`, `LnwZaTH-Analyze.ps1`,
`import-check.ps1`, `lang/LnwZaTH-Lang.ps1` (with `th.psd1` + `th-catalog.psd1` merge),
`LnwZaTH.cmd` and `build-LnwZaTH.cmd`, on Windows PowerShell 5.1.

Method: a script parses every file with the PowerShell AST and reports
(1) variable names that differ only in case (PowerShell names are case-insensitive),
(2) PowerShell 7-only syntax (`??`, `?.`, ternary, `&&`/`||`, `-Parallel`, `clean` blocks),
(3) a function or scriptblock used in the same body before it is defined,
(4) string keys used by `T` / `Set-T` that are missing in `en.psd1` or `th*.psd1`, and
`{n}` placeholder mismatches between the languages. Then a real run on a Windows 11
notebook (i5-13420H, Intel UHD only, PowerShell 5.1, 100 % DPI): every window was opened,
both languages, every experience card, the Advanced window and its tabs, the import
dialog and the PC check, with `logs\launcher-error.txt` checked after each run.

## Found and fixed

| # | Where | Problem | Effect | Fix |
|---|---|---|---|---|
| 1 | GUI (round 6) | `New-FlatButton` called before its definition | launcher crashed at start | fixed in 0713fa6; helpers now defined once at script level before any window |
| 2 | GUI | `New-Toggle` local `$c` overwrote the colour table `$C` | crash at start | fixed in 0713fa6; the table is now `$Theme` |
| 3 | GUI | event handlers `param($s, $e)` called `Import-Editor` / `Save-Editor` / `Add-SettingRow`, which use `& $S` (size scriptblock); inside the handler `$s` is the sender control | **Game settings** and **All keys** pages, Reload, Undo and Restore buttons would throw | `$C`/`$F`/`$P`/`$S` renamed to `$Theme`/`$Fonts`/`$Pt`/`$Sz` everywhere; no one-letter shared names left |
| 4 | GUI | same pattern for `$f` vs `$F` and `$p` vs `$P` in handlers | wrong font / point objects | same rename |
| 5 | GUI | the navigation handler `param($s)` ran `& $showPage`, which loads the editor | tab switch to the editor pages failed | same rename |
| 6 | Header | language combo placed over the subtitle | text overlap | combo removed; TH / EN buttons in a fixed header slot |
| 7 | Header | gradient bar drawn at fixed `0,108,900,4` | wrong at other DPI | drawn from the panel size and the DPI factor |
| 8 | Window | no DPI awareness, fixed 900 x 758 | blurry at 125-150 %, cut off at 1366 x 768 | `SetProcessDPIAware`, one scale factor for every position and size, window capped to the work area with scrolling |
| 9 | Advanced | `fsrLabel` (auto size) ran under the Import button | overlap | fixed box with ellipsis |
| 10 | Advanced | PC check button sat on the last toggle row | overlap | moved to the note strip |
| 11 | Advanced | performance-mode buttons too narrow for Thai | clipped text | wider segments |
| 12 | Advanced | language switch reset the binding list shared with the main window | main window would stop translating after Advanced | list saved and restored around the Advanced window |
| 13 | `import-check.ps1` | local `$root` beside the script-level `$Root` | harmless today, one edit away from a bug | renamed `$driveRoot` |
| 14 | Strings | none missing; `adv.manual_note` had doubled quotes in a here-string | `""Custom""` shown | quotes dropped |

Checked and left as is (not bugs): `$cpu`/`$Cpu`, `$gameDir`/`$GameDir`, `$maxFps`/`$MaxFps`,
`$preset`/`$Preset` are function parameters or locals that shadow script parameters on purpose;
`$Key` in `T` is a local. No PowerShell 7-only syntax; no define-before-use left; every key used
exists in English and Thai (468 keys; Thai 468 + 124 catalog labels, merged from `th.psd1` and
`th-catalog.psd1` because `Import-PowerShellDataFile` refuses more than 500 keys); placeholders match.
`LnwZaTH.cmd` and `build-LnwZaTH.cmd`: ASCII + CRLF, no issues.

## Round 7 design change (owner request)

The main window now has one choice instead of about thirty controls:

- game folder (big button; opens the import check, which opens the folder picker by itself),
- three experience cards, **Smoothest / Balanced / Best looking**, with the one that fits the PC marked
  *Recommended* and selected on first start,
- a big **PLAY** button that says what will run (resolution, upscaler, FPS and frame generation),
- one PC line and one health line with a one-click fix where there is one,
- TH / EN and **Advanced**.

`Set-Experience` derives preset, resolution, max FPS, frame generation, performance mode,
CPU assist, workers, pacing, display mode, cache and log settings from GPU vendor, VRAM, screen
height and refresh rate, and the hardware guard (table in the README). It runs at every start, so a
new GPU is picked up. Anything changed by hand in Advanced makes the experience `custom` and is kept.
The round-6 window is kept whole as the Advanced window (manual tuning, game settings editor with
backup / undo / restore all, all keys, CPU), without its own PLAY button.

## Tests

- AST parse of every script with PowerShell 7 and the audit script above (clean).
- Harness: `Set-Experience` / `Get-ExperienceSummary` for RTX 4070 12 GB, RX 9060 XT 16 GB on a 4K
  screen, RTX 3060 Ti 8 GB, a weak CPU and an Intel iGPU; every key it writes is a known ini key.
- Round-6 harness (CPU assist, plans) and the restore test give the same output as before.
- Real PC (Windows 11, PowerShell 5.1): start, TH, EN, each card (ini follows), Advanced in both
  languages and its tabs, a manual change to 60 FPS turns the main window to Custom, a card click
  returns to automatic, import dialog and folder picker, PC check; no entry in `launcher-error.txt`.
  The game was not started; nothing ran as administrator; no system setting was changed.

## Follow-up (pt36u): "why 3 modes when the specs are all the same?"

On the weak notebook all three cards showed "1080p · FSR Performance · 30 FPS". `Get-ExperienceGroups`
now compares what each choice really runs (summary lines) and merges identical ones into one card.
One card is shown wide as "Recommended for your PC", with a reason line; a weak or unsupported PC
adds "Fixed". Summary lines now start with the frame rate and frame generation, then size and picture
level. The picture level also tells the NVIDIA balanced and quality presets apart (both DLSS Quality;
quality uses the Series X profile).

Checked with the harness (simulated hardware, English and Thai):

| PC | Cards |
|---|---|
| Intel UHD notebook (unsupported) | 1: Recommended for your PC, Fixed |
| RTX 4070 + i5-9400F (guard: weak, under 8 threads) | 1: Recommended for your PC, Fixed |
| RTX 3060 Ti 8 GB, 60 Hz | 1: Recommended for your PC |
| RTX 3060 Ti 8 GB, 90 Hz | 2: Best looking (Smoothest + Best looking merged, 60 FPS), Balanced (90 FPS) |
| RTX 4070 12 GB + i5-12600K, 144 Hz, 1440p | 3 distinct: 120 / 90 / 60 FPS, Good / Sharp / Sharpest picture |
| RTX 4070 12 GB, 60 Hz, 1080p | 3 distinct by picture: Good / Sharp / Sharpest |
| RX 9060 XT 16 GB, 4K screen | 3 distinct: 1440p lighter / 1440p good / 4K sharpest |
