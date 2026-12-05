# Scope of unit D21, round 66

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** D21: MOTION-SPEC's two stale phrases are fixed and it joins the citation check, and CUSTOMIZE names code instead of line numbers (LEAD-396)

**Why.** Both MOTION-SPEC phrases are confirmed wrong at 4e08355ba. presentation_rows_test.gd:149 names the check 'outline stays the collider', and MOTION-SPEC:205 still says 'shell not collider'. carve_spin() is declared at ball_rules.gd:54 and called at rigid_ball.gd:172, inside _integrate_forces() (line 137), but MOTION-SPEC:50 attaches 'called by _integrate_forces()' to the two tuning constants. MOTION-SPEC is ready for the check today: 0 line tokens, 108 symbol citations, 0 missing names. A Godot 4.7.2 run from source reads a `res://../../docs/...` path directly, so joining needs one CITING line and no code change. CUSTOMIZE has 155 LINE_CITATION tokens on 107 lines, plus 1 json cite and 8 bare `:N` cites in an ASCII diagram, 164 in all. Its decal claim is wrong: `_apply_decal()` in cosmetic_presentation.gd goes to the Pod's DecalPlate, and only falls back to the `paint` surfaces of WeaponRing and the HeftC2-C5 'Pod' gap panels. Three more stale facts sit on cited lines: `RECORD_ONLY` (removed in 527b67cff), 'today 0 to 7' (`MASK_TILES` is 16), and the 'three copies of the ownership rule' (all three now call cosmetic_wear.gd).

**Files it would change.**
- docs/art/reference/MOTION-SPEC.md
- sketches/core-loop/design-v3/CUSTOMIZE.md
- sketches/core-loop/tests/unit/code_citations_case.gd (only if D20 does not run this round; see unsettled)

**Searches it ran.**
- git show ${TIP}:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -P '^LEAD-396\t' -> 1 row, status open, kind D, risk low
- git grep -n -P 'outline stays the collider|shell not collider' ${TIP} -- sketches/core-loop docs project-guide -> MOTION-SPEC.md:205 ('shell not collider', the second row numbered 19; line 204 is also a row 19), presentation_rows_test.gd:149 ('outline stays the collider'), plus the pool/units/STRUCTURE-SWEEP records
- git grep -n -P 'func carve_spin|carve_spin\(|func _integrate_forces' ${TIP} -- sketches/core-loop/src -> ball_rules.gd:54 (static func carve_spin), rigid_ball.gd:137 (func _integrate_forces), rigid_ball.gd:172 (Rules.carve_spin call). An awk check found no func declared between 137 and 172, so the call is inside _integrate_forces
- git grep -n -P '\.(gd|md|json)(:|#L)\d|(?<!\w):\d' ${TIP} -- docs/art/reference/MOTION-SPEC.md -> 0 lines
- Perl copy of code_citations_case.gd's LINE_CITATION, SHAPES and _missing, run on a scratch archive of sketches/core-loop/{src,tools,tests} (2402 .gd files). Calibration on today's CITING pages: 297 citations, the 4 HISTORY tokens, 0 missing, matching the case. MOTION-SPEC: 0 tokens, 108 citations, 0 missing. With both MOTION-SPEC fixes applied in scratch: still 269 lines, 18 lines holding '|', 108 citations, 0 missing. A planted _steer_pod() -> _steer_podx() is reported 3 times as 'hero_assets.gd _steer_podx (no such symbol)'
- Godot 4.7.2, HOME set to a scratch folder, minimal project: FileAccess.get_file_as_string('res://../../docs/art/X.md') returned err=0, len=22, get_file()='X.md'. Precedent in the tree: works_surge_test.gd:346 reads res://../../scripts via globalize_path
- git show ${TIP}:scripts/sketch-fast.mjs, classify(): a repo-root docs/*.md goes to `docs`, never `godot`. ALWAYS (unit_suite_test first) is added only when a sketch path changed (lines 706-707 and 1936-1938)
- git show ${TIP}:scripts/ci/dated-records.json | grep -c -P 'MOTION|CUSTOMIZE' -> 0. Only COSMETICS-ART-BRIEFS is frozen, so both pages may be edited
- LINE_CITATION perl count on CUSTOMIZE.md -> 155 tokens on 107 lines. git grep -n -P '\.(gd|md|json|py)(:|#L)\d|`:\d' -> 108 lines (adds assets/registry.json:114-116). git grep -n -P '(?<!\w):\d' minus those -> 5 more lines (108, 110, 112, 114, 120) with 8 bare cites in the grant-flow ASCII diagram: :240 :290 :132 :142 :145 :296 :299 :74
- git grep -c -P 'CUSTOMIZE(\.md)?(:|#L)\d' ${TIP} -- . -> docs/decisions.tsv:718 ('CUSTOMIZE.md:29 governs, decals never land on the Core') and research/comps/W13-INTEGRATION.md:247. Both are dated records, so CUSTOMIZE must not gain or lose a line
- Perl citation copy on CUSTOMIZE.md -> 155 tokens, 12 symbol citations, 1 missing: 'achievements.gd RECORD_ONLY (no such symbol)' on line 363. git log -S RECORD_ONLY -> 527b67cff (12 Nov) removed it
- git blame --line-porcelain --ignore-rev 97cf42aab ${TIP} -- CUSTOMIZE.md, then for each token git show <blame commit, or b4ea5675b for lines 27/338/355/363/382 whose blame commit is a later edit>:<cited file>, reading the cited lines and their enclosing declaration -> the 156-row map in parts. Of 79 (file, name) pairs, 78 are still declared in the same file at tip. The exception is owns(), now in src/core/cosmetic_wear.gd (static func owns, static func worn); class_card.gd, customize_page.gd, hero_assets.gd and cosmetic_presentation.gd preload it
- src/core/content_registry.gd -> moved to tests/support/content_registry.gd by 0f76a65ca; GOLDEN_HASHES at line 75 there
- _apply_decal() at cosmetic_presentation.gd:144-179 at tip: DecalPlate under pod first (decal_material('plate')), else WeaponRing and HeftC2..C5/'Pod' meshes whose material resource_name is 'paint' (decal_material('core')), else resolver.warn. MASK_TILES := 16 at cosmetics.gd:10

**Parts.**
- **Commit 1: MOTION-SPEC, two phrases fixed in place.** docs/art/reference/MOTION-SPEC.md line 50: rewrite the sentence as "`carve_spin()` in `ball_rules.gd`, called by `_integrate_forces()` in `rigid_ball.gd`, gives a correct no-slip spin about the wall (`GRIP_SLOPE_DOT` and `CARVE_DOT` in `tuning.gd`)." Line 205 (the second row 19, 'Stop the heft inflation'): change 'shell not collider' to 'outline stays the collider'. Add no line and no '|': rows 204-219 are cited by line number elsewhere. Done when `wc -l` still prints 269, the per-line '|' count is unchanged, `git grep -n 'shell not collider' -- docs/art/reference/MOTION-SPEC.md` prints nothing, and the scratch citation probe still prints 0 tokens, 108 citations and no missing name.
- **Commit 2: MOTION-SPEC joins CITING (whoever owns code_citations_case.gd; see unsettled).** In sketches/core-loop/tests/unit/code_citations_case.gd, add "res://../../docs/art/reference/MOTION-SPEC.md" as the first CITING entry (byte order: '.' sorts before 'd'). run() needs no other change: SourceScan.text reads that path on 4.7.2 from source, and path.get_file() labels it MOTION-SPEC.md. Raise MIN_CITATIONS from 230 to 375 (405 found = 297 + 108; 375/405 is the 0.925 ratio D8 used: 230/247 and 160/173). HISTORY and the plants are unchanged. Proof: in a scratch copy of the case pointed at a copy of the page with _steer_pod() renamed _steer_podx(), the case reports 'MOTION-SPEC.md: hero_assets.gd _steer_podx (no such symbol)'. On the base, renaming a cited name such as carve_spin is green; after this commit it fails.
- **Commit 3: CUSTOMIZE's stale claims, edited in place.** Line 29: replace '(`_apply_decal()` in `cosmetic_presentation.gd` projects onto Core today)' with '(`_apply_decal()` in `cosmetic_presentation.gd`)'; the row already names the DecalPlate first and the ring band and gap-panel fallback. In the same row, replace 'tiles 0 to 15 (today 0 to 7, `cosmetics.gd:111`)' with 'tiles 0 to 15 (`MASK_TILES` in `cosmetics.gd`)'. Line 363: drop '; the six wave 20 record-only rows in `achievements.gd` `RECORD_ONLY` are the named exception' (527b67cff removed RECORD_ONLY). Line 17: say in the present tense that ownership is decided once, in `owns()` and `worn()` in `cosmetic_wear.gd`, which `selected()` in `customize_page.gd`, `effective()` in `cosmetic_presentation.gd` and `paint_tint()` in `hero_assets.gd` call. The writer confirms each of those calls by grep first. If one does not hold, keep the old sentence and name only `selected()` and `paint_tint()`.
- **Commit 4: CUSTOMIZE line cites become names (all on the lines they hold today; the page keeps 528 lines).** Use the backticked shapes the case parses, "`name()` in `file.gd`" or "`file.gd` `A`, `B` and `C`", and keep paths unprefixed under sketches/core-loop. A .md cite becomes "<page> section N, row 'X'". Drop a number after a comma together with the cite it continues. Map (CUSTOMIZE line: old -> new):
L13 cosmetics.gd:17, :18, :99-101 -> SLOTS, ALLOWED, validate().
L14 cosmetics.gd:23-62 -> ROWS; achievements.gd:36-93 -> ROWS in achievements.gd.
L15 profile.gd:28, :206-211 -> SHAPE ('equipped' key), equipped() and equip(); cosmetics.gd:137-138 -> owner_for().
L16 progress.gd:290-299 -> _earn(); :132-148 -> grant_once(); :263-264 and :283-284 -> _need_met().
L17 customize_page.gd:129-131 -> owns() (now in cosmetic_wear.gd); :155-160 -> selected(); hero_assets.gd:335-353 -> paint_tint().
L18 customize_page.gd:13, :200-210, :177 -> ORDER, _step(), refresh().
L19 hero_assets.gd:55-62, :362-405 -> SHELLS, _fit(); class_preview.gd:143-160 -> _build_shell().
L27 hero_assets.gd:174-250 -> material(); :259-277 -> paint() (read at b4ea5675b; the blame commit 3d99a1309 gives the wrong body).
L28 assets/registry.json:114-116 -> `assets/registry.d/trail_forge_chips.json`.
L30 tools/blender/PILOT-RIG.md:23-40 -> PILOT-RIG section 'Bone hierarchy'; hero_assets.gd:572-595 -> react().
L33 companion_body.gd:65-68 -> model_path().
L34 hero_assets.gd:1497-1515 and :1549-1567 -> _dress_bay().
L38 cosmetics.gd:99-101 -> validate().
L39 cosmetics.gd:19-20 -> HOSTILE and HOSTILE_DISTANCE; :83-88 -> is_hostile().
L40 design-v3/HANDOFF.md:11 -> HANDOFF section 'Wave 11 landed', the fix round 3 entry; hero_assets.gd:447-463 -> air_cue().
L42 cosmetics.gd:177-232 -> resolve().
L56 (code block) achievements.gd:31-33 -> `PENDING_PILOTS` in `achievements.gd`.
L62 cosmetics.gd:26 -> the paint_sable_lagoon row of ROWS; :157-169 -> asset_paths().
L64 cosmetics.gd:92-134 -> validate(); L68, L69, L71 :102-103, :105-107, :115-116 -> validate().
L83 hero_assets.gd:335-353 -> paint_tint().
L85 cosmetics.gd:192 and :193-214 -> resolve().
L91 achievements.gd:169-175 -> validate() in achievements.gd; progress.gd:244-251 and :245-247 -> _evaluate().
L92 codex.gd:144-157 -> mark_discovered(); achievements.gd:72-73, :78, :93 -> ROWS rows codex_keeper, ach_d7_moth_tuft, ach_d7_moth_grey.
L95 and L292 achievements.gd:120-124 -> for_pilot().
L103, L104, L414 codex.gd:143, :157, :149 -> mark_discovered().
L106 progress.gd:220 -> _fact().
L108-114 and L120 (ASCII diagram): delete :240 :290 :132 :142 :145 :296 :299 :74 and pad with spaces so the columns stay aligned; the names are already in the diagram.
L116 hud.gd:289 -> setup() in hud.gd.
L119 progress.gd:41-69 -> setup().
L121 codex.gd:85-86 -> known().
L124 pilots/rivet.md:307, kest.md:389, tarn.md:353, cannon.md:449 -> each sheet's section 7 'Earned cosmetics'.
L125 and L434 game.gd:288 -> `_physics_process()` in `game.gd`, which still holds progress.setup (tip line 612).
L126 achievements.gd:114-117 -> toast_text().
L127 LEGIBILITY.md:23 -> LEGIBILITY 'The colour law', Amber row.
L138-146 profile.gd :14 SCHEMA, :17 MIGRATIONS, :23-32 SHAPE, :350-364 _defaults(), :123 merge(), :28 SHAPE, :206-211 equipped(), :328-330 and :318-319 _read(), :64-65 load_profile(); adr/TADR-004-persistence.md:34 -> TADR-004 section 'Decision'.
L168 and L185 profile_store_test.gd:495-507 -> _source_is_clean().
L169 and L170 profile.gd:326-327 and :322-325 -> _read().
L171 :71-73 -> load_profile(); :96-102 -> save().
L180 :123 -> merge().
L181 profile_store_test.gd:443 -> _v1_migrates_to_2().
L182 :9 -> KNOWN_FIELDS.
L183 :55 -> _future_bytes().
L184 pilot_locks_test.gd:128 -> _gp5_2_v2_fixture().
L186 :483-492 -> _schema_3_never_saves().
L214 hero_assets.gd:55-62 -> SHELLS.
L223, L238, L239, L242 hero_assets.gd 381-389, 390-404, 395-399, 369-374 and 367 -> _fit().
L241 :279-281 -> hide_placeholder().
L246 run_state.gd:249-265 -> heft_class().
L247 game_events.gd:36-37 -> heft_class_changed and heft_class_dropped; run_state.gd:277 pointed at a comment since deleted -> drop it or name heft_class().
L249 accretion.gd:28 -> FLING_SECONDS.
L254 hero_assets.gd:642-657 -> _tuck_chunks().
L258 SKILL-BAR.md:225 -> section 'Ready cue: one fact, every layer', body row; :608 -> 'B5 customization touch points'; hero_assets.gd:88 -> the class_accent row of SLOTS.
L262 :284-291 -> _scene().
L290 ui_customize_page_test.gd:113 -> _run() check '%s row fits viewport'.
L301 progress.gd:89-90 -> count_of().
L302 achievements.gd:17 (a header comment, now gone) -> the `hidden` field of ROWS in achievements.gd.
L311 customize_page.gd:266-268 -> _input().
L314 and L466 :134-144 -> equip().
L324 :224-254 -> handle().
L328 class_preview.gd:73-74 -> _init().
L329 hero_assets.gd:516-529 -> fit_pilot_into().
L330 class_preview.gd:138-139 -> _build_shell(); hero_assets.gd:142-144 -> _enter_tree().
L334 and L439 class_preview.gd:137-162 -> _build_shell().
L338 and L460 SKILL-BAR.md:608 and :609 -> 'B5 customization touch points'.
L347 codex_entries.gd:37-42 -> ENTRIES; combat.gd:2551-2552 -> _detect_after().
L348 sable.md:334 -> section 8 row switchback.
L503 sable.md:322 -> section 7 row shell_sable_felt.
L355 rivet.md:307 -> section 7 Welding Hood row.
L362 kest.md:402 -> section 8 kest_blast_vault row.
L363, L364, L366 kest.md:389, :390, :384 -> section 7 rows.
L366 palette.gd:19 and :21 -> HAZARD and BRASS.
L374 tarn.md:353 -> section 7 outfit_tarn_steady_cap row.
L382 tally.md:308 -> section 8 tally_books_balanced row.
L388-390 cannon.md:487-489 -> section 8 rows cannon_recital, cannon_time_on_target, cannon_old_tune.
L396-398 SKILL-BAR.md:461-463 -> 'Discovery and codex rows' rows set_piece, set_piece_core, set_piece_cash_in.
L412 :439 -> 'Runtime APIs'.
L422 :685 -> section 12 item 4 'One pilot knob'.
L423 game_events.gd:42 -> synergy_discovered.
L437 cosmetic_presentation :245 and :275 -> _step_trail(); D18's grep missed them because the file name is not on the cite.
L440 `src/core/content_registry.gd` :73-75 -> `GOLDEN_HASHES` in `tests/support/content_registry.gd` (moved by 0f76a65ca).
L470 profile_store_test.gd:9, :443, :483 -> KNOWN_FIELDS, _v1_migrates_to_2(), _schema_3_never_saves(); pilot_locks_test.gd:128 -> _gp5_2_v2_fixture(); customization_system_test.gd:198 -> _validation(); :181-183 -> _assets().
L489 profile.gd:218-219 -> add_stat().
Write the .md section names as prose, never backticked. Done when `git grep -n -P '\.(gd|md|json|py)(:|#L)\d|`:\d' -- sketches/core-loop/design-v3/CUSTOMIZE.md` prints nothing (108 lines on the base), the diagram lines 108-120 hold no ':<digit>', `wc -l` prints 528, and the scratch citation probe on CUSTOMIZE prints 0 tokens and no missing name (today: 155 tokens and 1 missing, RECORD_ONLY).

**Left, with reasons.**
- CUSTOMIZE stays out of CITING this round. code_citations_case.gd is contested with D20, and joining CUSTOMIZE is not in LEAD-396. The scratch probe gives the same proof for the unit. Record a lead to add it once the file is free.
- Other stale 'Today' prose in CUSTOMIZE (section 1 and the 'Today' columns of sections 3 and 5 describe the code before B5; the Status line says 'Nothing here is built or played'). This is outside LEAD-396 apart from the four claims in commit 3. Record a lead for it, or a ruling on whether CUSTOMIZE is a dated record. It was written in the same commit as SKILL-BAR.md and pilots/*.md, which the brief treats as dated, but registry strings and ROSTER-LOOK cite its sections as live.
- docs/decisions.tsv:718 and research/comps/W13-INTEGRATION.md:247 cite CUSTOMIZE by line number. Both are dated records, so leave them; adding no line to CUSTOMIZE keeps decisions.tsv's 'CUSTOMIZE.md:29' on the decal row.
- sketch-fast classify() sends a docs/ change to the docs check only, so a later MOTION-SPEC-only edit with a bad name is caught at the next sketch change, not on its own PR. The fix belongs in scripts/sketch-fast.mjs, which G63 edits this round. Record it as a lead; do not fix it here.

**Done looks like.** MOTION-SPEC: still 269 lines with the same '|' count per line. 'shell not collider' is gone and line 205 says 'outline stays the collider'. Line 50 attaches 'called by `_integrate_forces()` in `rigid_ball.gd`' to `carve_spin()`. The scratch probe prints 0 tokens, 108 citations and no missing name, and reports a planted _steer_podx(). Whichever unit owns code_citations_case.gd adds `res://../../docs/art/reference/MOTION-SPEC.md` to CITING and raises MIN_CITATIONS (375 with MOTION-SPEC alone; 405 found), and unit_suite_test passes. CUSTOMIZE: `git grep -n -P '\.(gd|md|json|py)(:|#L)\d|`:\d' -- sketches/core-loop/design-v3/CUSTOMIZE.md` prints nothing, the diagram holds no bare `:N`, `wc -l` prints 528, 'projects onto Core', 'today 0 to 7' and `RECORD_ONLY` are gone, and the scratch probe on CUSTOMIZE prints 0 tokens and no missing name. No comment is added. npm run check:docs, npm run check:project, node scripts/dated-records.mjs --base origin/entropy/gate and the one plain sketch:fast call pass.

**Focused tests.**
- tests/unit_suite_test.gd (runs code_citations_case; the plain sketch:fast call picks it when code_citations_case.gd changes, and only then)
- a scratch Godot probe under artifacts/local/ that preloads res://tests/unit/code_citations_case.gd and prints _line_tokens, _citations and _missing for MOTION-SPEC.md and CUSTOMIZE.md, plus the planted _steer_podx() case
- npm run check:docs
- npm run check:project
- node scripts/dated-records.mjs --base origin/entropy/gate

**Risks.**
- code_citations_case.gd overlaps D20 at the file level. Both units would insert at the head of CITING (MOTION-SPEC sorts first, PILOT-CLIPS just before ROSTER-LOOK) and both rewrite the MIN_CITATIONS line, so a merge conflicts for sure.
- If D21 runs with code_citations_case.gd, the plain sketch:fast call gets a Godot stage, which means a slot wait. Without it the unit is docs-only and has no Godot stage.
- The map's names come from the code at the commit each line was last written: b4ea5675b, or 3fa196848/3d99a1309/a606345db/cea8b76da where blame says so. Lines 27, 338, 355, 363 and 382 need b4ea5675b, because a later edit left the number in place. The writer checks each meaning against the prose before writing the name.
- The pilot sheets and SKILL-BAR are dated records. Cite them by section and row, and never edit them.

**Not settled.**
- Who owns code_citations_case.gd. Recommendation: if D20 runs in round 66, D20 owns the file and adds both pages, setting MIN_CITATIONS once over both. The MOTION-SPEC line does not depend on D21, because D21's two phrase fixes leave its 108 citations unchanged. D21 then touches only MOTION-SPEC.md and CUSTOMIZE.md, and the two can land in either order. If D20 does not run, D21 takes commit 2 with MIN_CITATIONS 375.
- Size: the whole CUSTOMIZE job is 164 cites on 112 lines plus 4 stale claims, about 1.5 times D18's MOTION-SPEC work. It fits one session if the brief carries the map above, since each edit is in place with its target already found. If the coordinator judges it too big, the first whole slice is sections 1 to 5 (lines 11-187: 90 cites, the 8 diagram cites, and the line 17 and line 29 claims), with a done check scoped to those lines. Sections 6 to 11 (66 cites and the RECORD_ONLY claim on line 363) would follow as a new lead.
- Not settled by reading: whether effective() in cosmetic_presentation.gd and paint_tint() in hero_assets.gd both call CosmeticWear.owns()/worn(). Both files preload cosmetic_wear.gd, but I did not trace the calls. The writer greps before rewriting line 17.
- Whether CUSTOMIZE should become a dated record rather than a live page is a judgment for the coordinator or Andrew. This plan follows LEAD-396 and D18 in treating it as live.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Commit 3, line 17: the proposed sentence says `paint_tint()` in `hero_assets.gd` calls `owns()`/`worn()` in `cosmetic_wear.gd`. It does not. `paint_tint()` (hero_assets.gd:393-411) still runs its own check, `profile != null and not (row.get("starter", false) or profile.has_cosmetic(paint_id))`, and so does not call `cosmetic_wear.gd`. The function that calls `CosmeticWear.worn(profile, id, "paint")` is `_equipped_paint()` (hero_assets.gd:414-415). The scout's fallback ('name only selected() and paint_tint()') is wrong for the same reason. What the code does: `selected()` (customize_page.gd:588-591) and `effective()` (cosmetic_presentation.gd:60-64) call `worn()`, and `_equipped_paint()` calls it too. `equip()` in customize_page.gd and `class_card.gd` call `owns()`. `paint_tint()` still holds one copy of the rule. I ran `git grep -n -P 'func paint_tint|_equipped_paint\(|func owns|\bowns\('`, which gave 15 hits, none in paint_tint.
- The risk note and the focused-tests note say that without code_citations_case.gd the unit is docs-only, gets no Godot stage, and that the plain sketch:fast call picks unit_suite_test only when code_citations_case.gd changes. That is wrong. `classify()` (sketch-fast.mjs:328-341) sends every path under `sketches/core-loop/` to `godot`, and `sketches/core-loop/design-v3/CUSTOMIZE.md` is under it. So ALWAYS (unit_suite_test, new_world_cost_test, colour_meanings_test, app_shell_test, identity_value_lint_test, asset_registry_test, test_tool_owners_test, every_script_compiles_test) runs on D21 either way. The CI job godot-affected also runs. D21 waits for a machine slot whoever owns the case file. The upside is that unit_suite_test checks MOTION-SPEC on D21's own PR once MOTION-SPEC is in CITING.
- Map row L290: ui_customize_page_test.gd has no check named '%s row fits viewport'. The row check is `_fits("%s row %s fits" % [tag, id], ...)` at line 245, inside `_page_checks()` (func at line 161), not `_run()`. The target should read: the '%s row %s fits' check in `_page_checks()` in `tests/ui_customize_page_test.gd`, or `_fits()` and `_page_checks()` in that file. I ran `git grep -n -P 'fits|viewport'` on that file: 0 hits for 'row fits viewport'.
- Map rows L56, L103, L104, L106, L116, L119 and L121 tell the writer to use the backticked shape "`name()` in `file.gd`". All 12 cite lines from 56 to 121 sit inside code fences: lines 48-58 are a gdscript block and lines 101-122 are the grant-flow diagram. In a fence the backticks show as literal characters. There the writer should drop the `file:N` and keep the plain names the lines already carry (codex.mark_discovered, progress._fact, progress.setup, codex.known). Where a file must stay named, use the unbackticked shape 1, `(hud.gd setup)`. Line 106 (`+-----------------> progress._fact  progress.gd:220 <+`) needs its `<+` to stay in the same column as the `|` above it, so pad it with spaces. The scout says to pad only for the 8 bare `:N` cites.

**Overlap with the unit in flight.**
- None with the units in flight. T47 (we and wo tests), T49 (park_r to park_z tests) and G61 (tree_bot tests and sketch-nightly.mjs) touch neither docs/art/reference/MOTION-SPEC.md, sketches/core-loop/design-v3/CUSTOMIZE.md nor tests/unit/code_citations_case.gd.
- Round-66 candidate D20 also edits sketches/core-loop/tests/unit/code_citations_case.gd (CITING and MIN_CITATIONS), so the two would conflict for certain. I agree with the scout: D20 owns the file and adds both pages, MOTION-SPEC first in byte order, and sets MIN_CITATIONS once over both. MOTION-SPEC passes today: perl LINE_CITATION gives 0 tokens and the scout found 108 citations, 0 missing. D21's phrase fixes keep those counts, so D20 does not wait on D21. D21 then owns only MOTION-SPEC.md and CUSTOMIZE.md, and the two can land in either order. If D20 does not run, D21 takes commit 2.
- G63 edits scripts/sketch-fast.mjs this round. The classify() gap (a docs/ change selects no Godot test) belongs there as a lead, not in D21. No other candidate (T50, T51, T52, C31, G64) touches these files.

**The plan the check recommends.** Keep the scout's plan with the corrections above. It is the right size: every edit stays in place on the same line, and no code or layer is added. One cheaper option needs a ruling and should not be decided in the brief: CUSTOMIZE's own Status line says 'design spec, wave 13 unit A4, written 2026-10-10 on cand/alpha-w13. Nothing here is built or played'. That is the same family as SKILL-BAR.md and pilots/*.md, which are treated as dated. Freezing it in scripts/ci/dated-records.json would be one line instead of 164 edits. Against that, docs/decisions.tsv:718 says 'CUSTOMIZE.md:29 governs', registry strings cite its sections as live, D18 already edited it as a live page, and its cites are not exact at any single commit (edited 10-19 Oct and 4 Dec), so it does not meet D18's freeze test. Follow LEAD-396 and treat it as live unless the coordinator rules otherwise. If the job runs long, the first whole part is the scout's slice: MOTION-SPEC plus CUSTOMIZE lines 11-187, which includes the whole fenced diagram.

**What the brief must carry.**
- Line 17 is a fact, not a guess. Write that ownership is decided in `owns()` and `worn()` in `cosmetic_wear.gd`, which `selected()` in `customize_page.gd`, `effective()` in `cosmetic_presentation.gd` and `_equipped_paint()` in `hero_assets.gd` call, and that `paint_tint()` in `hero_assets.gd` still checks starter-or-owned itself. Say plainly that one copy remains. Record a G lead: paint_tint()'s own ownership test duplicates CosmeticWear.owns(). Note that it differs on a null profile: paint_tint accepts, owns() refuses. So the fix is not a pure swap, and D21 changes no code.
- Cites inside code fences: 12 lines, namely 56, 103, 104, 106, 108, 110, 112, 114, 116, 119, 120 and 121 (found with an awk over the fences at 48/58 and 101/122). Use no backticks there. Drop `file:N` and keep the names already on the line, or use the shape `(file.gd name)`. Keep every diagram connector (`|`, `<+`, `-->`) in its column, and diff the column of each connector before and after.
- Correct map row L290: the target is the '%s row %s fits' check in `_page_checks()` in `tests/ui_customize_page_test.gd`, line 245 at tip.
- Pilot sheets and SKILL-BAR moved after CUSTOMIZE cited them. kest section 7 now starts at 391, though CUSTOMIZE cites kest.md:384-390. Cite by section title only. I checked at tip that every sheet has '## 7. Earned cosmetics' and '## 8. Discovery and codex rows' (rivet, kest, tarn, cannon, sable and tally). I also checked these SKILL-BAR headings: 'Ready cue: one fact, every layer' (215), 'Runtime APIs' (435), 'Discovery and codex rows' (456), 'B5 customization touch points' (608) and section 12 (682).
- The plain sketch:fast call gets a Godot stage and runs unit_suite_test because CUSTOMIZE.md is a sketch path. Expect a slot wait. No extra --test call is needed for unit_suite_test.
- The res://../../docs read in CITING is safe in CI: the godot-affected and godot-full jobs check out the whole repository, not a sparse checkout (ci.yml lines 339-343 and 413-418), and the sketch:fast base worktree is a full `git worktree add`. The writer still proves it on the real case: unit_suite_test passes, and a planted bad name on MOTION-SPEC fails it.
- Keep 'class up juice' on MOTION-SPEC line 205. That check still exists at presentation_rows_test.gd:108. Change only 'shell not collider' to 'outline stays the collider' (presentation_rows_test.gd:149). Before the edit, `git grep -n 'shell not collider'` outside the structure-sweep records has exactly 1 hit, MOTION-SPEC:205.
- Leave docs/decisions.tsv:718 and research/comps/W13-INTEGRATION.md:247 (dated records that cite CUSTOMIZE by line). Add no line to CUSTOMIZE, so line 29 stays the decal row. CONTRACTS.md:702 and the registry `exception_why` strings cite 'MOTION-SPEC row 208' (a table row number, not a file line), so no line may be added to MOTION-SPEC either.
