import not clean (engine crashed in the second pass; all files were there, not repeated)

Run flow: four faults, all in Continue, all repaired. Tests are `run_continue_*_test`; "red" is before the repair.

1. An upgrade taken in the current park was gone after Continue and asked again, all seven pilots. Tally's Own Circuit also counted twice. `flow.gd:889`, `upgrade_tree.gd:367`. `picks`: 15 of 77 red, now green. dff41a300
2. The two or three chests on the high hooks vanished after Continue, in every park tested. `run_state.gd:1590`. `devices`: 16 of 36 red, now green. 9a2d4f355
3. An upgrade earned in the air was lost if the game closed at a boss, after its fall, or on arrival. `flow.gd:843`. `between`: 10 of 31 red (with 4), now green. 36bdb3da5
4. Continue emptied the big move's charge. `flow.gd:860`. Same test. d2188ddfd

Open: after nine punches the time card says every card is paid, though three more pay once Brindle is beaten. `shift_board.gd:296`; read, not tested. Needs new words.

Suspected: Second Wind, Smoke Trail and Face Runner lose their midair steering in world 2, at once after Continue, otherwise at the next upgrade. `build.gd:931`. Perhaps intended.

Clean: new run from every state in all worlds, death, win, boss reset, node growth, tick rates (read only).

Seven tests are red here and equally on the trunk: companion_escape, park_jobs, pocket_draw, run_progress_fields, shift_variants, trade_pockets, run_tier.

Not read: `event_kinds.gd`, `pilot_story.gd`, content tables, mesh files.

For somebody with a screen: continue in a later park and look at the high chests, the upgrade row and the charge ring.
