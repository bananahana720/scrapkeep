# Feel & Readability (historical study — HUD layout table preserved)

> **Status:** Historical Sept 2026 feel & readability study. Superseded as general UI/visual authority by [LEGIBILITY.md](LEGIBILITY.md), ATTACK-READS.md (`ATTACK-READS.md`), [SIGHT-PERSONA.md](SIGHT-PERSONA.md), and [DECISIONS.md](../../../project-guide/handoff/DECISIONS.md). Full verbatim study preserved in git history prior to Batch DC-3.
>
> **Note:** Section `### 2.5` below is preserved intact because `sketches/core-loop/tools/hud_mock.py` parses its 13-row 1080p layout table directly.

### 2.5 Layout at 1080p with safe zones

Title-safe margins are 5%: x=96..1824, y=54..1026. Coordinates below are (x, y, width, height) at 1920×1080. These correct the old 322 px ability-bar arithmetic: 4×80 + 3×14 = 362. At other sizes or UI scales, reflow within the safe rectangle and validate collisions; scaling alone is insufficient. Text, chain digits and prompts never enter the exclusion. Only aim geometry, the reticle and its hold gauge may enter it, together with the actual world scene.

| Element | Box (x, y, w, h) | Band |
| --- | --- | --- |
| Status: stage pips, clock, difficulty | 96, 54, 220, 84 | top |
| Objective: icon, ≤ 5 words, core pips, integrity chunks | 640, 54, 640, 64 | top |
| Toast, one | 560, 168, 800, 44 | toasts |
| Callout or hold-R meter, mutually exclusive | 720, 224, 480, 30 | toasts |
| Reticle exclusion | 760, 340, 400, 400 | play |
| Chain counter | 1176, 414, 72, 72 | play, outside exclusion |
| Prompt slot 1 | 115, 680, 360, 44 | left |
| Prompt slot 2 | 115, 738, 360, 44 | left |
| Prompt slot 3 | 1445, 680, 360, 44 | right |
| Prompt corridor, forbidden to prompts | 660, 670, 600, 172 | play floor |
| Health tank + speed | 384, 966, 360, 40 | bottom left |
| Ability bar: four 80 px slots, 14 px gaps, keycaps and pips | 779, 916, 362, 110 | bottom centre |
| Heft dial + scrap | 1216, 930, 186, 96 | bottom right |

`screen_regions.gd` owns these rectangles. Run `python3 sketches/core-loop/tools/hud_mock.py` to regenerate the 1080p placement mock under `artifacts/local/hud-mock/`.

### 2.6 Live authorities

- **UI & legibility law:** [LEGIBILITY.md](LEGIBILITY.md) (especially section 13)
- **Visual & colour grammar:** ATTACK-READS.md (`ATTACK-READS.md`) and [SIGHT-PERSONA.md](SIGHT-PERSONA.md)
- **Live HUD/FX contracts:** [CONTRACTS.md](../CONTRACTS.md)
