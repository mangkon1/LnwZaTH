# LnwZaTH round 8: which hardware and modes can handle the game

Scope: the game running through the emulator core (larp engine), on Windows.
"Rendered" = frames the game itself draws (limited mostly by the CPU).
"Displayed" = frames on screen after frame generation (rendered x 2 with 2x FG).
**Reported** = taken from a public report or the engine docs. **Estimated** = our reading of
those reports for hardware nobody reported; treat it as a guess.

## What the reports say

| Source (issue / discussion numbers of the upstream emulator project, public forum reports) | Hardware | Result |
|---|---|---|
| engine/docs/recommended-settings.md | RTX 2070 to RTX 4090 | "the game runs at about 20 to 30 frames a second on every card ... the processor is the limit"; output size and upscaler mode barely move the frame rate |
| upstream discussion #6416 | RTX 4070 12 GB + Ryzen 7 7800X3D, 1440p | native DLAA about 27 rendered / about 54 displayed with 2x; Ultra Quality about 37 rendered / about 73 displayed with 2x (3x about 98); VRAM about 10 GB |
| upstream discussion #6140 | RTX 4070 + 7800X3D | 1080p, FG off: about 38 rendered / 46 displayed; 1440p DLSS Balanced + 2x: about 32 rendered / 64 displayed |
| upstream discussion #5430 | RTX 5060 Ti 8 GB + i5-14400F | 19-28 FPS depending on draw count, bound by CPU submission; in-engine FG generated but not presented (fixed later by #4418) |
| upstream issue #4954 | RX 9060 XT 16 GB + i7-8700, 1440p | about 21 base; FSR FG 2x about 39 displayed; some stutter |
| upstream discussion #1445 | RX 9060 XT (Linux) | 30 base (about 60 with FG) in light scenes, 21-24 in heavy ones |
| public forum report | RTX 4070 Super + i5-14600KF, 1440p | stable 60 displayed with 2x |
| public forum report | RTX 3060 Ti + Ryzen 9 3900X | about 22 rendered, 35-40 with FG |
| our earlier RX 9060 XT measurement (README) | RX 9060 XT | about 25-32 real FPS in the city, 21-24 in 10-12k-draw scenes |

Summary: no card renders much above 30-38 FPS in busy scenes, because the CPU prepares each
frame. Frame generation 2x roughly doubles what you see, so **about 40-70 displayed FPS is the
realistic range on a good PC**, less in heavy scenes. 120 displayed FPS needs 40 rendered x 3 or
60 rendered x 2; the reports do not show a sustained 60 rendered FPS, and 3x adds latency and
(per community reports on the RTX 4070) is less stable than 2x.

## Viability by graphics card

| GPU | VRAM | Expected experience | Basis |
|---|---|---|---|
| RTX 4070 12 GB | 12 | Playable and smooth-looking with 2x FG: about 50-70 displayed in normal scenes, 40-55 in heavy ones, 1440p Quality/Balanced. Best looking: 1440p, about 50-60 displayed. | Reported (discussions #6416, #6140, forum) |
| RX 9060 XT 16 GB | 16 | Playable with 2x FG: about 40-60 displayed, 1440p; heavy scenes 35-45. 16 GB allows Best looking at 4K output, at a lower displayed rate. | Reported (issue #4954, discussion #1445, our measurement) |
| 8 GB cards (RTX 3060 Ti / 3070 / 4060 / 5060 8 GB, RX 6600, RX 9060 XT 8 GB) | 8 | Playable at 1080p with Series S profile and lower textures: about 20-28 rendered, 35-45 displayed if FG is used. VRAM is the limit, not raw speed. | Reported (#5430, forum 3060 Ti); card-by-card differences estimated |
| RTX 20 / 30 10-12 GB (RTX 2080 Ti, 3080, 3060 12 GB) | 10-12 | Playable; no DLSS FG, so expect the rendered rate unless FSR FG 2x is turned on by hand: about 25-35 rendered, 40-60 displayed with FSR FG. | Estimated from engine docs (RTX 20/30: no FG proposed) |
| Older / 6 GB and under (GTX 16xx, RX 580, GTX 1060) | <= 6 | Not recommended: low rendered rate, VRAM shortage, stutter. | Estimated (engine docs: under 6 GB tier "low") |
| Integrated graphics (Intel UHD/Iris, Radeon iGPU) | shared | Not viable. | Estimated |

## Viability by processor

| CPU | Threads | Expected | Basis |
|---|---|---|---|
| i5-9400F | 6C / 6T | CPU-limited: about 20-25 rendered, about 40-50 displayed with 2x FG and CPU assist. Playable, with dips in crowds and traffic. | Estimated (no public report with this CPU found; the engine docs say 8 threads or fewer need CPU-side care) |
| i5-12400F | 6C / 12T | Playable: close to the reports above, about 25-32 rendered, 45-65 displayed with 2x. | Estimated (near the i5-14400F report #5430 and i5-14600KF forum report) |
| Higher (i5-12600K / 13600K / 14600K, Ryzen 7 5800X3D / 7800X3D, Ryzen 5 7600) | 12-24 | Best case: the X3D chips give the highest rendered rates in the reports (27-37 rendered). | Reported (#6416, #6140) |
| Under 4 cores, or very old (pre-2015 Intel, pre-Ryzen AMD) | < 4 cores | Not recommended. | Estimated |

## RAM

| RAM | Expected |
|---|---|
| 32 GB | Comfortable; shader compile workers can use more memory during the first start. |
| 16 GB | Works (the reports' PCs mostly have 16-32 GB). Close other programs. Estimated from the reports. |
| Under 12 GB | Not recommended: paging, stutter (LnwZaTH locks the low-end preset). |

## What changed in LnwZaTH because of this

- **AMD auto frame generation now stays at 2x** (it used 3x for 90/120, i.e. "Up to 120 FPS").
  RX 9060 XT Smoothest / Balanced now show **"Up to 80 FPS · Frame Gen 2x"**, Best looking
  "Up to 60 FPS · Frame Gen 2x", the same ceilings as the RTX 4070. 3x/4x remain a manual choice
  in Advanced.
- Card labels keep **"Up to"**: the number is the ceiling (real cap x multiplier), reached only
  where the CPU holds the real cap. Typical displayed rates in busy scenes are lower (see table).
- No card promises 90 or 120 FPS any more with auto settings.

## Follow-up (round 8 test 2)

The frame plan (`Get-FpsPlan`) reads the card from `$script:gpu`, which the launcher never set. Every
card therefore got the AMD auto plan: 3x for Max FPS 90/120 (up to 90 or 120 displayed) in the
rounds before round 8, and 2x after round 8 made the AMD table 2x. The earlier simulation set that
variable itself, which is why it showed NVIDIA at 2x while the real launcher did not.
`$script:gpu` is now set to the detected card, so:
- RTX 40/50 auto: 2x (real cap 30 or 40, up to 60 or 80 displayed);
- RTX 20/30 auto: no frame generation (engine docs), as intended;
- AMD auto: 2x.

Ceilings now match this table: Smoothest / Balanced up to 80 displayed (40 x 2), Best looking up to
60 (30 x 2), CPU-limited PCs up to 60 (30 x 2 with CPU assist). The values written to
`settings.ini` (`frame_rate`, `frame_generation`) equal the card text divided by the multiplier.
3x/4x remain a manual choice in Advanced.
