# Mistakes log

Standing pre-flight checklist for digital art, 3D modeling, park dressing, lighting, animation, and visual verification (`DECISIONS.md` §10, *Purpose before making*). Read the relevant category before building or reviewing an asset unit, cite the rules checked in your receipt, and add any newly discovered root-cause rule under its category below.

## 1. Palette, swatches and reference boards

1. **Map every recipe colour to a named board swatch before writing hexes:** Build a role-to-swatch table (`body`, `panel`, `fitting`, `label`, `rubber`) from the approved board in `docs/art/reference/` first. Never invent geology/lore hexes (e.g., unauthorized turquoise near player mint) or omit required faction roles (Spillway/Dig waterworks & industrial props require petrol enamel + copper/oxide fittings, never plain grey/ochre alone).
2. **Near-mint banned-colour lint is a floor, not a board match:** Verify each built kind side-by-side against its reference panel; a stand-in tint counts only within `0.08` distance of the board chip (`kit.py`), and any intentional deviation must be logged explicitly.
3. **Divide texture multipliers by the imported asset's measured RGB mean:** Never divide by a nominal `Palette.*` constant (e.g., `Palette.SAND` `(0.824, 0.773, 0.647)` vs imported floor texture mean `(0.733, 0.598, 0.412)`); pin the measured mean in a unit test.
4. **Never mutate shared headless `Texture2D.get_image()` buffers in place:** Always call `.get_image().duplicate()` before format conversion so `Terrain3D` and shared materials never corrupt or emit `ERROR` lines.
5. **Re-grep open briefs/prompts when a look ruling lands:** Strip ruled-out visual variants (e.g., open lattice vs solid cutaway ball, `ruling en`) from active prompts before generating sheets.

## 2. Geometry, colliders, UVs and topology

6. **Fit colliders to what the ball can actually reach (`<= 2.2 m` above ground) at shipped scale:** Never wrap `mesh.get_aabb()` around overhead tree canopies (`CampHub.reach_box`), never stretch a drawn post away from its fitted collider, and map every gap/probe height through the loader's world `Y` scale (`2–140 m` rows).
7. **Follow concave/arched cross-sections with convex per-segment pieces (`-col`):** Single bounding boxes across curved arch segments create invisible interior walls and floating decks; verify `-col` face winding/normals (`ring_solid` winds outward from centre) in `clip_audit.py`.
8. **Never drop failing geometry cells to pass a clearance check:** Missing cells read as torn walls in play; refit or trim the mesh and inspect a drawn still.
9. **Ride-surface drawn decks stay flush on their physics collider:** Separate coplanar overlaps (`>= 2–3 cm` along face normal) on non-ridden dressing/liners only; never lift a ridden grind deck or alternate tile copies (`park_park_flume_test`).
10. **Vertex-paint decimated Mojulo shells; model hard colour borders as separate geometry:** Face-painted bands on collapse-decimated meshes produce jagged sawtooth edges; use separate rings, bands, or insets for crisp borders.
11. **Re-derive dependent transforms, normals, and bevel thresholds after dimension edits:** Updating wheel radius requires updating axle height (`bounds.min.z == 0`); flare-wall stencils take surface-taper normals; set `bevel_min` above the longest hardware edge before reducing cylinder segments so triangle counts do not spike; never bend low-subdivision prism plates beneath curved child hardware; read `ROSTER-LOOK.md` panel stretch (`1.5x`) before matching tiny refsheet details.
12. **Verify UV2 / baked-wear consumers across `src/` before claiming a channel is unused:** Grep runtime shaders and `BakeLook.dress` before writing pipeline claims.

## 3. Park placement, keepouts and landform drapes

13. **Measure clearance against the drawn `2 m` trimesh (`terrain.gd` `b-c` diagonal), never bilinear `ground.bin`:** Bilinear sampling drifts up to `5–9 m` on steep walls.
14. **Size event keepouts from `event_ground.gd` / `natural.gd` terrain footprints, not `strike_m` damage radii:** Re-run every park's placement/graph check (`cmp` unchanged parks) whenever a keepout or graph rule changes, and include asymmetric (`x != z`), boundary-exact (`== 60 m`), and unbucketed long-stamp (`> 200 m`) planted controls whose mutation fails *only* the targeted rule.
15. **Cross-check all placement layers against each other:** Post placers check already-kept posts across overlapping fields and lane joints (`>= 8 m`, `park_field_posts_test`); scatter/litter checks authored vignette footprints (`park_props_test`); moving any anchor post re-runs the `40 m` grapple-reach lattice check; compare per-class instance counts and manifest `height * scale` against `KITS.md` / `LOW_GROUND_MAX_M` after any rule edit.
16. **Avoid collinear, equal-spaced, single-yaw prop lines:** Scan park JSONs for `>= 3` spots collinear within `1.5 m` with uniform spacing (`CV < 0.1`) or identical yaw; compose lived-in vignettes with varied yaw aimed at focal points.
17. **De-overlap steep landform drapes by polygon cut (`outside_of`), not vertical `Y` offset:** Vertical `2 cm` offsets fail on steep/vertical walls; smaller specific rows keep ground facets (by area, never file order) and larger rows clip straddling facets cleanly without exceeding triangle caps (`park_recipes_dam_dressing_test`).
18. **Greybox burn-down requires full footprint coverage:** Partial `2–4%` sheet windows do not burn down a greybox row.

## 4. Lighting, grading and telegraph contrast

19. **Boot `Game.LAUNCH_TABLE` (`"park"`) through real game entry paths (`flow.enter_boss`):** Arena dresses apply custom `set_lighting`, keys, and rims; booting legacy tables or raw `enter_world` measures the wrong scene. Every light row must match its stage design page (e.g., open-sky Dig noon vs legacy dome fog).
20. **Composite telegraphs through live painter alpha/underlay (`_area_tone` + `tuning.gd`) and stress-test with hit VFX:** Never test opaque swatch constants against ground; when HAZARD (`L* 60.7`) sits near pale sandstone (`L* 64–67`), alpha alone cannot add lightness contrast — change value, keyline, or pattern, and verify warnings draw above overlapping hit bursts (`P1` stress capture).
21. **Grade colour/irradiance on GPU stills, never `llvmpipe` or resized contact sheets:** Open every cropped region first to confirm real textured ground/sky (catching placeholder checkerboards or `2×2 px` unlaid viewports immediately); measure clip/crush via `grade_probe.gd --stills`, take the median of 3 runs on noisy captures, include private probe visual layers in `Light3D` masks, and compare engine floats with `near()` tolerances (`1e-3 m` in world, viewport-clamped in screen px).

## 5. Rigging, animation and Blender / Godot execution

22. **Preserve all slow-path guards when rewriting or caching animation blenders:** Keep animator re-take guards on pose-cache hits, measure bone pop limits per-bone rather than against the fastest bone, compare blended Warden tells against same-instant idle across multiple phases (`warden_tell_read_test`), and fail `--strict` rig audits on `seam_untested` clips.
23. **Use `tools/blender/cycles_device.py` and respect process locks:** Never hardcode `scene.cycles.device = "CPU"`; run `--import` before any probe in a fresh tree; serialize heavy park audits through `audit.sh`; bound child runs with `timeout` and never run `pkill -f` pattern kills (`L25`).

## 6. Evidence, stills, budgets and citations

24. **Inspect every still at play distance before claiming a pass:** Pixel-diff percentages alone are never evidence; verify `before` and `after` come from the exact same base tree, pose, and world tick, check object recipes before blaming the wrong file, and review blind outline/look sheets only after verifying full-frame bounds (`SIGHT-PERSONA.md` §7 reader counts).
25. **Verify every number, SHA, `file:line`, and test reader from live tool output before reporting:** Paste SHAs from `git rev-parse HEAD`; read base values via `git show <base>:<path>`; re-grep all line citations, counts, pins, and `"no X"` claims after every edit; grep `tests/` for all readers of any modified `.bin`/`.json` bake; rebuild/run `sketch:placeholders` before marking art owed; check `STEMS.sha256` before exports; and never commit stub files that collide with sibling branches.
