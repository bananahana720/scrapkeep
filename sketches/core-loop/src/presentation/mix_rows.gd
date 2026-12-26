extends RefCounted

const BUS_DB := {"Music": -1.0, "CombatPriority": -2.0, "SFX": -6.0, "UI": -8.0, "Ambient": -7.0}

const SFX_COMP := {"threshold_db": -16.0, "ratio": 3.0, "attack_us": 3000.0, "release_ms": 120.0, "gain_db": 0.0}
const SFX_CEILING_DB := -2.0
const PRIORITY_CEILING_DB := -1.5
const MASTER_COMP := {"threshold_db": -14.0, "ratio": 2.5, "attack_us": 8000.0, "release_ms": 200.0, "gain_db": 0.0}
const MASTER_CEILING_DB := -1.5

const PRIORITY_SOUNDS := [
	"crit_ping", "boss_weak_hit", "shatter", "chunk_low", "guard_creak",
	"foreman_tell", "dispatcher_tell", "splitter_tell", "linker_tell",
	"jolt_layer_tell", "bat_return_clang", "found_chime",
]
const PRIORITY_EXEMPT_ROOM := [
	"crit_ping", "boss_weak_hit", "shatter", "chunk_low", "guard_creak",
	"foreman_tell", "dispatcher_tell", "splitter_tell", "linker_tell",
	"jolt_layer_tell", "bat_return_clang",
]

const STATES := {
	"menu": {"Music": -6.0, "Ambient": -14.0},
	"camp": {"Music": -8.0, "Ambient": -6.0},
	"roam": {"Music": -5.0},
	"combat": {"Music": -1.5, "Ambient": -5.0},
	"shop": {"Music": -8.0, "Ambient": -6.0},
	"miniboss": {"Ambient": -10.0},
	"boss_1": {"Music": -1.0, "Ambient": -14.0},
	"boss_2": {"Music": -0.5, "Ambient": -14.0},
	"boss_3": {"Ambient": -16.0},
	"boss_4": {"Ambient": -18.0},
	"run_over": {"Music": -7.0, "Ambient": -16.0},
}
const COMBAT_ON := 0.4
const COMBAT_OFF := 0.25


static func combat_after(was: bool, pressure: float) -> bool:
	if pressure >= COMBAT_ON:
		return true
	if pressure <= COMBAT_OFF:
		return false
	return was
const GLIDE_DOWN_DB_S := 30.0
const GLIDE_UP_DB_S := 6.0

const FOCUS := {"Music": -2.0, "Ambient": -8.0, "hold_s": 0.4}

const DROP_ROOM := {"duck": {"SFX": -5.0}, "lift": {"Music": 3.0}}
const DROP_ROOM_BARS := 2
const DROP_ROOM_LEAD_S := 0.1

const MAKE_ROOM := {
	"hurt": {"db": -10.0, "hold_s": 0.35},
	"near_whoosh": {"db": -8.0, "hold_s": 0.3, "only": ["threat_tear"]},
	"threat_window": {"db": -6.0, "hold_s": 0.38},
	"boss_telegraph": {"db": -7.5, "hold_s": 0.45},
	"ratchet_cue": {"db": -6.0, "hold_s": 0.38},
	"reactor_tick": {"db": -6.0, "hold_s": 0.35},
	"jolt_layer_tell": {"db": -6.0, "hold_s": 0.38},
	"tele_crane_sweep": {"db": -7.5, "hold_s": 0.45},
	"tele_slag_ring": {"db": -7.5, "hold_s": 0.45},
	"tele_charge": {"db": -7.5, "hold_s": 0.45},
	"tele_charge_wall": {"db": -7.5, "hold_s": 0.45},
	"tele_eject": {"db": -7.5, "hold_s": 0.45},
	"threat_tick": {"db": -6.0, "hold_s": 0.35},
	"threat_whoosh": {"db": -6.0, "hold_s": 0.35},
	"threat_whistle": {"db": -6.0, "hold_s": 0.35},
	"threat_hum": {"db": -6.0, "hold_s": 0.35},
	"warn_burrow": {"db": -6.0, "hold_s": 0.38},
	"warn_bore": {"db": -6.0, "hold_s": 0.38},
	"warn_lure": {"db": -6.0, "hold_s": 0.38},
	"warn_cut": {"db": -6.0, "hold_s": 0.38},
	"warn_winch": {"db": -6.0, "hold_s": 0.38},
	"warn_dive": {"db": -6.0, "hold_s": 0.38},
	"warn_tether": {"db": -6.0, "hold_s": 0.38},
	"warn_flap": {"db": -6.0, "hold_s": 0.38},
	"warn_reel": {"db": -6.0, "hold_s": 0.38},
}


static func room_db(room_for: String, sound: String, warning: bool, sounding := true) -> float:
	if sound == room_for or not MAKE_ROOM.has(room_for):
		return 0.0
	if MAKE_ROOM[room_for].has("only"):
		return float(MAKE_ROOM[room_for]["db"]) if sounding and sound in MAKE_ROOM[room_for]["only"] else 0.0
	if warning:
		return 0.0
	return float(MAKE_ROOM[room_for]["db"])

const CROWD_SOUNDS := ["weapon_zap", "hit_thwack", "clank", "scrap_tick", "cog_tick", "kill_pop",
	"dash_whoosh", "near_whoosh", "kest_kick_thump", "rarity_tick", "panel_note", "shell_spring", "land_thud", "hop",
	"pin_double_thwack", "rebound_spring_snap", "kest_snare_crack", "cracked_wall_crumble",
	"synergy_hit", "breach_crack", "scrap_rip", "line_zip", "wear_sputter", "zap_hum", "sable_root_fifth",
	"slag_sizzle", "armor_crack", "ice_form", "element_resolved", "panel_ratchet", "armor_reclaim", "armor_deflect",
	"destructible_wood", "destructible_scrap", "destructible_masonry", "destructible_steel",
	"vault_rise", "active_cutting_torch_heat"]
const CROWD_FREE := 6
const CROWD_DB_PER_DOUBLING := 3.0
const CROWD_FLOOR_DB := -9.0

const VOICE_DEFAULT := 3
const VOICE_LIMIT := {"weapon_zap": 3, "scrap_tick": 3, "cog_tick": 3, "hit_thwack": 3, "kill_pop": 3, "enemy_arrive": 2, "beacon_hum": 1, "sluice_siren_two_tone": 1, "steam_whistle_rise": 1, "ride_cable_clink": 2, "ride_rolling_metal": 1,
	"hop": 2, "land_thud": 2, "hurt": 2, "babble": 1, "rarity_tick": 2, "panel_note": 3, "clank": 2, "grapple_clink": 2,
	"swarm_buzz": 2, "kill_chain_tier": 1, "kill_chain_tier_1": 1, "kill_chain_tier_2": 1, "kill_chain_tier_3": 1, "kill_chain_tier_4": 1, "kill_chain_tier_5": 1,
	"achievement_chime": 1, "rescue_fanfare": 1,
	"menu_move": 2, "menu_confirm": 1, "menu_back": 1, "verb_fail": 1, "gauge_dry_click": 1, "marble_tick_ladder": 3,
	"drop_thud": 1, "drop_whiff": 1, "guard_creak": 1, "beacon_open_chime": 1, "callout_warden_chime": 1,
	"motif_accumulate": 1, "pin_double_thwack": 2,
	"motif_accumulate_sable": 1, "motif_accumulate_rivet": 1, "motif_accumulate_kest": 1, "motif_accumulate_tarn": 1,
	"motif_accumulate_tally": 1, "motif_accumulate_cannon": 1, "motif_accumulate_patch": 1,
	"bat_return_clang": 2,
	"kindness_chime": 1, "quick_sync_horn": 1, "shift_over_sigh": 1,
	"rail_rise": 1, "rail_sink": 1,
	"synergy_hit": 2, "breach_crack": 2, "shell_spring": 2, "rebound_spring_snap": 2, "scrap_rip": 2, "line_zip": 2,
	"wear_sputter": 2, "zap_hum": 2, "sable_root_fifth": 2, "shatter": 2, "cracked_wall_crumble": 2, "kest_snare_crack": 2,
	"slag_sizzle": 2, "armor_crack": 2, "ice_form": 2, "element_resolved": 2, "kest_kick_thump": 2, "dash_whoosh": 2,
	"crit_ping": 2, "chunk_low": 2, "smash_crack": 2, "vault_drop": 2, "vault_rise": 2, "active_cutting_torch_heat": 1,
	"panel_ratchet": 2, "panel_jackpot": 2, "armor_reclaim": 2, "armor_shed": 2, "armor_shed_small": 2, "armor_shed_big": 2,
	"armor_deflect": 2, "destructible_wood": 2, "destructible_scrap": 2, "destructible_masonry": 2, "destructible_steel": 2,
	"ring_out_fall": 2}
const MIN_GAP_MS := {"weapon_zap": 55, "scrap_tick": 40, "cog_tick": 40, "enemy_arrive": 200, "hit_thwack": 35, "land_thud": 80, "kill_pop": 45,
	"hurt": 90, "hop": 40, "womp": 45, "mind_sable": 600, "mind_rivet": 600, "mind_kest": 600, "mind_tarn": 600, "mind_tally": 600, "mind_cannon": 600, "mind_patch": 600,
	"grapple_clink": 60, "ride_cable_clink": 60, "ride_rolling_metal": 250, "ride_hop_lift": 60, "ride_ledge_scuff": 60, "line_bite": 60, "slam_boom": 60, "core_slam": 60,
	"grown_sub": 60, "grown_crack": 60, "grown_tail": 120, "grown_rattle": 120,
	"achievement_chime": 400, "rescue_fanfare": 400, "clank": 90, "bat_return_clang": 70, "rarity_tick": 45,
	"menu_move": 45, "menu_confirm": 90, "menu_back": 90, "verb_fail": 150, "gauge_dry_click": 120, "marble_tick_ladder": 60,
	"rail_rise": 250, "rail_sink": 250,
	"drop_thud": 120, "drop_whiff": 200, "guard_creak": 700, "beacon_open_chime": 400, "callout_warden_chime": 300,
	"flood_drop": 60, "fleet_anvil_brass_drop": 60, "lightning_strike": 60, "rockfall_boom": 60, "crater_crump_sub_boom": 60,
	"steam_whistle_percussion_drop": 60, "ancient_family_drop": 60, "motif_line": 60, "pin_double_thwack": 90,
	"motif_line_sable": 60, "motif_line_rivet": 60, "motif_line_kest": 60, "motif_line_tarn": 60, "motif_line_tally": 60, "motif_line_cannon": 60, "motif_line_patch": 60,
	"sluice_valve_open": 60, "kindness_chime": 400, "quick_sync_horn": 200, "shift_over_sigh": 250,
	"synergy_hit": 45, "breach_crack": 45, "shell_spring": 45, "rebound_spring_snap": 60, "scrap_rip": 50, "line_zip": 50,
	"wear_sputter": 60, "zap_hum": 50, "sable_root_fifth": 50, "shatter": 55, "cracked_wall_crumble": 65, "kest_snare_crack": 55,
	"slag_sizzle": 50, "armor_crack": 50, "ice_form": 50, "element_resolved": 55, "kest_kick_thump": 55, "dash_whoosh": 55,
	"crit_ping": 45, "chunk_low": 55, "smash_crack": 55, "vault_drop": 80, "vault_rise": 50, "active_cutting_torch_heat": 60,
	"panel_ratchet": 45, "panel_note": 40, "panel_jackpot": 90, "armor_shed": 65, "armor_shed_small": 60,
	"armor_shed_big": 80, "armor_deflect": 55, "destructible_wood": 45, "destructible_scrap": 45, "destructible_masonry": 50,
	"destructible_steel": 50, "kill_chain_tier": 60, "kill_chain_tier_1": 60, "kill_chain_tier_2": 60, "kill_chain_tier_3": 60,
	"kill_chain_tier_4": 60, "kill_chain_tier_5": 60, "ring_out_fall": 80, "swarm_lock": 80, "swarm_scatter": 80}

const MENU_FLOWS := ["title", "class_select"]
const OVER_FLOWS := ["summary", "dead", "victory"]
const FIGHT_TRACKS := ["miniboss", "warden"]

# Anti-fatigue micro-variation per sound ID: [pitch_cents, volume_db].
# Musical / KEYED_SOUNDS / KEST_SOUNDS / kill_pop MUST keep pitch_cents == 0.0
# so harmonic tuning and SOUND-BIBLE pitch locks stay exact.
const JITTER := {
	"hit_thwack": [45.0, 1.0],
	"grown_sub": [35.0, 1.0],
	"grown_crack": [45.0, 1.0],
	"grown_tail": [40.0, 1.0],
	"grown_rattle": [50.0, 1.0],
	"weapon_zap": [15.0, 1.2],
	"clank": [60.0, 1.2],
	"shatter": [50.0, 1.2],
	"chunk_low": [40.0, 1.0],
	"armor_crack": [50.0, 1.2],
	"slag_sizzle": [55.0, 1.2],
	"zap_hum": [45.0, 1.0],
	"destructible_wood": [70.0, 1.5],
	"destructible_scrap": [70.0, 1.5],
	"destructible_masonry": [65.0, 1.5],
	"destructible_steel": [65.0, 1.5],
	"cracked_wall_crumble": [50.0, 1.2],
	"breach_crack": [45.0, 1.0],
	"scrap_rip": [50.0, 1.0],
	"line_zip": [45.0, 1.0],
	"wear_sputter": [55.0, 1.2],
	"crit_ping": [15.0, 0.8],
	"land_thud": [45.0, 1.0],
	"hop": [30.0, 0.8],
	"boost_whoosh": [35.0, 1.0],
	"dash_whoosh": [35.0, 1.0],
	"carve_release": [35.0, 1.0],
	"hurt": [35.0, 0.8],
	"armor_deflect": [45.0, 1.0],
	"armor_shed": [40.0, 1.0],
	"armor_shed_small": [45.0, 1.0],
	"armor_shed_big": [35.0, 1.0],
	"slam_boom": [35.0, 1.0],
	"womp": [35.0, 1.0],
	"panel_ratchet": [45.0, 1.0],
	"kest_kick_thump": [35.0, 1.0],
	"kest_snare_crack": [45.0, 1.0],
	"active_scrap_rocket": [35.0, 1.0],
	"active_glass_lance": [35.0, 1.0],
	"active_slag_mortar": [35.0, 1.0],
	"active_quake_knock": [35.0, 1.0],
	"active_lift_pulse": [35.0, 1.0],
	"active_silo_battery": [35.0, 1.0],
	"foreman_tell": [25.0, 0.8],
	"dispatcher_tell": [25.0, 0.8],
	"splitter_tell": [25.0, 0.8],
	"linker_tell": [25.0, 0.8],
	"foreman_break": [30.0, 1.0],
	"dispatcher_break": [30.0, 1.0],
	"splitter_break_clean": [30.0, 1.0],
	"splitter_break_split": [30.0, 1.0],
	"linker_break": [30.0, 1.0],
	# Pitch-locked / keyed repetitive cues: volume-only micro-variation.
	"kill_pop": [0.0, 1.2],
	"ice_form": [0.0, 1.0],
	"element_resolved": [0.0, 1.0],
	"shell_spring": [0.0, 1.0],
	"core_slam": [0.0, 0.8],
	"smash_crack": [0.0, 0.8],
	"pin_double_thwack": [0.0, 1.0],
	"rebound_spring_snap": [0.0, 1.0],
}


static func jitter_of(sound: String) -> Array:
	return JITTER.get(sound, [0.0, 0.0])


static func resolve(flow: String, camp_open: bool, track: String, boss_phase: int, shop: bool, combat: bool) -> String:
	if flow in MENU_FLOWS or flow == "":
		return "camp" if camp_open else "menu"
	if flow in OVER_FLOWS:
		return "run_over"
	if flow == "boss":
		return "boss_%d" % clampi(boss_phase, 1, 4)
	if track in FIGHT_TRACKS:
		return "miniboss"
	if shop:
		return "shop"
	return "combat" if combat else "roam"


static func state_db(state: String, bus: String) -> float:
	return float(STATES.get(state, {}).get(bus, 0.0))


static func crowd_db(live: int, priority: int) -> float:
	if priority >= 2 or live <= CROWD_FREE:
		return 0.0
	return maxf(CROWD_FLOOR_DB, -CROWD_DB_PER_DOUBLING * log(float(live) / CROWD_FREE) / log(2.0))


static func glide(now: float, want: float, delta: float, fast := false) -> float:
	if want < now or fast:
		if want > now:
			return minf(want, now + GLIDE_DOWN_DB_S * delta)
		return maxf(want, now - GLIDE_DOWN_DB_S * delta)
	return minf(want, now + GLIDE_UP_DB_S * delta)
