extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const ClassDef := preload("res://src/core/class_def.gd")


const HIDING_NATURAL_KINDS := ["collapse", "impact"]
const GROUPS := ["movement", "combat", "economy", "flow", "event"]
const SHAPES := preload("res://src/core/icon_shapes.gd").SHAPES
const FIELDS := ["group", "color", "shape", "sound", "hud", "objective", "priority"]
const TOAST_PRIORITY := 2

const ROWS := {
	"run_started": {"group": "flow", "color": Palette.SAND, "shape": "star", "sound": "stinger_run", "hud": "Run started", "objective": "", "priority": 3},
	"flow_changed": {"group": "flow", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"world_entered": {"group": "flow", "color": Palette.SAND, "shape": "none", "sound": "stinger_world", "hud": "World {world}", "objective": "", "priority": 3},
	"achievement_earned": {"group": "flow", "color": Palette.AMBER, "shape": "star", "sound": "achievement_chime", "hud": "", "objective": "", "priority": 1},
	"rescue_completed": {"group": "flow", "color": Palette.AMBER, "shape": "none", "sound": "rescue_fanfare", "hud": "", "objective": "", "priority": 2},
	"stage_entered": {"group": "flow", "color": Palette.SAND, "shape": "chevron", "sound": "stinger_stage", "hud": "Stage {stage}", "objective": "Break the Warden at the beacon ({distance} m). Punch {punch} / plating {plating}. {hint}", "priority": 3},
	"stage_cleared": {"group": "flow", "color": Palette.AMBER, "shape": "star", "sound": "stinger_clear", "hud": "Stage {stage} clear", "objective": "", "priority": 3},
	"run_ended": {"group": "flow", "color": Palette.AMBER, "shape": "star", "sound": "stinger_run_end", "hud": "Run complete", "objective": "", "priority": 3},
	"beacon_charge_changed": {"group": "flow", "color": Palette.ARC, "shape": "ring", "sound": "beacon_hum", "hud": "", "objective": "Warden {percent}% broken. Punch {punch} / plating {plating}. {hint}", "priority": 1},
	"warden_sighted": {"group": "flow", "color": Palette.HAZARD, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"warden_engaged": {"group": "flow", "color": Palette.HAZARD, "shape": "cross", "sound": "warden_theme_in", "hud": "The Warden wakes", "objective": "", "priority": 2},
	"stage_content_cleared": {"group": "flow", "color": Palette.SAND, "shape": "none", "sound": "stage_fade", "hud": "", "objective": "", "priority": 0},
	"beacon_unsealed": {"group": "flow", "color": Palette.AMBER, "shape": "star", "sound": "stinger_unseal", "hud": "", "objective": "Charge the beacon", "priority": 3},
	"quick_break": {"group": "economy", "color": Palette.AMBER, "shape": "star", "sound": "found_chime", "hud": "", "objective": "", "priority": 1},
	"scrap_collected": {"group": "economy", "color": Palette.AMBER, "shape": "square", "sound": "scrap_tick", "hud": "", "objective": "", "priority": 1},
	"cogs_collected": {"group": "economy", "color": Palette.AMBER, "shape": "square", "sound": "cog_tick", "hud": "", "objective": "", "priority": 1},
	"part_gained": {"group": "economy", "color": Palette.AMBER, "shape": "diamond", "sound": "part_get", "hud": "+ {part}", "objective": "", "priority": 2},
	"part_surplus": {"group": "economy", "color": Palette.LEDGER_CREAM, "shape": "diamond", "sound": "", "hud": "", "objective": "", "priority": 2},
	"hunt_closed": {"group": "economy", "color": Palette.BRASS, "shape": "none", "sound": "chunk_low", "hud": "", "objective": "", "priority": 2},
	"panel_gained": {"group": "economy", "color": Palette.SAND, "shape": "square", "sound": "panel_ratchet", "hud": "", "objective": "", "priority": 1},
	"player_blow": {"group": "combat", "color": Palette.HAZARD, "shape": "arrow", "sound": "blow_taken_1", "hud": "", "objective": "", "priority": 1},
	"blow_glanced": {"group": "combat", "color": Palette.SAND, "shape": "arrow", "sound": "blow_slid", "hud": "", "objective": "", "priority": 1},
	"player_hit": {"group": "combat", "color": Palette.RUST, "shape": "burst", "sound": "hurt", "hud": "", "objective": "", "priority": 2},
	"death_averted": {"group": "combat", "color": Palette.ARC, "shape": "star", "sound": "spare_frame", "hud": "Spare Frame used", "objective": "", "priority": 3},
	"escape_window": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"player_died": {"group": "combat", "color": Palette.RUST, "shape": "cross", "sound": "death", "hud": "Scrapped", "objective": "", "priority": 3},
	"enemy_killed": {"group": "combat", "color": Palette.COPPER, "shape": "burst", "sound": "kill_pop", "hud": "", "objective": "", "priority": 1},
	"milestone_won": {"group": "event", "color": Palette.AMBER, "shape": "star", "sound": "stinger_milestone", "hud": "{event} won", "objective": "", "priority": 3},
	"heft_class_changed": {"group": "economy", "color": Palette.AMBER, "shape": "star", "sound": "class_up", "hud": "Heft {class}", "objective": "", "priority": 3},
	"weight_lifted": {"group": "economy", "color": Palette.AMBER, "shape": "star", "sound": "class_up", "hud": "", "objective": "", "priority": 1},
	"heft_class_dropped": {"group": "economy", "color": Palette.RUST, "shape": "chevron", "sound": "class_down", "hud": "Heft {class}", "objective": "", "priority": 2},
	"scrap_lost": {"group": "economy", "color": Palette.RUST, "shape": "cross", "sound": "scrap_rip", "hud": "Chase your scrap", "objective": "", "priority": 2},
	"core_gained": {"group": "economy", "color": Palette.AMBER, "shape": "core", "sound": "core_socket", "hud": "Gates may offer rares", "objective": "", "priority": 3},
	"synergy_discovered": {"group": "economy", "color": Palette.AMBER, "shape": "star", "sound": "synergy_fanfare", "hud": "Synergy {name}", "objective": "", "priority": 3},
	"interaction_found": {"group": "event", "color": Palette.SANDSTONE, "shape": "diamond", "sound": "found_chime", "sound_next": "found_twinkle", "hud": "", "objective": "", "priority": 1},
	"jumped": {"group": "movement", "color": Palette.SAND, "shape": "chevron", "sound": "hop", "hud": "", "objective": "", "priority": 1},
	"boosted": {"group": "movement", "color": Palette.AMBER, "shape": "arrow", "sound": "boost_whoosh", "hud": "", "objective": "", "priority": 1},
	"dashed": {"group": "movement", "color": Palette.AMBER, "shape": "arrow", "sound": "dash_whoosh", "hud": "", "objective": "", "priority": 1},
	"landed": {"group": "movement", "color": Palette.SANDSTONE, "shape": "ring", "sound": "land_thud", "hud": "", "objective": "", "priority": 1},
	"bumped": {"group": "movement", "color": Palette.SANDSTONE, "shape": "burst", "sound": "land_thud", "hud": "", "objective": "", "priority": 1},
	"slammed": {"group": "movement", "color": Palette.AMBER, "shape": "ring", "sound": "core_slam", "hud": "", "objective": "", "priority": 1},
	"carved": {"group": "movement", "color": Palette.AMBER, "shape": "arrow", "sound": "carve_release", "hud": "", "objective": "", "priority": 1},
	"grapple_fired": {"group": "movement", "color": ClassDef.SABLE_COLOR, "shape": "diamond", "sound": "grapple_clink", "hud": "", "objective": "", "priority": 1},
	"grapple_released": {"group": "movement", "color": Palette.SAND, "shape": "none", "sound": "grapple_release", "hud": "", "objective": "", "priority": 1},
	"hook_thrown_empty": {"group": "movement", "color": Palette.SAND, "shape": "none", "sound": "hook_throw", "hud": "", "objective": "", "priority": 1},
	"hook_went_slack": {"group": "movement", "color": Palette.SAND, "shape": "none", "sound": "hook_slack", "hud": "", "objective": "", "priority": 1},
	"mounted": {"group": "movement", "color": Palette.AMBER, "shape": "square", "sound": "pylon_plant", "hud": "", "objective": "", "priority": 1},
	"dismounted": {"group": "movement", "color": Palette.AMBER, "shape": "arrow", "sound": "pylon_eject", "hud": "", "objective": "", "priority": 1},
	"enemy_spawned": {"group": "combat", "color": Palette.RUST, "shape": "chevron", "sound": "enemy_arrive", "hud": "", "objective": "", "priority": 1},
	"enemy_struck": {"group": "combat", "color": Palette.COPPER, "shape": "burst", "sound": "hit_thwack", "hud": "", "objective": "", "priority": 1},
	"shot_fired": {"group": "combat", "color": Palette.ARC, "shape": "bar", "sound": "weapon_zap", "hud": "", "objective": "", "priority": 1},
	"special_used": {"group": "combat", "color": Palette.ARC, "shape": "star", "sound": "special_fire", "hud": "", "objective": "", "priority": 2},
	"strike_deflected": {"group": "combat", "color": Palette.SAND, "shape": "square", "sound": "clank", "hud": "", "objective": "", "priority": 1},
	"reward_offered": {"group": "economy", "color": Palette.AMBER, "shape": "diamond", "sound": "gates_open", "hud": "", "objective": "Roll through a prize arch", "priority": 3},
	"reward_chosen": {"group": "economy", "color": Palette.AMBER, "shape": "diamond", "sound": "gate_through", "hud": "Took {part}", "objective": "Hold your line", "priority": 3},
	"element_resolved": {"group": "event", "color": Palette.ARC, "shape": "wave", "sound": "element_resolved", "hud": "", "objective": "", "priority": 1},
	"event_announced": {"group": "event", "color": Palette.HAZARD, "shape": "wave", "sound": "klaxon", "hud": "{event} incoming", "objective": "", "priority": 3},
	"event_started": {"group": "event", "color": Palette.HAZARD, "shape": "wave", "sound": "event_start", "hud": "{event}", "objective": "", "priority": 2},
	"event_ended": {"group": "event", "color": Palette.VERDIGRIS, "shape": "wave", "sound": "event_end", "hud": "{event} lost", "objective": "", "priority": 2},
	"event_progress": {"group": "event", "color": Palette.VERDIGRIS, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"table_shot": {"group": "event", "color": Palette.LEDGER_CREAM, "shape": "chevron", "sound": "special_fire", "hud": "", "objective": "", "priority": 1},
	"table_phase": {"group": "event", "color": Palette.LEDGER_CREAM, "shape": "ring", "sound": "special_fire", "hud": "", "objective": "", "priority": 1},
	"table_rises": {"group": "event", "color": Palette.LEDGER_CREAM, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"table_chain_ended": {"group": "economy", "color": Palette.LEDGER_CREAM, "shape": "none", "sound": "ultimate_land", "hud": "", "objective": "", "priority": 0},
	"table_throw_paid": {"group": "economy", "color": Palette.LEDGER_CREAM, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"table_piece_paid": {"group": "economy", "color": Palette.LEDGER_CREAM, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"table_move": {"group": "event", "color": Palette.ARC, "shape": "chevron", "sound": "special_fire", "hud": "", "objective": "", "priority": 0},
	"launched": {"group": "flow", "color": Palette.AMBER, "shape": "arrow", "sound": "launch_roar", "hud": "", "objective": "Hold your line", "priority": 3},
	"pressure_changed": {"group": "event", "color": Palette.RUST, "shape": "wave", "sound": "music_pressure", "hud": "", "objective": "", "priority": 0},
	"boss_arena_entered": {"group": "event", "color": Palette.BRASS, "shape": "star", "sound": "boss_arena_in", "hud": "Admiral Brindle", "objective": "Break Brindle's Requisition. Punch {punch} / hull plating {plating}.", "priority": 3},
	"boss_phase_changed": {"group": "event", "color": Palette.BRASS, "shape": "chevron", "sound": "boss_phase", "hud": "{name}", "objective": "", "priority": 3},
	"boss_attack_telegraphed": {"group": "combat", "color": Palette.BRASS, "shape": "chevron", "sound": "boss_telegraph", "hud": "", "objective": "", "priority": 2},
	"fight_phase_changed": {"group": "event", "color": Palette.BRASS, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"attack_cued": {"group": "combat", "color": Palette.BRASS, "shape": "chevron", "sound": "ratchet_cue", "hud": "", "objective": "", "priority": 2},
	"boss_weak_point_hit": {"group": "combat", "color": Palette.BRASS, "shape": "burst", "sound": "boss_weak_hit", "hud": "", "objective": "", "priority": 1},
	"boss_reeled": {"group": "economy", "color": Palette.AMBER, "shape": "square", "sound": "scrap_tick", "hud": "", "objective": "", "priority": 1},
	"quiet_scene": {"group": "flow", "color": Palette.BRASS, "shape": "none", "sound": "", "hud": "", "objective": "", "priority": 0},
	"boss_spoke": {"group": "flow", "color": Palette.BRASS, "shape": "none", "sound": "", "hud": "", "objective": "", "priority": 0},
	"boss_defeated": {"group": "flow", "color": Palette.BRASS, "shape": "star", "sound": "stinger_boss_defeated", "hud": "", "objective": "", "priority": 3},
	"threat_rose": {"group": "event", "color": Palette.RUST, "shape": "chevron", "sound": "threat_up", "hud": "Threat rising", "objective": "", "priority": 2},
	"enemy_rebounded": {"group": "combat", "color": Palette.SAND, "shape": "chevron", "sound": "shell_spring", "sound_next": "rebound_spring_snap", "hud": "", "objective": "", "priority": 1},
	"enemy_pinned": {"group": "combat", "color": Palette.COPPER, "shape": "burst", "sound": "hit_thwack", "sound_next": "pin_double_thwack", "hud": "", "objective": "", "priority": 1},
	"enemy_walled": {"group": "combat", "color": Palette.SANDSTONE, "shape": "burst", "sound": "land_thud", "hud": "", "objective": "", "priority": 1},
	"pack_offshift": {"group": "combat", "color": Palette.SANDSTONE, "shape": "ring", "sound": "offshift_sit", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"pack_idle": {"group": "combat", "color": Palette.SANDSTONE, "shape": "ring", "sound": "scrap_tick", "sound_next": "", "hud": "", "objective": "", "priority": 0},
	"pack_work": {"group": "combat", "color": Palette.SANDSTONE, "shape": "ring", "sound": "ui_tick", "sound_next": "", "hud": "", "objective": "", "priority": 0},
	"rail_fell": {"group": "event", "color": Palette.SANDSTONE, "shape": "bar", "sound": "destructible_steel", "hud": "", "objective": "", "priority": 1},
	"caisson_knock": {"group": "combat", "color": Palette.HAZARD, "shape": "ring", "sound": "fleet_anvil", "hud": "", "objective": "", "priority": 1},
	"caisson_roof": {"group": "combat", "color": Palette.HAZARD, "shape": "ring", "sound": "cave_in_rumble", "hud": "", "objective": "", "priority": 1},
	"heat_laid": {"group": "flow", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"crews_laid": {"group": "flow", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"great_ball_rolls": {"group": "flow", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"prizes_hung": {"group": "flow", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"bells_hung": {"group": "flow", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"sidings_laid": {"group": "flow", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"enemy_fell": {"group": "combat", "color": Palette.SANDSTONE, "shape": "burst", "sound": "land_thud", "hud": "", "objective": "", "priority": 1},
	"enemy_ringed_out": {"group": "combat", "color": Palette.COPPER, "shape": "arrow", "sound": "near_whoosh", "sound_next": "ring_out_fall", "hud": "", "objective": "", "priority": 1},
	"vault_kicked": {"group": "movement", "color": ClassDef.SABLE_COLOR, "shape": "ring", "sound": "pylon_eject", "sound_next": "sable_octave_leap", "hud": "", "objective": "", "priority": 1},
	"gauge_charging": {"group": "combat", "color": Palette.SAND, "shape": "ring", "sound": "beacon_hum", "sound_next": "motif_accumulate", "hud": "", "objective": "", "priority": 1},
	"gauge_released": {"group": "combat", "color": Palette.SAND, "shape": "star", "sound": "found_chime", "sound_next": "motif_release", "hud": "", "objective": "", "priority": 1},
	"gauge_cancelled": {"group": "combat", "color": Palette.SAND, "shape": "cross", "sound": "ui_tick", "sound_next": "gauge_dry_click", "hud": "", "objective": "", "priority": 1},
	"sprint_started": {"group": "movement", "color": ClassDef.RIVET_COLOR, "shape": "chevron", "sound": "boost_whoosh", "sound_next": "rivet_hat_roll", "hud": "", "objective": "", "priority": 1},
	"cc_ignored": {"group": "combat", "color": ClassDef.RIVET_COLOR, "shape": "chevron", "sound": "tenacity_choke", "sound_next": "rivet_cymbal_choke", "hud": "", "objective": "", "priority": 1},
	"cloak_started": {"group": "combat", "color": ClassDef.KEST_COLOR, "shape": "burst", "sound": "stage_fade", "sound_next": "kest_muffled_thump", "hud": "", "objective": "", "priority": 1},
	"cloak_broken": {"group": "combat", "color": ClassDef.KEST_COLOR, "shape": "burst", "sound": "shatter", "sound_next": "kest_snare_crack", "hud": "", "objective": "", "priority": 1},
	"sticky_detonated": {"group": "combat", "color": ClassDef.KEST_COLOR, "shape": "burst", "sound": "slam_boom", "sound_next": "bomb_blast_1", "hud": "", "objective": "", "priority": 1},
	"rocket_jumped": {"group": "movement", "color": ClassDef.KEST_COLOR, "shape": "burst", "sound": "boost_whoosh", "sound_next": "kest_blast_lift", "hud": "", "objective": "", "priority": 1},
	"blink_used": {"group": "movement", "color": ClassDef.KEST_COLOR, "shape": "burst", "sound": "dash_whoosh", "sound_next": "kest_blink_thump", "hud": "", "objective": "", "priority": 1},
	"arc_slammed": {"group": "movement", "color": ClassDef.SABLE_COLOR, "shape": "ring", "sound": "zap_hum", "sound_next": "sable_root_fifth", "hud": "", "objective": "", "priority": 1},
	"skid_smashed": {"group": "movement", "color": ClassDef.RIVET_COLOR, "shape": "chevron", "sound": "rivet_skid_plate", "sound_next": "rivet_snare_flam", "hud": "", "objective": "", "priority": 1},
	"demo_slammed": {"group": "movement", "color": ClassDef.KEST_COLOR, "shape": "burst", "sound": "kest_demo_knock", "sound_next": "kest_falling_triad", "hud": "", "objective": "", "priority": 1},
	"hold_started": {"group": "combat", "color": Palette.HAZARD, "shape": "bar", "sound": "hold_pit", "sound_next": "hold_by_kind", "hud": "", "objective": "", "priority": 1},
	"hung_machine_ended": {"group": "combat", "color": Palette.SAND, "shape": "burst", "sound": "zipline_snap", "hud": "", "objective": "", "priority": 1},
	"hold_broken": {"group": "combat", "color": Palette.SAND, "shape": "burst", "sound": "shatter", "sound_next": "class_break", "hud": "", "objective": "", "priority": 1},
	"hold_ended": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"tenacity_gained": {"group": "combat", "color": Palette.SAND, "shape": "square", "sound": "tenacity_choke", "hud": "", "objective": "", "priority": 1},
	"pack_arrived": {"group": "event", "color": Palette.HAZARD, "shape": "diamond", "sound": "fleet_motif", "sound_next": "faction_arrival", "icon": "fac_fleet", "hud": "", "objective": "", "priority": 2},
	"shield_vaulted": {"group": "movement", "color": Palette.SAND, "shape": "chevron", "sound": "pylon_eject", "sound_next": "rebound_spring_snap", "hud": "", "objective": "", "priority": 1},
	"vent_charging": {"group": "event", "color": Palette.HAZARD, "shape": "ring", "sound": "reactor_tick", "hud": "", "objective": "", "priority": 1},
	"vent_erupted": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "reactor_erupt", "hud": "", "objective": "", "priority": 2},
	"swarm_scattered": {"group": "combat", "color": Palette.SAND, "shape": "burst", "sound": "swarm_scatter", "hud": "", "objective": "", "priority": 1},
	"mind_adapted": {"group": "combat", "color": Palette.HAZARD, "shape": "ring", "sound": "mind_sable", "sound_next": "mind_quote", "hud": "", "objective": "", "priority": 2},
	"weak_point_opened": {"group": "combat", "color": Palette.ANCIENT, "shape": "core", "sound": "beacon_hum", "hud": "", "objective": "", "priority": 1},
	"tree_offered": {"group": "economy", "color": Palette.SAND, "shape": "diamond", "sound": "found_chime", "sound_next": "motif_fork", "hud": "", "objective": "", "priority": 1},
	"tree_picked": {"group": "economy", "color": Palette.SAND, "shape": "diamond", "sound": "part_get", "sound_next": "motif_pick", "hud": "", "objective": "", "priority": 1},
	"world_fact": {"group": "event", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"near_miss": {"group": "combat", "color": Palette.AMBER, "shape": "chevron", "sound": "near_whoosh", "hud": "", "objective": "", "priority": 1},
	"machine_passed": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "near_whoosh", "hud": "", "objective": "", "priority": 0},
	"moment_seen": {"group": "flow", "color": Palette.AMBER, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"interact_armed": {"group": "event", "color": Palette.AMBER, "shape": "ring", "sound": "ui_tick", "hud": "", "objective": "", "priority": 1},
	"field_tool": {"group": "event", "color": Palette.AMBER, "shape": "ring", "sound": "field_tool", "hud": "", "objective": "", "priority": 1},
	"interact_fired": {"group": "event", "color": Palette.AMBER, "shape": "burst", "sound": "found_chime", "hud": "", "objective": "", "priority": 1},
	"ambush_ended": {"group": "combat", "color": Palette.HAZARD, "shape": "cross", "sound": "event_end", "hud": "", "objective": "", "priority": 2},
	"bet_resolved": {"group": "economy", "color": Palette.COPPER, "shape": "star", "sound": "clank", "hud": "", "objective": "", "priority": 2},
	"activity_done": {"group": "event", "color": Palette.AMBER, "shape": "diamond", "sound": "found_chime", "hud": "", "objective": "", "priority": 1},
	"line_state_changed": {"group": "movement", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"verb_failed": {"group": "movement", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "sound_next": "verb_fail", "hud": "", "objective": "", "priority": 0},
	"prompt_shown": {"group": "movement", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"cause_armed": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"cause_fired": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"drop_landed": {"group": "movement", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "sound_next": "drop_thud", "hud": "", "objective": "", "priority": 1},
	"missed_drop": {"group": "movement", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "sound_next": "drop_whiff", "hud": "", "objective": "", "priority": 1},
	"evolution_fired": {"group": "economy", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "sound_next": "evolution_fired", "hud": "", "objective": "", "priority": 1},
	"posture_changed": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "drop_landing", "hud": "", "objective": "", "priority": 0},
	"core_loaded": {"group": "combat", "color": Palette.ANCIENT, "shape": "core", "sound": "lock_tick", "sound_next": "line_load", "hud": "", "objective": "", "priority": 1},
	"slot_selected": {"group": "combat", "color": Palette.SAND, "shape": "square", "sound": "ui_tick", "hud": "", "objective": "", "priority": 1},
	"slot_cast": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"line_skill_loaded": {"group": "combat", "color": Palette.SAND, "shape": "ring", "sound": "lock_tick", "sound_next": "line_load", "hud": "", "objective": "", "priority": 1},
	"line_skill_fired": {"group": "combat", "color": Palette.SAND, "shape": "burst", "sound": "line_bite", "sound_next": "motif_line", "hud": "", "objective": "", "priority": 1},
	"line_skill_expired": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "dry_tick", "hud": "", "objective": "", "priority": 1},
	"crew_called": {"group": "combat", "color": Palette.ARC, "shape": "none", "sound": "clip_tally", "hud": "", "objective": "", "priority": 1},
	"crew_joined": {"group": "combat", "color": Palette.ARC, "shape": "none", "sound": "plate_tally", "hud": "", "objective": "", "priority": 1},
	"machine_thrown": {"group": "combat", "color": Palette.ARC, "shape": "arrow", "sound": "throw_plain", "hud": "", "objective": "", "priority": 1},
	"machine_loaded": {"group": "combat", "color": Palette.SAND, "shape": "ring", "sound": "clank", "hud": "", "objective": "", "priority": 1},
	"active_fired": {"group": "combat", "color": Palette.AMBER, "shape": "burst", "sound": "active_scrap_rocket", "hud": "", "objective": "", "priority": 1},
	"active_heat": {"group": "combat", "color": Palette.AMBER, "shape": "burst", "sound": "active_cutting_torch_heat", "hud": "", "objective": "", "priority": 1},
	"ultimate_ready": {"group": "combat", "color": Palette.ARC, "shape": "ring", "sound": "found_chime", "sound_next": "ultimate_ready", "hud": "", "objective": "", "priority": 1},
	"ultimate_started": {"group": "combat", "color": Palette.ARC, "shape": "lane", "sound": "launch_roar", "hud": "", "objective": "", "priority": 1},
	"ultimate_peak": {"group": "combat", "color": Palette.ARC, "shape": "star", "sound": "special_fire", "sound_next": "motif_stinger", "hud": "", "objective": "", "priority": 1},
	"ultimate_landed": {"group": "combat", "color": Palette.AMBER, "shape": "burst", "sound": "ultimate_land", "hud": "", "objective": "", "priority": 1},
	"ultimate_cancelled": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "dry_tick", "hud": "", "objective": "", "priority": 1},
	"special_broken": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"radio_take_found": {"group": "flow", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"relay_stake_paid": {"group": "event", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"maker_set_completed": {"group": "economy", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"overflow_cashed": {"group": "combat", "color": Palette.SAND, "shape": "none", "sound": "overflow_cash_1", "hud": "", "objective": "", "priority": 0},
	"trade_taken": {"group": "event", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"hunt_opened": {"group": "economy", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"hunt_locked": {"group": "economy", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"hung_machine_passed": {"group": "event", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
}

# Silent on purpose: each of these makes its own sound or takes sound away.
const SILENT := {
	"boss_spoke": "the caller's bubble speaks the line in its own voice (moss_bubble.gd)",
	"quiet_scene": "it takes music and room tone away for a scene (audio.gd set_stillness)",
	"part_surplus": "its card sounds as it comes up (presentation.gd _on_part_surplus), the cogs as they are paid",
}
const GRAMMAR_SIGNALS := ["prompt_shown", "escape_window", "slot_selected", "slot_cast", "line_skill_expired",
	"special_broken", "radio_take_found", "relay_stake_paid", "maker_set_completed", "trade_taken", "moment_seen",
	"hunt_opened", "hunt_locked", "hung_machine_passed", "boss_spoke"]

const JUICE := {
	"enemy_struck": {"stop_ms": 10.0, "stop_per_damage": 0.4, "stop_min_ms": 12.0, "stop_cap_ms": 40.0,
		"crit": {"stop_mult": 1.4, "shake": 0.22, "color": Palette.BRASS, "sound": "crit_ping",
			"fx": {"crit_core": 24, "crit_halo": 24}},
		"heavy": {"stop_add_ms": 10.0, "kick": 0.45, "dust": 12}, "fx": {"spark_core": 16, "spark_halo": 16}},
	"enemy_rebounded": {"kick": 0.55, "shake": 0.35, "dust": 14},
	"enemy_killed": {"debris": 10, "fx": {"kill_shards": 16}, "chain_ms": 1500, "chain_cap": 7, "multi_ms": 90, "pips": 8},
	"scrap_collected": {"chain_ms": 1000, "chain_cap": 9, "pulse": 0.05, "pulse_cap": 0.16},
	"armor_reclaim": {"chain_ms": 900, "chain_cap": 7},
	"part_gained": {"fountain": 18, "element": {"frost": Palette.ANCIENT, "arc": Palette.ARC, "kinetic": Palette.SAND}},
	"core_gained": {"fountain": 24},
	"shot_fired": {"weapons": {"rapid_laser": {"kick": 0.05, "recoil": 0.04}, "arc_caster": {"kick": 0.12, "recoil": 0.08},
			"pylon_turret": {"kick": 0.08, "recoil": 0.0}, "sticky_charge": {"kick": 0.16, "recoil": 0.12},
			"claw_sweep": {"kick": 0.14, "recoil": 0.10}, "forked_lead": {"kick": 0.10, "recoil": 0.06},
			"gather_plate": {"kick": 0.06, "recoil": 0.04}, "link_clips": {"kick": 0.07, "recoil": 0.05},
			"balance_due": {"kick": 0.10, "recoil": 0.08}, "cannon_lane": {"kick": 0.2, "recoil": 0.14}},
		"throw": {"sound": "dash_whoosh", "pitch": 1.5, "db": -4.0}, "stick": {"sound": "grapple_clink", "pitch": 0.7}},
	"sticky_detonated": {"punch_fov": 3.0, "punch_per_enemy": 1.5, "punch_cap": 10.0, "debris": 12, "dust": 14, "shake": 0.35,
		"near_m": 6.0, "near_kick": 0.6},
	"rocket_jumped": {"kick": 0.8, "punch_fov": 8.0, "squash": 0.35},
	"near_miss": {"punch_fov": -5.0, "grace_ms": 250},
	"player_hit": {"squash": 0.18, "color": Palette.HAZARD,
		# A big marked hit: a knock from the side it came from and armour flying off.
		"big_kick": 0.8, "big_shards": 18},
	"scrap_lost": {"pulse": -0.22},
	"beacon_unsealed": {"punch_fov": 9.0},
	"quick_break": {"fountain": 28, "rise": 7.0},
	"rolling": {"fx": {"roll_dust": 90}, "min_speed": 9.0},
	"slammed": {"fx": {"slam_ring": 48, "slam_dust": 24}},
	"harpoon_bit": {"fx": {"latch_ring": 24, "latch_halo": 24, "latch_pulse": 12}},
	"surge_burst": {"fx": {"crack_debris": 28, "slam_dust": 14}},
	"surge_loose": {"fx": {"slam_dust": 14}},
	"cage_side_torn": {"fx": {"brass_spark": 14}},
	"cage_side_sticks": {"fx": {"crack_debris": 14, "slam_dust": 10}},
	"pigs_loose": {"fx": {"slam_dust": 14}},
	"rake_load_landed": {"fx": {"crack_debris": 28, "slam_dust": 14}},
	"fuel_drum_blew": {"fx": {"crack_debris": 14, "slam_dust": 10}},
	"timbers_gone": {"fx": {"crack_debris": 28, "slam_dust": 14}},
	"rogue_beaten_off": {"fx": {"crack_debris": 28, "steel_spark": 10}},
	"mind_blocked": {"fx": {"steel_spark": 10}},
	"mind_plate": {"fx": {"slam_dust": 14}},
	"wall_crumbled": {"fx": {"crack_debris": 28, "slam_dust": 14}},
	"tank_burst": {"fx": {"crack_debris": 16, "slam_dust": 12}},
	"off_shift_bumped": {"fx": {"slam_dust": 6}},
	"trestle_wrecked": {"fx": {"timber_dust": 8}},
	"trestle_cracked": {"fx": {"crack_debris": 14, "slam_dust": 18}},
	# How it goes sets how high and how loud, what it is made of sets the sound (prop_goods.gd).
	"prop_kicked": {"moves": {"fly": {"pitch": [1.35, 1.1], "db": -9.0, "dust": 8},
			"tip": {"pitch": [1.1, 0.95], "db": -7.0, "dust": 10},
			"shove": {"pitch": [0.95, 0.8], "db": -6.0, "dust": 12},
			"knock": {"pitch": [0.75, 0.6], "db": -5.0, "dust": 14},
			"swing": {"pitch": [1.2, 1.0], "db": -11.0, "dust": 4},
			"still": {"pitch": [0.9, 0.75], "db": -10.0, "dust": 6}},
		"stuffs": {"wood": {"sound": "destructible_wood", "pitch": 1.0, "db": 0.0},
			"stone": {"sound": "destructible_rock", "pitch": 1.0, "db": 0.0},
			"tin": {"sound": "clank", "pitch": 1.25, "db": 0.0},
			"iron": {"sound": "clank", "pitch": 0.85, "db": 0.0},
			"glass": {"sound": "destructible_glass", "pitch": 1.0, "db": -2.0},
			"soft": {"sound": "land_thud", "pitch": 1.1, "db": -1.0}}},
	"scene_struck": {"min_speed": 4.0, "full_speed": 30.0,
		"ring": {"sound": "bay_bell_ring", "pitch": 1.0, "db": [-8.0, 0.0]},
		"roll": {"sound": "destructible_wood", "pitch": 0.75, "db": [-12.0, -5.0]},
		"spin": {"sound": "clank", "pitch": 1.4, "db": [-12.0, -5.0]},
		"snap": {"sound": "land_thud", "pitch": 1.3, "db": [-14.0, -8.0]}},
	"prop_heaved": {"full_speed": 24.0, "near_m": 30.0,
		"up": {"iron": "destructible_steel", "tin": "destructible_steel", "stone": "destructible_masonry", "soft": "land_thud", "wood": "destructible_timber", "db": [-9.0, -4.0], "pitch": [0.95, 0.8],
			"shake": 0.12, "fx": {"slam_dust": 14}},
		"down": {"iron": "chain_crash", "tin": "chain_crash", "stone": "destructible_rock", "soft": "land_thud", "wood": "prop_crew_collapse", "db": [-14.0, -4.0], "pitch": [1.0, 0.75],
			"shake": 0.2, "fx": {"slam_dust": 24, "crack_debris": 12}}},
	"bumped": {"min_speed": 9.0, "full_speed": 30.0, "squash": 0.34, "kick": 0.45, "shake": 0.3, "shake_from": 0.5,
		"db": [-10.0, 1.0], "pitch": [1.2, 0.8], "fx": {"slam_dust": 18, "crack_debris": 12}},
	"enemy_walled": {"min_speed": 8.0, "full_speed": 30.0, "shake": 0.14, "near_m": 14.0,
		"db": [-12.0, -2.0], "pitch": [1.05, 0.75], "fx": {"slam_dust": 12, "crack_debris": 8}},
	"enemy_fell": {"min_speed": 6.0, "full_speed": 24.0, "db": [-10.0, 2.0], "pitch": [1.05, 0.7], "fx": {"slam_dust": 12, "crack_debris": 6}},
	"sticky_stuck": {"fx": {"spark_core": 8, "spark_halo": 8}},
	"breach_opened": {"fx": {"dig_debris": 10, "dig_dust": 12}, "low": {"dig_debris": 4, "dig_dust": 5}},
	"cache_spent": {"fx": {"cache_ember": 24, "cache_wisp": 6}},
	"net_caught": {"fx": {"net_dust": 14}},
	"thermal_ride": {"motes": [9, 27], "streaks": [6, 18]},
}
const IMPACT_FIELDS := ["knock", "lift", "stop", "shake", "react"]
const IMPACT := {
	"runner": {"knock": 3.0, "lift": 0.25, "stop": "none", "shake": 0.0, "react": "flinch"},
	"arc": {"knock": 5.0, "lift": 0.25, "stop": "none", "shake": 0.0, "react": "flinch"},
	"turret": {"knock": 6.0, "lift": 0.25, "stop": "none", "shake": 0.0, "react": "flinch"},
	"sticky": {"knock": 26.0, "lift": 0.4, "stop": "hit", "shake": 0.1, "react": "launch"},
	"line": {"knock": 28.0, "lift": 0.5, "stop": "hit", "shake": 0.1, "react": "launch"},
	"burst": {"knock": 24.0, "lift": 0.4, "stop": "hit", "shake": 0.1, "react": "launch"},
	"spill": {"knock": 12.0, "lift": 0.3, "stop": "hit", "shake": 0.1, "react": "stagger"},
	"overdrive": {"knock": 34.0, "lift": 0.5, "stop": "hit", "shake": 0.1, "react": "launch"},
	"proc": {"knock": 8.0, "lift": 0.3, "stop": "hit", "shake": 0.1, "react": "stagger"},
	"ram": {"knock": 24.0, "lift": 0.35, "stop": "heavy", "shake": 0.3, "react": "launch"},
	"slam": {"knock": 26.0, "lift": 0.5, "stop": "heavy", "shake": 0.3, "react": "launch"},
	"stomp": {"knock": 7.0, "lift": 0.0, "stop": "heavy", "shake": 0.3, "react": "stagger"},
	"claw": {"knock": 8.0, "lift": 0.3, "stop": "hit", "shake": 0.1, "react": "stagger"},
	"clamp": {"knock": 10.0, "lift": 0.1, "stop": "hit", "shake": 0.1, "react": "stagger"},
	"ledger": {"knock": 6.0, "lift": 0.2, "stop": "hit", "shake": 0.05, "react": "stagger"},
	"flail": {"knock": 14.0, "lift": 0.3, "stop": "hit", "shake": 0.15, "react": "launch"},
	"cannon": {"knock": 9.0, "lift": 0.25, "stop": "hit", "shake": 0.15, "react": "stagger"},
	"rocket": {"knock": 14.0, "lift": 0.3, "stop": "hit", "shake": 0.08, "react": "stagger"},
	"lance": {"knock": 8.0, "lift": 0.3, "stop": "hit", "shake": 0.1, "react": "stagger"},
	"debris": {"knock": 0.0, "lift": 0.0, "stop": "none", "shake": 0.0, "react": "flinch"},
}
const REACTIONS := {
	"flinch": {"angle": 10.0, "rise": 0.03, "hold": 0.0, "recover": 0.09, "overshoot": 0.0, "tumble": 0.0, "limit": 0.15},
	"stagger": {"angle": 28.0, "rise": 0.05, "hold": 0.07, "recover": 0.24, "overshoot": 0.18, "tumble": 0.0, "limit": 0.45},
	"launch": {"angle": 65.0, "rise": 0.05, "hold": 0.0, "recover": 0.18, "overshoot": 0.0, "tumble": 220.0, "limit": 0.9},
	"jolt": {"angle": 18.0, "rise": 0.03, "hold": 0.0, "recover": 0.19, "overshoot": 0.0, "tumble": 0.0, "limit": 0.25},
	"rock": {"angle": 15.5, "rise": 0.02, "hold": 0.045, "recover": 0.08, "overshoot": 0.0, "tumble": 0.0, "limit": 0.15},
	"rattle": {"angle": 12.0, "rise": 0.02, "hold": 0.0, "recover": 0.14, "overshoot": 0.0, "tumble": 0.0, "limit": 0.18},
	"reel": {"angle": 45.0, "rise": 0.06, "hold": 0.12, "recover": 0.7, "overshoot": 0.22, "tumble": 0.0, "limit": 0.9},
}
# What a weapon's hit does on top of its IMPACT shove. react: the pose it makes in place of the IMPACT row's, ""
# keeps that one. A quick gun rattles: each kick is over before its next shot lands. press: speed in m/s that each
# hit adds to a light machine's backward walk. slow: share of its walk a heavy machine loses while the hits come; with
# the shove on top, every gun leaves it about half. sparks: times as many as the plain hit, and as large by its root. reel_s: how long a heavy machine loses its step to a blast; it is
# shorter than the reel one sees, so a bomb never holds a machine off for as long as it looks.
const SHOT_FORCE := {
	"runner": {"react": "rattle", "press": 2.0, "slow": 0.5, "reel_s": 0.0},
	"arc": {"react": "jolt", "press": 1.5, "slow": 0.35, "sparks": 1.6, "reel_s": 0.0},
	"turret": {"react": "jolt", "press": 2.0, "slow": 0.4, "sparks": 1.2, "reel_s": 0.0},
	"ledger": {"react": "", "press": 1.5, "slow": 0.35, "sparks": 1.4, "reel_s": 0.0},
	"cannon": {"react": "", "press": 2.5, "slow": 0.35, "sparks": 1.8, "reel_s": 0.0},
	"sticky": {"react": "", "press": 0.0, "slow": 0.0, "reel_s": 0.7},
	"line": {"react": "", "press": 0.0, "slow": 0.0, "reel_s": 0.7},
	"burst": {"react": "", "press": 0.0, "slow": 0.0, "reel_s": 0.7},
	"rocket": {"react": "", "press": 0.0, "slow": 0.0, "reel_s": 0.5},
}
# How a body of a given weight takes it, lightest first. press: share of the added walk. hop: share of a
# hit's lift; at 0 the feet and the shadow under them stay down. twist, blast_twist: degrees the body turns when a shot or a blast hits it off its middle. rocks: the
# pose a gun's hit gives it instead of the gun's own. sway: degrees that pose is swung off the line of fire towards the
# unhit side, because a lean straight away from the player cannot be seen from the player's seat. slows: whether a
# gun's hits slow its walk.
const FORCE_CLASS := [
	{"id": "light", "upto": 1.7, "press": 1.0, "hop": 1.0, "twist": 30.0, "blast_twist": 60.0, "chips": 0.4, "reels": false, "rocks": "", "sway": 0.0, "slows": false},
	{"id": "middle", "upto": 2.5, "press": 0.5, "hop": 1.0, "twist": 24.0, "blast_twist": 40.0, "chips": 0.7, "reels": false, "rocks": "", "sway": 0.0, "slows": false},
	{"id": "heavy", "upto": INF, "press": 0.0, "hop": 0.0, "twist": 10.0, "blast_twist": 25.0, "chips": 1.0, "reels": true, "rocks": "rock", "sway": 55.0, "slows": true},
]
# A fully charged shot leans and turns a body this much further. It shoves and hurts no more for it.
const CHARGED_LEAN := 1.5
# Added-up shots stay under every speed that breaks an attack, and far under any ram or slam.
const PRESS_CAP := 3.0
const PRESS_DECAY := 5.0
# Pressed this hard, a machine takes no step of its own.
const PRESS_STOPS_WALK := 1.8
# A slowed machine has its full walk back this long after the last hit, and gets it back over the last SLOW_EASE.
const SLOW_S := 0.4
const SLOW_EASE := 0.1
# Only a walk is slowed. Anything faster is an attack on its way, and shots never take the force out of one.
const SLOW_UPTO := 8.0
# A machine that starts an attack catches itself this much faster, so its wind-up is not read as a reel.
const REEL_CATCH := 3.0
const IMPACT_STOPS := ["none", "hit", "heavy"]
const IMPACT_REACTS := ["flinch", "stagger", "launch", "jolt", "rattle", "rock", "reel"]
const IMPACT_FALLBACK := {"knock": 0.0, "lift": 0.0, "stop": "hit", "shake": 0.1, "react": "flinch"}

const STOP_GAP_MS := 90
const STOP_WINDOW_MS := 300
const STOP_WINDOW_BUDGET_MS := 60.0
const STOP_BUDGET_MS := 100.0
const STOP_PER_EXTRA_HIT_MS := 2.0

const WEIGHT := {
	"none": {"stop_ms": 0.0, "shake": 0.0, "kick": 0.0, "punch_fov": 0.0, "fx_scale": 0.8, "body": "", "body_st": 0.0},
	"hit": {"stop_ms": "hit", "shake": 0.1, "kick": 0.1, "punch_fov": 0.0, "fx_scale": 1.0, "body": "", "body_st": 0.0},
	"heavy": {"stop_ms": "heavy", "shake": 0.3, "kick": 0.45, "punch_fov": -4.0, "fx_scale": 1.4, "body": "womp", "body_st": 0.0},
	"massive": {"stop_ms": 55.0, "shake": 0.4, "kick": 0.6, "punch_fov": -6.0, "fx_scale": 1.9, "body": "chunk_low", "body_st": -12.0},
	"climax": {"stop_ms": 60.0, "shake": 0.5, "kick": 0.6, "punch_fov": 9.0, "fx_scale": 2.5, "body": "chunk_low", "body_st": -17.0},
}

const WEIGHTED := {
	"enemy_struck": {"rule": "strike", "allegiance": "player", "visual": ""},
	"enemy_killed": {"rule": "death_parts", "allegiance": "player", "visual": ""},
	"gauge_released": {"rule": "gauge", "allegiance": "player", "visual": ""},
	"player_hit": {"rule": "amount", "allegiance": "hostile", "visual": ""},
	"posture_changed": {"rule": "posture", "allegiance": "player", "visual": "spark_core"},
	"posture_break": {"class": "massive", "allegiance": "player", "visual": "spark_core"},
	"ultimate_landed": {"class": "massive", "allegiance": "player", "visual": ""},
	"boss_defeated": {"class": "climax", "allegiance": "player", "visual": ""},
	"boss_weak_point_hit": {"class": "heavy", "allegiance": "player", "visual": ""},
	"player_died": {"class": "massive", "allegiance": "hostile", "visual": ""},
	"slammed": {"class": "heavy", "allegiance": "player", "visual": ""},
	"sticky_detonated": {"class": "heavy", "allegiance": "player", "visual": ""},
	"enemy_rebounded": {"class": "heavy", "allegiance": "player", "visual": ""},
	"cloak_broken": {"class": "hit", "allegiance": "player", "visual": ""},
	"hold_broken": {"class": "hit", "allegiance": "player", "visual": ""},
	"swarm_scattered": {"class": "hit", "allegiance": "player", "visual": ""},
	"enemy_pinned": {"class": "hit", "allegiance": "player", "visual": ""},
	"enemy_ringed_out": {"class": "heavy", "allegiance": "player", "visual": ""},
	"arc_slammed": {"class": "none", "allegiance": "player", "visual": ""},
	"skid_smashed": {"class": "none", "allegiance": "player", "visual": ""},
	"demo_slammed": {"class": "none", "allegiance": "player", "visual": ""},
	"cloak_started": {"class": "none", "allegiance": "player", "visual": ""},
	"sprint_started": {"class": "none", "allegiance": "motion", "visual": ""},
	"cc_ignored": {"class": "none", "allegiance": "player", "visual": ""},
	"blink_used": {"class": "none", "allegiance": "motion", "visual": ""},
	"vault_kicked": {"class": "none", "allegiance": "motion", "visual": ""},
	# Nothing is struck here, a machine only stops working: its sound and no more.
	"pack_offshift": {"class": "none", "allegiance": "reward", "visual": ""},
}

const WEIGHT_EXEMPT := {
	"line_skill_fired": "The line skill's bite; its landed strike is enemy_struck.",
	"machine_loaded": "The ram that took it is enemy_struck; this only counts the load.",
	"crew_called": "The call's own cue; what the helpers strike is enemy_struck.",
	"crew_joined": "A helper gets up; it lands no hit.",
	"machine_thrown": "The throw's own cue; what the machine strikes on its way is enemy_struck.",
	"active_fired": "The active's launch cue; its landed strikes are enemy_struck.",
	"active_heat": "A building heat tick under the active's sound row; it lands no hit, its cut is enemy_struck.",
	"achievement_earned": "Reward and economy ladders own the cue; rewards never stop time.",
	"activity_done": "World, interaction and activity rows own their contextual glyph and sound.",
	"ambush_ended": "World, interaction and activity rows own their contextual glyph and sound.",
	"beacon_charge_changed": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"beacon_unsealed": "The beacon is a reward with no stop; the breaking strike is posture_break.",
	"bet_resolved": "World, interaction and activity rows own their contextual glyph and sound.",
	"boosted": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"boss_arena_entered": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"boss_attack_telegraphed": "Threat, windup and floor cues keep their committed geometry and sound; impact must not restyle them.",
	"boss_phase_changed": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"boss_reeled": "Reward and economy ladders own the cue; rewards never stop time. Its strike is enemy_struck.",
	"quiet_scene": "Clears display, music and room tone for a scene; nothing lands.",
	"boss_spoke": "The caller bubble speaks the line in its own voice; nothing lands.",
	"caisson_knock": "Threat, windup and floor cues keep their committed geometry and sound; impact must not restyle them.",
	"caisson_roof": "Threat, windup and floor cues keep their committed geometry and sound; impact must not restyle them.",
	"cause_armed": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"cause_fired": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"cogs_collected": "Reward and economy ladders own the cue; rewards never stop time.",
	"core_gained": "Reward and economy ladders own the cue; rewards never stop time.",
	"dashed": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"dismounted": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"element_resolved": "World, interaction and activity rows own their contextual glyph and sound.",
	"enemy_spawned": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"event_announced": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"event_ended": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"event_progress": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"event_started": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"flow_changed": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"gauge_cancelled": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"gauge_charging": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"grapple_fired": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"grapple_released": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"hook_thrown_empty": "The hook flies out and has caught nothing; nothing lands.",
	"hook_went_slack": "The hook came off with its work not done; nothing lands.",
	"harpoon_bit": "Latch feedback owns its dedicated stop and glyph; damage is weighted through enemy_struck.",
	"harpoon_smashed": "Harpoon contact owns its latch glyph; damage is weighted through enemy_struck.",
	"heft_class_changed": "Reward and economy ladders own the cue; rewards never stop time.",
	"heft_class_dropped": "Reward and economy ladders own the cue; rewards never stop time.",
	"hold_ended": "Threat, windup and floor cues keep their committed geometry and sound; impact must not restyle them.",
	"hold_started": "Threat, windup and floor cues keep their committed geometry and sound; impact must not restyle them.",
	"hung_machine_passed": "Nothing has struck anything: it tells the machine's holder.",
	"interact_armed": "World, interaction and activity rows own their contextual glyph and sound.",
	"field_tool": "Hardware has its own sound. An actual strike is carried by enemy_struck.",
	"interact_fired": "World, interaction and activity rows own their contextual glyph and sound.",
	"great_ball_rolls": "It hands the stage's great ball to its view; nothing has happened to anyone yet.",
	"crews_laid": "It hands the stage's crews to their view; nothing has happened to anyone yet.",
	"heat_laid": "It hands the stage's fires and water to their view; nothing has happened to anyone yet.",
	"hung_machine_ended": "A machine comes off what held it; the blow that did it is enemy_struck's own.",
	"interaction_found": "World, interaction and activity rows own their contextual glyph and sound.",
	"jumped": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"landed": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"bumped": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"enemy_fell": "Its own fall deals no damage; the thud and the dust are juice.gd's.",
	"enemy_walled": "A thrown body stopped by a wall deals no damage; its thud, dust and stagger are juice.gd's and enemy.gd's.",
	"launched": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"core_loaded": "The ring round the open core owns it; the blow that uses it is posture_changed.",
	"line_skill_loaded": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"line_state_changed": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"milestone_won": "Reward and economy ladders own the cue; rewards never stop time.",
	"mind_adapted": "Threat, windup and floor cues keep their committed geometry and sound; impact must not restyle them.",
	"mounted": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"near_miss": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"machine_passed": "The ball did not ram it; only its air is heard.",
	"moment_seen": "Something worth a remark; the line director answers it with words, never with a stop.",
	"pack_arrived": "Threat, windup and floor cues keep their committed geometry and sound; impact must not restyle them.",
	"hunt_closed": "Reward and economy ladders own the cue; rewards never stop time.",
	"part_gained": "Reward and economy ladders own the cue; rewards never stop time.",
	"part_surplus": "Reward and economy ladders own the cue; rewards never stop time.",
	"panel_gained": "Reward and economy ladders own the cue; rewards never stop time.",
	"death_averted": "The blow it took is weighted through player_hit; being saved never stops time.",
	"blow_glanced": "A strike slid off a ball at speed and cost nothing; its soft touch never stops time.",
	"player_blow": "The scrape on the ball's rim toward the blow; the damage of the same hit is weighted through player_hit.",
	"pressure_changed": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"prizes_hung": "It hands the stage's hung prizes to their view; nothing has happened to anyone yet.",
	"bells_hung": "It hands the stage's bells to their view; nothing has happened to anyone yet.",
	"sidings_laid": "It hands the great ball's sidings to their view; nothing has happened to anyone yet.",
	"rail_fell": "A rod falls and lies as ground; the blow that toppled it is its own.",
	"rescue_completed": "Reward and economy ladders own the cue; rewards never stop time.",
	"reward_chosen": "Reward and economy ladders own the cue; rewards never stop time.",
	"reward_offered": "Reward and economy ladders own the cue; rewards never stop time.",
	"rocket_jumped": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"run_ended": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"run_started": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"scrap_collected": "Reward and economy ladders own the cue; rewards never stop time.",
	"scrap_lost": "Reward and economy ladders own the cue; rewards never stop time.",
	"shield_vaulted": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"carved": "Ball motion preserves momentum; its existing camera and cue profile owns it.",
	"shot_fired": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"special_used": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"stage_cleared": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"stage_content_cleared": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"stage_entered": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"strike_deflected": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"synergy_discovered": "Reward and economy ladders own the cue; rewards never stop time.",
	"tenacity_gained": "Reward and economy ladders own the cue; rewards never stop time.",
	"threat_rose": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"tree_offered": "Reward and economy ladders own the cue; rewards never stop time.",
	"tree_picked": "Reward and economy ladders own the cue; rewards never stop time.",
	"ultimate_cancelled": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"special_broken": "Achievement facts own no impact; the earned toast is the cue.",
	"radio_take_found": "Achievement facts own no impact; the earned toast is the cue.",
	"relay_stake_paid": "Achievement facts own no impact; the earned toast is the cue.",
	"maker_set_completed": "Achievement facts own no impact; the earned toast is the cue.",
	"overflow_cashed": "The blast it goes off with owns the impact.",
	"trade_taken": "World, interaction and activity rows own their contextual glyph and sound.",
	"hunt_opened": "A rule of the hunt; what the player sees and hears of it is hunt_closed.",
	"hunt_locked": "A rule of the hunt; what the player sees and hears of it is hunt_closed.",
	"ultimate_peak": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"ultimate_ready": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"ultimate_started": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"vent_charging": "Threat, windup and floor cues keep their committed geometry and sound; impact must not restyle them.",
	"vent_erupted": "Hostile floor eruption owns its danger geometry and reactor cue; it never shakes, kicks or stops the screen.",
	"verb_failed": "The verb or ability grammar owns this cue; its landed strike is enemy_struck.",
	"warden_engaged": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"warden_sighted": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"weak_point_opened": "Threat, windup and floor cues keep their committed geometry and sound; impact must not restyle them.",
	"world_entered": "Run and stage lifecycle owns music and cleanup, not an impact.",
	"world_fact": "World, interaction and activity rows own their contextual glyph and sound.",
	"table_shot": "World, interaction and activity rows own their contextual glyph and sound.",
	"table_move": "World, interaction and activity rows own their contextual glyph and sound.",
	"table_phase": "World, interaction and activity rows own their contextual glyph and sound.",
	"table_rises": "The band tells it, so it has no impact and no cue of its own.",
	"table_throw_paid": "The shot's own row has the cue; the band only keeps it for the end of the peak.",
	"table_piece_paid": "The shot's own row has the cue; the band only keeps it for the end of the peak.",
	"table_chain_ended": "Reward and economy ladders own the cue; rewards never stop time.",
}


# They preload this file in turn, so they are loaded at their first use, and only then.
static var _scripts := {}


static func reset_for_tests() -> void:
	_scripts.clear()


static func _script(path: String) -> Variant:
	if not _scripts.has(path):
		_scripts[path] = load(path)
	return _scripts[path]


static func weigh(fact: String, args: Dictionary = {}) -> Dictionary:
	var entry: Dictionary = WEIGHTED.get(fact, {})
	var weight := String(entry.get("class", "none"))
	var strength := 1.0
	var damage := maxf(float(args.get("damage", args.get("force", 0.0))), 0.0)
	match String(entry.get("rule", "")):
		"strike":
			weight = String(impact(String(args.get("kind", "")))["stop"])
			strength = damage / 30.0
		"death_parts":
			var kind := String(args.get("kind", ""))
			var windup = _script("res://src/presentation/windup_rows.gd")
			var parts := int(windup.ROWS.get(kind, {}).get("death", {}).get("parts", 4))
			var massive := parts >= 8 or bool(args.get("elite", false))
			weight = "climax" if kind == "warden" else ("massive" if massive else ("heavy" if parts >= 5 else "hit"))
		"gauge":
			strength = float(args.get("fraction", 0.0))
			weight = "heavy" if strength >= 1.0 else "hit"
		"amount":
			var amount := float(args.get("amount", 0.0))
			weight = "massive" if amount >= 20.0 else ("heavy" if amount >= 10.0 else "hit")
			strength = amount / 25.0
		"posture":
			var lost := maxi(int(args.get("chunks_lost", 0)), 0)
			weight = "massive" if bool(args.get("staggered", false)) else ("heavy" if lost > 0 else "none")
			if lost > 0:
				var posture = _script("res://src/combat/boss_posture.gd")
				strength = float(lost) / posture.CHUNKS
	strength = clampf(float(args.get("strength", strength)), 0.0, 1.0)
	var profile: Dictionary = WEIGHT[weight]
	var allegiance := String(entry.get("allegiance", "motion" if String(ROWS.get(fact, {}).get("group", "")) == "movement" or fact == "launched" else "reward"))
	var stop := 0.0
	if profile.stop_ms is String:
		var juice_script = _script("res://src/presentation/juice.gd")
		@warning_ignore("unsafe_method_access")
		stop = juice_script.stop_ms_for(damage, bool(args.get("crit", false)), profile.stop_ms == "heavy")
	else:
		stop = float(profile.stop_ms)
	var rows_script = _script("res://src/presentation/rows.gd")
	@warning_ignore("unsafe_method_access")
	var sound: Variant = rows_script.sound(fact)
	return {
		"fact": fact, "weight": weight, "allegiance": allegiance, "strength": strength,
		"stop_ms": stop if allegiance == "player" else 0.0,
		"shake": 0.0 if allegiance == "hostile" else float(profile.shake) * strength,
		"kick": 0.0 if allegiance == "hostile" else float(profile.kick) * strength,
		"punch_fov": float(profile.punch_fov) * strength, "fx_scale": float(profile.fx_scale),
		"body": String(profile.body), "body_ratio": pow(2.0, float(profile.body_st) / 12.0), "body_db": 0.0,
		"visual": String(entry.get("visual", "")), "sound": sound,
	}


static func juice(kind: String) -> Dictionary:
	return JUICE.get(kind, {})


static func impact(kind: String) -> Dictionary:
	return IMPACT.get(kind, IMPACT_FALLBACK)


static func force_class(weight: float) -> Dictionary:
	for row in FORCE_CLASS:
		if weight <= float(row["upto"]):
			return row
	return FORCE_CLASS[-1]

const THREAT_ROWS := {
	"threat_instant": {"group": "combat", "color": Palette.HAZARD, "shape": "ring", "sound": "threat_tick", "hud": "", "objective": "", "priority": 2},
	"threat_wave": {"group": "combat", "color": Palette.HAZARD, "shape": "wave", "sound": "threat_whoosh", "hud": "", "objective": "", "priority": 2},
	"threat_projectile": {"group": "combat", "color": Palette.HAZARD, "shape": "cross", "sound": "leave_spot", "hud": "", "objective": "", "priority": 2},
	"threat_lane": {"group": "combat", "color": Palette.HAZARD, "shape": "bar", "sound": "threat_hum", "hud": "", "objective": "", "priority": 2},
}

const NONE := "none"
const PLACEHOLDER := "tbd"
const ATTACK_GROUPS := ["enemy", "warden", "brindle", "pilot"]
const ATTACK_FIELDS := ["label", "threat", "glyph", "color", "pose", "warn", "release", "floor"]
const FLOOR_MODES := ["L", "H", "B", NONE]
const ATTACK_ROWS := {
	"E01": {"label": "Chaser lunge", "group": "enemy", "owner_kind": "roster", "owner": "chaser", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "e01_brace_back", "warn": "atk_e01_warn", "release": "atk_e01_release", "floor": "B", "open": []},
	"E02": {"label": "Lobber shell", "group": "enemy", "owner_kind": "roster", "owner": "lobber", "allegiance": "hostile", "threat": "threat_projectile", "glyph": "cross", "color": Palette.HAZARD,
		"pose": "e02_tube_raise", "warn": "atk_e02_warn", "release": "atk_e02_release", "floor": "B", "open": []},
	"E03": {"label": "Drop hammer leap slam", "group": "enemy", "owner_kind": "roster", "owner": "miniboss", "allegiance": "hostile", "threat": "threat_instant", "glyph": "burst", "color": Palette.HAZARD,
		"pose": "e03_leap_spread", "warn": "atk_e03_warn", "release": "atk_e03_release", "floor": "B", "open": []},
	"E04": {"label": "Drop hammer charge", "group": "enemy", "owner_kind": "roster", "owner": "miniboss", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "e04_charge_close", "warn": "atk_e04_warn", "release": "atk_e04_release", "floor": "B", "open": []},
	"E05": {"label": "Mag trapper pit", "group": "enemy", "owner_kind": "roster", "owner": "mag_trapper", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "e05_stack_hoist", "warn": "atk_e05_warn", "release": "atk_e05_release", "floor": "B", "open": []},
	"E06": {"label": "Harpoon rig", "group": "enemy", "owner_kind": "roster", "owner": "hooker", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "e06_harpoon_draw", "warn": "atk_e06_warn", "release": "atk_e06_release", "floor": "L", "open": []},
	"E07": {"label": "Netcaster air net", "group": "enemy", "owner_kind": "roster", "owner": "netcaster", "allegiance": "hostile", "threat": "threat_instant", "glyph": "star", "color": Palette.HAZARD,
		"pose": "e07_net_umbrella", "warn": "atk_e07_warn", "release": "atk_e07_release", "floor": "L", "open": []},
	"E08": {"label": "Bola throw", "group": "enemy", "owner_kind": "roster", "owner": "bola_thrower", "allegiance": "hostile", "threat": "threat_projectile", "glyph": "cross", "color": Palette.HAZARD,
		"pose": "e08_loop_raise", "warn": "atk_e08_warn", "release": "atk_e08_release", "floor": "B", "open": []},
	"E09": {"label": "Plated brute slam", "group": "enemy", "owner_kind": "roster", "owner": "plated_brute", "allegiance": "hostile", "threat": "threat_instant", "glyph": "burst", "color": Palette.HAZARD,
		"pose": "e09_pads_raise", "warn": "atk_e09_warn", "release": "atk_e09_release", "floor": "B", "open": []},
	"E10": {"label": "Deflector brace", "group": "enemy", "owner_kind": "roster", "owner": "deflector", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "e10_dish_wall", "warn": "atk_e10_warn", "release": "atk_e10_release", "floor": "L", "open": []},
	"E11": {"label": "Winch drone pull", "group": "enemy", "owner_kind": "roster", "owner": "winch_drone", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "e11_cable_guide", "warn": "atk_e11_warn", "release": "atk_e11_release", "floor": "L", "open": []},
	"E12": {"label": "Gyro jammer field", "group": "enemy", "owner_kind": "roster", "owner": "gyro_jammer", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "e12_hoops_planes", "warn": "atk_e12_warn", "release": "atk_e12_release", "floor": "B", "open": []},
	"E13": {"label": "Swatter swing", "group": "enemy", "owner_kind": "roster", "owner": "swatter", "allegiance": "hostile", "threat": "threat_instant", "glyph": "chevron", "color": Palette.HAZARD,
		"pose": "e13_paddle_side", "warn": "atk_e13_warn", "release": "atk_e13_release", "floor": "B", "open": []},
	"E14": {"label": "Ramp flipper", "group": "enemy", "owner_kind": "roster", "owner": "ramp_flipper", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "e14_lip_raise", "warn": "atk_e14_warn", "release": "atk_e14_release", "floor": "B", "open": []},
	"E15": {"label": "Catch trap", "group": "enemy", "owner_kind": "roster", "owner": "catch_trap", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "e15_cup_splay", "warn": "atk_e15_warn", "release": "atk_e15_release", "floor": "B", "open": []},
	"E16": {"label": "Reactor relic eruption", "group": "enemy", "owner_kind": "roster", "owner": "reactor_relic", "allegiance": "hostile", "threat": "threat_instant", "glyph": "burst", "color": Palette.HAZARD,
		"pose": "e16_vents_open", "warn": "atk_e16_warn", "release": "atk_e16_release", "floor": "B", "open": []},
	"E17": {"label": "Swarm formation dive", "group": "enemy", "owner_kind": "roster", "owner": "swarm_remnant", "allegiance": "hostile", "threat": "threat_lane", "glyph": "arrow", "color": Palette.HAZARD,
		"pose": "e17_rack_bow", "warn": "atk_e17_warn", "release": "atk_e17_release", "floor": "B", "open": []},
	"E18": {"label": "Mind hand strike", "group": "enemy", "owner_kind": "roster", "owner": "mind_hand", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "e18_elbow_telescope", "warn": "atk_e18_warn", "release": "atk_e18_release", "floor": "L", "open": []},
	"E19": {"label": "Burrower floor burst", "group": "enemy", "owner_kind": "roster", "owner": "burrower", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "e19_mound_rise", "warn": "atk_e19_warn", "release": "atk_e19_release", "floor": "B", "open": []},
	"E20": {"label": "Drill crew breach", "group": "enemy", "owner_kind": "roster", "owner": "drill_crew", "allegiance": "hostile", "threat": "threat_instant", "glyph": "square", "color": Palette.HAZARD,
		"pose": "e20_bit_lower", "warn": "atk_e20_warn", "release": "atk_e20_release", "floor": "B", "open": []},
	"E21": {"label": "Lamp swarm lure bloom", "group": "enemy", "owner_kind": "roster", "owner": "lamp_swarm", "allegiance": "hostile", "threat": "threat_wave", "glyph": "wave", "color": Palette.HAZARD,
		"pose": "e21_lamps_open", "warn": "atk_e21_warn", "release": "atk_e21_release", "floor": "L", "open": []},
	"E22": {"label": "Line cutter throw", "group": "enemy", "owner_kind": "roster", "owner": "line_cutter", "allegiance": "hostile", "threat": "threat_projectile", "glyph": "cross", "color": Palette.HAZARD,
		"pose": "e22_disc_cock", "warn": "atk_e22_warn", "release": "atk_e22_release", "floor": "B", "open": []},
	"E23": {"label": "Anchor crew winch", "group": "enemy", "owner_kind": "roster", "owner": "anchor_crew", "allegiance": "hostile", "threat": "threat_lane", "glyph": "arrow", "color": Palette.HAZARD,
		"pose": "e23_hook_swing", "warn": "atk_e23_warn", "release": "atk_e23_release", "floor": "L", "open": []},
	"E24": {"label": "Kite drone dive", "group": "enemy", "owner_kind": "roster", "owner": "kite_drone", "allegiance": "hostile", "threat": "threat_instant", "glyph": "diamond", "color": Palette.HAZARD,
		"pose": "e24_wings_fold", "warn": "atk_e24_warn", "release": "atk_e24_release", "floor": "B", "open": []},
	"E25": {"label": "Splitter pod fuse blast", "group": "enemy", "owner_kind": "roster", "owner": "splitter_pod", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "e25_pod_glow", "warn": "atk_e25_warn", "release": "atk_e25_release", "floor": "B", "open": []},
	"E26": {"label": "Dispatcher tube drop", "group": "enemy", "owner_kind": "roster", "owner": "dispatcher", "allegiance": "hostile", "threat": "threat_projectile", "glyph": "cross", "color": Palette.HAZARD,
		"pose": "e26_tube_suck", "warn": "atk_e26_warn", "release": "atk_e26_release", "floor": "B", "open": []},
	"E27": {"label": "Jolt layer mat", "group": "enemy", "owner_kind": "roster", "owner": "jolt_layer", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "e27_coil_swell", "warn": "atk_e27_warn", "release": "atk_e27_release", "floor": "B", "open": []},
	"E30": {"label": "Pit jaw bite", "group": "enemy", "owner_kind": "roster", "owner": "pit_jaw", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "e30_jaw_part", "warn": "atk_e30_warn", "release": "atk_e30_release", "floor": "B", "open": []},
	"E31": {"label": "Prop crew roof drop", "group": "enemy", "owner_kind": "roster", "owner": "prop_crew", "allegiance": "hostile", "threat": "threat_instant", "glyph": "burst", "color": Palette.HAZARD,
		"pose": "e31_prop_kicked", "warn": "atk_e31_warn", "release": "atk_e31_release", "floor": "B", "open": []},
	"E32": {"label": "Ballast heavy brace slam", "group": "enemy", "owner_kind": "roster", "owner": "ballast_heavy", "allegiance": "hostile", "threat": "threat_instant", "glyph": "burst", "color": Palette.HAZARD,
		"pose": "e32_claws_brace", "warn": "atk_e32_warn", "release": "atk_e32_release", "floor": "B", "open": []},
	"E33": {"label": "Gap net charge", "group": "enemy", "owner_kind": "roster", "owner": "gap_net", "allegiance": "hostile", "threat": "threat_lane", "glyph": "star", "color": Palette.HAZARD,
		"pose": "e33_net_crackle", "warn": "atk_e33_warn", "release": "atk_e33_release", "floor": "L", "open": []},
	"E34": {"label": "Gate crane sweep", "group": "enemy", "owner_kind": "rogue", "owner": "rogue_crane", "allegiance": "hostile", "threat": "threat_lane", "glyph": "wave", "color": Palette.HAZARD,
		"pose": "e34_hook_swing_out", "warn": "atk_e34_warn", "release": "atk_e34_release", "floor": "B", "open": []},
	"E35": {"label": "Gate crane leaf drop", "group": "enemy", "owner_kind": "rogue", "owner": "rogue_crane", "allegiance": "hostile", "threat": "threat_projectile", "glyph": "burst", "color": Palette.HAZARD,
		"pose": "e35_leaf_hoist", "warn": "atk_e35_warn", "release": "atk_e35_release", "floor": "B", "open": []},
	"E36": {"label": "Haul skip haul", "group": "enemy", "owner_kind": "rogue", "owner": "rogue_skip", "allegiance": "hostile", "threat": "threat_lane", "glyph": "arrow", "color": Palette.HAZARD,
		"pose": "e36_skip_route_brace", "warn": "atk_e36_warn", "release": "atk_e36_release", "floor": "B", "open": []},
	"E37": {"label": "Haul skip dump", "group": "enemy", "owner_kind": "rogue", "owner": "rogue_skip", "allegiance": "hostile", "threat": "threat_projectile", "glyph": "cross", "color": Palette.HAZARD,
		"pose": "e37_bucket_tip", "warn": "atk_e37_warn", "release": "atk_e37_release", "floor": "B", "open": []},
	"E38": {"label": "Cable tender harpoon", "group": "enemy", "owner_kind": "rogue", "owner": "rogue_tender", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "e38_harpoon_run_out", "warn": "atk_e38_warn", "release": "atk_e38_release", "floor": "B", "open": []},
	"E39": {"label": "Cable tender whip", "group": "enemy", "owner_kind": "rogue", "owner": "rogue_tender", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "e39_spool_wind", "warn": "atk_e39_warn", "release": "atk_e39_release", "floor": "B", "open": []},
	"E40": {"label": "Boom tender boom sweep", "group": "enemy", "owner_kind": "roster", "owner": "boom_tender", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "e40_reel_ratchet", "warn": "atk_e40_warn", "release": "atk_e40_release", "floor": "L", "open": []},
	"E41": {"label": "Tail loader rock throw", "group": "enemy", "owner_kind": "roster", "owner": "tail_loader", "allegiance": "hostile", "threat": "threat_instant", "glyph": "chevron", "color": Palette.HAZARD,
		"pose": "e41_tail_rise", "warn": "atk_e41_warn", "release": "atk_e41_release", "floor": "B", "open": []},
	"E42": {"label": "Toller ring", "group": "enemy", "owner_kind": "roster", "owner": "toller", "allegiance": "hostile", "threat": "threat_wave", "glyph": "wave", "color": Palette.HAZARD,
		"pose": "e42_stay_cracks", "warn": "atk_e42_warn", "release": "atk_e42_release", "floor": "B", "open": []},
	"E43": {"label": "Pourer slag", "group": "enemy", "owner_kind": "roster", "owner": "pourer", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "e43_pot_tips", "warn": "atk_e43_warn", "release": "atk_e43_release", "floor": "B", "open": []},
	"E44": {"label": "Powder car keg", "group": "enemy", "owner_kind": "roster", "owner": "powder_car", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "e44_handle_up", "warn": "atk_e44_warn", "release": "atk_e44_release", "floor": "B", "open": []},
	"W01": {"label": "Warden pulse", "group": "warden", "owner_kind": "faction", "owner": "reactor", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "w01_vents_lift", "warn": "atk_w01_warn", "release": "atk_w01_release", "floor": "B", "open": []},
	"W02": {"label": "Hive Warden pulse", "group": "warden", "owner_kind": "faction", "owner": "swarm", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "w02_cells_retract", "warn": "atk_w02_warn", "release": "atk_w02_release", "floor": "B", "open": []},
	"W03": {"label": "Hive guard dive", "group": "warden", "owner_kind": "faction", "owner": "swarm", "allegiance": "hostile", "threat": "threat_lane", "glyph": "arrow", "color": Palette.HAZARD,
		"pose": "w03_cells_direct", "warn": "atk_e17_warn", "release": "atk_e17_release", "floor": "B", "open": []},
	"W04": {"label": "Mind Warden pulse", "group": "warden", "owner_kind": "faction", "owner": "mind", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "w04_mast_telescope", "warn": "atk_w04_warn", "release": "atk_w04_release", "floor": "B", "open": []},
	"W06": {"label": "Mind Warden adaptation", "group": "warden", "owner_kind": "faction", "owner": "mind", "allegiance": "neutral", "threat": "", "glyph": "core", "color": Palette.SAND,
		"pose": "w06_lens_stare", "warn": "atk_w06_warn", "release": "atk_w06_release", "floor": "none", "open": []},
	"W07": {"label": "Caught-pulse crater", "group": "warden", "owner_kind": "faction", "owner": "reactor", "allegiance": "hostile", "threat": "", "glyph": "burst", "color": Palette.HAZARD,
		"pose": "w07_crater_bowl", "warn": NONE, "release": "atk_w07_release", "floor": "B", "open": []},
	"W08": {"label": "Whipping rope", "group": "warden", "owner_kind": "warden", "owner": "warden", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "w08_rope_runs_out", "warn": NONE, "release": NONE, "floor": "B", "open": []},
	"W09": {"label": "Ballast stone", "group": "warden", "owner_kind": "warden", "owner": "warden", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "w09_stone_lets_go", "warn": NONE, "release": NONE, "floor": "B", "open": []},
	"W10": {"label": "Fan of fire", "group": "warden", "owner_kind": "warden", "owner": "warden", "allegiance": "hostile", "threat": "threat_instant", "glyph": "burst", "color": Palette.HAZARD,
		"pose": "w10_breath_in", "warn": NONE, "release": NONE, "floor": "B", "open": []},
	"W11": {"label": "Rolling wheel", "group": "warden", "owner_kind": "warden", "owner": "warden", "allegiance": "hostile", "threat": "threat_lane", "glyph": "arrow", "color": Palette.HAZARD,
		"pose": "w11_curls", "warn": NONE, "release": NONE, "floor": "B", "open": []},
	"W12": {"label": "Snapping tail", "group": "warden", "owner_kind": "warden", "owner": "warden", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "w12_tail_up", "warn": NONE, "release": NONE, "floor": "B", "open": []},
	"W13": {"label": "Landing beast", "group": "warden", "owner_kind": "warden", "owner": "warden", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "w13_comes_down", "warn": NONE, "release": NONE, "floor": "B", "open": []},
	"B01": {"label": "Crane sweep", "group": "brindle", "owner_kind": "boss", "owner": "brindle", "allegiance": "hostile", "threat": "threat_wave", "glyph": "wave", "color": Palette.HAZARD,
		"pose": "b01_crane_windback", "warn": "atk_b01_warn", "release": "atk_b01_release", "floor": "B", "open": []},
	"B02": {"label": "Furnace slag", "group": "brindle", "owner_kind": "boss", "owner": "brindle", "allegiance": "hostile", "threat": "threat_instant", "glyph": "ring", "color": Palette.HAZARD,
		"pose": "b02_outlets_open", "warn": "atk_b02_warn", "release": "atk_b02_release", "floor": "B", "open": []},
	"B03": {"label": "Scuttle charge", "group": "brindle", "owner_kind": "boss", "owner": "brindle", "allegiance": "hostile", "threat": "threat_lane", "glyph": "bar", "color": Palette.HAZARD,
		"pose": "b03_prow_dip", "warn": "atk_b03_warn", "release": "atk_b03_release", "floor": "B", "open": []},
	"B04": {"label": "Drone deployment", "group": "brindle", "owner_kind": "boss", "owner": "brindle", "allegiance": "neutral", "threat": "", "glyph": "diamond", "color": Palette.AMBER,
		"pose": "b04_hatch_open", "warn": "atk_b04_warn", "release": NONE, "floor": "L", "open": []},
	"B05": {"label": "Ejection chase", "group": "brindle", "owner_kind": "boss", "owner": "brindle", "allegiance": "neutral", "threat": "", "glyph": "arrow", "color": Palette.BRASS,
		"pose": "b05_seat_compress", "warn": NONE, "release": "atk_b05_release", "floor": "none", "open": []},
	"P01": {"label": "Arc caster volley", "group": "pilot", "owner_kind": "class", "owner": "pylon_engineer", "allegiance": "player", "threat": "", "glyph": "ring", "color": ClassDef.SABLE_COLOR,
		"pose": "p01_prongs_aim", "warn": NONE, "release": "atk_p01_release", "floor": "L", "open": []},
	"P02": {"label": "Discharge and plant burst", "group": "pilot", "owner_kind": "class", "owner": "pylon_engineer", "allegiance": "player", "threat": "", "glyph": "ring", "color": ClassDef.SABLE_COLOR,
		"pose": "p02_coils_open", "warn": "atk_p02_warn", "release": "atk_p02_release", "floor": "L", "open": []},
	"P03": {"label": "Arc slam", "group": "pilot", "owner_kind": "class", "owner": "pylon_engineer", "allegiance": "player", "threat": "", "glyph": "ring", "color": ClassDef.SABLE_COLOR,
		"pose": "p03_prongs_down", "warn": "atk_p03_warn", "release": "atk_p03_release", "floor": "L", "open": []},
	"P04": {"label": "Rapid laser", "group": "pilot", "owner_kind": "class", "owner": "runner_gunner", "allegiance": "player", "threat": "", "glyph": "chevron", "color": ClassDef.RIVET_COLOR,
		"pose": "p04_barrel_shoulder", "warn": NONE, "release": "atk_p04_release", "floor": "L", "open": []},
	"P05": {"label": "Overdrive blast", "group": "pilot", "owner_kind": "class", "owner": "runner_gunner", "allegiance": "player", "threat": "", "glyph": "chevron", "color": ClassDef.RIVET_COLOR,
		"pose": "p05_vanes_flare", "warn": "atk_p05_warn", "release": "atk_p05_release", "floor": "L", "open": []},
	"P06": {"label": "Sprint ram and skid", "group": "pilot", "owner_kind": "class", "owner": "runner_gunner", "allegiance": "player", "threat": "", "glyph": "chevron", "color": ClassDef.RIVET_COLOR,
		"pose": "p06_brace_forward", "warn": "atk_p06_warn", "release": "atk_p06_release", "floor": "L", "open": []},
	"P07": {"label": "Sticky charge", "group": "pilot", "owner_kind": "class", "owner": "demolitions_caster", "allegiance": "player", "threat": "", "glyph": "burst", "color": ClassDef.KEST_COLOR,
		"pose": "p07_payload_raise", "warn": "atk_p07_warn", "release": "atk_p07_release", "floor": "B", "open": []},
	"P08": {"label": "Detonation line", "group": "pilot", "owner_kind": "class", "owner": "demolitions_caster", "allegiance": "player", "threat": "", "glyph": "burst", "color": ClassDef.KEST_COLOR,
		"pose": "p08_detonator_stretch", "warn": "atk_p08_warn", "release": "atk_p08_release", "floor": "B", "open": []},
	"P09": {"label": "Demo slam mini-charges", "group": "pilot", "owner_kind": "class", "owner": "demolitions_caster", "allegiance": "player", "threat": "", "glyph": "burst", "color": ClassDef.KEST_COLOR,
		"pose": "p09_rack_open", "warn": "atk_p09_warn", "release": "atk_p09_release", "floor": "B", "open": []},
	"P10": {"label": "Phantom blink cut", "group": "pilot", "owner_kind": "class", "owner": "demolitions_caster", "allegiance": "player", "threat": "", "glyph": "burst", "color": ClassDef.KEST_COLOR,
		"pose": "p10_tool_blink", "warn": NONE, "release": "atk_p10_release", "floor": "L", "open": []},
	"P11": {"label": "Ram, crush and stomp", "group": "pilot", "owner_kind": "pilot_any", "owner": "any", "allegiance": "player", "threat": "", "glyph": "arrow", "color": Palette.SAND,
		"pose": "p11_cockpit_tilt", "warn": "atk_p11_warn", "release": "atk_p11_release", "floor": "L", "open": []},
	"P12": {"label": "Batted shell and pins", "group": "pilot", "owner_kind": "pilot_any", "owner": "any", "allegiance": "player", "threat": "", "glyph": "ring", "color": Palette.AMBER,
		"pose": "p12_trail_stretch", "warn": NONE, "release": "atk_p12_release", "floor": "B", "open": []},
	"P13": {"label": "Pilot upgrade attacks", "group": "pilot", "owner_kind": "pilot_any", "owner": "any", "allegiance": "player", "threat": "", "glyph": "diamond", "color": Palette.SAND,
		"pose": "p13_parent_pose", "warn": NONE, "release": NONE, "floor": "L", "open": []},
}

const CODEX_CATEGORIES := {
	"build": {"label": "Build", "color": Palette.AMBER, "shape": "diamond", "reserved": false},
	"world": {"label": "World", "color": Palette.ARC, "shape": "wave", "reserved": false},
	"enemy": {"label": "Enemy", "color": Palette.RUST, "shape": "burst", "reserved": false},
	"npc": {"label": "NPC", "color": Palette.SANDSTONE, "shape": "square", "reserved": true},
	"coop": {"label": "Co-op", "color": Palette.COPPER, "shape": "chevron", "reserved": true},
}


static func has(kind: String) -> bool:
	return ROWS.has(kind) or LINE_SIGNALS.has(kind)


static func row(kind: String) -> Dictionary:
	if LINE_SIGNALS.has(kind):
		return line_as_row(LINE_SIGNALS[kind])
	return ROWS.get(kind, {})


static func color(kind: String) -> Color:
	return row(kind).get("color", Palette.SAND)


static func priority(kind: String) -> int:
	return row(kind).get("priority", 0)


static func hud(kind: String, fields := {}) -> String:
	return String(row(kind).get("hud", "")).format(fields)


static func objective(kind: String, fields := {}) -> String:
	return String(row(kind).get("objective", "")).format(fields)


static func category(id: String) -> Dictionary:
	return CODEX_CATEGORIES.get(id, CODEX_CATEGORIES["build"])


static func has_attack(id: String) -> bool:
	return ATTACK_ROWS.has(id)


static func attack_row(id: String) -> Dictionary:
	return ATTACK_ROWS.get(id, {})


static func attack_ids(group := "") -> Array[String]:
	var ids: Array[String] = []
	for id in ATTACK_ROWS:
		if group == "" or ATTACK_ROWS[id]["group"] == group:
			ids.append(id)
	return ids


static func attack_label(id: String) -> String:
	return String(attack_row(id).get("label", ""))


static func attack_threat(id: String) -> String:
	return String(attack_row(id).get("threat", ""))


static func attack_glyph(id: String) -> String:
	return String(attack_row(id).get("glyph", "none"))


static func attack_color(id: String) -> Color:
	return attack_row(id).get("color", Palette.SAND)


static func attack_pose(id: String) -> String:
	return String(attack_row(id).get("pose", ""))


static func attack_warn_cue(id: String) -> String:
	return String(attack_row(id).get("warn", NONE))


static func attack_release_cue(id: String) -> String:
	return String(attack_row(id).get("release", NONE))


static func attack_floor(id: String) -> String:
	return String(attack_row(id).get("floor", NONE))


static func attack_open(id: String) -> Array:
	return attack_row(id).get("open", [])


const COLOR_ROLES := ["hazard", "live", "amber", "cream", "slate", "rust", "neutral"]
const MOTIONS := ["pulse", "steady", "none"]
const MAX_WORDS := 3
const STATE_FIELDS := ["color", "motion", "shape", "sound", "verb", "word"]
const LINE_FIELDS := STATE_FIELDS

const LINE_ROWS := {
	"searching": {"color": "neutral", "motion": "none", "shape": "cross", "sound": NONE, "verb": NONE, "word": ""},
	"locked": {"color": "live", "motion": "pulse", "shape": "ring", "sound": "lock_tick", "verb": "harpoon", "word": "HOOK"},
	"dry_fire": {"color": "slate", "motion": "none", "shape": "bar", "sound": "dry_tick", "verb": "harpoon", "word": ""},
	"latched_world": {"color": "live", "motion": "steady", "shape": "square", "sound": "anchor_clunk", "verb": "winch", "word": ""},
	"latched_body": {"color": "live", "motion": "steady", "shape": "diamond", "sound": "line_bite", "verb": "winch", "word": "SMASH"},
	"smash_committed": {"color": "live", "motion": "none", "shape": "arrow", "sound": "smash_whistle", "verb": NONE, "word": ""},
	"smash_lands": {"color": "live", "motion": "none", "shape": "ring", "sound": "slam_boom", "verb": NONE, "word": ""},
	"rewinding": {"color": "live", "motion": "none", "shape": "chevron", "sound": "dock_click", "verb": NONE, "word": ""},
	"let_go": {"color": "live", "motion": "none", "shape": "chevron", "sound": "line_zip", "verb": "harpoon", "word": ""},
	"broke": {"color": "rust", "motion": "none", "shape": "burst", "sound": "line_twang", "verb": NONE, "word": ""},
	"chain_link": {"color": "live", "motion": "none", "shape": "diamond", "sound": "line_bite", "verb": NONE, "word": ""},
	"chain_pivot": {"color": "live", "motion": "none", "shape": "square", "sound": NONE, "verb": NONE, "word": ""},
	"chain_end": {"color": "slate", "motion": "none", "shape": "chevron", "sound": "line_zip", "verb": NONE, "word": ""},
	"chain_miss": {"color": "slate", "motion": "none", "shape": "bar", "sound": "dry_tick", "verb": NONE, "word": ""},
}
const LINE_SIGNALS := {"harpoon_bit": "latched_body", "harpoon_smashed": "smash_lands"}
const LINE_SIGNAL_GROUP := "movement"
const LINE_SIGNAL_PRIORITY := 1

const STATE_ROWS := {
	"posture_step": {"color": "neutral", "motion": "none", "shape": "chevron", "sound": "hit_thwack", "verb": NONE, "word": ""},
	"chunk_shatter": {"color": "live", "motion": "none", "shape": "burst", "sound": "shatter", "verb": NONE, "word": ""},
	"latched": {"color": "live", "motion": "steady", "shape": "diamond", "sound": NONE, "verb": NONE, "word": ""},
	"will_break": {"color": "live", "motion": "pulse", "shape": "bar", "sound": NONE, "verb": NONE, "word": ""},
	"open": {"color": "live", "motion": "steady", "shape": "core", "sound": "boss_weak_hit", "verb": NONE, "word": ""},
	"glancing": {"color": "slate", "motion": "none", "shape": "burst", "sound": "clank", "verb": NONE, "word": ""},
	"interrupted": {"color": "live", "motion": "none", "shape": "star", "sound": NONE, "verb": NONE, "word": ""},
	"held": {"color": "hazard", "motion": "steady", "shape": "bar", "sound": "hold_pit", "verb": NONE, "word": ""},
	"beacon_sealed": {"color": "slate", "motion": "none", "shape": "ring", "sound": NONE, "verb": NONE, "word": ""},
	"beacon_open": {"color": "amber", "motion": "steady", "shape": "ring", "sound": "beacon_open_chime", "verb": NONE, "word": ""},
	"wearing": {"color": "rust", "motion": "steady", "shape": "chevron", "sound": NONE, "verb": NONE, "word": ""},
	"dented": {"color": "slate", "motion": "none", "shape": "square", "sound": NONE, "verb": NONE, "word": "DENT"},
	"zzapped": {"color": "live", "motion": "none", "shape": "cross", "sound": NONE, "verb": NONE, "word": "ZZAP!"},
	"plated": {"color": "slate", "motion": "steady", "shape": "square", "sound": NONE, "verb": NONE, "word": ""},
}

const CAUSE_FIELDS := ["color", "shape", "motif"]
const CAUSE_ROWS := {
	"wrecking_ball": {"color": "amber", "shape": "ring", "motif": ["C3", "G3", "C4"]},
	"tesla_pylon": {"color": "amber", "shape": "cross", "motif": ["D4", "A4", "F4"]},
	"pinwheel": {"color": "amber", "shape": "star", "motif": ["E4", "G4", "B4"]},
	"shrapnel_bloom": {"color": "amber", "shape": "burst", "motif": ["A3", "E4", "A4"]},
	"lightning_rod": {"color": "amber", "shape": "arrow", "motif": ["G4", "D5", "B4"]},
	"glacier_hull": {"color": "amber", "shape": "shield", "motif": ["C3", "G3", "E4"]},
	"storm_lattice": {"color": "amber", "shape": "clamp", "motif": ["A3", "E4", "D5"]},
	"thermal_shock": {"color": "amber", "shape": "burst_ring", "motif": ["D5", "A4", "D4"]},
	"linked_spiral": {"color": "amber", "shape": "rings", "motif": ["D5", "A4", "D5"]},
	"slag_vent": {"color": "amber", "shape": "launch", "motif": ["A3", "E4", "A3"]},
	"pack_relay": {"color": "amber", "shape": "target", "motif": ["G3", "D4", "G4"]},
}

const TAG_GLYPHS := {
	"arc": "bolt", "kinetic": "disc", "mass": "core", "anchor": "bar", "speed": "chevron",
	"spiral": "wave", "split": "diamond", "chain": "square", "frost": "double_chevron",
}

const ACTIVITY_FIELDS := ["color", "motion", "shape", "sound", "word"]
const ACTIVITY_ROWS := {
	"enemy_camp": {"color": "amber", "motion": "steady", "shape": "machine", "sound": "found_chime", "word": "Outpost"},
	"surge_run": {"color": "amber", "motion": "steady", "shape": "flood", "sound": "found_chime", "word": "Surge"},
	"ambush_altar": {"color": "amber", "motion": "steady", "shape": "trap", "sound": "found_chime", "word": "Ambush"},
	"cracked_cache": {"color": "amber", "motion": "steady", "shape": "crate", "sound": "found_chime", "word": "Cache"},
	"hauler_bounty": {"color": "amber", "motion": "steady", "shape": "prize", "sound": "found_chime", "word": "Bounty"},
	"hold_the_relay": {"color": "cream", "motion": "steady", "shape": "mast", "sound": "found_chime", "word": "Relay"},
}


static func role_color(role: String) -> Color:
	match role:
		"hazard":
			return Palette.HAZARD
		"live":
			return Palette.live()
		"amber":
			return Palette.AMBER
		"cream":
			return Palette.LEDGER_CREAM
		"slate":
			return Palette.SLATE
		"rust":
			return Palette.RUST
		"neutral":
			return Palette.SAND
	push_error("EventKinds.role_color: no colour role named '%s'" % role)
	return Palette.SAND


static func line_row(state: String) -> Dictionary:
	return LINE_ROWS.get(state, {})


static func line_color(state: String) -> Color:
	return role_color(String(line_row(state).get("color", "")))


# A hook that came off with its work not done says so in place of the sound of this end of its line, by the reason that
# hook_went_slack gives. A reason without a row leaves that sound as it is.
const SLACK_ENDS := {"slipped": "broke", "early": "let_go"}


static func line_sound(state: String) -> String:
	return String(line_row(state).get("sound", NONE))


static func line_as_row(state: String) -> Dictionary:
	var entry := line_row(state)
	return {"group": LINE_SIGNAL_GROUP, "color": line_color(state), "shape": entry.get("shape", "none"), "sound": entry.get("sound", NONE),
		"hud": "", "objective": "", "priority": LINE_SIGNAL_PRIORITY}


static func state_row(id: String) -> Dictionary:
	return STATE_ROWS.get(id, {})


static func state_color(id: String) -> Color:
	return role_color(String(state_row(id).get("color", "")))


static func cause_row(id: String) -> Dictionary:
	return CAUSE_ROWS.get(id, {})


static func cause_color(id: String) -> Color:
	return role_color(String(cause_row(id).get("color", "")))


static func cause_motif(id: String) -> Array:
	return cause_row(id).get("motif", [])


static func tag_glyph(tag: String) -> String:
	return String(TAG_GLYPHS.get(tag, ""))


static func cause_glyphs(tags: Array) -> Array:
	var out: Array = []
	for tag in tags:
		var glyph := tag_glyph(String(tag))
		if glyph == "":
			return []
		out.append(glyph)
	return out


static func activity_row(id: String) -> Dictionary:
	return ACTIVITY_ROWS.get(id, {})


static func activity_color(id: String) -> Color:
	return role_color(String(activity_row(id).get("color", "")))


const UI_ROWS := {
	"posture_break": {"group": "combat", "color": Palette.SAND, "shape": "burst", "sound": "drop_landing", "hud": "", "objective": "", "priority": 1},
	"guard_critical": {"group": "combat", "color": Palette.SAND, "shape": "bar", "sound": "guard_creak", "hud": "", "objective": "", "priority": 2},
	"ability_ready": {"group": "combat", "color": Palette.SAND, "shape": "ring", "sound": "class_motif", "hud": "", "objective": "", "priority": 1},
	"ability_cooling": {"group": "combat", "color": Palette.VERDIGRIS, "shape": "ring", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"ability_active": {"group": "combat", "color": Palette.SAND, "shape": "star", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"ability_unavailable": {"group": "combat", "color": Palette.SANDSTONE, "shape": "cross", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"cooldown_refunded": {"group": "combat", "color": Palette.SAND, "shape": "chevron", "sound": "ui_tick", "hud": "", "objective": "", "priority": 1},
	"key_glyph": {"group": "flow", "color": Palette.SAND, "shape": "square", "sound": "ui_tick", "hud": "", "objective": "", "priority": 1},
	"run_timer": {"group": "flow", "color": Palette.SAND, "shape": "ring", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"callout_scrap": {"group": "economy", "color": Palette.AMBER, "shape": "square", "sound": "callout_chime", "hud": "Scrap = heft", "objective": "", "priority": 2},
	"callout_warden": {"group": "flow", "color": Palette.HAZARD, "shape": "cross", "sound": "callout_chime", "sound_next": "callout_warden_chime", "hud": "Break it", "objective": "", "priority": 2},
	"callout_gates": {"group": "economy", "color": Palette.AMBER, "shape": "diamond", "sound": "callout_chime", "hud": "Roll through", "objective": "", "priority": 2},
	"callout_notes": {"group": "flow", "color": Palette.SAND, "shape": "square", "sound": "callout_chime", "hud": "Hold {key_tab} for notes", "objective": "", "priority": 2},
	"hint_wall_bait": {"group": "flow", "color": Palette.BRASS, "shape": "chevron", "sound": "callout_chime", "hud": "Make him hit walls", "objective": "", "priority": 3},
	"companion_ready": {"group": "combat", "color": Palette.OLD_VERDIGRIS, "shape": "diamond", "sound": "companion_chirp_ready", "hud": "", "objective": "", "priority": 1},
	"companion_spent": {"group": "combat", "color": Palette.SANDSTONE, "shape": "ring", "sound": "companion_chirp_spent", "hud": "", "objective": "", "priority": 1},
	"escape_acted": {"group": "combat", "color": Palette.VERDIGRIS, "shape": "arrow", "sound": "companion_chirp_ready", "sound_next": "companion_chirp_escape", "hud": "", "objective": "", "priority": 1},
	"cadence_rivet_notch_open": {"group": "combat", "color": Palette.SAND, "shape": "ring", "sound": "cadence_rivet_notch_open", "hud": "", "objective": "", "priority": 1},
	"cadence_rivet_notch_hit": {"group": "combat", "color": ClassDef.RIVET_COLOR, "shape": "burst", "sound": "cadence_rivet_notch_hit", "hud": "", "objective": "", "priority": 1},
	"cadence_rivet_spent": {"group": "combat", "color": Palette.SLATE, "shape": "bar", "sound": "cadence_rivet_spent", "hud": "", "objective": "", "priority": 1},
	"cadence_sable_full": {"group": "combat", "color": Palette.SAND, "shape": "ring", "sound": "cadence_sable_full", "hud": "", "objective": "", "priority": 1},
	"cadence_sable_bolt": {"group": "combat", "color": Palette.COBALT, "shape": "burst", "sound": "cadence_sable_bolt", "hud": "", "objective": "", "priority": 1},
	"cadence_kest_window": {"group": "combat", "color": Palette.SAND, "shape": "ring", "sound": "cadence_kest_window", "hud": "", "objective": "", "priority": 1},
	"cadence_kest_snap": {"group": "combat", "color": ClassDef.KEST_COLOR, "shape": "burst", "sound": "cadence_kest_snap", "hud": "", "objective": "", "priority": 1},
	"cadence_tarn_window": {"group": "combat", "color": Palette.SAND, "shape": "cross", "sound": "cadence_tarn_window", "hud": "", "objective": "", "priority": 1},
	"cadence_tarn_rend": {"group": "combat", "color": ClassDef.TARN_COLOR, "shape": "burst", "sound": "cadence_tarn_rend", "hud": "", "objective": "", "priority": 1},
	"cadence_tally_beat": {"group": "combat", "color": Palette.SAND, "shape": "square", "sound": "cadence_tally_beat", "hud": "", "objective": "", "priority": 1},
	"cadence_tally_paid": {"group": "combat", "color": Palette.LEDGER_CREAM, "shape": "square", "sound": "cadence_tally_paid", "hud": "", "objective": "", "priority": 1},
	"cadence_cannon_lock": {"group": "combat", "color": Palette.SAND, "shape": "lane", "sound": "cadence_cannon_lock", "hud": "", "objective": "", "priority": 1},
	"cadence_cannon_rail": {"group": "combat", "color": ClassDef.CANNON_COLOR, "shape": "lane", "sound": "cadence_cannon_rail", "hud": "", "objective": "", "priority": 1},
	"cadence_cannon_barrage": {"group": "combat", "color": Palette.SLATE, "shape": "lane", "sound": "cadence_cannon_barrage", "hud": "", "objective": "", "priority": 1},
	"cadence_patch_bridge_open": {"group": "combat", "color": Palette.SAND, "shape": "bar", "sound": "cadence_patch_bridge_open", "hud": "", "objective": "", "priority": 1},
	"cadence_patch_splice_hit": {"group": "combat", "color": ClassDef.PATCH_COLOR, "shape": "burst", "sound": "cadence_patch_splice_hit", "hud": "", "objective": "", "priority": 1},
	"cadence_patch_vent": {"group": "combat", "color": Palette.SLATE, "shape": "bar", "sound": "cadence_patch_vent", "hud": "", "objective": "", "priority": 1},
	"rail_rise": {"group": "flow", "color": Palette.SAND, "shape": "bar", "sound": "rail_rise", "hud": "", "objective": "", "priority": 1},
	"rail_sink": {"group": "flow", "color": Palette.SLATE, "shape": "bar", "sound": "rail_sink", "hud": "", "objective": "", "priority": 1},
}

const FACTION_ICONS := {"fleet": "fac_fleet", "reactor": "fac_reactor", "swarm": "fac_swarm", "mind": "fac_mind"}


static func faction_icon(faction: String) -> String:
	return FACTION_ICONS.get(faction, "fac_fleet")


const LOOT_ROWS := {
	"shop_entered": {"group": "economy", "color": Palette.AMBER, "shape": "square", "sound": "pylon_plant", "hud": "", "objective": "", "priority": 1},
	"shop_left": {"group": "economy", "color": Palette.AMBER, "shape": "arrow", "sound": "pylon_eject", "hud": "", "objective": "", "priority": 1},
	"shop_bought": {"group": "economy", "color": Palette.AMBER, "shape": "diamond", "sound": "part_get", "sound_next": "shop_bell", "hud": "", "objective": "", "priority": 2},
	"shop_charge": {"group": "economy", "color": Palette.AMBER, "shape": "core", "sound": "core_socket", "sound_next": "shop_bell", "hud": "", "objective": "", "priority": 2},
	"shop_rerolled": {"group": "economy", "color": Palette.SANDSTONE, "shape": "square", "sound": "clank", "sound_next": "bench_clank", "hud": "", "objective": "", "priority": 1},
	"shop_sold": {"group": "economy", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "scrap_tick", "sound_next": "bench_clank", "hud": "", "objective": "", "priority": 1},
	"shop_refused": {"group": "economy", "color": Palette.SAND, "shape": "cross", "sound": "ui_tick", "sound_next": "moss_grumble", "hud": "", "objective": "", "priority": 1},
	"moss_beat": {"group": "economy", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "sound_next": "moss_babble", "hud": "", "objective": "", "priority": 1},
	"moss_relent": {"group": "economy", "color": Palette.AMBER, "shape": "star", "sound": "found_chime", "sound_next": "moss_babble_sigh", "hud": "", "objective": "", "priority": 2},
	"item_proc": {"group": "economy", "color": Palette.AMBER, "shape": "diamond", "sound": "found_chime", "sound_next": "trigger_tick", "hud": "", "objective": "", "priority": 0},
	"par_split": {"group": "flow", "color": Palette.SAND, "shape": "bar", "sound": "ui_tick", "hud": "", "objective": "", "priority": 0},
	"reward_common": {"group": "economy", "color": Palette.SANDSTONE, "shape": "diamond", "sound": "rarity_tick", "hud": "", "objective": "", "priority": 1,
		"tier": "common", "pause": "never"},
	"reward_rare": {"group": "economy", "color": Palette.COBALT, "shape": "ring", "sound": "rarity_bell", "hud": "", "objective": "", "priority": 1,
		"tier": "rare", "pause": "never", "stop_ms": 45.0, "ring_m": 4.5, "flare_s": 0.5},
	"reward_reveal": {"group": "economy", "color": Palette.AMBER, "shape": "diamond", "sound": "reveal_clank", "sound_snap": "synergy_hit", "hud": "", "objective": "", "priority": 2,
		"tier": "reveal", "pause": "never", "heart": Palette.ARC, "in_s": 0.22, "hold_s": 2.4, "out_s": 0.25, "snap_s": 0.18, "words": 6,
		"stamps": {"common": "FIELD KIT", "rare": "FLEET GRADE", "relic": "RELIC", "evolved": "EVOLVED", "evolution": "EVOLVED", "first": "NEW"}},
	"reward_ceremony": {"group": "economy", "color": Palette.AMBER, "shape": "star", "sound": "ceremony_build", "sound_burst": "ceremony_resolve", "hud": "", "objective": "", "priority": 3,
		"tier": "ceremony", "pause": "calm", "burst_role": "class", "in_s": 0.25, "build_s": 1.4, "hold_s": 1.8, "out_s": 0.25,
		"calm_hold_s": 0.4, "threat_m": 30.0, "enemy_m": 24.0, "fall_speed": 4.0},
	"reward_payoff": {"group": "economy", "color": Palette.AMBER, "shape": "diamond", "sound": "rarity_bell", "hud": "", "objective": "", "priority": 1,
		"tier": "payoff", "pause": "never", "flash_s": 0.7},
	"armor_hit": {"group": "combat", "color": Palette.AMBER, "shape": "burst", "sound": "armor_shed", "hud": "", "objective": "", "priority": 1},
	"armor_reclaim": {"group": "economy", "color": Palette.AMBER, "shape": "square", "sound": "armor_reclaim", "hud": "", "objective": "", "priority": 1},
	"armor_deflect": {"group": "combat", "color": Palette.SAND, "shape": "square", "sound": "armor_deflect", "hud": "", "objective": "", "priority": 1},
}

const REWARD_TIERS := ["common", "rare", "reveal", "ceremony"]
const REWARD_TIER_BY_RARITY := {"common": "common", "rare": "rare", "relic": "reveal", "evolved": "ceremony", "evolution": "ceremony"}
const CEREMONY_SOURCES := ["gate", "boss", "vault", "cache", "cage", "warden", "evolution"]
# The player picked these themselves seconds ago, so no card comes up to tell them what they took. A guard's part has none
# either: the ball says what it is as it clicks on (hud.gd). A card would wait for a quiet moment, and come long after the win.
const CHOSEN_SOURCES := ["guard", "start_pick", "gate", "boss_cobalt", "shop", "station", "tri_terminal", "fabricator", "part_press", "alt_loadout"]
const REWARD_RUNGS := {"common": 0, "rare": 4, "relic": 5, "evolved": 7, "evolution": 7}
const REWARD_RUNG_CUES := {"rare": "rung_coil"}
# Paid for without knowing which part comes out.
const BLIND_BUYS := ["salvage_auction", "trade_chest"]


static func reward_row(tier: String) -> Dictionary:
	return LOOT_ROWS.get("reward_" + tier, {})


const ANCIENT_LIGHT := Palette.ANCIENT
const WORLD_ROWS := {
	"hook_taken": {"group": "economy", "color": Palette.AMBER, "shape": "diamond", "sound": "smash_crack", "db": 2.0, "hud": "", "objective": "", "priority": 2},
	"hook_held": {"group": "economy", "color": Palette.SAND, "shape": "ring", "sound": "clank", "sound_next": "bench_clank", "db": 2.0, "hud": "", "objective": "", "priority": 2},
	"gate_unbarred": {"group": "economy", "color": Palette.AMBER, "shape": "bar", "sound": "clank", "sound_next": "world_gate", "hud": "", "objective": "", "priority": 1},
	"ground_slump": {"group": "event", "color": Palette.HAZARD, "shape": "bar", "pattern": "dust_crack", "dust_height_m": 3.0, "crack_width_m": 0.3, "sound": "threat_tick", "sound_next": "rock_grind_dust_hiss", "hud": "", "objective": "", "priority": 2},
	"ground_slump_landed": {"group": "event", "color": Palette.HAZARD, "shape": "bar", "pattern": "dust_crack", "dust_height_m": 3.0, "crack_width_m": 0.3, "sound": "slam_boom", "sound_next": "rockfall_boom", "hud": "", "objective": "", "priority": 2},
	"flood_rising": {"group": "event", "color": Palette.HAZARD, "shape": "wave", "sound": "threat_whistle", "sound_next": "flood_falling_pure", "hud": "", "objective": "", "priority": 2},
	"flood_landed": {"group": "event", "color": Palette.HAZARD, "shape": "wave", "sound": "slam_boom", "sound_next": "flood_drop", "hud": "", "objective": "", "priority": 2},
	"fleet_inbound": {"group": "event", "color": Palette.HAZARD, "shape": "cross", "sound": "threat_whistle", "sound_next": "fleet_falling_pure", "hud": "", "objective": "", "priority": 2},
	"fleet_landed": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "slam_boom", "sound_next": "fleet_anvil_brass_drop", "hud": "", "objective": "", "priority": 2},
	"cage_rising": {"group": "event", "color": Palette.HAZARD, "shape": "chevron", "sound": "threat_tick", "sound_next": "lift_chuff_clank", "hud": "", "objective": "", "priority": 2},
	"cage_landed": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "slam_boom", "sound_next": "fleet_anvil_brass_drop", "hud": "", "objective": "", "priority": 2},
	"zipline_inbound": {"group": "event", "color": Palette.HAZARD, "shape": "arrow", "sound": "threat_whistle", "sound_next": "fleet_falling_pure", "hud": "", "objective": "", "priority": 2},
	"zipline_landed": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "slam_boom", "sound_next": "fleet_anvil_brass_drop", "hud": "", "objective": "", "priority": 2},
	"ancient_stirring": {"group": "event", "color": Palette.HAZARD, "shape": "ring", "sound": "threat_whistle", "sound_next": "ancient_falling_pure", "hud": "", "objective": "", "priority": 2},
	"ancient_erupted": {"group": "event", "color": ANCIENT_LIGHT, "shape": "burst", "sound": "slam_boom", "sound_next": "ancient_family_drop", "hud": "", "objective": "", "priority": 2},
	"boiler_pressure": {"group": "event", "color": Palette.HAZARD, "shape": "ring", "sound": "threat_whistle", "sound_next": "boiler_falling_pure", "hud": "", "objective": "", "priority": 2},
	"boiler_landed": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "slam_boom", "sound_next": "steam_whistle_percussion_drop", "hud": "", "objective": "", "priority": 2},
	"lightning_charge": {"group": "event", "color": Palette.HAZARD, "shape": "cross", "sound": "threat_whistle", "sound_next": "lightning_falling_pure", "hud": "", "objective": "", "priority": 2},
	"lightning_landed": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "slam_boom", "sound_next": "lightning_strike", "hud": "", "objective": "", "priority": 2},
	"crust_crack": {"group": "event", "color": Palette.SAND, "harmless": true, "outline": false, "dark_rim": true, "shape": "ring", "sound": "threat_tick", "sound_next": "rock_grind_dust_hiss", "hud": "", "objective": "", "priority": 2},
	"crust_crack_landed": {"group": "event", "color": Palette.SANDSTONE, "outline": false, "shape": "burst", "sound": "slam_boom", "sound_next": "rockfall_boom", "hud": "", "objective": "", "priority": 2},
	"drain_gurgle": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "boost_whoosh", "sound_next": "ride_glide_wind", "hud": "", "objective": "", "priority": 1},
	"drain_landed": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "found_chime", "sound_next": "found_chime", "hud": "", "objective": "", "priority": 1},
	"trestle_groan": {"group": "event", "color": Palette.HAZARD, "shape": "bar", "sound": "threat_tick", "sound_next": "rock_grind_dust_hiss", "hud": "", "objective": "", "priority": 2},
	"trestle_cracked": {"group": "event", "color": Palette.SAND, "shape": "burst", "sound": "shatter", "sound_next": "destructible_timber", "hud": "", "objective": "", "priority": 2},
	"trestle_landed": {"group": "event", "color": Palette.HAZARD, "shape": "bar", "sound": "slam_boom", "sound_next": "rockfall_boom", "hud": "", "objective": "", "priority": 2},
	"timbers_gone": {"group": "event", "color": Palette.HAZARD, "shape": "bar", "sound": "slam_boom", "sound_next": "flood_drop", "hud": "", "objective": "", "priority": 2},
	"rogue_beaten_off": {"group": "event", "color": Palette.SAND, "shape": "burst", "sound": "clank", "sound_next": "destructible_steel", "hud": "", "objective": "", "priority": 2},
	"pig_sent": {"group": "event", "color": Palette.SAND, "shape": "arrow", "sound": "land_thud", "hud": "", "objective": "", "priority": 1},
	"pig_struck": {"group": "event", "color": Palette.SAND, "shape": "burst", "sound": "clank", "sound_next": "destructible_steel", "hud": "", "objective": "", "priority": 2},
	"pigs_loose": {"group": "event", "color": Palette.SAND, "shape": "arrow", "sound": "slam_boom", "sound_next": "pigs_loose", "hud": "", "objective": "", "priority": 2},
	"surge_loose": {"group": "event", "color": Palette.HAZARD, "shape": "arrow", "sound": "clank", "sound_next": "destructible_timber", "hud": "", "objective": "", "priority": 2},
	"surge_burst": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "slam_boom", "sound_next": "rockfall_boom", "hud": "", "objective": "", "priority": 2},
	"rake_let_go": {"group": "event", "color": Palette.HAZARD, "shape": "bar", "sound": "clank", "sound_next": "chain_crash", "hud": "", "objective": "", "priority": 2},
	"rake_load_landed": {"group": "event", "color": Palette.HAZARD, "shape": "bar", "sound": "slam_boom", "sound_next": "rockfall_boom", "hud": "", "objective": "", "priority": 2},
	"fuel_drum_blew": {"group": "event", "color": Palette.SAND, "shape": "burst", "sound": "slam_boom", "sound_next": "bomb_blast_1", "hud": "", "objective": "", "priority": 1},
	"trestle_wrecked": {"group": "event", "color": Palette.SAND, "shape": "burst", "sound": "shatter", "sound_next": "destructible_timber", "hud": "", "objective": "", "priority": 1},
	"lightning_mark": {"group": "event", "color": Palette.HAZARD, "shape": "ring", "sound": "threat_whistle", "sound_next": "lightning_falling_pure", "hud": "", "objective": "", "priority": 2},
	"lightning_mark_landed": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "slam_boom", "sound_next": "lightning_strike", "hud": "", "objective": "", "priority": 2},
	"reactor_overload": {"group": "event", "color": Palette.HAZARD, "shape": "ring", "sound": "threat_whistle", "sound_next": "boiler_falling_pure", "hud": "", "objective": "", "priority": 2},
	"reactor_landed": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "slam_boom", "sound_next": "crater_crump_sub_boom", "hud": "", "objective": "", "priority": 2},
	"sluice_siren": {"group": "event", "color": Palette.VERDIGRIS, "shape": "chevron", "sound": "beacon_hum", "sound_next": "sluice_siren_two_tone", "hud": "", "objective": "", "priority": 2},
	"sluice_landed": {"group": "event", "color": Palette.VERDIGRIS, "shape": "chevron", "sound": "boost_whoosh", "sound_next": "sluice_gush_roar", "hud": "", "objective": "", "priority": 2},
	"shell_air_shift": {"group": "movement", "color": Palette.AMBER, "shape": "ring", "sound": "shell_spring", "hud": "", "objective": "", "priority": 1},
	"lift_weighed": {"group": "event", "color": Palette.SAND, "shape": "ring", "sound": "clank", "sound_next": "world_contraption", "hud": "", "objective": "", "priority": 0},
	"lift_fired": {"group": "event", "color": Palette.SAND, "shape": "chevron", "sound": "boost_whoosh", "sound_next": "lift_chuff_clank", "hud": "", "objective": "", "priority": 1},
	"launcher_charging": {"group": "event", "color": Palette.SAND, "shape": "ring", "sound": "beacon_hum", "sound_next": "steam_whistle_rise", "hud": "", "objective": "", "priority": 0},
	"cannon_fired": {"group": "event", "color": Palette.SAND, "shape": "arrow", "sound": "launch_roar", "sound_next": "cannon_bang_rail_whoosh", "hud": "", "objective": "", "priority": 1},
	"trebuchet_fired": {"group": "event", "color": Palette.SAND, "shape": "arrow", "sound": "launch_roar", "sound_next": "trebuchet_creak_whoosh", "hud": "", "objective": "", "priority": 1},
	"glaze_skim": {"group": "event", "color": Palette.LEDGER, "shape": "wave", "sound": "line_zip", "sound_next": "glaze_skim_hiss", "hud": "", "objective": "", "priority": 0},
	"cinder_glow": {"group": "event", "color": Palette.HAZARD, "shape": "ring", "sound": "threat_tick", "sound_next": "rock_grind_dust_hiss", "hud": "", "objective": "", "priority": 1},
	"cinder_burn": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "threat_tick", "sound_next": "valve_womp_hiss", "hud": "", "objective": "", "priority": 2},
	"cinder_cooled": {"group": "event", "color": Palette.SAND, "shape": "wave", "sound": "boost_whoosh", "sound_next": "valve_womp_hiss", "hud": "", "objective": "", "priority": 0},
	"geyser_fired": {"group": "event", "color": Palette.SAND, "shape": "arrow", "sound": "launch_roar", "sound_next": "geyser_whistle_bang", "hud": "", "objective": "", "priority": 1},
	"valve_smashed": {"group": "event", "color": Palette.SAND, "shape": "ring", "sound": "slam_boom", "sound_next": "valve_womp_hiss", "hud": "", "objective": "", "priority": 2},
	"route_opened": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "found_chime", "sound_next": "found_chime", "hud": "", "objective": "", "priority": 1},
	"cave_in_crumble": {"group": "event", "color": Palette.HAZARD, "shape": "ring", "sound": "threat_tick", "sound_next": "rock_grind_dust_hiss", "hud": "", "objective": "", "priority": 2},
	"cave_in_swap": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "slam_boom", "sound_next": "rockfall_boom", "hud": "", "objective": "", "priority": 2},
	"impact_incoming": {"group": "event", "color": Palette.HAZARD, "shape": "cross", "sound": "threat_whistle", "sound_next": "far_thunk_falling_whistle", "hud": "", "objective": "", "priority": 2},
	"impact_swap": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "slam_boom", "sound_next": "crater_crump_sub_boom", "hud": "", "objective": "", "priority": 2},
	"crater_ride": {"group": "event", "color": Palette.SANDSTONE, "shape": "ring", "sound": "boost_whoosh", "sound_next": "rail_ride_whoosh", "hud": "", "objective": "", "priority": 1},
	"layer_undercroft": {"group": "event", "color": Palette.VERDIGRIS, "shape": "none", "sound": "ui_tick", "sound_next": "music_layer_reese_sub", "hud": "", "objective": "", "priority": 0},
	"layer_shelf": {"group": "event", "color": Palette.SANDSTONE, "shape": "none", "sound": "ui_tick", "sound_next": "music_layer_theme", "hud": "", "objective": "", "priority": 0},
	"layer_sky": {"group": "event", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "sound_next": "music_layer_bells_arp", "hud": "", "objective": "", "priority": 0},
	"layer_crown_hoodoos": {"group": "event", "color": Palette.SANDSTONE, "shape": "none", "sound": "ui_tick", "sound_next": "music_layer_crown_hoodoos", "hud": "", "objective": "", "priority": 0},
	"layer_crown_alcove": {"group": "event", "color": Palette.SANDSTONE, "shape": "none", "sound": "ui_tick", "sound_next": "music_layer_crown_alcove", "hud": "", "objective": "", "priority": 0},
	"layer_crown_toppled": {"group": "event", "color": Palette.SANDSTONE, "shape": "none", "sound": "ui_tick", "sound_next": "music_layer_crown_toppled", "hud": "", "objective": "", "priority": 0},
	"layer_crown_ramp": {"group": "event", "color": Palette.SAND, "shape": "none", "sound": "ui_tick", "sound_next": "music_layer_crown_ramp", "hud": "", "objective": "", "priority": 0},
	"layer_mind_quote_spillway": {"group": "event", "color": ANCIENT_LIGHT, "shape": "none", "sound": "ui_tick", "sound_next": "music_layer_mind_quote_spillway", "hud": "", "objective": "", "priority": 0},
	"ride_grapple_line": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "grapple_clink", "sound_next": "ride_cable_clink", "hud": "", "objective": "", "priority": 1},
	"ride_glide_drop": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "dash_whoosh", "sound_next": "ride_glide_wind", "hud": "", "objective": "", "priority": 1},
	"ride_skylight": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "boost_whoosh", "sound_next": "ride_rail_hum", "hud": "", "objective": "", "priority": 1},
	"ride_chute": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "boost_whoosh", "sound_next": "ride_rolling_metal", "hud": "", "objective": "", "priority": 1},
	"ride_bowl": {"group": "event", "color": Palette.SANDSTONE, "shape": "ring", "sound": "boost_whoosh", "sound_next": "ride_bowl_carve", "hud": "", "objective": "", "priority": 1},
	"ride_drop": {"group": "event", "color": Palette.SANDSTONE, "shape": "arrow", "sound": "dash_whoosh", "sound_next": "ride_drop_swoop", "hud": "", "objective": "", "priority": 1},
	"ride_ledge": {"group": "event", "color": Palette.SANDSTONE, "shape": "bar", "sound": "boost_whoosh", "sound_next": "ride_ledge_scuff", "hud": "", "objective": "", "priority": 1},
	"ride_hop": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "dash_whoosh", "sound_next": "ride_hop_lift", "hud": "", "objective": "", "priority": 1},
	"ride_sheet": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "boost_whoosh", "sound_next": "ride_sheet_swell", "hud": "", "objective": "", "priority": 1},
	"mind_struck": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "core_slam", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"mind_shut": {"group": "event", "color": Palette.SANDSTONE, "shape": "bar", "sound": "anchor_clunk", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"mind_blocked": {"group": "event", "color": Palette.SANDSTONE, "shape": "bar", "sound": "bat_return_clang", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"mind_plate": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "drop_thud", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"mind_cards": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "breach_crack", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"mind_weight": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "chain_crash", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	# danger: the strikes where the hand points
	"hand_points": {"group": "event", "color": Palette.HAZARD, "shape": "arrow", "sound": "jolt_layer_tell", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	# danger: the strikes on both sides of the way
	"hand_closes": {"group": "event", "color": Palette.HAZARD, "shape": "bar", "sound": "warn_cut", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	# danger: the row of strikes that runs with the hand
	"hand_sweeps": {"group": "event", "color": Palette.HAZARD, "shape": "wave", "sound": "threat_whoosh", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hand_calls_jar": {"group": "event", "color": Palette.LEDGER_CREAM, "shape": "ring", "sound": "rope_chance", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hoist_ride": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "boost_whoosh", "sound_next": "hoist_winch_g5", "hud": "", "objective": "", "priority": 1},
	"hoist_struck": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "hoist_struck", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hoist_level": {"group": "event", "color": Palette.SANDSTONE, "shape": "ring", "sound": "arena_lock_slam", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hoist_weak": {"group": "event", "color": Palette.SANDSTONE, "shape": "arrow", "sound": "drop_thud", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hoist_tap": {"group": "event", "color": Palette.SANDSTONE, "shape": "bar", "sound": "clank", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"hoist_miss": {"group": "event", "color": Palette.SANDSTONE, "shape": "bar", "sound": "hoist_miss", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"hoist_nudge": {"group": "event", "color": Palette.SANDSTONE, "shape": "chevron", "sound": "hoist_nudge", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"hoist_creak": {"group": "event", "color": Palette.SANDSTONE, "shape": "wave", "sound": "guard_creak", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hoist_ore_hung": {"group": "event", "color": Palette.LEDGER_CREAM, "shape": "ring", "sound": "rope_chance", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hoist_ore": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "rockfall_boom", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hoist_snap": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "chain_crash", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hoist_prop_crack": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "breach_crack", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hoist_prop_out": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "hoist_prop_out", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"hoist_through": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "hoist_through", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"caisson_vent": {"group": "event", "color": Palette.HAZARD, "shape": "wave", "sound": "threat_whistle", "sound_next": "boiler_falling_pure", "hud": "", "objective": "", "priority": 1},
	"cage_side_torn": {"group": "event", "color": Palette.STEEL, "shape": "burst", "sound": "chain_crash", "sound_next": "destructible_steel", "hud": "", "objective": "", "priority": 2},
	"cage_side_sticks": {"group": "event", "color": Palette.STEEL, "shape": "burst", "sound": "slam_boom", "sound_next": "clank", "hud": "", "objective": "", "priority": 2},
	"relief_valve": {"group": "event", "color": Palette.LEDGER_CREAM, "shape": "ring", "sound": "valve_chance", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"relief_valve_shut": {"group": "event", "color": Palette.LEDGER_CREAM, "shape": "ring", "sound": "valve_womp_hiss", "sound_next": "", "hud": "", "objective": "", "priority": 2},
	"pool_swell": {"group": "event", "color": Palette.SANDSTONE, "shape": "wave", "sound": "boost_whoosh", "sound_next": "pool_low_swell", "hud": "", "objective": "", "priority": 1},
	"landmark_hum": {"group": "event", "color": ANCIENT_LIGHT, "shape": "wave", "sound": "beacon_hum", "sound_next": "landmark_sub_pulse", "hud": "", "objective": "", "priority": 0},
	"thermal_ride": {"group": "event", "color": Palette.SAND, "shape": "wave", "sound": "boost_whoosh", "sound_next": "thermal_updraft_swell", "hud": "", "objective": "", "priority": 1},
	"net_catch": {"group": "event", "color": Palette.SAND, "shape": "wave", "sound": "dash_whoosh", "sound_next": "ride_ledge_scuff", "hud": "", "objective": "", "priority": 1},
	"net_throw": {"group": "event", "color": Palette.SAND, "shape": "arrow", "sound": "boost_whoosh", "sound_next": "net_throw_snap", "hud": "", "objective": "", "priority": 1},
	"warp_snapped": {"group": "event", "color": Palette.SAND, "shape": "burst", "sound": "line_twang", "sound_next": "zipline_snap", "hud": "", "objective": "", "priority": 1},
	"dye_spilled": {"group": "event", "color": Palette.SAND, "shape": "wave", "sound": "shatter", "sound_next": "sluice_gush_roar", "hud": "", "objective": "", "priority": 1},
	"works_stopped": {"group": "event", "color": Palette.BRASS, "shape": "square", "sound": "slam_boom", "sound_next": "warden_gate_release", "hud": "", "objective": "", "priority": 1},
	"isle_landed": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "slam_boom", "sound_next": "isle_down", "hud": "", "objective": "", "priority": 2},
	"wall_crumbled": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "shatter", "sound_next": "cracked_wall_crumble", "hud": "", "objective": "", "priority": 1},
	"off_shift_bumped": {"group": "event", "color": Palette.SANDSTONE, "shape": "ring", "sound": "clank", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"tank_burst": {"group": "event", "color": Palette.BRASS, "shape": "burst", "sound": "shatter", "sound_next": "valve_womp_hiss", "hud": "", "objective": "", "priority": 1},
	"reactor_vented": {"group": "event", "color": ANCIENT_LIGHT, "shape": "wave", "sound": "beacon_hum", "sound_next": "reactor_vent_sine_plume", "hud": "", "objective": "", "priority": 1},
	"bay_bell": {"group": "event", "color": Palette.SAND, "shape": "ring", "sound": "found_chime", "sound_next": "bay_bell_ring", "hud": "", "objective": "", "priority": 1},
	"bay_jukebox": {"group": "event", "color": Palette.AMBER, "shape": "wave", "sound": "ui_tick", "sound_next": "lounge_flip", "hud": "", "objective": "", "priority": 1},
	"bay_marble_note": {"group": "event", "color": Palette.SAND, "shape": "square", "sound": "scrap_tick", "sound_next": "marble_tick_ladder", "hud": "", "objective": "", "priority": 1},
	"bay_pins": {"group": "event", "color": Palette.SAND, "shape": "burst", "sound": "hit_thwack", "sound_next": "pins_crash", "hud": "", "objective": "", "priority": 1},
	"sign_knocked": {"group": "event", "color": Palette.SAND, "shape": "burst", "sound": "destructible_wood", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"wheel_knocked": {"group": "event", "color": Palette.STEEL, "shape": "burst", "sound": "destructible_scrap", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"heavy_knocked": {"group": "event", "color": Palette.STEEL, "shape": "burst", "sound": "destructible_steel", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"stone_marked": {"group": "event", "color": Palette.SANDSTONE, "shape": "burst", "sound": "destructible_masonry", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"camp_answer": {"group": "event", "color": Palette.SAND, "shape": "burst", "sound": "destructible_wood", "sound_next": "", "hud": "", "objective": "", "priority": 1},
	"lap_started": {"group": "event", "color": Palette.SAND, "shape": "chevron", "sound": "ui_tick", "sound_next": "lap_start_tick", "hud": "", "objective": "", "priority": 1},
	"lap_checkpoint": {"group": "event", "color": Palette.SAND, "shape": "chevron", "sound": "scrap_tick", "sound_next": "lap_checkpoint_tick", "hud": "", "objective": "", "priority": 1},
	"lap_finished": {"group": "event", "color": Palette.SAND, "shape": "star", "sound": "found_chime", "sound_next": "lap_done_beeps", "hud": "Lap {seconds} s", "objective": "", "priority": 2},
	"steam_lift_fired": {"group": "event", "color": Palette.SAND, "shape": "arrow", "sound": "launch_roar", "sound_next": "return_launch_arpeggio", "hud": "", "objective": "", "priority": 1},
	"breach_opened": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "breach_crack", "sound_next": "plate_crack_rubble_fall", "hud": "", "objective": "", "priority": 1},
	"ledger_returned": {"group": "event", "color": Palette.SAND, "shape": "star", "sound": "found_chime", "hud": "", "objective": "", "priority": 1},
	"machine_calls": {"group": "combat", "color": Palette.HAZARD, "shape": "chevron", "sound": "flank_call", "hud": "", "objective": "", "priority": 2},
	"yard_started": {"group": "event", "color": Palette.HAZARD, "shape": "ring", "sound": "slam_boom", "sound_next": "yard_arrival", "hud": "", "objective": "", "priority": 2},
	"arena_wave": {"group": "event", "color": Palette.HAZARD, "shape": "cross", "sound": "threat_whistle", "sound_next": "arena_wave_whistle", "hud": "", "objective": "", "priority": 2},
	"yard_won": {"group": "event", "color": Palette.SANDSTONE, "shape": "ring", "sound": "found_chime", "sound_next": "yard_bells", "hud": "", "objective": "", "priority": 2},
	"overtime_offered": {"group": "event", "color": Palette.BRASS, "shape": "ring", "sound": "overtime_offer", "hud": "", "objective": "", "priority": 1},
	"overtime_rung": {"group": "event", "color": Palette.BRASS, "shape": "burst", "sound": "overtime_ring", "hud": "", "objective": "", "priority": 2},
	"overtime_filled": {"group": "event", "color": Palette.BRASS, "shape": "ring", "sound": "overtime_fill", "hud": "", "objective": "", "priority": 2},
	# danger: the hit that spilled the pot
	"overtime_spilled": {"group": "event", "color": Palette.HAZARD, "shape": "burst", "sound": "overtime_spill", "hud": "", "objective": "", "priority": 2},
	"overtime_paid": {"group": "event", "color": Palette.BRASS, "shape": "star", "sound": "overtime_pay", "hud": "", "objective": "", "priority": 2},
	"sluice_warning": {"group": "event", "color": Palette.HAZARD, "shape": "arrow", "sound": "threat_whistle", "sound_next": "sluice_valve_warning", "hud": "", "objective": "", "priority": 2},
	"call_window": {"group": "event", "color": Palette.BRASS, "shape": "square", "sound": "found_chime", "sound_next": "call_tick", "hud": "", "objective": "", "priority": 1},
	"shot_called": {"group": "event", "color": Palette.BRASS, "shape": "square", "sound": "clank", "sound_next": "call_ink", "hud": "", "objective": "", "priority": 2},
	"call_met": {"group": "event", "color": Palette.BRASS, "shape": "star", "sound": "found_chime", "sound_next": "call_success", "hud": "", "objective": "", "priority": 2},
	"call_missed": {"group": "event", "color": Palette.CHARCOAL, "shape": "square", "sound": "clank", "sound_next": "call_drop", "hud": "", "objective": "", "priority": 1},
	"sluice_open": {"group": "event", "color": Palette.HAZARD, "shape": "ring", "sound": "slam_boom", "sound_next": "sluice_valve_open", "hud": "", "objective": "", "priority": 2},
	"kindness_offered": {"group": "event", "color": Palette.KINDNESS, "shape": "ring", "sound": "kindness_chime", "hud": "", "objective": "", "priority": 1},
	"quick_sync": {"group": "event", "color": Palette.BRASS, "shape": "ring", "sound": "quick_sync_horn", "hud": "", "objective": "", "priority": 2},
	"shift_over": {"group": "event", "color": Palette.AMBER, "shape": "burst", "sound": "shift_over_sigh", "hud": "", "objective": "", "priority": 2},
	"site_flip": {"group": "event", "color": Palette.SAND, "shape": "diamond", "sound": "site_flip", "hud": "", "objective": "", "priority": 1},
}


static func world_row(kind: String) -> Dictionary:
	return WORLD_ROWS.get(kind, {})
