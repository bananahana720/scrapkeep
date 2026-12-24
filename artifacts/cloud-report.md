import not clean

# Test run: Earth parks

Commit c4dd3c87, comparison commit accca08c. Three tests at a time, 25 minute limit each. No game code or test changed.
Run so far: 20 of 43. Green 19, red 0, no test file 1.

The native horde_stepper library did not load in at least one test; the slower script path ran there: pit_fight, pit_reads, warden_iron, warden_bodies, waking_contacts, waking_win, machine_cliff, caisson_fight, pit_ramp, pit_lens, pit_blast, pit_crowd, pit_props, pit_shaft, waking_low_planks, waking_climb_rises, waking_quiet_places, waking_attacks, waking_floors.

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
- waking_attacks: green, 10 s
- waking_floors: green, 6 s

Still to run: waking_off_climb waking_foot waking_return waking_way_out waking_rim caisson_ride caisson_reach warden_guard_goes warden_peace_kinds warden_solid warden_posture warden_family enemy_swarm tube_pace one_card sink_roof sink_smash park_park_pit park_park_sinkhole sound_twins table_invariants content_registry_reach unit_suite
