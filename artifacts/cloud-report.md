import not clean

# Test run: Earth parks

Commit c4dd3c87, comparison commit accca08c. Three tests at a time, 25 minute limit each. No game code or test changed.
Run so far: 43 of 43. Green 39, red 3, no test file 1.

The native horde_stepper library did not load in at least one test; the slower script path ran there: pit_fight, pit_reads, warden_iron, warden_bodies, waking_contacts, waking_win, machine_cliff, caisson_fight, pit_ramp, pit_lens, pit_blast, pit_crowd, pit_props, pit_shaft, waking_low_planks, waking_climb_rises, waking_quiet_places, waking_off_climb, waking_attacks, waking_floors, waking_foot, waking_return, waking_way_out, waking_rim, caisson_ride, caisson_reach, warden_guard_goes, warden_peace_kinds, warden_solid, warden_posture, warden_family, enemy_swarm, tube_pace, one_card, sink_roof, sink_smash, park_park_pit, park_park_sinkhole, sound_twins, table_invariants, content_registry_reach, unit_suite.

- pit_fight: green, 477 s
- pit_reads: green, 225 s
- warden_iron: green, 39 s
- warden_bodies: green, 181 s
- waking_contacts: green, 210 s
- waking_win: green, 179 s
- machine_cliff: green, 59 s
- caisson_fight: green, 114 s
- arch_remembers: no test file of this name, not run
- pit_ramp: green, 274 s
- pit_lens: green, 93 s
- pit_blast: green, 6 s
- pit_crowd: green, 126 s
- pit_props: green, 225 s
- pit_shaft: green, 202 s
- waking_low_planks: green, 117 s
- waking_climb_rises: green, 166 s
- waking_quiet_places: green, 242 s
- waking_off_climb: RED, 331 s
  exit 1
  ```
  [whoever stays off the climb is called every few seconds] at the rim: 9, longest 8.1 s -> FAIL
  waking_off_climb_test: FAIL (1 of 7 checks)
  ```
  comparison: this test does not exist at accca08c, so it cannot be compared (not 'old')
- waking_attacks: green, 10 s
- waking_floors: green, 6 s
- waking_foot: green, 344 s
- waking_return: green, 226 s
- waking_way_out: green, 166 s
- waking_rim: RED, 78 s
  exit 1
  ```
  [the rim keeps the speed, 20 m/s] least 0.51, wanted 0.60 -> FAIL
  waking_rim_test: FAIL (1 of 8 checks)
  ```
  comparison: this test does not exist at accca08c, so it cannot be compared (not 'old')
- caisson_ride: green, 123 s
- caisson_reach: green, 53 s
- warden_guard_goes: green, 178 s
- warden_peace_kinds: green, 601 s
- warden_solid: green, 263 s
- warden_posture: green, 67 s
- warden_family: green, 39 s
- enemy_swarm: green, 51 s
- tube_pace: green, 17 s
- one_card: green, 133 s
- sink_roof: green, 122 s
- sink_smash: green, 51 s
- park_park_pit: green, 172 s
- park_park_sinkhole: green, 8 s
- sound_twins: green, 14 s
- table_invariants: green, 12 s
- content_registry_reach: green, 4 s
- unit_suite: RED, 30 s
  exit 1
  ```
  [unchanged registered content validates] got [{ "table": "boss.codex_entries.WAKING", "rule": "golden_hash", "row": "table", "detail": "observed e464429160c35c5973c3326d00f96ae62fea3341b6ea26a6e711d19c3ae89c85" }, { "table": "worlds.BOSSES", "rule": "golden_hash", "row": "table", "detail": "observed 034fbeb237ea02b1aee74d040dbabdeac7212715bda0f002b37e81e9480e9fd8" }], want [] -> FAIL
  [golden digest boss.codex_entries.WAKING] e464429160c35c5973c3326d00f96ae62fea3341b6ea26a6e711d19c3ae89c85 -> FAIL
  [golden digest worlds.BOSSES] 034fbeb237ea02b1aee74d040dbabdeac7212715bda0f002b37e81e9480e9fd8 -> FAIL
  [fixtures leave source snapshots unchanged] got [{ "table": "boss.codex_entries.WAKING", "rule": "golden_hash", "row": "table", "detail": "observed e464429160c35c5973c3326d00f96ae62fea3341b6ea26a6e711d19c3ae89c85" }, { "table": "worlds.BOSSES", "rule": "golden_hash", "row": "table", "detail": "observed 034fbeb237ea02b1aee74d040dbabdeac7212715bda0f002b37e81e9480e9fd8" }], want [] -> FAIL
  [presentation listener coverage] got ["pack_offshift"], want [] -> FAIL
  unit_suite_test: FAIL (5 of 1171 checks)
  ```
  comparison: red at accca08c too (29 s, exit 1) but NOT the same lines, so not 'old'. Lines there:
  ```
  [presentation listener coverage] got ["pack_offshift"], want [] -> FAIL
  unit_suite_test: FAIL (1 of 1152 checks)
  ```
