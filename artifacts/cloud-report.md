# Suite run on ce8eddd7d2

111 names ran: **95 PASS, 15 FAIL, 1 without a verdict**. No game file changed. Full log: `artifacts/cloud-log.txt`.

## Not run as ordered
- The runner ran no test. Its `--import` aborted three times (SIGABRT; gdb showed a segfault, apparently at editor shutdown; cause unknown). All 4965 `.import` files have their outputs. No stamp was written.
- Instead, each test ran on its own engine (`CLOUD-WORKER.md` direct command), judged by the runner's exported rules, 4 at once, solo tests alone.
- `horde_stepper` needs GLIBC 2.43, the VM has 2.39: the slower script path ran. Only its load errors were ignored.

## Without a verdict
- `bot_skill_bar_test`: killed for memory, twice (16 child games of about 1.3 GB on 16 GB).

## FAIL
- `world_flow`: `[timeout] stalled in gates, phase approach`
- `bot_cadence_band`: `SCRIPT ERROR: Invalid assignment of property or key '_sheet_hold_fire' ... (bot_driver.gd)`
- `posture_bands_mind`: `small 61.9 s, grown 37.9 s, ratio 1.63`; `small 61.9 s, pin 70.9 s`; `grown 37.9 s, pin 30.8 s`
- `pocket_draw`: `[every park with outer rooms draws, and no other] got true, want false` (x3); `[D10 measured detour meets floor: park_dam] 1.833936 >= 2.000000`
- `foreman_sync`: `[planted holding kind in lock wave fails]`; `[planted boom_tender in lock wave fails]`
- `prop_crew_clearance`: `[the roof holds its canopy] 1 nodes`; `[the crew has a prop]`; `[the roof walk found its meshes] 0 meshes`; `[the prop is a mesh]`
- `cannon_kit`: `[cable target struck once] got 0, want 1`
- `world_boss_files`: `[waking's plate name] got "Slam a leaf", want "The Waking"`; `[waking's objective names it] Slam a leaf`; `[mind's objective names it] Keep off the marked line, then hit the Mind while its hand is down.`
- `w46_hud_findings`: `[refused: E with nothing in reach while a call-in talks (it never reads E)] call , up false, fails []`; `[refused: E with nothing in reach while a bark is up (it never reads E)] up true, fails []`
- `bot_fairness`: `ERROR: Parameter "material" is null.`; `[unplanted F2 ... on the passing side] stop_tax 1.662, slow 149.2 hull / 442.35 s, fast 30.0 hull / 147.81 s`; `[fast_tax leaves F1 within 0.15] planted 0.718, unplanted 1.0`
- `old_works_screens_hand`: `["run-over memo seam is 697272"], want []`; `SCRIPT ERROR: ... 'start_pick_pending' in base 'RefCounted (FakeRun)'`; `[Sable's start pick card wears her screen colour]`
- `horde_silhouettes`: `[The opening follows the displayed ball] (-61.94478, 41.63694, -146.1095, 1.0)`
- `trade_pockets`: `SCRIPT ERROR: Invalid access to property or key 'LIGHTS' on a base object of type 'GDScript'`
- `contact_approach` (exit 0, own PASS): `ERROR: 2 resources still in use at exit`
- `look_after_warm` (exit 0, own PASS): `ERROR: Parameter "material" is null.` (x8)

## Open
- The last two are green under the looser rule in `CLOUD-WORKER.md` (no `SCRIPT ERROR`).
- No parent commit was run: new versus old failures, and VM effects, are not known.
- A `SCRIPT ERROR` stops a test, so later checks did not run.
