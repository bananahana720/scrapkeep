# Roof crew: what is drawn and what is hit

The test finds the crew's roof and prop again and fails when a part is missing. It now shows three faults in the game, so it stays red. The game is unchanged. Work commit: 58c2146a6.

## Faults (standing crew, ball radius 1 m)

- **Two invisible posts**, 2.9 m behind the crew and 2.2 m to each side. A ball stops there up to 2.44 m and 2.54 m from anything drawn (limit 0.25 m). The player hits thin air. Source: the last two `prop_crew` boxes in `enemy_footprint.gd`.
- **The roof falls 1.32 m behind the drawn roof** (limit 0.5 m). It jumps back as it drops.
- **The base reaches past the body**: skids 0.38 m, base 0.31 m (limit 0.25 m). The ball sinks a little into them.

Good: the prop fits its body to 0.01 m; a 2 m ball fits under the roof (2.32 m).

## Tests, before and after

- prop_crew_clearance_test: FAIL (4 of 26 checks), now FAIL (3 of 33), only the faults above
- enemy_prop_crew_test: PASS (18 checks), both times
- impact_families_test: PASS (50), both times
- machine_pieces_test: PASS (80), both times
- Lint and node-arch pass.

Eight planted faults each turn their own check red. With each game fault mended in a trial copy, its check goes green.

## Open

- The limits 0.25 m and 0.5 m come from two neighbouring tests.
- Only the standing pose is tested. After its jack blow the drawn roof dips to about 0.4 m over the ground without a body. Needs a look on a screen.
- `sketch:load` loads everything, but reports removed names in three untouched tests: great_rest, run_continue_machines, second_lunch.
- The import aborted at its end: all files there, no stamp. The fast crowd library did not load.
