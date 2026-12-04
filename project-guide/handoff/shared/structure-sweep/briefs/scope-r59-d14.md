# Scope of unit D14, round 59

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** D14: design-page pointers and claims left outside D13 (LEAD-363), pages only, 6 Markdown files

**Why.** I checked all five LEAD-363 claims against 9971417d3, and every one holds.

1. **Journey page band.** `park/journeys/world-1-spillway-works.md` gives the Spillway skipper band as 50 to 90 s on lines 20 and 338. The code holds 45 to 90 s: `const SPILLWAY_SKIPPER_S := Vector2(45.0, 90.0)` at `tests/alpha_posture_bands_test.gd:10`. Both lines also cite `1-park_dam.md:265`, which is now a table row (`peak_speed_mps`). The live statement is the "Warden band timing" paragraph of 1-park_dam.md.
2. **ROSTER-LOOK.md dated headers.** The page still asks for dated headers or dated re-pins on five lines: 357, 432, 455, 459 and 560. CONTRIBUTING "Editing conventions" now forbids such comments, and D13 dropped the same wording on the pilot and park pages. Line 357 also cites two stale lines:
   - `tools/blender/common.py:61`: `PAINT_SET` is now at line 49.
   - `hero_assets_test.gd:172, :205`: the paint check is now the `paint_set` list near line 215, checked by `_check_lattice`.
3. **mind.md band claim.** Line 159 says "every pilot's Warden fight" sits inside 24.5 to 128 s. `alpha_posture_bands_w23_test.gd` `_bands()` checks `_median(_fights(...))`, one median per stage over the six `PILOTS`.
4. **Missing Mac pin.** reactor.md:119 and mind.md:159 say live medians stay within 10 percent of `EXPECT_SMALL_S` and `EXPECT_GROWN_S` in `tests/posture_bands_test.gd`. That test picks the small pin with `PlatformPin.pick(EXPECT_SMALL_S, EXPECT_SMALL_S_MAC)`, lines 116, 117 and 160. `EXPECT_GROWN_S` has no Mac pin.
5. **Hood-grant line numbers.**
   - `tools/blender/outfits/README.md:49` and `COSMETICS-ART-BRIEFS.md:203` cite `tests/rivet_set_piece_test.gd:849-850`. At the tip, line 849 is in the `foundry_cutter` setup. At the brief's own commit b96c2fa the check there was "the items wait for their art", which is gone.
   - The grant checks now sit around lines 1087 to 1103: "every granted item is pending or has a registered, shipping asset" and "Calibrated is live".
   - The cites in the same sentences are also off: `tally_set_piece_test.gd:645` (now 646 to 649), `tarn_set_piece_test.gd:249`, `sable_kit_test.gd:318` (the check is now "Felt Rig is live" at line 325) and `kest_kit_test.gd:355` (now line 362).
   - `PENDING_ART` is `[]` at `src/core/cosmetics.gd:11`, not line 27.

None of the six pages is in `scripts/ci/dated-records.json`, which has 22 frozen pages and 4 logs. D13 already edited ROSTER-LOOK, reactor.md and mind.md. The README's port-notes section has a "Shipped status" banner but is not frozen.

COSMETICS-ART-BRIEFS.md calls itself a "wave 19 brief, written 2026-10-16 from `main` at b96c2fa". It is point-in-time but not listed as dated. I keep its survey statements (lines 9, 11 and 213, which cite `cosmetics.gd:27`) as written and change only port note 1.

The citation guard `tests/unit/code_citations_case.gd` lists only the park stage pages and park JSON files in `CITING`, so no test reads these six pages. Only test comments name them. No Godot run is needed.

**Files it would change.**
- sketches/core-loop/design-v3/park/journeys/world-1-spillway-works.md
- sketches/core-loop/design-v3/ROSTER-LOOK.md
- sketches/core-loop/design-v3/wardens/reactor.md
- sketches/core-loop/design-v3/wardens/mind.md
- sketches/core-loop/tools/blender/outfits/README.md
- sketches/core-loop/design-v3/COSMETICS-ART-BRIEFS.md

**Searches it ran.**
- git grep -n -P '50 to 90|50–90|50-90|45 to 90' 9971417d3 -- '*.md': the journey page has 2 hits (lines 20 and 338, both '50 to 90'). reactor.md:119 and 128 and 1-park_dam.md:381 say 45 to 90. DECISIONS.md:274-275 and DESIGN-NOTES.md:410 and 413 are rulings and a log, so they are left. The research comps pages are other games' figures.
- git grep -n -P 'SPILLWAY_SKIPPER_S|REACH_SKIPPER_S|REACH_COMPLETIONIST_FACTOR|WARDEN_BAND_S|EXPECT_SMALL_S|EXPECT_GROWN_S' 9971417d3 -- 'sketches/core-loop/tests/*.gd': SPILLWAY_SKIPPER_S is Vector2(45.0, 90.0) at alpha_posture_bands_test.gd:10. WARDEN_BAND_S is at alpha_posture_bands_w23_test.gd:12. posture_bands_reactor_test and posture_bands_flume_test have _MAC pins; posture_bands_mind_test has none. Grep of posture_bands_test.gd: EXPECT_SMALL_S 63.3 at line 116, EXPECT_SMALL_S_MAC 62.0 at 117, EXPECT_GROWN_S 25.6 at 118 with no Mac pin, PlatformPin.pick at 160.
- git grep -n -P 'EXPECT_SMALL_S|EXPECT_GROWN_S|_MAC\b|inside the band|every pilot|dated' 9971417d3 -- sketches/core-loop/design-v3/wardens/{mind,reactor,swarm}.md: the pins are named only at reactor.md:119 and mind.md:159, and no page names _MAC. 'every pilot's Warden fight' appears once (mind.md:159). swarm.md does not name the pins.
- git grep -c -P -i 'dated[ `-](header|re-pin|comment)'` 9971417d3 -- 'sketches/core-loop/design-v3/*.md': 39 hits on 19 pages. ROSTER-LOOK has 5 and COSMETICS-ART-BRIEFS 1; CUSTOMIZE 6, tally 5, rivet 3, cannon 3, SKILL-BAR 3 (a dated spec, see U3), kest 2, W13-INTEGRATION-3 2, and 1 each on PARK, PILOT-CLIPS, park stages 1, 2, 4, 5 and 6, sable, tarn and W13-INTEGRATION-2. Only ROSTER-LOOK is in the lead.
- git grep -n -P 'rivet_set_piece' 9971417d3 -- '*.md' '*.tsv': the hood-grant cites are COSMETICS-ART-BRIEFS.md:203 and tools/blender/outfits/README.md:49. The other hits are decisions.tsv (a log), the structure-sweep combat.md and tools-tests.md (frozen), pool.tsv and pilots/rivet.md:347 (no line cite).
- git -C <repo> show 9971417d3:sketches/core-loop/tests/rivet_set_piece_test.gd | grep -n -P 'hood|PENDING_ART|is live|unaccounted': the grants dict is at line 1087, the check 'every granted item is pending or has a registered, shipping asset' at 1099 and 'Calibrated is live' at 1103. At b96c2fa, line 850 was 'the items wait for their art'.
- git show of tally_set_piece_test.gd, tarn_set_piece_test.gd, sable_kit_test.gd and kest_kit_test.gd at the tip: tally 649 and tarn 252 'the shell is live'; tally 648 and tarn 251 'every granted look is pending or ships, and none has a price'; sable 325 'Felt Rig is live'; kest 362 'delivered Roost Frame is live'. src/core/cosmetics.gd:11 is 'const PENDING_ART := []'.
- git grep -n -P '(rivet|tally|tarn)_set_piece_test\.gd:\d|(sable|kest)_kit_test\.gd:(318|355)|cosmetics\.gd:27' 9971417d3 -- COSMETICS-ART-BRIEFS.md tools/blender/outfits/README.md: 7 lines (brief lines 9, 11, 201, 202, 203, 204 and 213; README line 49).
- git grep -n -P 'common\.py:61|hero_assets_test\.gd:172' 9971417d3 -- ROSTER-LOOK.md: 1 line (357). PAINT_SET is now at common.py:49, and hero_assets_test.gd:215 holds the paint_set list with the enamels.
- git show 9971417d3:sketches/core-loop/tests/unit/code_citations_case.gd: CITING holds the six park stage pages and seven park JSON files, so none of D14's pages is guarded.
- git grep -n -P 'ROSTER-LOOK\.md|COSMETICS-ART-BRIEFS|world-1-spillway-works|wardens/(reactor|mind)\.md|outfits/README' 9971417d3 -- sketches/core-loop/tests sketches/core-loop/tools/*.gd scripts tests: 16 hits, all in comments that cite section numbers or old line numbers. D14 changes no section number.

**Parts.**
- **Journey page: Spillway band follows the code.** In park/journeys/world-1-spillway-works.md, line 20 (act 4 row, Time cell): replace 'Skipper band 50 to 90 s (`1-park_dam.md:265`)' with 'Skipper band 45 to 90 s (`SPILLWAY_SKIPPER_S` in `tests/alpha_posture_bands_test.gd`)'. Line 338 (beat D6): replace '- **Seconds:** the stage's skipper band is 50 to 90 s at the break, re-measured at KF2 (`1-park_dam.md:265`).' with '- **Seconds:** the stage's skipper band is 45 to 90 s at the break, re-measured at KF2 (`SPILLWAY_SKIPPER_S` in `tests/alpha_posture_bands_test.gd`).' Change no other line: the page's other 265 file:line cites are out of scope (see leave).
- **ROSTER-LOOK.md: drop dated-header wording, name the paint check.** Line 357: replace '(`common.PAINT_SET`, `tools/blender/common.py:61`), and `hero_assets_test.gd:172, :205` fails any other paint vertex colour. HOBERMAN-BASE re-pins the test to add the two enamels, with a dated header, and samples' with '(`common.PAINT_SET` in `tools/blender/common.py`), and the paint check in `tests/hero_assets_test.gd` fails any other paint vertex colour. HOBERMAN-BASE re-pins the test to add the two enamels and samples'. Line 432: replace '- The unit's named tests, red then green. Re-pins carry dated headers.' with '- The unit's named tests, red then green.' Line 455: 'is green after the dated re-pin.' becomes 'is green after the re-pin.' Line 459: 'and a dated re-pin of `tests/world_one_shell_sable_test.gd`' becomes 'and a re-pin of `tests/world_one_shell_sable_test.gd`'. Line 560: 'extend the paint set, with a dated re-pin.' becomes 'extend the paint set, with a re-pin.'
- **reactor.md and mind.md: name the Mac small pin.** reactor.md:119: replace 'and live medians stay within 10 percent of `EXPECT_SMALL_S` and `EXPECT_GROWN_S` in `tests/posture_bands_test.gd`.' with 'and live medians stay within 10 percent of the small pin (`EXPECT_SMALL_S` on Linux, `EXPECT_SMALL_S_MAC` on the Mac) and of `EXPECT_GROWN_S` in `tests/posture_bands_test.gd`.' In mind.md:159, replace 'live medians stay within 10 percent of `EXPECT_SMALL_S` and `EXPECT_GROWN_S` in `tests/posture_bands_test.gd`.' with 'live medians stay within 10 percent of the small pin (`EXPECT_SMALL_S` on Linux, `EXPECT_SMALL_S_MAC` on the Mac) and of `EXPECT_GROWN_S` in `tests/posture_bands_test.gd`.'
- **mind.md: the world 3 band checks each stage's median.** mind.md:159: replace 'every pilot's Warden fight inside 0.7 times 35 s to 1.6 times 80 s, so 24.5 to 128 s' with 'each stage's median skipper Warden fight over the six pilots inside 0.7 times 35 s to 1.6 times 80 s, so 24.5 to 128 s'. Leave the table row 'world 3 pilots ... 24.5 to 128 s' at line 168.
- **outfits README step 3: name the checks.** tools/blender/outfits/README.md:49: replace 'from `PENDING_ART` (`src/core/cosmetics.gd:27`) as each row lands. Then re-pin the tests the briefs' port notes name: `tests/rivet_set_piece_test.gd:849-850` (the hood is live), `tests/tally_set_piece_test.gd:645` and `tests/tarn_set_piece_test.gd:249` (the outfit is live), and run' with 'from `PENDING_ART` in `src/core/cosmetics.gd` as each row lands. Then re-pin the tests the briefs' port notes name: `tests/rivet_set_piece_test.gd` (the hood is live: its check "every granted item is pending or has a registered, shipping asset"), `tests/tally_set_piece_test.gd` and `tests/tarn_set_piece_test.gd` (the outfit is live: each one's check "every granted look is pending or ships, and none has a price"), and run'. Keep the Shipped status banner.
- **COSMETICS-ART-BRIEFS port note 1: name the checks, drop dated headers.** Line 201: replace '`src/core/cosmetics.gd:27`: remove' with '`src/core/cosmetics.gd`: remove', and 'Re-pin, with dated headers:' with 'Re-pin:'. Line 202: replace '`tests/sable_kit_test.gd:318` becomes "Felt Rig is live": not pending, and the GLB exists (copy `kest_kit_test.gd:355`).' with '`tests/sable_kit_test.gd`: "Felt Rig is live": not pending, and the GLB exists (copy the check "delivered Roost Frame is live" in `kest_kit_test.gd`).' Line 203: replace '`tests/rivet_set_piece_test.gd:849-850`: only the trail and hood wait; the shell is live.' with '`tests/rivet_set_piece_test.gd`: only the trail and hood wait; the shell is live (its checks "every granted item is pending or has a registered, shipping asset" and "Calibrated is live").' Line 204: replace '`tests/tally_set_piece_test.gd:645`, `tests/tarn_set_piece_test.gd:249`: check pending' with '`tests/tally_set_piece_test.gd`, `tests/tarn_set_piece_test.gd`: check pending', and add ' (each test's checks "every granted look is pending or ships, and none has a price" and "the shell is live")' before the final period. Lines 9, 11 and 213 stay as they are: they record what the brief read at b96c2fa.

**Left, with reasons.**
- The other dated-header wording on design pages: 33 hits on 17 pages outside D14's two (CUSTOMIZE 6, tally 5, rivet 3, cannon 3, SKILL-BAR 3, kest 2, W13-INTEGRATION-3 2, and 1 each on PARK, PILOT-CLIPS, park stages 1, 2, 4, 5 and 6, sable, tarn and W13-INTEGRATION-2). SKILL-BAR.md is a dated spec that U3 had to put back. CUSTOMIZE.md says it was 'written 2026-10-10 on cand/alpha-w13'. 4-park_sinkhole.md:436 is headed 'Historical'. Some of D13's pilot pages also keep hits on lines D13 did not change. LEAD-363 names only ROSTER-LOOK, so I propose a new lead: decide page by page whether to drop the wording or list the page as dated.
- The journey page's other 265 file:line cites (267 at the tip). Most point at the 2026-10-10 stage pages; for example `1-park_dam.md:234`, cited for the music pivot, is now the '## 8. contraption_rows' heading. A pointer slice would need its own unit, or a call to list the page as a dated record. New lead.
- tools/posture_sweep.md:122 says the Reach skipper median band is '30 to 80 s' in `tests/posture_bands_test.gd`. The code holds REACH_SKIPPER_S 35 to 80 in `tests/alpha_posture_bands_test.gd`. The page records sweeps and may be point-in-time; LEAD-363 does not name it. New lead.
- The tables in reactor.md and mind.md say 'small median at least 2 times grown', while `GROWTH` in posture_bands_test.gd is 1.85. Those tables are the KF2 and KF4 per-kind bands, which the kind tests hold. D13 already pointed reactor's twice-grown claim at posture_bands_reactor_test. Not in the lead.
- COSMETICS-ART-BRIEFS.md lines 9, 11 and 213 and its other line cites (35 at the tip): they are its survey of b96c2fa, and the header names that commit. Listing the whole page in dated-records.json instead is the Gate's call, as D8's call on ATTACK-READS was, and is not a pages-only change.
- A citation guard for these pages: adding them to `CITING` in tests/unit/code_citations_case.gd would fail on the journey page's 267 line cites and the warden pages' cites (32 and 54). That is not small.

**Done looks like.** The diff touches exactly the six listed Markdown files and nothing in scripts/ci/dated-records.json. A word diff shows only the tokens named in the parts. These done searches, run from the writer's checkout at HEAD, give the stated output:

1. `git grep -n -P '50 to 90' HEAD -- sketches/core-loop/design-v3/park/journeys/` prints nothing (2 lines at 9971417d3).
2. `git grep -c -P 'SPILLWAY_SKIPPER_S' HEAD -- sketches/core-loop/design-v3/park/journeys/world-1-spillway-works.md` prints 2.
3. `git grep -n -P -i 'dated[ -](header|re-pin)' HEAD -- sketches/core-loop/design-v3/ROSTER-LOOK.md sketches/core-loop/design-v3/COSMETICS-ART-BRIEFS.md` prints nothing (6 lines at 9971417d3).
4. `git grep -c -P 'EXPECT_SMALL_S_MAC' HEAD -- sketches/core-loop/design-v3/wardens/` prints reactor.md:1 and mind.md:1 (0 lines at 9971417d3).
5. `git grep -n -P "every pilot's Warden fight" HEAD -- sketches/core-loop/design-v3/wardens/` prints nothing (1 line at 9971417d3).
6. `git grep -n -P '(rivet|tally|tarn)_set_piece_test\.gd:\d|(sable|kest)_kit_test\.gd:(318|355)' HEAD -- sketches/core-loop/design-v3/COSMETICS-ART-BRIEFS.md sketches/core-loop/tools/blender/outfits/README.md` prints nothing (4 lines at 9971417d3).
7. `git grep -c -P 'cosmetics\.gd:27' HEAD -- sketches/core-loop/design-v3/COSMETICS-ART-BRIEFS.md sketches/core-loop/tools/blender/outfits/README.md` prints only COSMETICS-ART-BRIEFS.md:3, for lines 9, 11 and 213.
8. `git grep -n -P 'common\.py:61|hero_assets_test\.gd:172' HEAD -- sketches/core-loop/design-v3/ROSTER-LOOK.md` prints nothing.

`node scripts/dated-records.mjs --base origin/entropy/gate` exits 0.

**Focused tests.**
- No Godot test reads these pages: code_citations_case's CITING covers only the park stage pages and park JSON, and the other references are test comments. So no focused Godot test applies.
- npm run check:docs
- npm run check:project
- node scripts/dated-records.mjs --base origin/entropy/gate
- One plain call of npm run sketch:fast -- --base origin/entropy/gate (writer rule; it should pick no Godot test and run the lint and docs check)
- npm run sketch:lint

**Risks.**
- A reviewer may say COSMETICS-ART-BRIEFS.md is a point-in-time brief and should not be edited at all. Its header names b96c2fa, and its cite at 203 was one line off there, not wrong. The plan keeps its survey lines and changes only port note 1, which LEAD-363 names. If the Gate prefers to list the page in dated-records.json, part 6 is dropped and the README fix stands alone.
- The check labels quoted on the pages are test strings, and the T-letter comment strips do not touch them. A later unit that renames a check label would leave the page stale, as line numbers do now, but labels move far less often.
- No player-facing, test or code change, so there is no behaviour risk. The only check that could fail is check:docs, if it disliked new quoted text; it has no such rule today.

**Not settled.**
- Overlap with the other candidates: none at the file level. T31 (tests/c*.gd), T32 (tests/p*.gd, including posture_bands_test.gd, posture_bands_mind_test.gd and posture_bands_reactor_test.gd), C25 (L26 forwarding copies), C26 (rule B6 in src/presentation/w50_asset_hooks.gd and Consumables), G51 (lint fixture), T33 (check labels with ']'), C27 (effects pool and spawner) and the in-flight T29 (tests/b*.gd) and T25 touch no page in D14. T32 strips only comments from the posture band tests, and D14 cites their constants, which T32 keeps. D14 can land in any order.
- T33 (check labels that hold a closing bracket): D14 quotes five check labels; none holds a ']'. If T33 rewrites any of these labels, the pages would need to follow. From the brief alone I could not tell whether T33 renames labels.
- Whether COSMETICS-ART-BRIEFS.md and the journey page should be listed as dated records instead of edited is a Gate call, as D8's call on ATTACK-READS was. I could not settle it by reading.
- I did not run check:docs or check:project on a scratch copy; I settled the plan by reading. The writer runs them.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Done search 7 is wrong. At 9971417d3, `git grep -n -P 'cosmetics\.gd:27'` on the two files hits brief lines 9, 201 and 213 and README line 49. It does not hit line 11, which holds `tests/kest_kit_test.gd:355`. Once the plan changes lines 201 and 49, the search prints COSMETICS-ART-BRIEFS.md:2, not :3.
- Done search 6 is wrong. Its pattern `(sable|kest)_kit_test\.gd:(318|355)` also matches brief line 11 (`tests/kest_kit_test.gd:355`), and the plan keeps that line. At the tip the search prints 5 lines, not 4: brief lines 11, 202, 203 and 204, and README line 49. After the plan it still prints line 11, not nothing. Either drop the brief from the search or expect exactly line 11.
- The search note says the cite grep finds '7 lines (brief lines 9, 11, 201, 202, 203, 204 and 213; README line 49)'. That list has 8 entries, and the pattern it names does not match all of them. A minor miscount.
- The quoted check labels do not support the 'is live' claims. In README part 5 and brief line 203, 'the hood is live: its check "every granted item is pending or has a registered, shipping asset"' is not true of that check. `CosmeticArt.unaccounted` passes a pending item too, so the check holds only that each item is pending or ships. The tally and tarn label 'every granted look is pending or ships' is the same, so it does not mean 'the outfit is live'. It reads as live today only because `PENDING_ART` is `[]`. No rivet, tally or tarn check asserts that the hood or outfit is live.
- 'Stale line numbers' in COSMETICS-ART-BRIEFS is not accurate. Every cite in port note 1 was right at the brief's own commit b96c2fa. I checked each: rivet 849-850 is the grants line plus 'the items wait for their art'. Tally 645 and tarn 249 are 'pending art hidden and no price'. Sable 318 is 'Felt Rig stays pending until its art lands', kest 355 is 'delivered Roost Frame is live', and `cosmetics.gd:27` is the `PENDING_ART` list. The page is a correct point-in-time record, not a stale one.
- Likewise, the journey page's '50 to 90 s' was right on its date. Its header says it is the 'Wave 13 journey board ... (2026-10-10)'. SQ2 (723cfab8d, 2026-10-17) moved the floor of `SPILLWAY_SKIPPER_S` to 45 s afterwards. The edit is still worth making, because the header calls the page current ('have since shipped on main') and no dated-records entry lists it. The PR text should say the value changed in SQ2.
- The proposed Mac-pin wording says '`EXPECT_SMALL_S` on Linux'. `PlatformPin.pick` returns the Mac pin only when `OS.get_name() == "macOS"` and `EXPECT_SMALL_S` everywhere else. More exact: '`EXPECT_SMALL_S`, or `EXPECT_SMALL_S_MAC` on the Mac (`PlatformPin.pick`)'.
- mind.md cite lines: `git grep -c` gives 55 lines at the tip, not 54. This does not affect the plan.

**Overlap with the unit in flight.**
- None at the file level. T29 owns tests/b*.gd and T25 owns tests/tree_bot_test.gd, tests/seed_replay_test.gd, scripts/sketch-fast.mjs and scripts/ci/selection-mutation.test.mjs; D14 only runs sketch-fast. T31 owns tests/c*.gd. T32 owns tests/p*.gd, including posture_bands_test.gd, which D14 cites by constant names that T32 keeps; the dated comments at lines 84 to 114 go, but D14 cites none of them. C26 owns w50_asset_hooks.gd and consumables.gd, and none of the six pages names them (0 hits). C25, G51 and C27 own code and lint files. T33 has no overlap either: none of the check labels D14 would quote holds ']'. D14 can land in any order. sable_kit_test.gd:324 keeps a comment 'Re-pinned 2026-10-16 (COSMETICS-ART-BRIEFS port note 1)'. Port note 1 keeps its number, so a later T-strip of tests/s*.gd will not break that link either way.

**The plan the check recommends.** Keep parts 1 to 4 as scoped. They are verified:
- Journey page lines 20 and 338.
- ROSTER-LOOK lines 357, 432, 455, 459 and 560. `common.py` PAINT_SET is at line 49, and hero_assets_test's paint_set list is at line 215, its check 'neutral paint' in `_check_lattice` at 331.
- reactor.md:119 and mind.md:159. PlatformPin is at posture_bands_test.gd:160, and `_bands` at w23 lines 80 to 95 checks one median per stage over six pilots.

Shrink parts 5 and 6 so they leave less text and quote no test labels:

(a) COSMETICS-ART-BRIEFS.md: leave the whole page. Its header calls it a 'wave 19 brief, written 2026-10-16 from main at b96c2fa', and every cite was right at that commit. The dated-records advice in scripts/dated-records.mjs reads 'A dated record keeps the names and paths it was written with. Put the new fact in the page that describes the project today.' Dropping 'with dated headers' from it would also rewrite what the brief asked for back then. Whether to list it in dated-records.json is the Gate's call, as D8's call on ATTACK-READS was; it is not part of D14.

(b) tools/blender/outfits/README.md line 49: drop only the line numbers. `src/core/cosmetics.gd:27` becomes `src/core/cosmetics.gd`, `tests/rivet_set_piece_test.gd:849-850` becomes `tests/rivet_set_piece_test.gd`, `tests/tally_set_piece_test.gd:645` becomes `tests/tally_set_piece_test.gd`, and `tests/tarn_set_piece_test.gd:249` becomes `tests/tarn_set_piece_test.gd`. Keep the '(the hood is live)' and '(the outfit is live)' wording under the existing 'Shipped status' banner, which already says step 3 landed. Do not add quoted labels: no check asserts the hood or outfit is live, and labels would tie the page to strings in the tests.

If the Gate wants LEAD-363's brief half done anyway, do the same line-number-only drop on brief lines 201 to 204 and leave the 'dated headers' wording.

Fix the done searches as follows:
- Search 3: limit it to ROSTER-LOOK.md and expect nothing (5 lines at the tip).
- Search 6: limit it to the README and expect nothing (1 line at the tip).
- Search 7: limit it to the README and expect nothing.

**What the brief must carry.**
- Correct the done-search expectations as follows. If the brief stays in scope: search 6 still prints brief line 11 after the plan, and search 7 prints COSMETICS-ART-BRIEFS.md:2 (lines 9 and 213), not :3. Under the slimmer plan, limit searches 3, 6 and 7 to ROSTER-LOOK.md and the README, and each prints nothing.
- Do not write 'is live' beside the labels 'every granted item is pending or has a registered, shipping asset' or 'every granted look is pending or ships'. Those checks pass a pending item as well. Prefer dropping the line numbers to quoting labels.
- COSMETICS-ART-BRIEFS.md was right at its stated commit b96c2fa (each cite checked with git show b96c2fa). The default is to leave it; any edit there is limited to removing line numbers.
- Mac-pin wording: `PlatformPin.pick` (tests/support/platform_pin.gd) returns the Mac pin on macOS and `EXPECT_SMALL_S` on every other OS. Write it as '`EXPECT_SMALL_S`, or `EXPECT_SMALL_S_MAC` on the Mac', and not 'on Linux'.
- In the PR text, say that the journey page's 50 to 90 s was right on 2026-10-10 and that SQ2 (723cfab8d, 2026-10-17) moved the floor to 45 s.
- None of the six pages is in scripts/ci/dated-records.json (22 frozen pages, 4 logs; checked). Do not edit that file.
- Many files point at these pages: 76 hits across tests, tools, src, scripts and JSON, among them the registry `brief` and `build_spec` fields and the docstrings in tools/blender. All of them name a page or a section, never a line, and D14 renames no section, so none needs to change.
