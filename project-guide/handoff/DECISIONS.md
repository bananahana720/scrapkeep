# Scrapkeep decisions register

Authoritative register of Andrew's product, creative, and operational rulings. **Newest ruling wins.** Replaced rulings stay in `## Replaced rulings` so nobody revives them; open product questions, promise calls, and overturnable Gate assumptions live in [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md); architectural/ADR escalations live in [PENDING-DECISIONS.md](../../docs/architecture/PENDING-DECISIONS.md).

Next free ruling letter: `grep -o '^| Ruling [a-z][a-z]' project-guide/handoff/DECISIONS.md | sort | tail -1` (`npm run check:docs` fails duplicate active letters). Full commit provenance: `git log -p -- project-guide/handoff/DECISIONS.md`.

## Direction (standing principles, not single rulings)

| Principle | When |
| --- | --- |
| **Intent everywhere:** every park, level, and moment gets the care of the first one; World 1 is never front-loaded trailer bait. | 17 Oct |
| **World-unique enemies:** enemies build on core verbs (roll, ram, grapple, carve), never rehashed or gimmicky; later worlds are harder remixes as the pilot grows. | 17 Oct |
| **Motifs in harmony:** every idea Andrew voices is a deliberate motif carried where it fits, never spread Thinly everywhere. | 17 Oct |
| **Chaos you can learn:** many fair, readable attackers scaling with player power without cancelling out a cracked build. | 16 Oct |
| **Overpowered pays:** strong builds and lucky runs are never punished; any rule change that would curb a strong build requires Andrew's call. | 17 Oct |
| **Broad, deep itemisation:** colour-tiered ladder (grey panels, mint field kits, cobalt fleet grade, post-alpha pearl/gold; purple strictly the Mind's), actives, elemental affixes, weapon overrides, and maker sets. Comps (Isaac, RoR2, Roboquest, Borderlands) model ambition only — never copy on the nose. | 17 & 23 Oct |
| **Discovery & collecting:** secrets, unlocks, hidden tunes, and lore gathered across runs are the long-term pull, with intuitive visual UX popping where needed. | 17 & 23 Oct |
| **The Mind through-line ("All hands"):** crew numbers, gloves, and `HIRED` stamps foreshadow the Foreman from World 1 onward. | 17 Oct |
| **Playground tone:** melodrama that winks, energy and switch-ups over tidy theory, multi-phase bosses (3 phases) and mini-bosses (2 phases) with sound as the fairness channel. | 16–23 Oct |
| **One register, standing operational authority:** newest ruling wins; agents run operations at full speed under standing authority while bringing taste/scope calls to Andrew early with researched options. | 17–23 Oct |
| **Deep modules, simple interfaces:** put behaviour inside the module that owns the state, expose small interfaces, and never reach into private `_` members ([DEEP-SWEEP.md](DEEP-SWEEP.md)). | 9 Nov |
| **Soft-toy & cutaway graphic-novel polish:** smooth plush critters, crisp bevelled machines, baked wear, multi-angle refsheets (`1.84 m` ball scale) before new bodies/landmarks, and heroic cutaway pilot proportions (`ruling en`). | 18 Oct – 23 Nov |
| **Hard but fair, Souls-like:** bosses and parks demand kit mastery while cracked builds still steamroll (`ruling cu`). | 19 Oct |
| **Pinball with a pendulum:** universal grapple mobility, reel-in gap closer, and air-slam dunk charges spent on weak-point reel impacts. | 21 Oct |
| **Satirical Kardashev theme:** trusting an unaligned smarter machine ("the Foreman") forfeits fear, failure, and experiment; companies appear only as original parody megacorps. | 22 Oct |
| **Lead with gameplay, map, and music:** build assets where gameplay demands them; layer post-alpha expansion (pearl/gold, crew, NG+ mutations, 4th-world seed) after the sittings. | 17–23 Oct |

## 1. Goal and acceptance

| Ruling | When | How | Replaced |
| --- | --- | --- | --- |
| Ship a finished-feeling Linux alpha (`Scrapkeep.AppImage` + desktop entry, Camp in scope, gamepad optional) across all three worlds and six dressed parks, accepted by Andrew across 11 areas on the Sitting Kit with zero `"Not yet"`, zero blockers, 4080 frame times in budget, and zero placeholders (5 external first-timers dropped). | 16–17 Oct | typed + taps | stranger-installs / playbook table / camp cut |
| Build all six core systems for alpha; route post-sitting story, boss, and system tweaks from Sitting Kit verdicts. | 16 Oct | typed + tap | |
| Two-sitting acceptance: Andrew plays a 100% polished World 1 sitting first (Title, Camp, Dam, Flume, Brindle; ~10–15 min average run, ~30 min completionist), then the Full-Alpha sitting across Worlds 1–3. | 23 Oct | typed | single wave-21 sitting |
| Ruling bm: play the World 1 sitting on a full-gate-promoted build rather than a pre-gate install (timing superseded by `bo`, then `cs`). | 8 Nov | typed | un-gated build |
| Ruling bo: run a pre-sitting challenge pass across workflows, design, technicals, perf, and look/feel under blanket operational approval except destructive/outside-repo actions (timing superseded by `cs`). | 9 Nov | typed | `bm` timing |
| Ruling cs: World 1 sprint closes only when World 1 is fully polished (all World 1 `PLAY-FINDINGS.tsv`, sound conductor link, sight fixes, Slag Bowl stand crew, sitting sheet); musical-grid arrivals stay parked. | 10 Nov | typed + card | `bo` timing |
| Ruling dh: `claude.ai` project coordination (`12–14 Nov`; **superseded by `ds`, `eb`, `ep`**). | 12 Nov | tap | `cs` PC coordination |
| Ruling dj: all four World 1 visual critique rebuilds ship before the sitting — distinct crew heads (`W1-24`), dam (`W1-25`), title screen (`W1-47`), and Brindle armour plates (`W1-48`). | 12 Nov | tap | |
| Ruling dk: `--profile=sitting-earned` ends won at Brindle with summary, stamps, and HARD rung 1 (`W1-60`, `W1-73`, `W1-79`). | 12 Nov | tap | rolling into parked Dig |
| Ruling dl: hidden 7th pilot **Patch** (possum hacker who re-clocks broken ordinary machine husks for a timed shift; cut the rogues' command lines; unlocked across 3 runs via dial-up wall trail, [pilots/patch.md](../../sketches/core-loop/design-v3/pilots/patch.md)); unparked behind `HIDDEN_PILOTS`/`HIDDEN_SHELLS` under `ruling ep`. | 13 Nov | tap | |
| Ruling ds: one local session coordinates and acts as the Gate, stopping `claude.ai` threads (machine moved to Mac Studio by `eb`; stage-stacking superseded by `ep`). | 15 Nov | typed | `dh` |
| Ruling dt: World 1 sitting readiness is decided by `npm run sketch:world1-bands -- --sitting`, enforcing `ruling cu` bands, 4080-only frame budgets, planted-fault receipts across 11 areas, and separate ungraded human sitting rows. | 15 Nov | approved plan | `15%/42%` legacy targets |
| Ruling du: `tuning.gd` `end_players_run_at_world_one` ended played runs at Brindle while Worlds 2–3 were parked (superseded on `main` when `ruling ep` unparked Worlds 1–3). | 14 Nov | tap | `dk` plain-launch continuation |
| Ruling dv: `main` requires a recorded gate pass on the exact tested commit ([GATE.md](GATE.md)). | 15 Nov | tap | PR-body gate notes |
| Ruling dw: promotion gates include the weekly list and all bot tests in idle machine capacity once scheduled, retiring the weekly split. | 15 Nov | tap | `ca`/`cy` weekly omission |
| Ruling dx: retries never decide verdicts (new batch-fail/solo-pass blocks; no new `flake` rows; `red` rows cover only their pinned `check` labels). | 15 Nov | tap | new-flake pass; whole-test `red` rows |
| Ruling dy: post-red fix commits require an incremental gate verdict (`scripts/gate/carry.mjs`) on the new SHA. | 15 Nov | tap | close-commit solo reruns |
| Ruling dz: whole-run first-timer PC film moves to a release-gate UAT pass (clustered fixes + confirm film), while per-PR visual changes still carry before/after stills. | 16 Nov | chat | per-wave whole-run film loop |

## 2. How Andrew is involved (working rules)

| Ruling | When | How | Replaced |
| --- | --- | --- | --- |
| Agents own engineering, execution, and PM at maximum speed with standing merge/branch housekeeping authority; Andrew owns vision, taste, scope trade-offs, and go-ahead boundaries ([AGENTS.md](../../AGENTS.md)). | 16–18 Oct | typed | per-merge taps |
| No per-wave human playtest asks; sittings happen at World 1 ready and Full-Alpha ready ("wave 21" in older docs means the Full-Alpha sitting). | 18 & 23 Oct | typed | wave-19 feel check |
| Escalation ladder: resolve inside module/worker first, escalate to coordinator next, and bring Andrew concise decision cards (context, options, recommended default). | 18 Oct | typed | |
| Dual-GPU split on `ahana`: 4080/3060 run throughput bakes/renders in parallel when not timing; 4080 frame-time captures require a completely idle card; Blender Cycles uses single-4080 adaptive by default (`SCRAPKEEP_CYCLES=all` only when adaptive is off). | 23–24 Oct | typed + `x` | |
| Ruling cz: write every brief, receipt, PR, board post, and message for an intelligent reader with zero session context in ASD-STE100 plain English, citing repo paths/SHAs/PRs rather than machine-local paths ([COMMS.md](COMMS.md)). | 11 Nov | typed | |
| Ruling dn: finish every to-do before going idle — re-read the original ask and account for every item as done (with SHA/file), handed off, or finished now; cap interactive PC waits at ~45 min ([AGENTS.md](../../AGENTS.md) Rule 1). | 14 Nov | typed | |
| Ruling dp: Andrew's recommended defaults stand unless he says otherwise — keep building on the recommendation without blocking on non-go-ahead cards ([OPEN-INQUIRIES.md](OPEN-INQUIRIES.md)). | 14 Nov | typed | |

## 3. Tone and story

| Ruling | When | How | Replaced |
| --- | --- | --- | --- |
| Scott Pilgrim / comic-book playground tone: dry crew-log written lore paired with melodramatic camera, cards, captions, and music ("anime" means trope energy, never East Asian scales/instruments). | 16 Oct | typed | |
| Title & run framing: Sable cold open first, then rotating pilots/worlds on Theme A, met bosses on Theme B, won summary/ending on Theme C (take 1); every run ends as a collectible Camp scrapbook comic page, Camp reacts with one dry line + Moss's rewired pet drone (`"Pet. One. Unpaid."`), lore notes collect across runs (`7–17` per zone), and the Mind first appears in Spillway as a musical quote. | 16–17 Oct | taps + typed | old lore / plain summary |
| Pilot character bits (`~3.7 s` two-bar hop-out on title deck, pilot select, and openings; right-drag/stick orbit + zoom; bosses frame closer without hop-out); Cannon's long barrel silhouette stays with one deadpan cartoon wink in Brindle's intro (`PR #407`). | 17 & 23 Oct | typed | |
| Ruling bw: run openings speak one voice at a time (`src/presentation/opening.gd`): paused kit/start briefing first, then stage/shift title after launch panel clears, then Moss, then tips/unlocks after `4 s` rolling; restarts/bots skip straight in. | 9 Nov | card | simultaneous entry overlays |
| Ruling ch: ordinary park enemies are requisitioned Old Works utility machines doing their old jobs to you; Brindle's Fleet animals watch from stands/decks and are never targets ([STORY-MAP.md](../../sketches/core-loop/design-v3/STORY-MAP.md)). | 9 Nov | card | animal-crewed enemy reading |
| Ruling ci: World 1 trade spots are the **Keeper's Gamble** (risky, chalked odds) and **Foreman's Kindness** (safe, polite, purple, pays slightly less). | 9 Nov | card | generic Trade/Bleed/Mend |
| Ruling cj: core premise — *"A crew of loose cannons, bulls in the Foreman's china shop, take their world back from a machine that believes life can be run perfectly."* The Foreman IS the Mind; life's dynamic give-and-take beats rigid optimisation ([STORY-MAP.md](../../sketches/core-loop/design-v3/STORY-MAP.md) §1). | 9 Nov | dictated + card | draft shift line |
| Ruling ck: the horn-blowing plating-mend special is named **Shift Boss** everywhere (`"The Foreman"` refers exclusively to the Mind, voiced with dry corporate/tech-exec satire). | 9 Nov | card | enemy name Foreman |
| Ruling cx: **no slop** in any player-facing UI or text — strip eyebrow labels, redundant headings/labels, and filler; prefer position, shape, colour, icon, motion, or sound before words ([LEGIBILITY.md](../../sketches/core-loop/design-v3/LEGIBILITY.md) §13, enforced by `sketch:lint`). | 10 Nov | typed | |

## 4. Music and sound

| Ruling | When | How | Replaced |
| --- | --- | --- | --- |
| Gritty steampunk-cyberpunk jazz-house + EDM anthems: melody leads (`<= 2` labeled drum-forward radio pieces), combat `129 BPM`, roaming/opening `172 BPM`, hit SFX `<= 5 ms`, musical answers on next beat (sound-only on-beat payoff, never damage), speed-ramped roam stems, lighter camp/loss/ending, blank jukebox hints, and unique special-enemy presence/wind-up/death cues. | 16–19 Oct | typed + taps | "Written themes" |
| HUD radio & takeover hierarchy: GTA/Cyberpunk-style collectible HUD radio (wordless vocals on 6 radio takes only; game score strictly vocal-free); Wardens and bosses take over unless a radio track is pinned, except **Eurodance boss final phases always override pins**; never discard existing tracks without Andrew's ear pick. | 17 Oct | taps + typed | |
| Radio quality & 3-axis audit: every track must pass **melodic development**, **2–3 min sectional arc**, and **zero-seam coherence**; failing takes go through written story/motif brief -> `>=6` renders on 3060 -> stem mix/master. | 19 Oct | typed + spoken | raw render picks |
| Fight anthems (`Swedish House Mafia / Avicii / Basshunter` energy): singable lead hook + build + two drops for bosses, mini-bosses (2 phases), and intense events; phase 2 runs `+10 BPM` and phase 3 `+20 BPM` with heavier bass (`Theme C` scores won summary/ending; jazz-club scores loss). | 17–23 Oct | spoken + typed | flat 129/140–150 BPM finals |
| Ruling bt: roaming lead stem floor stays near `0.5` while rolling, lifting to `1.0` on threat/approach/chain/landmark and returning via home cadence after Warden break (`ace_sequencer.gd`). | 9 Nov | card | zero-lead calm roam |
| Ruling cr: **the year is 2010** (festival-era sax over machine + big-room anthems by house band *Local 172*, `1996`/`1978` kept as radio stations; look adds edge wear + real brass, [SOUND-BIBLE.md](../../sketches/core-loop/design-v3/SOUND-BIBLE.md), [SIGHT-PERSONA.md](../../sketches/core-loop/design-v3/SIGHT-PERSONA.md) §5). | 10 Nov | typed | open year candidates |

## 5. Enemies and difficulty

| Ruling | When | How | Replaced |
| --- | --- | --- | --- |
| Attacker budget & warning gap: budget `6` base (`+1`/heft class, `+2`/world, cap `12`, bosses/Shift Boss/Linker/hive defenders exempt; Dispatcher chasers & Splitter pieces count); `0.2 s` inter-pack warning gap everywhere except near live hives (`1.85x` reactor growth ratio, `2.0x` hive growth ratio; `bot_latch_arm_test` ratio floor in `bh`). | 16–24 Oct | taps + typed | `2x` everywhere / `0.2 s` at hives |
| Warden stagger windows: ordinary builds first-stagger Wardens in `45–70 s` (stage-3 hive `~50.3 s ± 10 s` 24-seed median with 2-chunk grown smash; Flume clamp-open grown `15–35 s`); monster builds stagger faster (`3x` plating hit cap, `70%` ult fill). | 17–24 Oct | taps + `w` | `60–85 s` hive / full-crew clamp count |
| Four L4D2-style specials (Shift Boss, Dispatcher escalating `chaser -> hooker -> brute`, Splitter mama, Linker) + 1 seeded 2-phase freed-machine rogue mini-boss per stage (Spillway crane, Dig skip, Highdraft tender; brass governor, no purple). | 17 & 23 Oct | taps + typed | post-alpha rogues |
| World themes, resistances & cast times: Spillway *Flow*, Dig *Plate* (carving walls safe from floor threats), Highdraft *Wind* (Smash-style island ring-outs on heavies); resistances lean without walling off builds (weakness shown on first hit; bad matchups `1.5x` counter-loot nudge); electric fields jam abilities `0.5 s` without slowing roll; cast wind-ups on big `Q` abilities only (`0.35–0.8 s`); relay stakes `0–4` stay within stage budget. | 17 Oct | taps + typed | |
| Souls-like skill bands & 5-rung HARD ladder (`RunTier.TOP`): Novice / Learner (`a1` info-only at bosses/Wardens, `>=0.6 s` lethal tells, `0` Learner boss deaths `<45 s`) / Expert (`>=85%`, cracked `>=97%`); HARD rungs `1–5` scale pace/attack dials and cut regen only on rungs `4–5`, paying up to `1.5x` (`PAY_GAIN_CAP`); Dam stage-1 mob damage `x1.5` (`ChallengeDials.MOBS_DAMAGE_W1`); mounted reactor pulses `chunk_N` at posture quarters (`Warden.phase_chunks_left`). | 19–27 Oct | typed + `ab` | single HARD toggle |
| Ruling cu: **harder and never easier** — default difficulty tunes upward through pressure on a ball that slows, stops, or rolls a predictable straight line, never by stopping a rolling, turning ball ([difficulty-plan.md](shared/world1/difficulty-plan.md)). World 1 targets: Dam Novice `<=20%`, Flume Novice `<=15%`, World 1 Novice clear `<=5%` (`>=60%` Novice losses by death), Learner `a5` `30–60%`, Expert `>=85%` per fight / `>=70%` whole run (fight time within `10%`), `>=95%` hull loss and `100%` kills from `>=0.6 s`-telegraphed hazards, slow-ball hull loss `>=2x` cruise, first hit `>=3 s` after contact. Under `cu`: regen runs only at cruise+, terrain blocks shells while lobbers lead harder, silt boils punish stalls (`silt_boil.gd`), and chasers outrun walk speed while leading lines. Enemy HP stays frozen (`ruling al`). <a id="L199"></a> | 10 Nov | dictated | `bk` Novice ceiling; static base regen; wide-kite boils |

## 6. Movement, combat feel and power

| Ruling | When | How | Replaced |
| --- | --- | --- | --- |
| 3D jungle gym & speed rules: automatic wall grip above cruise (with sitting toggle), `60 m/s` soft speed cap converting excess speed into hit damage + pilot-coloured blazing trail, `36 m` pinball knockback, weight-governed pole vs flail, bolted-turret rip-and-swing when grown, base-cruise hit-tier thresholds (`PR #424`), `0.85x` cruise cracked-face break (`Activities.RAM_MIN_PER_CRUISE`), and late-run power shown via presence/ink/words rather than `3x` screen-blocking bursts. | 16–26 Oct | taps + `ad` | uncapped speed / modded-cruise tiers |
| Pinball pendulum, `SPIL-9` & build kits: universal grapple + separate reel-in gap closer + air-slam dunk stored for weak-point reel impacts; `SPIL-9` grows per seated module and fires a ram-triggered assist; pilot-specific move-while-casting; element fusions merge; 6 actives + maker sets, off-kit shop fallback once kit caps fill (`#222`), library-heft monster Warden thresholds at arrival (`#222`), Range Sight code-spec exception (`PROMPTS.md`), 9-rare World 1 cobalt pool + guaranteed rare-or-better Warden gate & shop slot 1, and `Spare Frame` earned death-save relic on shop top hook (`EarnedSave.tla`). | 16–28 Oct | typed + taps | |
| Five-rung item ladder: grey panels (uncapped additive mass plates, `Panels.DROP_BY_WORLD[1]` `32% + 6%` pity), mint field kits, cobalt fleet grade, and post-alpha pearl prototypes + gold relics, alongside brass boss trophies, rogue hotwire kits, and escalating post-alpha purple Mind deals; `int_arena_standdown_test` ignores player-item self-pushes; `park_reactor_fight_test` measures from `max(engaged_s, gate_open_s)` (`53.7 s` allowance). | 23–28 Oct | typed + `ai` | per-world rung cap / engage-to-break |
| Ruling af: Spillway yard lock kills roll no individual panels; clearing the yard drops 1 panel at centre (`build.gd` `yard_cleared`). | 27 Oct | typed | per-kill yard panel rolls |
| Ruling ag: World 1 completionist target stays `15–20` bot-min (`20.8` bot-min measured at `--explore-by=900`, cutting zero content; human-to-bot ratio read at sitting). | 27 Oct | coordinator | `--explore-by=520` cap |
| Ruling ah: `panels_drop_sim_test.gd` re-recorded on yard-pays-once streams counting completionist `RIB_CACHES` (`RUN_BAND` `5–16`, `RUN_CAP` `21` on World 1; `<3/stage` bar evaluated on Worlds 2–3 `7% + 1.5%` ordinary kills). | 27 Oct | coordinator | cap `14`, kill-only completionist check |
| Ruling ax: Flume skipper median (`154 s` vs `180 s` floor, total run `7.2` bot-min in `6.5–8.5` band) is recorded as a non-blocking miss for Andrew's sitting feel check (`lock_rows.gd` Flume 7-wave forecourt yard + 1-pack clamp). | 28–29 Oct | coordinator | pre-sitting Flume `>=180 s` gate |
| Ruling bf: stored dunk pays on smash landing on the bitten body OR stomp/ram/slam within `0.2 s` (`Augments.REEL_GRACE`) of right-mouse hauling onto a bitten enemy. | 8 Nov | typed | smash-only dunk payout |
| Ruling bg: build stats stay uncapped except physics-safe `Tuning.BOOST_COOLDOWN_FLOOR = 0.15 s` (`~124–216 m/s` peak without tunnelling). | 8 Nov | default card | uncapped tick-rate boost |
| Ruling bh: `bot_latch_arm_test` enforces `RIDE_SHARE_MIN = 0.05` of `warden_broken_s` instead of fixed seconds. | 8 Nov | coordinator | fixed `2.0 s` floor |
| Ruling bi: `skill_band_test` single-seed hull order is informational; band order is gated over multi-seed sweeps. | 8 Nov | coordinator | single-seed hull-order fail |
| Ruling bj: `posture_bands_flume_test` re-pinned after per-stage RNG streams (`23.9 / 17.8 / 17.8 s` with `bl`), holding the `15 s` grown design floor. | 8 Nov | coordinator | `26.5 / 19.1 / 19.1 s` |
| Ruling bk: wave-31 `w1` Novice ceiling waiver `<=42%` (**superseded 10 Nov by `ruling cu` `<=20%` target**). | 8 Nov | coordinator | `ab` `<=40%` |
| Ruling bl: `BotDriver.PASS_BITE_GAP_S = 0.25 s` replaces 90 Hz tick-spam harpoon bites, re-pinning 24-seed reactor `posture_bands_test`. | 8 Nov | coordinator | every-tick / full-block bites |
| Ruling bn: **cobalt is the top ordinary rung across all three worlds for alpha**; pearl and gold are post-alpha. | 8 Nov | typed | World 3 pearl drops |
| Ruling ce: `Riveted Shell` stacks on as-played base armour (`5` scrap/HP, `0.75x` air steer -> `2.5` scrap/HP, `0.5625x` air steer with shell). | 9 Nov | typed | unshipped `10` scrap/HP spec |
| Ruling cw: first kit pick shows only the two cards; `Scrap Armor` renamed `Scrap Bulk` (`"armour"` reserved strictly for armour-bar cards, `card_words_test`). | 10 Nov | veto pass | |
| Ruling da: **Redline (`--heat`), Overtime (`--overtime`), and Called Shot (`--called-shot`)** (`docs/design/loops.md`) accepted behind launch flags (`1.5x` hot damage, overtime atop yard-pays-once, missed call burns bonus core; `Stamp It HIRED` post-alpha). | 11 Nov | typed | |
| Ruling dc: fold relics and hot-wire into part-ladder rungs and fold named synergies/3-part sets onto maker sets (`docs/systems-audit/`). | 11 Nov | tap | 10 separate build subsystems |
| Ruling dd: build three resource sinks behind flags — **marked hull** (gambling lowers max hull until next Warden), **Moss scale** (sell mass for cogs), and **SPIL-9 core carry**. | 11 Nov | tap | |
| Ruling df: at most **one** core may carry to the immediately next stage when socketed in `SPIL-9` (amends `BIBLE.md` §1 & `STORY-MAP.md` §4). | 11 Nov | typed | strict zero-carry cores |

## 7. Bosses

| Ruling | When | How | Replaced |
| --- | --- | --- | --- |
| Three world bosses — **Brindle** (Spillway, key `D`), **the Waking** (Dig, key `E`, burrow/cave-in/bore attacks), **the Mind** (Highdraft, key `G`, `"All hands"` numbered glove curling per phase + `HIRED` victory stamp) — with pre-boss exploration, pilot-specific boss lines, `50–90 s` ordinary Waking/Mind TTK via pattern/evasion (`U4`, no build nerfs), `28/24/22 s` Brindle phase-floor fit, `2 s` invulnerable phase transitions (`+0.5 s` ratchet cue before `0.6 s` tightened tells), and 75% Brindle armour-hit mass spills (`Boss.take_spill`, `aw`). | 16–28 Oct | taps + typed + `aw` | arena spill destroyed / static boss BPM |
| Ruling ay: post-spill-fix Brindle `150 s` duration line is a sitting watch item (`188 s` worst deterministic seed before `#584` Furnace trim to `146 s`), not a hard gate. | 29 Oct | coordinator | `>150 s` gate fail |
| Ruling bs: hits landed during Brindle's held phase floors bank up to `50%` of the next bar in brass (`HELD_BANK = 50`). | 9 Nov | typed | wasted held-floor hits |
| Ruling bv: human-only `ChaseCamera.glance_at` (`0.9 s` arrival, `0.7 s` phase turn, cancelled by input or reduced motion; off for bots) frames Brindle when off-centre. | 9 Nov | card | off-screen Brindle intro |
| Ruling cf: human-only first-arrival Brindle comic inset (`flourish_inset.gd`) + `0.3x` world slow-motion (`2.3 s` wall, 90 Hz physics preserved, sequenced one-voice captions). | 9 Nov | card | full-speed card-only intro |
| Ruling ed: **Brindle keeps pressing while reeling** (slowed attacks continue during the loot shower, `BrindleReel.tla`, [W1-139.md](../../docs/promises/W1-139.md)), subject to `ruling cu` rolling escape. | 17 Nov | chat | passive reeling boss |

## 8. Parks, landmarks, camp and art

| Ruling | When | How | Replaced |
| --- | --- | --- | --- |
| Park foundations: 5 approved storyboards (camp hub ring, Hanging Isle moving tip, solid headframe legs, sinkhole full ring, 30 m spire waist), one skill per park, dawn-to-dusk full-run day arc, 60 s Meteor Crater free-roll ending, pilot rescues in all 3 worlds, Highdraft mooring/net-weaver locals, full-width mesa/play-rect stamped rows counted as ground (`MESA_EDGE`), Sinkhole `"Wall pays"` (`1.5 s` free floor then non-lethal `4 hull/s` + `7 m/s²` glazed wall push, Sable flyer exempt), open 90 m Flume butte carry, lived-in vignette dressing (`LOD0 <=20k` hero tris, `300–3k` props), smooth Mojulo critters vs crisp bevelled Blender machines, refsheets with `1.84 m` ball scale before new bodies/landmarks, Flume 166-spot vignette parity, and `surge_run` second pocket allowance (`PARK.md` §2.12). | 16–24 Oct | taps + typed | dome lighting / sparse dressing / flat sinkhole |
| Ruling ac: `reward_ratio` in `tools/park_graph.gd` is informational only; `detour_m` (`150–600 m`) enforces detour cost. | 26 Oct | coordinator | `reward_ratio >= 1.5` |
| Ruling az: per-park rib-cache door floor (`director.gd` `RIB_MIN_DOORS`, `3` on Flume qualifying 8 dead ends within `300 m` detour). | 30 Oct | coordinator | global 16-door floor |
| Ruling bd: `"off_spine": true` park-row tag preserves `2.5x` rib panel drop rate across terrain connectivity fixes. | 31 Oct | coordinator | graph-only off-spine |
| Ruling bu: Dam joins the stage-modifier roll and draws variable camp payouts (`dam_night_shift`/`overtime`/`crew_short` expanded in `ruling ei`). | 9 Nov | typed | static Dam / fixed camp parts |
| Ruling cd: Dam and Flume floor lines carry weighted, armoured beat-spaced ground scrap every `9.8 m` (8-piece phrases, 4-beat rest, `1,000 ms` streak window, no hoops/gears). <a id="L320"></a><a id="L320-L321"></a> | 9 Nov | tap + typed | zero park-line scrap |
| Ruling ct: **ten-point map standard** enforced by code/picture checks with planted failing cases ([map-audit.md](shared/world1/map-audit.md)): landmarks visible anywhere, breathers, heavy/quiet rhythm, frame + run variety, cover/safe ground, reactive features, height tiers, snag-free fight bowls, tier-joining hub, and far-marked objectives/skill-line rewards. <a id="L321"></a> | 10 Nov | typed | |
| Ruling cv: **one continuous ride per world** — stage exits match arrivals in speed/heading, next stage visible from the last, seamless swipe/rail handovers instead of hard cuts ([transitions-audit.md](shared/world1/transitions-audit.md)). <a id="L322"></a> | 10 Nov | dictated | mid-launch hard cuts |
| Ruling do: Tripo 3D generation covers World 1 props, POIs, set pieces, enemies, critters, and attack props behind `--models=tripo` (terrain stays Blender recipes; uncapped Pro/API credits on game assets). | 14 Nov | typed | pilots/parts-only Tripo scope |

## 9. Pilots, cosmetics and progression

| Ruling | When | How | Replaced |
| --- | --- | --- | --- |
| Roster & progression rules: 18 cosmetics (Rigger Harness cut; Kest `Rigger Blue`, Sable deep-green trail, shader Core frame paint), fresh profiles start with Sable and unlock pilots on a ladder (`--profile=sitting-earned` / sitting profile opens roster; Tally unlocks via sky-islands cage OR 3 ledger leaves), fixed `radius 1.0` physics collider across all heft classes (`SHELL_PER_CLASS = 0`), **no free world retries** (death restarts fast in World 1; `Spare Frame` earned save item), Rivet flat Breach & Full Cut hit instantly (`~0.18 s` slope Breach pending dense-fight budget toward `0.11 s`), Mojulo blockout recipes proven in Godot with the ball (`scrapkeep-blockout`), and 23 Oct map-veto defaults ratified (`>=3.52 m` line clearance, 5 height layers / `<=3` per fight, hue `300–330°` consumed band). | 16–23 Oct | taps + typed | `1.4x` collider growth / free world retry |
| Ruling bx: player-facing UI always says **pilot**, never `class` (`"Choose your pilot"`). | 9 Nov | card | `"Choose your class"` |
| Ruling cc: `RUN OVER` `"NEXT SHIFT"` death tips hint what to read/move without spoiling codex payouts, showing only the punch-vs-plating gap (`death_tips.gd`). | 9 Nov | card | |
| Ruling cl: run drop opens paused on kit pick followed immediately by paused 3-tile start pick (`"Spillway Works. Running perfectly. Go and fix that."`); ball rolls once picked (`workshop.gd`). | 9 Nov | card | in-play start card |
| Ruling de: hide the `0/4` Head Starts page until unlockable content populates it (`ruling cx`). | 11 Nov | tap | broken-looking `0/4` page |
| Ruling dm: **solid plated cutaway ball** showing `>=75%` of the seated pilot and outfit (`ROSTER-LOOK.md`; promoted to single hero authoring target in `ruling en`). | 13 Nov | tap | |
| Ruling ea: **an earned reward is never lost** — if a profile save fails across `Continue`, leave the reward unmarked so the next earning launch pays it once (`Rewards.tla`). | 16 Nov | card | at-most-once loss on save fail |

## 10. Release, gates and process calls

| Ruling | When | How | Replaced |
| --- | --- | --- | --- |
| Foundation process calls: 60 fps bug bar (`BUG-BAR.md`), best-of-3 park-win proof, `Reduce flashes` toggle without assist mode, post-first-win held secrets, all 81 radio takes shipped, **Purpose before making** + [ART-MISTAKES.md](ART-MISTAKES.md) check, **Canon questioner + Bad-faith red team** lenses, Kardashev I–II utility-fleet & parody-megacorp canon (3 worlds × 2 stages), **Reference & Grounding before making** ([GROUNDING.md](../../docs/art/reference/GROUNDING.md), pilot board exceptions for mulberry Tally & Cannon green relic seams/muzzle bot), `1,024 KB` pilot GLB cap, and lock-adjusted completionist bot `STAGE_LIMIT` (`t`). | 16–24 Oct | taps + typed | `640 KB` cap / war-machine lore |
| Ruling ba: `run_tier_test` schedule hashes re-pinned cleanly when flume pier collider nudges (`#602`) move park positions without changing gameplay hashes. | 31 Oct | coordinator | w21 schedule pins |
| Ruling bb: temporary wave-29 `w1` Learner `a5 >= 58%` waiver (**retired 9 Nov** once `w31`/`w32` measured `83%` against `>=60%`). | 31 Oct | coordinator | `>=60%` (`retired 9 Nov`) |
| Ruling bc: 48-seed correction of `ruling aq` HARD rung 5 (`56%` on `w29` vs `69%` on `w28`, `p = 0.29`; 24-seed `79%` was sample luck). | 31 Oct | coordinator | `aq` 24-seed `79%` |
| Ruling be: HARD rung 5 confirmed `56%` (`27/48`) tick-identical across `w29`/`w30`; re-read after World 1 sitting. | 31 Oct | coordinator | `bc` `~65%` estimate |
| Ruling bp: tier-based model routing capped at `high` effort (**superseded for Gate-started work by `ruling ej`**, retained in `.agents/agents` & `.claude/agents` as fallback). | 9 Nov | typed | Oct version-named pins |
| Ruling bq: carried red/flake tests must live in [KNOWN-FAILING.tsv](KNOWN-FAILING.tsv) with `cause`, `owner`, and `review` date (`scripts/known-failing.mjs`). | 9 Nov | typed | unowned prose red list |
| Ruling br: stale PRs audited/closed; tracked deletes and unmerged branch removals require Andrew's go-ahead list with recovery SHAs. | 9 Nov | typed | unowned stale PRs |
| Ruling by: **one unit, one writer** — each writer owns its diff and checks in an isolated worktree; sub-agents only search, research, run noisy jobs, and review (`AGENTS.md` Rule 2). | 9 Nov | typed | nested sub-agent writers |
| Ruling bz: **one home for every fact** — update existing canonical docs and link instead of duplicating (`AGENTS.md` Rule 6, [START-HERE.md](START-HERE.md)). | 9 Nov | typed | scattered duplicate notes |
| Ruling ca: long/low-catch and parked tests move to [WEEKLY.tsv](WEEKLY.tsv) (`<=7`-day sweep; 4 unique fault-catchers stay in every gate; superseded when `dw` lands). | 9–10 Nov | typed | every test in every wave gate |
| Ruling cb: fullscreen + VRR + 90 Hz frame interpolation on by default (`SettingsStore.fullscreen`, `--fullscreen=0` override). | 9 Nov | card | windowed default |
| Ruling cg: `--sitting-notes` logs stuck/wedged/hitch/F8 events silently to `user://sitting-notes/` ([CONTRACTS.md](../../sketches/core-loop/CONTRACTS.md)). | 9 Nov | card | memory-only sitting notes |
| Ruling cm: Dam Warden spillway sheet keeps first-pulse ball heading without fixed `sheet_dir` (axis pin doubled Novice lobber damage); east/slow-roll feel tracked on sitting watch list. | 9 Nov | coordinator | `bb` sheet-foot bot fit |
| Ruling cn: player-feel issues track in [PLAY-FINDINGS.tsv](PLAY-FINDINGS.tsv) with grade/owner/review date and never block dev promotions. | 10 Nov | typed | unowned watch notes |
| Ruling co: [sitting-watch-list.md](shared/alpha-status/sitting-watch-list.md) holds only feel, ear, and real-hardware checks ([OPEN-INQUIRIES.md](OPEN-INQUIRIES.md) §3). | 10 Nov | typed | flat deferred list |
| Ruling cp: 4080 live first-timer films (`--self-play-film-live=1`) grade colour/light/effects (cadence moved to release gate by `dz`). | 10 Nov | typed | software-renderer look grading |
| Ruling cq: taste picks bring Andrew multiple candidates, a numeric pass bar, in-game PC verification, and one comparison page. | 10 Nov | typed | ad-hoc taste checks |
| Ruling cy: **tiered gate** — scoped wave gate per promotion, full release gate once per sprint/sitting, and difficulty calibration last after polish ([ORCHESTRATOR.md](../../ORCHESTRATOR.md)). | 11 Nov | dictated | full gate every promotion |
| Ruling db: size simulations/bot runs to the shortest statistically valid sample (e.g., 24 seeds) and never stall active engineering on wall-clock UAT. | 11 Nov | typed | multi-hour blocking sims |
| Ruling dg: `scripts/challenge/run.mjs --early-stop` may stop non-baseline columns once remaining seeds cannot flip pass/fail, reporting seeds run. | 11 Nov | card | mandatory full seeds on dead columns |
| Ruling di: **2010 club DJ score (`set_director.gd`, `--set-director=on`)** — Arlo (decks) & June (alto) adapt bar-by-bar to room state while melody leads. | 12 Nov | chat | static loop playback |
| Ruling dq: project thread/coordinator interim model split (**superseded by `ej` and `el`**). | 13 Nov | typed | `bp` thread model |
| Ruling dr: `--models=tripo` loads per-model accepted assets (`model_variants.gd`), while `--models=tripo-all` previews all candidates for taste review. | 14 Nov | coordinator | all-or-nothing Tripo flag |
| Ruling eb: **Mac Studio (`M5 Max`) is the Coordinator and Gate machine**, running gates, bands, and Mac-baselined checks while shipping the Linux build ([DEVICES.md](DEVICES.md)). | 16 Nov | typed | `ds` PC Gate machine |
| Ruling ec: Codex GPT-6.2 Astra threads may execute World 1 promise cards `W1-131`–`W1-144` ([docs/promises/README.md](../../docs/promises/README.md)); Gate owns integration and canonical state docs. | 17 Nov | typed | total Codex retirement |
| Ruling ee: player-facing promise subtasks include a GPT-6.2 Sol visual/gameplay QA verdict from off-screen stills (`display-run.mjs --offscreen`) as non-admitting evidence. | 18 Nov | typed | |
| Ruling ef: World 1 sitting gates on the **35 active `gate` rows** in `scripts/world1-bands.rows.json`; unfinished `W1-131`–`W1-144` rows stay at `report`. | 20 Nov | session pick | open promise-gate scope |
| Ruling eg: land Isaac-style build diversity, authored drop-pool wiring (`W45-B1`), ability-mutating items, kit-swap relics, and evolutions (`ABILITY-MUTATIONS.md`, `W45-B2`) ahead of the sitting cut. | 20 Nov | typed | pre-mutation sitting cut |
| Ruling eh: **heft-scaled destructible props (`W45-C`, `HEFT-DESTRUCTIBLES.md`, `Destructibles.tla`)** scale across heft classes `1–5` (slam/explosive `+1` tier) for combat, shortcuts, and capped loot; heightfield/bridge/footing terrain stays indestructible (`Q-P22`). | 21 Nov | typed | open `Q-P22` prop scope |
| Ruling ei: **World 1 Demo Catalysts (`W46-C1`–`C5`, `WORLD1-DEMO-CATALYST.md`)** — 2010 gig-poster pop, playable Flow/districts/concave Flume basin/Brindle horizon, slapstick workers + Brindle duel + Moss's Last Call, purple Foreman's Kindness + billboards + babble call-ins + living Camp, and `dam_night_shift`/`overtime`/`crew_short` Shift Variants, all upholding Souls-like `ruling cu` mastery. | 21 Nov | dictated | post-sitting deferral of Kindness/babble/Night Shift |
| Ruling ej: **workers by kind of work (`AGENTS.md` Rule 11)** — Claude Fable 5.2 leads planning/design, Claude Opus 5.5 owns 3D/geometry/lighting/stills, and **Gemini 4 Neon** owns game code, tests, formal models, gates, and **every independent admitting review**, all at `high` effort (never above `high`); repo-wide rules live in `AGENTS.md` (private memory cleared). | 21 Nov | typed | `bp`/`dq` pins & Claude-only admitting review |
| Ruling ek: **Wave 46 skill-cadence & Four-Hand UI expansion** — 6 skill-based pilot weapon drivers (`weapon_driver.gd`, `WeaponCadence.tla`, empty start `Scrap Rocket Rack`, `DamageFamilies.WEAK = 1.25`), watertight `<=6,500`-tri 3-sided pilot cages, bottom-right `BuffLedger` Nixie rail (`>=3 s` timers, copper/bone), Four-Hand `ScrapFrame` UI (`Palette.KINDNESS` `#D936B0` on Kindness only, `PAID` Tally-only), and no-minimap World 1 wayfinding (mint `#8BF0D3` strictly `"act here"`). | 22 Nov | typed | hold-auto starter guns |
| Ruling el: local Mac Studio Coordinator & Gate session may run on Gemini 4 Neon `high` while preserving Rule 4 fresh-Neon independent reviews and Rule 11 worker routing. | 23 Nov | typed | Fable-only Gate host |
| Ruling em: temporary 22 Nov Neon-quota stand-in allowing Claude Opus 5.5 `high` to write/review with explicit receipt notes until Neon resumed. | 22 Nov | typed | strict Neon-only block during outage |
| Ruling en: **cutaway-first heroic weapon proportions** — solid cutaway ball (`ruling dm`) is the single hero look for all 6 pilots; weapon reach cap raised to `1.65–1.75 m` (above `Y -0.55 m`, sphere collider unchanged) with bold graphic-novel silhouettes across all 3D domains, verified in Godot cutaway stills against Gemini refsheets. | 23 Nov | typed | `ek` `1.35 m` weapon reach cap |
| Ruling eo: **fast dev-wave promotion** — non-sitting dev promotions require focused tests, `sketch:fast -- --shuffle`, `sketch:lint`, `check:docs`, `known-failing --promotion`, `node-tests --shuffle`, and fresh Neon `high` `PASS` review, deferring multi-hour Sitting Gate sweeps/films to sitting/milestone cuts. | 25 Nov | chat | per-wave full Sitting Gate |
| Ruling ep: **unified pre-alpha baseline flat on `main`** — flattens Waves 47–50 + audited W44 wins + `.agents/` workflows onto `main`, **unparking Worlds 1–3 (`game.gd`) and activating Patch behind `HIDDEN_PILOTS`/`HIDDEN_SHELLS`**, retiring `stage/alpha-w<N>` wave stacking and legacy plugins, and enforcing repo-wide `/no-comments` ([CONTRIBUTING.md](../../CONTRIBUTING.md)). | 25 Nov | `/grill-me` | `ds` stage stacking & `at` parked Worlds 2–3 |
| Ruling eq: **26 Nov 2026 Full-Alpha milestone on `main` (`ba4b8bef`)** — closes Borderlands graphic-novel HUD/ink outlines across Worlds 1–3, BoI risk/reward items/swaps, Molten Slag & Steam chains, `120 ms` input buffers + slam cancels, Lyria 3.5 -> `htdemucs` 3-stem World 2/3 tracks, World 2/3 posture calibration (`posture_bands_mind_test` graduated), 11/11 TLA+ proofs, Mac/Linux `run_tier_test` pins, and packed Linux `Scrapkeep.AppImage` + 4-action launcher. | 26 Nov | Gate close | pre-alpha `mind`/`run_tier` ledger rows |
| Ruling er: **1 Dec 2026 Release Certification & ADR ratification (`PD-01`–`PD-06` + Sitting Defaults)** — Andrew approved all recommended Option-1 defaults in [RELEASE-CERTIFICATION-DOSSIER.md](../../docs/architecture/RELEASE-CERTIFICATION-DOSSIER.md) §5: isolate `/` and `/orchard.html` behind Rule `N4` until Phase 2 retirement (`PD-01`); renumber park ADR to [TADR-013](../../adr/TADR-013-park-terrain-and-warden-kinds.md) (`Accepted`, `PD-02`); amend [TADR-007](../../adr/TADR-007-sketch-promotion-and-playtest-traceability.md) to recognize `sketches/core-loop` as the canonical Godot codebase (`PD-03`); amend [TADR-003](../../adr/TADR-003-content-pipeline.md), [TADR-008](../../adr/TADR-008-ability-contract.md), and [TADR-009](../../adr/TADR-009-element-material-interactions.md) to ratify immutable GDScript `const` tables + schema-validated JSON (`PD-04`); amend [TADR-004](../../adr/TADR-004-persistence.md) for earned `Spare Frame` + multi-file atomic `SafeStore` (`PD-05`); delete dead `flume_piers.gd`/`grapple_footing.gd` and move `dress_warning.gd` into `tests/support/` (`PD-06`); keep the two-sitting cadence (`World 1` -> `Full-Alpha`) and serial merge-queue order (`reduce_architectural_entropy` -> `w52/*` code seams -> `visual-craft` -> `visual-upgrade` -> `asset-craft`, retiring `aifirstify_repo_gemini_workflows`); ratify `OI-01` (scrap-paid levers + slow-ball risk only), `OI-02` (`WorldLook.consumed_material(CONSUMED)` magenta restricted to Foreman's Kindness), `OI-03` (suggested takes default, `--set-director=on` held behind flag for sitting ear check), `OI-04` (`--ball-look=cutaway` default, `--models=tripo` opt-in for PC sign-off), `OI-05` (macOS `.app` held), `A1` (`72°` resting FOV + `+7°` dash kick trial at sitting, current arm & centered roll), and `UF-03` (`--telegraph=clear` default, `tape` opt-in). | 1 Dec | typed | `PD-01`–`PD-06` & sitting-default escalation sheet |
| Ruling es: **2 Dec 2026 Full-Alpha Consolidated Push & Telemetry Defaults** — under Andrew's blanket technical and creative delegation, skip separate World 1 human playtesting and consolidate acceptance into one **Full-Alpha sitting** across Worlds 1–3 (`Spillway`, `Dig`, `Highdraft`) after qualifying and installing `Scrapkeep.AppImage` on `ahana`; adopt `origin/main` `83b25f467` striped `--telegraph=tape` default (`UF-03` closed) while preserving `reduce_architectural_entropy` modular code boundaries (`L12`–`L15`) and `TLA+` pins. | 2 Dec | typed | `cs`/`er` separate World 1 sitting gate & `UF-03` `clear` default |

## Older rulings still in force

Standing Sep–17 Oct decisions verified against `BIBLE.md`, owner interviews, and `PARK.md`:

| Ruling | Source |
| --- | --- |
| Three worlds in sequence from World 1 (`30–45 min` full run); unlocks only carry across runs; `Continue` after quit stays free; normal tuned toward first win in 3–5 attempts. | 2–22 Oct |
| **Enemy HP never scales with run tier (`ruling al`):** `director.hp_scale()` reads stage threat only; `RunTier` scales pace, attack, and top-rung regen dials; world damage dial caps at `1.3x` (Wardens excluded). | Oct / `al` |
| Falls below a map's net deck respawn on the deck (never instant death); **events and weather never stun, slow, drag, or alter ball handling**; damage taken never shakes the camera. | Oct, `PARK.md`, `DESIGN-V3` |
| **Movement belongs to the pilot:** shared parts alter verb behaviour rather than base roll speed/distance; abilities fire on the move with crisp visual+audio weight; every mechanic telegraphs cause before action and effect on impact. | Sep–Oct |
| Kickers trigger from ramp faces only; shortcuts and skill-test pockets stay off the critical path; enemy homes are breakable side goals; activities signpost from drop-in; Tally turns in ledger leaves at Moss's shop. | Oct |
| Harpoon spam stays legal (combo counter, miss cost, skill-shot window); deflectors and counter-ram enemies start in World 2 (none in World 1); park Wardens shatter via set-piece/sheet interactions. | Oct |
| One global warning colour grammar across all worlds; ancient light is uranium-glass green (`#9dff3c`); Southwest sandstone/keyframe look (`80–90%` of concept boards, `60 fps` lower preset on RTX 3060); CC0/CC-BY base meshes allowed with recorded licence (ripped assets banned). | Sep–Oct |
| Hot-wired parts carry real downsides; synergies chain visibly; `>=2` kit-tree play identities per pilot; 4-tier treasure ceremony; skippable story/intro cards; music continues across pause and Camp bay; rough HUD frames never obscure crisp data; Main Menu leads with Play, Camp, Settings, Help, Achievements; `"level-ups"` mean heft class-ups (no XP curve). | Sep–17 Oct |

## Replaced rulings (kept so nobody revives them)

| Old ruling | Replaced by | When |
| --- | --- | --- |
| Separate human World 1 sitting gate (`rulings cs, er`) and `--telegraph=clear` default (`er` `UF-03`) | `Ruling es`: single consolidated **Full-Alpha sitting** across Worlds 1–3 (`Scrapkeep.AppImage`) plus `--telegraph=tape` default (`83b25f467`) | 2 Dec |
| Per-wave `stage/alpha-w<N>` branch stacking, wave board issues, and `ruling at` parking Worlds 2–3 | `Ruling ep` & `eq`: flat `main` development with Worlds 1–3 unparked and Patch active behind hidden trail | 25–26 Nov |
| Per-wave multi-hour Sitting Gate sweeps/films between dev waves | `Ruling eo`: fast dev-wave promotion; full Sitting Gate reserved for human sittings & milestones | 25 Nov |
| `1.35 m` (`1.48 m` Cannon) weapon reach cap & lattice-only Blender verification (`ek`) | `Ruling en`: `1.65–1.75 m` heroic cutaway proportions verified in Godot cutaway stills | 23 Nov |
| Version-named tier pins (`bp`, `dq`), Claude-only Gate host, and Claude admitting reviews (`ec`) | `Rulings ej, el`: Fable 5.2 planning, Opus 5.5 3D, Gemini 4 Neon `high` code/tests/gates & admitting reviews on Mac Studio (`eb`) | 16–23 Nov |
| `claude.ai` project threads & Remote Control PC coordinator (`cs`, `dh`, `ds` PC host) | `Rulings ds, eb`: single local Coordinator/Gate session on Mac Studio (`M5 Max`) | 15–16 Nov |
| Per-wave whole-run PC film blocking wave close (`cp` cadence) | `Ruling dz`: clustered whole-run UAT film at release gate; per-PR stills retained | 16 Nov |
| Weekly/bot test omissions (`ca`), verdict-deciding retries, whole-test `red` rows, and solo-only close commits | `Rulings dv, dw, dx, dy`: commit-bound gate verdicts, pinned check labels, incremental fix-commit carry | 15 Nov |
| Full promotion gate on every wave & mid-sprint difficulty tuning | `Ruling cy`: scoped wave gate per promotion, full gate at sprint release, difficulty tuned last | 11 Nov |
| `w1` Novice `<=40%/42%` ceiling (`ab`, `bk`), static `6 hp/s` base regen, and wide-kite silt boils | `Ruling cu`: Novice target `<=20%` (Dam) / `<=15%` (Flume), cruise-only regen, stall-only boils | 10 Nov |
| Dam `sheet_dir` `[0,0,-1]` axis lock & `bb` `>=58%` Learner `a5` waiver / bot sheet-foot return | `Ruling cm` & 9 Nov re-read: first-pulse ball heading kept; `w1` Learner `a5` restored to `>=60%` (`83%` measured) | 9 Nov |
| Unowned prose red/play-finding lists, nested sub-agent writers (`ORCHESTRATOR` Sep), and windowed default | `Rulings bq, by, cb, cn`: `KNOWN-FAILING.tsv`, `PLAY-FINDINGS.tsv`, one writer per unit, fullscreen+VRR default | 9–10 Nov |
| World 3 ordinary pearl drops (`23 Oct`) & `aq`/`bc` HARD rung 5 `79%/65%` estimates | `Rulings bn, be`: cobalt top ordinary rung everywhere for alpha; HARD rung 5 `56%` (`48` seeds) | 31 Oct – 8 Nov |
| `Ruling ae` `40×40` / `HeightMapShape3D` collider cuts (`#505`), `reward_ratio >= 1.5` (`SR15`), and `RunTier` `1.6x` enemy HP (`HEALTH_DIAL_CAP`) | `80 m` Jolt mesh tiles (`#503`/`#609`), `ruling ac` informational `reward_ratio`, and `ruling al` zero run-tier HP scaling | 26–27 Oct |
| Free per-world retry (`BIBLE.md:5`), `1.4x` collider growth, `60–85 s` hive stagger, post-alpha rogues, multi-bot alpha crew (`TADR-011`), 5 external playtesters, and flat `129 BPM` boss phases | Earned `Spare Frame` save, fixed `1.0` collider, `~50 s` hive stagger, 3 alpha rogues, single `SPIL-9`, Andrew's 11-area sitting, and `+10/+20 BPM` boss phase covers | 16–23 Oct |
| Overkill scrap payout (`18 Oct`, sped small pilots more than grown ones and broke hive `2x` rule) | Big scaled damage numbers (`+6 pt`/doubling past 40, cap 60) as the overpowered payoff | 18 Oct |

## Open (waiting on a call)

All open product inquiries, promise-card calls (`A1`–`A13`, `D1`–`D6`, `G1`–`G2`), active overturnable coordinator/Gate assumptions, and Andrew's World 1 & Full-Alpha sitting feel checks are centralized in **[OPEN-INQUIRIES.md](OPEN-INQUIRIES.md)**. Architectural, ADR, and tracked-file deletion escalations (`PD-01`–`PD-07`) live in **[PENDING-DECISIONS.md](../../docs/architecture/PENDING-DECISIONS.md)**.
