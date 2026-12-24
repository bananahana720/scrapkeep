**Leftovers hunt: four faults repaired and pushed on `claude/hunt-leftovers`. No picture was checked.**

Repaired, worst first (test before → after):
1. In crowds, a wrecked machine is reused as a new one but still counted for its old place or dispatcher, which then sent too few. `enemy.gd:1440`, `dispatcher.gd:546`. `pooled_machine_tags_test`: 3 of 9 failed → PASS. `fcfa9895e`
2. Such a machine arrived frosted or marked as locked, untouched. `element_field.gd:1791`. `pooled_machine_marks_test`: 2 of 7 failed → PASS. `22124d2da`
3. Each popped drill plate and each second-world boss fight left a node in memory. `drill_crew.gd:345`, `arena_waking_sieve.gd:15`. `nodes_left_outside_test`: 2 of 3 failed → PASS. `be4eae066`
4. Every run left about 27 paint copies and 190 dead list entries. `highdraft_scenery.gd:300`, `graphics_preset.gd:243`. New `leftover_soak_test`, 5 runs: objects and outside nodes rose every run → PASS. `16a5aae69`

My mistake: `e3da4ec20` holds only fault 2's red test; the next commit repairs it.

Clean: 14 runs with every pilot, each ending in a loss, level off. Regular machines leave no marks.

Open: about 8 small paint copies per run (`bake_look.gd`, `arena_mind_dress.gd`) and two tiny lists.

Suspected: none.

Red without my changes too: `foreman_sync`, `stage_swap_build_budget_guard`, `world_momentum`, `presentation_density`, `enemy_drill_crew_asset`, `dig_highdraft_events`, `park_world_scenery`. Unsteady on both: `horde_silhouettes`, `terrain_lazy_world` (load time).

Lint and load check pass; full suite not run. The fast crowd library did not load, so crowds ran on the slow path.

On a screen: visit the second world's parks twice in one session; the paint should look the same.

Not read in full: much of `src/presentation` and `src/ui`, most of `src/world`; the soak and probes only exercised them.

Also added: the missing `.uid` files of three trunk tests, made by the import.
