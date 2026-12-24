# Null material line: found and repaired

**Cause.** `LaidPart` gave the ramp flipper's plate and the pit jaw's two lips a paint that only the part itself held. A drawn node drops its paints before the renderer drops the node, so the renderer looked up a freed one. MultiMesh, hit flash and wreck pieces are not involved.

**For a player.** Nothing visible changes. Only a part being removed was affected; a living machine keeps its paint. It was not headless only: on trunk, OpenGL (software) prints it for a `LaidPart` freed before its first frame or under an override. With the fix, none.

**Repair** (407f5f377). `laid_part.gd` uses the existing `Palette.override_surface()`.

**New check.** `enemy_paint_release_test`: 39 kinds built, hit, seen through, beaten, freed. It also asks who holds each paint, because the line itself comes by chance.
- Trunk code: FAIL, ramp flipper and pit jaw
- Fixed: PASS (161 checks)
- Planted faults: 39 of 39 kinds red built, 36 of 36 wrecks red

**Null lines, before / after**
- enemy_ramp_flipper_double_snap: 1 / 0, PASS (17)
- machine_pieces: 2 / 0, PASS (80)
- enemy_contact_fit: 1 / 0, FAIL 14 of 223
- enemy_clips: 0 / 0, FAIL 2 of 380
- enemy_reactions: 0 / 0, FAIL 2 of 190
- off_shift FAIL 1 of 102, fub_enemy_materials FAIL 1 of 39

All red tests fail on the same lines with trunk code.

PASS: laid_part, enemy_pit_jaw, ramp_flipper_asset, ramp_and_boom, fub_ramp_flash, near_lens, clear_view_small_fight, machine_bodies, crew_mesh_reuse, shader_autoregister, teardown_material. Lint, node-arch and load pass.

**Not proven.** The whole game on a graphics card; Vulkan. The fast crowd library did not load.

**Open.** Calling `free()` on a warden in the frame it is built crashed the engine in `_dress_warden` (`hero_assets.gd`). Not touched.
