# Open inquiries, active assumptions and sitting checks

One centralized register for every unresolved product question, promise-card decision, overturnable coordinator/Gate assumption, and human-only playtest check accumulated across Scrapkeep development.

- **Settled rulings** live in [DECISIONS.md](DECISIONS.md) (newest wins; do not re-ask a ruled question).
- **Architectural, ADR and file-deletion escalations** (`PD-01`–`PD-07`) live in [PENDING-DECISIONS.md](../../docs/architecture/PENDING-DECISIONS.md); the concise non-empirical human decision sheet and empirical certification receipts live in [RELEASE-CERTIFICATION-DOSSIER.md](../../docs/architecture/RELEASE-CERTIFICATION-DOSSIER.md).
- **Machine and film ledgers** live in [KNOWN-FAILING.tsv](KNOWN-FAILING.tsv), [PLAY-FINDINGS.tsv](PLAY-FINDINGS.tsv), and [UI-FINDINGS.tsv](UI-FINDINGS.tsv).
- Under **ruling dp**, recommended defaults below remain active in `main` until Andrew overturns one in a single line or marks an area on the Sitting Kit (`project-guide/handoff/sitting-kit/`).

---

## 1. Open product and design inquiries

### 1.1 Standing product calls and post-sitting seeds

| ID | Topic | Question or decision needed | Active default / current state | Source |
| --- | --- | --- | --- | --- |
| `OI-01` | Risk-vs-reward lines & paid levers | What risk-versus-reward traversal lines pay out, whether a paid contraption lever costs scrap or cogs, and whether activating one may add slow-ball risk | **Ratified (`ruling er`, 1 Dec):** paid devices cost **scrap** and only add slow/stopped-ball risk (`ruling cu`) | [DECISIONS.md](DECISIONS.md), [promises/README.md](../../docs/promises/README.md) `A4`/`D4` |
| `OI-02` | Consumed purple readability | Does `Palette.KINDNESS` (`#D936B0`, hue 315°, `ruling ek`) stay distinct from hostile warnings, lilac life cues, and golden-hour / Mind-arena lighting? | **Ratified (`ruling er`, 1 Dec):** keep `WorldLook.consumed_material(CONSUMED)` (`316–328°`) restricted to Foreman's Kindness in World 1; sitting eye check | [DECISIONS.md](DECISIONS.md) §3, §9, §10 |
| `OI-03` | Music & DJ set ear picks | Which Anthem Jukebox / 81 radio renders to swap, which 2010 roaming tune replaces the placeholder (`ruling cr`), and whether Arlo & June's bar-reactive DJ set (`--set-director=on`, `ruling di`) becomes the default | **Ratified (`ruling er`, 1 Dec):** keep suggested takes as default; hold `--set-director=on` behind flag until Andrew listens on and off (`ruling cq`) | [DECISIONS.md](DECISIONS.md) §4, §10 |
| `OI-04` | Cutaway ball & Tripo model picks | Flip cutaway ball (`--ball-look=cutaway`, `rulings dm, en`) and accepted Tripo World 1 props (`--models=tripo`, `rulings do, dr`) from flags to defaults after PC inspection | **Ratified (`ruling er`, 1 Dec):** keep `cutaway` shipped default (`+36–41%` pilot visibility); hold `--models=tripo` opt-in for PC sign-off | [DECISIONS.md](DECISIONS.md) §8, §9, §10 |
| `OI-05` | Packed macOS build | Approve cutting and testing a packed macOS `.app` (`npm run sketch:export-mac`, `BACKLOG MG-05`) alongside the shipped Linux `Scrapkeep.AppImage` | **Ratified (`ruling er`, 1 Dec):** hold macOS `.app` until explicit go-ahead; Linux `Scrapkeep.AppImage` remains primary sitting build | [DEVICES.md](DEVICES.md) |
| `OI-06` | Post-Wave-51 calibration tails | Confirm `w46-s1-ba46f103` 48-seed band tails on `ahana` | **Confirmed (`3c97469545bd`, `ahana`):** 36-seed `c3-9cells-rc3` **9/9 PASS** (`alpha-bands.mjs --sitting`); 48-seed `c3-oi06-rc3` `w2` `0%/67%/100%/100%` (4/4 ✓), `brindle` `2%/92%/98%/96%` (Wilson `[86%–99%]`, `0/48` `<45 s` deaths ✓); `HARD 1..5` `96% -> 96% -> 92% -> 54% -> 11%` | [STATE.md](STATE.md), [RELEASE-CERTIFICATION-DOSSIER.md](../../docs/architecture/RELEASE-CERTIFICATION-DOSSIER.md) §4.4, §6.1 |
| `OI-07` | Scrap-bot crew post-alpha details | Settle crew cap, role list, and scrap repair prices (`Q-P15`) when the multi-bot crew expands beyond `SPIL-9` | `SPIL-9` single growing companion for alpha (`Replaced rulings`); full crew parked post-alpha | [TADR-011](../../adr/TADR-011-scrap-bot-crew.md), `BACKLOG.md#q-p15` |
| `OI-08` | Post-alpha world & story seeds | Fourth world or twist where the defeated Mind is not the real foreman; pearl/gold rungs, brass trophies, hotwire kits, escalating purple Mind deals, Work Orders menu, and `Stamp It HIRED` loop | Parked until after the full-alpha sitting (`rulings bn, da`) | [ROADMAP.md](ROADMAP.md) Phase 3, [loops.md](../../docs/design/loops.md) |
| `OI-09` | Architecture, ADRs & file pruning | Browser-proof (`/` vs `/orchard.html`) consolidation (`PD-01`), `TADR-011` collision (`PD-02`), `TADR-007`/`003`/`008`/`009`/`004` alignments (`PD-03`–`PD-05`), and dead-file `git rm` list (`PD-06`); `PD-07` (`KNOWN-FAILING.tsv` overdue dates) resolved in Batch E-1 (`0/21` overdue) | **Closed (`ruling er`, 1 Dec):** `PD-01`–`PD-06` approved & executed (`TADR-013`, `TADR-003/004/007/008/009` amended, `PD-06` pruned/moved in `30c599944`) | [PENDING-DECISIONS.md](../../docs/architecture/PENDING-DECISIONS.md) |

<a id="promise-decisions"></a>

### 1.2 World 1 promise-card calls and design gaps (`A1`–`A13`, `D1`–`D6`, `G1`–`G2`)

Consolidated from [docs/promises/README.md](../../docs/promises/README.md) and [docs/promises/GAPS.tsv](../../docs/promises/GAPS.tsv). Under `rulings ef, es`, unfinished `W1-131`–`W1-144` rows stay at `status: "report"` and do not block the Full-Alpha sitting.

| ID | Gap IDs | Question | Recommended default | Scope |
| --- | --- | --- | --- | --- |
| `A1` | `D1.1`–`D1.9` | Adopt Andrew's nine Godot camera/grade numbers (resting FOV `80–90` vs `65`, dash `+8–12°` vs `+7°`, arm `4.5–6 m` vs `7.5–12 m`, shoulder offset `0.6–0.8 m`, floor `<50%` vs sandstone `~80%`, warning fill `0.4–0.8 s`, burst `0.15–0.3 s`, white hit flash `0.03–0.05 s`, SSIL on)? | **Ratified (`ruling er`, 1 Dec):** trial `72°` resting FOV + `+7°` dash kick at sitting; keep current arm, centered roll, `>=0.6 s` tells, and Arizona sandstone floor; trial shorter bursts, `FlashGuard`-safe white flash, and SSIL on High preset only | `W1-133h`, `W1-138c,d` |
| `A2` | `D2` | Use sharp geometry on static contact hazards or live warnings only? | Sharp shapes on anything that hurts on contact; never on harmless decoration | `W1-141e`, `W1-142b` |
| `A3`, `A6` | `D3`, `D6` | Enable crossing chaser (`challenge_dials.gd`) in World 1, and how far should chasers lead? | Enable if straight-pass threat rises without taxing a weaving ball; lead up to the limit where turning within `0.6 s` of the warning always escapes | `W1-133f` |
| `A5` | `D5` | Do enemy crews need terrain pathfinding / navmesh? | No navmesh: crews enter via spawn mouths and recycle if held against terrain for `2 s` | `W1-134b,d` |
| `A7` | — | Fallback when macOS off-screen rendering cannot capture a check? | Run headless `gamescope` on the Linux PC (`ahana`) | `W1-131a` |
| `A8` | — | Who picks a look board if unmarked after 48 hours? | Top-tier reviewer picks blind, logged as an overturnable assumption | Board subtasks |
| `A9` | — | Bring Warden escalation into World 1 ahead of Phase 2? | Yes (boss/Warden calibration landed across Waves 46–51 under `rulings cu, eq`) | `W1-139c` |
| `A10` | — | Install pinned Blender `5.2.2` into `~/Applications` on Mac Studio? | Recommended yes (needs go-ahead for outside-repo install; cloud/PC shim used meanwhile) | `W1-136e`, `W1-143b` |
| `A11` | — | Add visual warnings to Brindle's sound-only follow-up ring and hook turn? | Yes: match visual tell onset to existing audio tell without changing attack commit timing | `W1-139e`, `W1-105/106` |
| `A12`, `A13` | — | Review admission and effort caps for Codex Astra/Sol promise threads | Settled by `ruling ej`: fresh Gemini 4 Neon at `high` owns admitting reviews; Astra/Sol run at `high` (never `xhigh`) as QA/draft evidence | All PRs |
| `G1`–`G2` | `G1a`–`G1e`, `G2a`–`G2b` | Explicit per-region purpose/verb mapping on Dam & Flume (`G1a–e`) and fast-rider (`28 m/s`) lobber / boom-tender lead (`G2a–b`) | Partially addressed in Wave 45 `P3` and Wave 46 `W46-C2`/`W46-S1`; remaining region/lead checks tracked on `W1-133` and `W1-141` | `W1-133`, `W1-141` |

---

## 2. Active coordinator and Gate assumptions (overturnable at the sitting)

Every one-line assumption recorded under standing authority (`AGENTS.md`, `ruling dp`) across Waves 41–51, `DECISIONS.md`, and `docs/design/loops.md`:

### 2.1 Combat, hazards, fairness and bosses
1. **Park flood hold cap (`W1-148`):** The `2 s` flood hold cap counts time inside the footprint whether grounded or airborne (`ParkFlood.tla`).
2. **Hazard kills:** Ambient un-baited world hazard kills grant zero player on-kill item triggers; player-baited hazard/destructible/hauler kills (`<= 4.0 s` after player hit/bite/fling/debris) emit `environment_baited_kill` for `Redline.skim()` and a single-step Depth-1 synergy spark (`Batch E-3/E-5`).
3. **Fairness dual-reading (`W1-149`):** `F1` and `F2` fairness checks fail when either scrap-adjusted or raw reading misses.
4. **Boss charge stop window (`PR 1122`):** A boss charge leads a straight line and may miss a ball that dead-stops for `0.25 s`.
5. **Brindle hazard strike (`FX-27`):** Ground landing mark carries a hazard strike on Brindle without a separate `requisition.gd` hull flash unless the release film reads weak.
6. **Boss camera reach (`W1-14`, `PR 1055`):** `set_boss_reach` remains unwired until verified on a PC film so live boss framing does not shift unreviewed.
7. **Brindle victory hold (`PF-19`, `PR 1056`):** `ROUTED` centre stamp and Tarn sign-on play simultaneously inside the `2 s` victory hold rather than extending the hold.

### 2.2 World 1 map sites, pacing and posture pins
8. **Mend Ward (`W45 P3`):** Clearing its three guards and resting `8 s` claims the `40%` heal.
9. **Breakable shortcuts (`W45 P3`):** Straight-geometry shortcuts save `~2.5 s` (Dam) and `~3.4 s` (Flume) vs the `3.90 s` grid-path estimate.
10. **Lore Plates (`W45 P8`):** Plates track event-moved terrain height rather than floating or burying at original ground height.
11. **Ride-line footings (`W44`):** Footings yield wherever an authored ride line passes.
12. **Dam kicker & bowl timing (`PR 957/1033/1049`):** Dam kicker sits at `(0, 476)`; yard bowl moves the stage-1 pocket hash and raises skipper clamp-open-to-break median from `35.7 s` to `40.6 s` (`53.7 s` allowance kept; harder holds under `ruling cu`).
13. **Small-build reactor & flume durations:** Small-build reactor break (`73.1 s` vs `45–70 s` ordinary ruling) and ~5% shorter Flume Warden fight are carried for Andrew's feel check; `posture_bands_flume_test` and `posture_bands_swarm_test` pins are never lowered to faster times (`ruling cu`).
14. **Drop card & boost prompt (`W1-63`, `W1-77`, `PR 1046`):** Start pick moves to yard clear only when no harder run tier is unlocked (rung-holders pick at drop); boost prompt fires at `20 s` if fast tier was not reached sooner.
15. **Equal-difficulty admissions (`W1-65`, `W1-67`, `PR 1053`):** Paired ~94-seed Learner reads (`59/94` base vs `59/92` and `60/96`) count as equal and valid under `ruling cu`.

<a id="loop-prototypes"></a>

### 2.3 Loop prototypes (`docs/design/loops.md` — `--heat=on`, `--overtime=on`, `--called-shot=on`)
16. **Redline (`src/combat/redline.gd`):** Named `Redline` in code ("heat" is overdrive's rim); skims count only at cruise+; hot shell raises damage taken `1.5x` without slowing handling; cook-off at rest blasts at cruise floor; rumble scales with Screen shake.
17. **Overtime (`src/world/overtime.gd`):** Authored on Dam yard first (code shapes triggered at ram speed; colliders/art post-sitting); waves repeat final yard wave + 1 plated brute, paying panel -> rare -> rare + core across rings 1–3 on top of "yard pays once" (`ruling af`).
18. **Called Shot (`src/build/called_shot.gd`):** Triggered by holding haul (`Ctrl` / pad `X`) with no line out while facing the Warden (braking is the call price); met call lifts both gate cards above common; missed call burns 1 stage bonus core (cobalt floor preserved).

### 2.4 UI, wording and audio defaults
19. **HUD & radio naming (`PF-36`, `PF-38`, `PF-51`, `W45 P4`):** `1 px` `ShotBits` line flair (`0` reticle occlusion); `THREAT` word kept on HUD steps (`3/3` blind readers); `BACK 88.1` station sign and `MOUNT` verb kept; radio record/take names omit "Warden" and boss bar names (`Shelf Riff`, `Reach Static`, `Bench Hammer`, `Works Grind`, `Draft Surge`, `Crown Peal`).
20. **First-meet tips & mesa ground (`#240`, `MESA_EDGE`):** Show one tip after drop and hold remaining tips until Warden 1 ends; stamped greybox rows spanning the play rect count as ground (`park_map.gd`).

---

## 3. Human playtest sitting checklist (feel, ear and hardware)

Distilled from [sitting-watch-list.md](shared/alpha-status/sitting-watch-list.md) (`ruling co`) and [ROADMAP.md](ROADMAP.md). Machine and film checks run first; only Andrew can judge these in play.

### 3.1 Controls, menus and real hardware (`ahana` / gamepad / Hyprland)
- **Run-start briefing (`ruling cl`):** Free cursor on paused kit + start-pick pages, `1–3` / click / stick+confirm selection, `V` reroll, no carried confirm from kit page, instant mouse-look return on roll, and readable 6-rung tier gauges (`Crowd`, `Hits`, `Regen`, `Pay`) by mouse and pad.
- **Pause & pointer edges:** `Esc` / `P` / `Start` over unlocked tier card pauses cleanly without clicking through or flicking into mouse look on close; `Esc` on summary returns to Camp; workspace switch under Hyprland and pad unplug auto-pause cleanly (`Controller disconnected`).
- **Pad bindings & glyphs:** D-pad down fires the racked active while radio next-track is keyboard-only (`.` key), and the 6th bar slot shows keyboard `F` until D-pad glyphs exist — keep or put radio on pad / add D-pad caps?
- **Cold launch & Flume drop frames (RTX 4080):** Watch boot frame and the Flume entry drop (`~58 ms` entry + `20–34 ms` over frames `+1..+5`) — reads as one landing beat or a stutter? Also check ultrawide `21:9` pillarbox vs fill preference, remaining Forward+ `GeometryInstance3D.transparency` fade sites (`ambient_life.gd`, `radio_cache.gd`, trail cards), and the `28–32 ms` first-draw Warden engage / `25 ms` first-telegraph frame.

### 3.2 Pacing, combat feel, Wardens and Brindle (Full-Alpha sitting — World 1 arc)
- **Human-to-bot run clock (`rulings ag, ax, be`):** Measure Andrew's World 1 completionist and skipper wall times against bot medians (`20.8 min` explorer, `7.2 min` skipper; Flume `154 s` vs `180 s` band floor) and re-read HARD rung 5 (`56%` at 48 seeds).
- **Dispatcher cliff:** Leaving a Dispatcher unanswered escalates drops (`chaser 8 s -> hooker 4.5 s -> brute 3 s`) — fair kill-first urgency or too steep?
- **Dam Warden water sheet (`ruling cm`) & 4 s break window:** Approach once from the east (`~39°` slanted sheet) and once at a slow roll (`~4 m/s` vs `10 m/s` needed to reach core) — does it read as "come in faster on the water road"? Does a water hit that opens the `4 s` break bar from range (~1 in 7 fights) feel like a cheat?
- **Dam `eye_fin_east` (`98, 103, 137`) & Flume pre-gate ledge (`271, 0.4, 480`):** Confirm smooth human roll-off and lane guidance.
- **Brindle duel feel (`rulings ay, bs, bv, cf, ed`):** Arrival arc (`1.4 s`), slow-motion inset (`0.3x` for `2.3 s`), phase-turn camera glance (`0.7 s`), brass banked damage across `28/24/22 s` held floors, light-build Furnace length, phase-3 "Make him hit walls" toast (or add amber wall-impact mark?), and rout scooter slow-mo flight (`1.2 s`).

### 3.3 Visual legibility and HUD at speed
- **Objectives & target brackets:** Velocity-led objective line stability, `1.6 s` ticked completion beat, boss/target brackets (`MAGNET`, `VENT CAP`, `COCKPIT`, `SCOOTER`), and across-yard 3-line reward-gate previews (`1080p` vs `720p`).
- **HUD bars, danger mark & pickups:** `HEALTH` / `ARMOUR` bars + 3-step `THREAT` blink (`1.5 s`), overhead pending-hit danger diamond (`danger_mark.gd` — helpful or flickery?), single dashed wall-kick/slingshot aim line, world-stamped grey panel popups vs HUD-carried, and `RUN OVER` "cogs left" clarity.
- **Models, materials & sightlines:** Brindle petrol/bone ship readability over Fleet oxide arena (`ruling cr` / `SIGHT-PERSONA.md`), Dam oxide enemies in dawn shade, Shift Boss vs lobber silhouette in a crowd, shrink-away death debris (`FlashGuard` toggle on/off), Dam lime beam (`PF-28`), Flume canal `2–17 cm` liner seam, `80–100 m` far-prop LOD darkening, half-screen summary comic (`450 px`), cursed stage-card repeat line, and Flume crew hello resuming after Warden card.
- **C4 blind-film sitting-watch polish (`3c97469545bd`, Dossier §6.2):** Check `field_tips.gd` `"ultimate"` tip wording (*"Press the key under it on the bar"*) against the floating `[Q] ULTIMATE` prompt and 6-slot bottom bar (`1, 2, 3, Shift, Ctrl, F`), the `ENEMY` header on `Chain`/`Counter-ram` interaction cards, and the narrow `RUN OVER` 3-panel comic header (`"TROUBLE AT SPILLW"`).

### 3.4 Music and voices by ear
- **Score transitions:** Roam-to-Warden 1-beat drum-only pivot; reactive Warden track form (3/4-broken build, stagger drop-out, next-beat shatter drop vs `--warden-form=loop`); all 6 stage roam loops + 3 boss openings + title A/B/C loop joins and key/stretch feel; 6+ kill chain bar-locked cymbal crash.
- **Voices & radio UI:** Cute mouth-babble voices (Moss octave-up at bench, zero low growl on Moss/Brindle, distinct 2-note caller chirps) and first-run Radio box title fit (`New signal: Top Shelf`).

### 3.5 Worlds 2 and 3 checks (Full-Alpha sitting)
- **Dig (Pit, Sinkhole, Waking):** Cutting Torch 2-burn heavy-plate feel; Sinkhole lava floor (`1.5 s` free, `4 hull/s` non-lethal) + glazed wall push (`7 m/s²`) + Sable flyer floor-skip; Waking brawler early first stagger (`35–46 s` vs `65–71 s` skipper); Stage 3 hive rare ranged-only camper break (`~1/16` seeds at `222 s`).
- **Highdraft (Islands, Crown, Mind):** Stage 6 Crown exit gates (`5 m` beside `25 m` drop); Mind "All hands" 6 crew-log lines, `HIRED` victory stamp, and epitaph tone (`"Glove set by the empty place."`).
