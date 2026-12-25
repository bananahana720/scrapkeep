import not clean: the second import pass crashed (SIGABRT) on the first import; all 4,939 imported assets have their output files.

Native horde_stepper library does not load here (needs GLIBC 2.43), so crowds run on the slower script path in every run.

Comparisons with the control (481194cc5f) follow once the control has run.

## c6e437fcfb (people/crowd-nearest)

- machine_bodies: `machine_bodies_test: PASS (220 checks)`, exit 0, 356 s, SCRIPT ERROR lines: 0, failing lines: none

## 9e4cc6b971 (people/old-reds; older trunk base, merge-base 587b73b6de)

All exit 0, SCRIPT ERROR lines: 0, failing lines: none.

- enemy_body_cues: `enemy_body_cues_test: PASS (33 checks)`, 42 s
- enemy_clips: `enemy_clips_test: PASS (380 checks)`, 59 s
- enemy_mag_trapper_windup: `enemy_mag_trapper_windup_test: PASS (64 checks)`, 119 s
- enemy_reactions: `enemy_reactions_test: PASS (190 checks)`, 83 s
- off_shift: `off_shift_test: PASS (103 checks)`, 152 s
