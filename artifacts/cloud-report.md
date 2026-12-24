# Roof crew: what is drawn and what is hit

The test finds the crew's roof and prop again and fails when a part is missing. It now shows three faults in the game, so it stays red. The game is unchanged. Work commit: 58c2146a6.

## Faults (standing crew, ball radius 1 m)

- **Two invisible posts**, 2.9 m behind the crew and 2.2 m to each side. A ball stops there up to 2.44 m and 2.54 m from anything drawn (limit 0.25 m). The player hits thin air. They are the last two `prop_crew` boxes in `enemy_footprint.gd`.
- **The roof falls 1.32 m behind the drawn roof** (limit 0.5 m). It jumps back as it drops.
- **The base reaches past the body**: skids 0.38 m, base 0.31 m (limit 0.25 m). The ball sinks a little into them.

Good: the prop fits its body to 0.01 m, and the roof hangs 2.32 m up, above a 2 m ball.

## Tests, before and after

- prop_crew_clearance_test: FAIL (4 of 26 checks), now FAIL (3 of 33), only the faults above
- enemy_prop_crew_test: PASS (18 checks), both times
- impact_families_test: PASS (50), both times
- machine_pieces_test: PASS (80), both times
- Lint and node-arch pass.

Eight planted faults each turn their own check red. With the posts switched off in a trial copy, the post check goes green; the same held for roof and skids.

## Open

- The limits 0.25 m and 0.5 m come from two neighbouring tests.
- Only the standing pose is tested. After its jack blow the drawn roof dips to about 0.4 m over the ground without a body. Someone with a screen should look.
- `sketch:load` loads everything, but names removed lines in great_rest, run_continue_machines and second_lunch tests, which this work did not touch.
- The import aborted at its end, so no stamp was written; all files were there. The fast crowd library did not load.
