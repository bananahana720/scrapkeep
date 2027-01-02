extends RefCounted

const PlaceBus := preload("res://src/core/place_bus.gd")

const BUS_DB := {"Music": -1.0, "SFX": -9.0, "UI": -8.0, "Ambient": -7.0}

# Godot's compressor reads twice the overshoot: from a ratio of about 1.9 on, a louder sound comes out quieter.
const SFX_COMP := {"threshold_db": -6.0, "ratio": 1.3, "attack_us": 3000.0, "release_ms": 120.0, "gain_db": 0.0}
const SFX_CEILING_DB := -2.0
const MASTER_COMP := {"threshold_db": -8.0, "ratio": 1.5, "attack_us": 8000.0, "release_ms": 200.0, "gain_db": 0.0}
const MASTER_CEILING_DB := -1.5

# How the effects and the music share a fight; tuning `fight_mix` picks the row, "old" is the mix before it.
#   event_duck    a sound of priority 2 or more pulls the whole music to this level for so many seconds
#   danger_bass   a warning pulls the synth band's bass to this level (the recorded tracks have no such bus)
#   world_duck    lightning or a crack of the crust lands: level, seconds
#   fender_duck   a fender drum is struck: level, seconds
#   fight_moments, moments   the only events whose fanfare pulls the music down; without the keys, all of them do.
#                 The first are the fight's own turns, its end and the way out of it, and pull at any time; the
#                 second have nothing to do with a fight and pull only outside FIGHT_STATES
#   kick          the player's own hard hit makes a hole in the music: how deep, how long it holds, how long the way
#                 back is, and from what strength of a slam (0 to 1) and force of a blow on a machine it counts as hard.
#                 The hardest, a slam of 1 or a blow of `full_force`, goes down to `db`, one that is just hard to
#                 `least_db`. Within `gap_s` of the last one there is none, unless it goes deeper by `deeper_db`.
#                 In a recorded band the named stems step back by this much of it. Its drums do so above their own `hz`
#                 alone, where they hide a hit, so the kick keeps its body. The synth band has no stems: there the
#                 hole lies below `hz`
#   rest          the lane of every effect that is no warning and nothing the ball strikes: its level where the tune
#                 lies, and how much of that it gets back below and above; a warning presses it down (`warn_comp`).
#                 In FIGHT_STATES, in over `in_s` and out over `out_s`, and on the open road the same way while the
#                 ball's own weapon fires and for `gun_s` after its last shot; anywhere else the lane changes nothing
#   music_gap     the room for warnings in a fight: the music is this much lower between these two Hz, and as it was
#                 beside them. In FIGHT_STATES only, over the times of `rest`. While the warning of an attack sounds it is `warned_db`, in a fight or not:
#                 there in `open_s`, held for `hold_s` from the last warning's start, gone again after `back_s`
#   warn, shots   with it, warnings and what a shot hits leave the lows to the bass and the ball's own hits: how much
#                 below which `hz`. Without a row for shots their hits are in the lane of the ball's
const FIGHT_MIXES := {
	"old": {
		"master_comp": {"threshold_db": -14.0, "ratio": 2.5, "attack_us": 8000.0, "release_ms": 200.0, "gain_db": 0.0},
		"event_duck": [0.55, 0.35], "danger_bass": 0.3, "world_duck": [0.48, 0.55], "fender_duck": [0.45, 0.15]},
	"room": {
		"master_comp": MASTER_COMP,
		"fight_moments": ["run_started", "world_entered", "stage_entered", "stage_cleared", "run_ended", "beacon_unsealed",
			"ultimate_peak", "ultimate_landed", "boss_arena_entered", "boss_phase_changed", "boss_defeated"],
		"moments": ["reward_offered", "milestone_won", "event_announced", "event_started", "heft_class_changed",
			"synergy_discovered", "special_drop"],
		"kick": {"hz": 300.0, "least_db": -4.0, "db": -9.0, "deeper_db": 2.5, "hold_s": 0.07, "back_s": 0.12, "gap_s": 0.5,
			"slam_from": 0.5, "force_from": HARD_BLOW_FORCE, "full_force": 160.0, "stems": {"AceBass": 1.0, "AceOther": 1.0},
			"drums": {"bus": "AceDrums", "hz": 300.0, "share": 0.5}},
		"rest": {"in_s": 1.0, "out_s": 2.0, "gun_s": 1.0, "db": -7.0, "low": {"hz": 200.0, "db": 3.0}, "high": {"hz": 3000.0, "db": 9.0},
			"warn_comp": {"threshold_db": -30.0, "ratio": 1.4, "attack_us": 1000.0, "release_ms": 150.0, "gain_db": 0.0}},
		"music_gap": {"from_hz": 800.0, "to_hz": 6000.0, "db": -4.0, "warned_db": -13.0, "open_s": 0.03, "hold_s": 0.45, "back_s": 0.25},
		"warn": {"hz": 300.0, "db": -6.0},
		"shots": {"hz": 300.0, "db": -9.0}},
}

# What being hurt does to the whole mix (hurt_dull.gd), the short form of what low health does to the music: muffled means
# that you are hurt. Warnings, the hurt itself and the ball's own blows are left as they are.
#   hz, db        music, ambience and every other effect go through a low-pass this far down, and step back by this much
#   bad_db        after being hurt a lot the other effects step back by this much more
#   hold_s, back_s   how long it stays, and the way back
#   gap_s         they go dull at most this often; being hurt a lot only waits for the last time that was a lot too
const HURT_DULL := {"hz": 500.0, "db": -4.0, "bad_db": -10.0, "hold_s": 0.35, "back_s": 0.25, "gap_s": 1.5}

# What low health sounds like.
#   from, until   low below this share of full health, and no longer low from that share on. The flag on the gauge
#                 (instrument_reading.gd) goes by the same two, so what is seen, the hull_low sound and the music agree
#   moment        falling to low closes the music alone, a low-pass on its bus (music_dsp.gd): how far down, how long,
#                 the way back, which is shorter than a bar of any band. Then the music is whole again
#   gap_s         falling to low again sooner than this closes nothing
# Thin armour does nothing here: it can last for minutes, and the band leaves out its lead for it (ace_sequencer.gd).
const LOW_HEALTH := {"from": 0.25, "until": 0.35, "gap_s": 5.0,
	"moment": {"hz": 700.0, "hold_s": 1.5, "back_s": 1.0}}


static func low_health_after(was: bool, share: float) -> bool:
	return share < float(LOW_HEALTH["until" if was else "from"])


# Lanes of the effects mix, each a bus into "SFX" at 0 dB, so a mix can treat them apart. A warning
# (audio.gd says which sound is one) is in "warn", a sound listed here or beginning with a prefix here
# in "hits" (what the ball strikes, lands on, hooks and breaks) or, when a shot is its cause, in "shots",
# and every other effect in REST_BUS. In a fight FIGHT_MIXES thins out the last and takes the lows from
# warnings and shots.
const REST_BUS := PlaceBus.LANE
# Shots and the rest pass through one bus of their own, so that a hurt can treat them together.
const OTHERS_BUS := "SfxOthers"
const LANES := {
	"warn": {"bus": "SfxWarn"},
	"shots": {"bus": "SfxShots", "send": OTHERS_BUS},
	"hits": {"bus": "SfxHits", "prefixes": ["destructible_"], "sounds": [
		"hit_thwack", "ball_blow", "last_blow", "crit_ping", "kill_pop", "kill_crack", "timber_crack", "shatter", "curse_ball_break", "boss_weak_hit", "pin_double_thwack",
		"rebound_spring_snap", "shell_spring", "bat_return_clang", "zap_hum", "slag_sizzle",
		"slam_boom", "core_slam", "smash_crack", "womp", "land_thud", "hop", "ride_ledge_scuff",
		"armor_crack", "armor_deflect", "armor_holds", "armor_gives", "breach_crack", "cracked_wall_crumble",
		"chunk_low", "kest_snare_crack",
		"grown_crack", "grown_sub", "grown_tail", "grown_rattle", "line_bite", "line_hum",
		"hurt", "hurt_little", "blow_slid", "blow_taken_1", "blow_taken_2", "spare_frame"]},
}


# The kinds of strike that are the ball's own work: its body, and what it bats, swings or throws. Any other is a shot's.
const BALL_STRIKES := ["stomp", "ram", "slam", "pin", "shell", "flail", "debris"]
# The ball's own body. From HARD_BLOW_FORCE on it is a hard blow.
const BODY_STRIKES := ["stomp", "ram", "slam"]
# So is a machine that hits another as hard. It can go through a whole row of them: one thud in so many seconds, and the
# others are small hits.
const THROWN_BLOW_GAP_S := 0.25


static func lane_of(sound: String, warning: bool, shot := false) -> String:
	var row: Dictionary = LANES["hits"]
	# Being hurt is protected as a warning is, but its weight belongs with the hits.
	if warning and not sound in row["sounds"]:
		return "warn"
	if sound in row["sounds"] or row["prefixes"].any(func(prefix): return sound.begins_with(prefix)):
		return "shots" if shot else "hits"
	return ""


# The bus a lane's player sends to, "SFX" where the audio director has made none.
static func lane_bus(lane: String) -> String:
	var bus: String = LANES.get(lane, {}).get("bus", REST_BUS)
	return bus if AudioServer.get_bus_index(bus) >= 0 else "SFX"


# A bus's own effect by its class, not its place: a recorder puts its tap in front.
static func effect_of(bus_name: String, effect_class: String) -> AudioEffect:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus < 0:
		return null
	for i in AudioServer.get_bus_effect_count(bus):
		var effect := AudioServer.get_bus_effect(bus, i)
		if effect.get_class() == effect_class:
			return effect
	return null


# How many dB of its lows the warnings' lane takes at this moment, 0 outside a fight.
static func lows_taken_from_warnings() -> float:
	var shelf := effect_of(lane_bus("warn"), "AudioEffectLowShelfFilter") as AudioEffectFilter
	return -linear_to_db(shelf.gain) * 2.0 if shelf != null else 0.0


const STATES := {
	"menu": {"Music": -6.0, "Ambient": -14.0},
	"camp": {"Music": -8.0, "Ambient": -6.0},
	"roam": {"Music": -2.5},
	"combat": {"Music": -1.5, "Ambient": -5.0},
	"shop": {"Music": -8.0, "Ambient": -6.0},
	"miniboss": {"Ambient": -10.0},
	"boss_1": {"Music": -2.0, "Ambient": -14.0},
	"boss_2": {"Music": -1.5, "Ambient": -14.0},
	"boss_3": {"Ambient": -16.0},
	"boss_4": {"Ambient": -18.0},
	"victory": {"Music": 0.0, "Ambient": -6.0},
	"run_over": {"Music": -7.0, "Ambient": -16.0},
}
# A boss whose phases climb in their own steps, on top of the shared rows: each phase of the Waking is
# 1.5 to 2 dB above the one before, the last one full.
const BOSS_STEPS := {
	"waking": {"boss_1": -0.2, "boss_2": -0.3, "boss_3": -2.0, "boss_4": 0.0},
}
# The music draws breath as the boss's core opens, in its late phases. The next warning ends it.
const BOSS_BREATH := {
	"waking": {"from_phase": 3, "Music": -5.0, "hold_s": 3.8, "apart_s": 20.0},
}
const FIGHT_STATES := ["combat", "miniboss", "boss_1", "boss_2", "boss_3", "boss_4"]
const COMBAT_ON := 0.4
const COMBAT_OFF := 0.25
# Machines that are near and strike no blow bring the music this far: it leans in, and a fight that is over does not cut it off.
const WAITING_THREAT := 0.35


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
	"crowd_broken": {"db": -14.0, "hold_s": 0.7, "only": ["hit_tick", "shot_click", "reclaim_tick", "scrap_tick", "cog_tick", "cable_click",
		"synergy_hit", "panel_ratchet", "panel_note"]},
	"near_whoosh": {"db": -8.0, "hold_s": 0.3, "only": ["threat_tear"]},
	"near_air": {"db": -12.0, "hold_s": 0.3, "only": ["threat_tear"]},
	"core_slam": {"db": -4.0, "hold_s": 0.15, "only": ["armor_holds", "armor_gives"], "late": true},
	"reactor_tick": {"db": -8.0, "hold_s": 0.35, "only": ["bomb_blast_1", "bomb_blast_2", "bomb_blast_3"]},
	"threat_window": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"boss_telegraph": {"db": -7.5, "hold_s": 0.45},
	"ratchet_cue": {"db": -6.0, "hold_s": 0.38},
	"tele_crane_sweep": {"db": -7.5, "hold_s": 0.45},
	"tele_slag_ring": {"db": -7.5, "hold_s": 0.45},
	"tele_charge": {"db": -7.5, "hold_s": 0.45},
	"tele_charge_wall": {"db": -7.5, "hold_s": 0.45},
	"tele_eject": {"db": -7.5, "hold_s": 0.45},
	"tele_big_blow": {"db": -7.5, "hold_s": 0.45},
	"works_horn": {"db": -7.5, "hold_s": 0.45},
	"threat_tick": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.35},
	"threat_whoosh": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.35},
	"threat_whistle": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.35},
	"leave_spot": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.35},
	"threat_hum": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.35},
	"strike_now": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.2},
	"warn_burrow": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_bore": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_keg": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_belt": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_pour": {"db": -5.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_stay": {"db": -5.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_lure": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_cut": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_winch": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_dive": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_tether": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_flap": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_reel": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_leaf": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_lunge": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_jaw": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_disc": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_tube": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_net": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_slab": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_ballast": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_hook": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_lens": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_vent": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_hammer": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
	"warn_rack": {"db": -6.0, "blow_db": -2.0, "hold_s": 0.38},
}


# No enemy's warning, but it says where a danger is, so it gives way to none.
const HOLDS_ROOM := ["curse_ball_near"]


# `only` names who steps back. One that starts during the hold keeps its level, unless the row says `late`. With `blow_db` what the ball strikes steps back that far instead of
# `db`: in a crowd one machine or another always warns, and the player's own hits would be turned down for the whole fight.
static func room_db(room_for: String, sound: String, warning: bool, sounding := true) -> float:
	if sound == room_for or sound in HOLDS_ROOM or not MAKE_ROOM.has(room_for):
		return 0.0
	if MAKE_ROOM[room_for].has("only"):
		return float(MAKE_ROOM[room_for]["db"]) if (sounding or MAKE_ROOM[room_for].get("late", false)) and sound in MAKE_ROOM[room_for]["only"] else 0.0
	if warning:
		return 0.0
	var row: Dictionary = MAKE_ROOM[room_for]
	return float(row["blow_db"] if row.has("blow_db") and rank_of(sound, false) == RANK_BLOW else row["db"])

const CROWD_SOUNDS := ["weapon_zap", "hit_thwack", "clank", "scrap_tick", "cog_tick", "kill_pop", "crit_ping", "shatter",
	"dash_whoosh", "near_whoosh", "bomb_blast_1", "bomb_blast_2", "bomb_blast_3", "rarity_tick", "panel_note", "shell_spring", "land_thud", "hop",
	"pin_double_thwack", "rebound_spring_snap", "kest_snare_crack", "cracked_wall_crumble",
	"synergy_hit", "breach_crack",
	"hit_tick", "reclaim_tick", "shot_click", "cable_click", "near_air", "land_tap", "boost_air", "ball_blow", "kill_crack", "timber_crack",
	"foley_w1_gate", "foley_w1_contraption", "foley_w2_gate", "foley_w2_contraption", "foley_w3_gate", "foley_w3_contraption", "foley_w4_gate", "foley_w4_contraption",
	"wf_sable_spark", "wf_sable_turret", "wf_rivet_shot", "wf_rivet_hot", "wf_kest_lob",
	"wf_tarn_shear", "wf_tally_stamp", "wf_cannon_pulse", "wf_patch_fork",
	"wf_imp_arc", "wf_imp_machinist", "wf_imp_ordnance", "wf_imp_shear", "wf_imp_stamp", "wf_imp_breech", "wf_imp_splice"]
# What gives way to what: a warning to nothing, a blow of the ball to warnings, everything else to both.
const RANK_WARNING := 2
const RANK_BLOW := 1
const RANK_SMALL := 0
const CROWD_FREE := [3, 4, 0]
const CROWD_DB_PER_DOUBLING := 3.0
const CROWD_DB_PER_ABOVE := 1.5
# A blow steps back for one warning and no further, however many sound.
const CROWD_BLOW_ABOVE := 1
const CROWD_FLOOR_DB := -9.0

# The effects of a fight are one part of the band: one sound for one thing, and small ones thin.
# The lane sets how loud a small sound is (LANES), a row says what plays and how often. A row is a sound, or "kind/sound" for that sound from one event kind only. Outside a fight none applies.
#   silent  the picture or another sound already says it
#   as      the thinner sound that stands in for it
#   hard    only with a blow of the ball of at least HARD_BLOW_FORCE
#   share   it shares one place in every half beat with all others that share, and leaves the start of a warning free
#   share_shots  only what a shot sets off shares; the ball's own blow is always told
const FIGHT_PARTS := {
	"armor_reclaim": {"as": "reclaim_tick", "share": true},
	"scrap_tick": {"share": true},
	"cog_tick": {"share": true},
	"panel_ratchet": {"share": true},
	"panel_note": {"share": true},
	"weapon_zap": {"as": "shot_click", "share": true},
	"clank": {"share": true},
	"foley_w1_gate": {"share": true},
	"foley_w1_contraption": {"share": true},
	"foley_w2_gate": {"share": true},
	"foley_w2_contraption": {"share": true},
	"foley_w3_gate": {"share": true},
	"foley_w3_contraption": {"share": true},
	"foley_w4_gate": {"share": true},
	"foley_w4_contraption": {"share": true},
	"strike_deflected/clank": {"share_shots": true},
	# The count of the winch: the player times a move by it.
	"ride_sheet/foley_w1_contraption": {},
	"synergy_hit": {"share": true},
	"shot_pierce/breach_crack": {"as": "hit_tick", "share": true},
	"hit_tick": {"share": true},
	"ride_cable_clink": {"as": "cable_click"},
	"near_whoosh": {"as": "near_air"},
	"land_thud": {"as": "land_tap"},
	"boost_whoosh": {"as": "boost_air"},
	"smash_whistle": {"as": "smash_breath"},
	"lock_tick": {"silent": true},
	"zap_hum": {"silent": true},
	"ride_bowl_carve": {"silent": true},
	"fleet_motif": {"silent": true},
	"kill_pop": {"as": "kill_crack"},
	"destructible_timber": {"as": "timber_crack"},
	"enemy_struck/hit_thwack": {"as": "ball_blow"},
	"enemy_struck/womp": {"hard": true},
	"enemy_struck/grown_crack": {"silent": true},
	"enemy_struck/grown_tail": {"silent": true},
	"enemy_struck/grown_rattle": {"silent": true},
}
# The player's own gun in a fight is a part of the rhythm, whoever holds it.
#   own        by the weapon's trigger: the sounds it makes with every shot. A shot plays one of them or the click, never both
#   pause_s    the first shot after a pause this long is clear, at `first_db`, and has `clear_s` to itself
#   stream_db  the shots after it are one soft click a beat, on the eighth between two beats
#   ready      what tells the player to act now: it is heard at `ready_db`, and the click next to it stays away
const GUN := {"own": {"tap_charge": ["cadence_sable_bolt"], "lock": ["cadence_cannon_rail", "cadence_cannon_barrage"]},
	"pause_s": 0.9, "first_db": -3.0, "clear_s": 0.3, "stream_db": -6.0, "ready_db": -3.0,
	"ready": ["cadence_rivet_notch_open", "cadence_sable_full", "cadence_kest_window", "cadence_tarn_window", "cadence_tally_beat", "cadence_cannon_lock"]}
# A sound that comes again within `pause_s` and says the same. The first after a pause is always whole (again.gd).
#   free, step_db, least_db   after this many each is a step quieter, down to `least_db`
#   gap_s      after `free`, one stands for all that come within this time
#   sway_db, sway_st   each differs from the last: up to so much quieter, up to so many semitones up or down. No pitch for a
#              sound with a note of the music's key or one whose pitch tells something
#   road       only outside a fight, where GUN and FIGHT_PARTS do not thin it
#   shots      only what a shot sets off: the ball's own blow is never touched
# Never a warning, and never a sound of being hurt.
const AGAIN := {
	"weapon_zap": {"pause_s": 0.9, "free": 1, "step_db": -1.0, "least_db": -3.0, "sway_db": 3.0, "sway_st": 1.2, "road": true},
	"cadence_sable_bolt": {"pause_s": 0.9, "free": 1, "step_db": -2.0, "least_db": -6.0, "sway_db": 3.0, "sway_st": 1.0, "road": true},
	"cadence_sable_full": {"pause_s": 0.9, "free": 1, "step_db": -1.0, "least_db": -2.0, "sway_db": 4.0, "road": true},
	"boost_whoosh": {"pause_s": 3.0, "free": 1, "step_db": -2.0, "least_db": -4.0, "sway_db": 2.0, "sway_st": 1.0, "road": true},
	"hit_thwack": {"pause_s": 1.5, "free": 3, "step_db": -1.0, "least_db": -3.0, "sway_db": 2.0, "sway_st": 1.0, "road": true, "shots": true},
	"shell_spring": {"pause_s": 1.5, "free": 3, "step_db": -1.5, "least_db": -4.5, "sway_db": 4.0, "shots": true},
	"armor_holds": {"pause_s": 1.5, "free": 3, "gap_s": 0.6, "step_db": -1.0, "least_db": -3.0, "sway_db": 2.0, "sway_st": 0.8, "shots": true},
	"anchor_clunk": {"pause_s": 1.5, "free": 3, "gap_s": 0.6, "step_db": -1.0, "least_db": -3.0, "sway_db": 2.0, "sway_st": 0.8},
	"shot_click": {"pause_s": 0.9, "sway_st": 1.0},
	"zap_hum": {"pause_s": 3.0, "sway_st": 1.0},
	"onbeat_clap": {"pause_s": 3.0, "sway_db": 4.0},
	"destructible_scrap": {"pause_s": 3.0, "sway_st": 1.2},
	"bench_clank": {"pause_s": 3.0, "sway_db": 3.0, "sway_st": 1.5},
	"kill_crack": {"pause_s": 3.0, "sway_st": 0.6},
	"timber_crack": {"pause_s": 3.0, "sway_st": 0.6},
	"hit_tick": {"pause_s": 1.5, "sway_db": 1.5, "sway_st": 0.6},
	"near_air": {"pause_s": 3.0, "sway_db": 1.5, "sway_st": 0.6},
	"land_tap": {"pause_s": 3.0, "sway_db": 1.5, "sway_st": 0.6},
}
# Steps of an even spread over 0 to 1: neighbours are never close, and level and pitch do not move together.
const AGAIN_LEVEL_STEP := 0.7549
const AGAIN_PITCH_STEP := 0.5698
# Being hurt has three steps, nothing, a little and a lot, and DamageRule.hurt picks one for the picture and the sound.
# Several little ones within `again_s` get quieter, and the first after `pause_s` without one is full again.
const HURT := {"again_s": 10.0, "again_db": -3.0, "least_db": -9.0, "pause_s": 3.0}
# Harm that goes on (a charged field, a hull that drains) is reported in every physics tick. A report of at most `tick_hp`
# from a source that hurt the ball within the last `within_s` is no new hit, whatever the tick rate: it has no sound of its
# own, and `sound` comes again every `every_s` for as long as the harm lasts. The time is three of its own knocks, so the
# pairs run on evenly. `db` lifts it over a fight's music, and it does not get quieter as separate little hits do.
# `sources` are those that hurt in steps of their own: the cinder floor takes 2 HP every half second (cinder_heat.gd).
const HURT_GOES_ON := {"tick_hp": 1.0, "within_s": 0.12, "every_s": 0.345, "sound": "hurt_little", "db": 3.0,
	"sources": {"cinder_floor": {"tick_hp": 2.0, "within_s": 0.6}}}
const LIGHT_HIT := "hit_tick"
# The blow that opens a hole in the music's lows is the blow that fills it, so both read this one number. A ram in
# passing is 8 to 39, a hook into a smash 53 to 172 (60 blows of six bot runs): one blow in five is hard.
const HARD_BLOW_FORCE := 45.0
# The body of a blow plays with the frame's other hits, a moment after the blow is told.
const HARD_BLOW_S := 0.1
# What a hard blow of the ball does not share with softer hits.
#   own_pitch    it does not climb with the guard or the wear of what it hits: an octave up it is half as long and has no low end
#   keeps_level  these of its sounds are not turned down by the room an earlier sound still holds. A warning that starts
#                after the blow turns them down as it does everything
#   answers      what the same blow broke: the first of these that it starts is heard `answer_s` after it, the others not at all.
#                A blow within that time has its own thud and its own answer, and the first one's still comes
#   unbroken     "kind/sound" that sounds like an answer where nothing broke, here the ice on a cold hit: it is none
#   said         the blow or its answer already says these; "kind/sound" is that sound from one event kind only. The low hit
#                of a broken guard piece is none of them: it starts with the thud and is most of that blow's weight
#   cuts         these stop when it lands
#   hush         the small effects that sound already step back under it: how far, how long, and the way back
#   gun_s        the player's own gun is silent this long
#   chord_s      the notes of an opened guard wait for the next beat, or this long without one, and a blow that breaks
#                the guard before then takes their place
#   reward       when it ends the Warden's fight, the unsealed beacon is its only reward sound. It comes on the first
#                beat at least `from_s` after the blow (`on` "beat"), or on the first such half bar ("half_bar"), and on
#                that beat when the half bar is later than `until_s`. The open beacon's chime is seen, not heard, and a
#                new weight class is heard after `until_s`
const HARD_BLOW := {"own_pitch": true, "keeps_level": ["ball_blow", "last_blow", "womp", "chunk_low"],
	"answers": ["shatter", "kill_crack", "armor_crack", "timber_crack"], "answer_s": 0.09, "answer_db": 1.5,
	"unbroken": ["enemy_struck/shatter"],
	"said": ["crit_ping", "beacon_charge_changed/beacon_hum"], "cuts": ["boss_weak_hit"],
	"hush": {"db": -10.0, "hold_s": 0.18, "back_s": 0.12}, "gun_s": 0.5, "chord_s": 0.15,
	"reward": {"on": "beat", "from_s": 0.8, "until_s": 1.6}}
# The blow of the ball that ends a Warden's fight: `sound` falls away under its thud, `db` over its level in the bank.
#   instead_of  the deep bodies of an ordinary blow, which it takes the place of
const LAST_BLOW := {"sound": "last_blow", "db": 0.0, "instead_of": ["chunk_low", "womp"]}
# The ball's own blow in a fight: soft to nearly hard, and the step up to a hard one.
const BLOW_DB := {"soft": -5.0, "firm": -2.5, "hard": 1.0}

# Several attacks at once (warning_queue.gd). `full` voices are heard in full, the rest `back_db` lower: still there, and
# quiet enough that the one in front is told apart from them. Warnings of one kind that start within `together_s` are one voice when they come from one side of the ball (`same_side_deg` apart at most). A name speaks for a mark this near to it (`same_place_m`). What comes first
# is the time left, plus the way to the landing from the ball's line `ahead_s` ahead at `closing_mps`.
# The next one is heard in full beside the first when it lands near too, at most `soon_s` after it: a warning is short,
# and one that only came forward after the first blow would have lost its beginning.
# `beneath_db` is for what belongs to a warning and is no rival of it: the held sound under a name, and its like on the
# other side of the ball.
# A Warden's or a boss's warning (its mark's `struck_by`, Roster.is_warden_or_boss) waits at `chief_back_db`. With `chief_leads`
# the first of them that lands near is in full from its start, beside the small attack that lands before it.
# `near_db` lifts these sounds, as far as the fight's mix has taken their lows (FIGHT_MIXES `warn`), while they stand in front and their attack lands within `near_m` of that line. They are the
# ones with room below the ball's hard blow (warning_under_blow_test); from farther away they stay as they are.
const WARNINGS := {"full": 1, "back_db": -14.0, "beneath_db": -9.0, "chief_back_db": -9.0, "chief_leads": true, "near_m": 20.0, "soon_s": 1.5,
	"near_db": {"warn_winch": 3.5, "warn_flap": 3.0, "threat_hum": 1.2},
	"step_db_s": 90.0, "together_s": 0.15, "same_side_deg": 60.0, "same_place_m": 3.0,
	"ahead_s": 2.0, "closing_mps": 15.0, "keeps_place_s": 0.2}
# An attack that lands away from the ball's way steps back by where it lands, whatever is the first to land: whole up to
# `from_m`, `db` down from `to_m` on. Then a warning in full means a blow close by.
const WARNING_FAR := {"from_m": 25.0, "to_m": 60.0, "db": -12.0}
# The last word before a blow lands on the ball or beside it: one short sharp sound that nothing else in the game uses,
# `lead_s` before it, for blows within `within_m`. Blows that land within `apart_s` of each other share one.
const LAST_CALL := {"sound": "strike_now", "lead_s": 0.28, "within_m": 3.0, "apart_s": 0.15}
const WARNING_FREE_S := 0.12

# A warning that counts down: it starts as far into its recording as the attack is near, so the recording's end is the
# hit. It grows from `start_db` along `curve`. With `attack` it is heard at the throw first: `db` for `hold_s`, then down
# to its growth within `back_s`. Of several the first to land is in front, `behind` more stand back, the rest are silent
# until their turn. One that is broken off fades and never reaches its end. A row taken out is an ordinary warning again.
# What it sounds like is its row in SfxBank.FILE_SOUNDS.
# With `keeps_level` it is as loud from far as from near when the ball will be in the mark as the blow lands. `past` is for
# one that the ball will miss if nobody steers: whole up to `from_m` from the ball's way, `db` down from `to_m` on. Its side stays.
const COUNTDOWNS := {
	"leave_spot": {"front": 1, "behind": 2, "start_db": -7.9, "curve": 1.0, "keeps_level": true,
		"past": {"from_m": 8.0, "to_m": 25.0, "db": -12.0},
		"attack": {"db": -1.0, "hold_s": 0.05, "back_s": 0.15}},
}
const COUNTDOWN_SILENT_DB := -60.0


# What its place among several does to a warning: `beneath` belongs to another one, `chief` is a Warden's or a boss's, `back` is behind the one that matters most, `near` lands close to the ball.
static func warning_place_db(sound: String, back: bool, beneath: bool, near: bool, chief := false, fight := 1.0) -> float:
	if beneath:
		return float(WARNINGS["beneath_db"])
	if back:
		return float(WARNINGS["chief_back_db" if chief else "back_db"])
	return float(WARNINGS["near_db"].get(sound, 0.0)) * fight if near else 0.0


# `meets` says that the ball will be in the mark as the blow lands. It counts only for a warning that keeps its level.
static func warning_far_db(gap_m: float, sound: String, meets := true) -> float:
	var keeps := keeps_level(sound)
	if keeps and meets:
		return 0.0
	var row: Dictionary = COUNTDOWNS[sound]["past"] if keeps else WARNING_FAR
	return float(row["db"]) * clampf(inverse_lerp(float(row["from_m"]), float(row["to_m"]), gap_m), 0.0, 1.0)


# The level `heard_s` into a warning of `seconds`.
static func countdown_db(sound: String, heard_s: float, seconds: float) -> float:
	var row: Dictionary = COUNTDOWNS[sound]
	var grown := float(row["start_db"]) * (1.0 - pow(clampf(heard_s / maxf(seconds, 0.001), 0.0, 1.0), float(row["curve"])))
	if not row.has("attack"):
		return grown
	var attack: Dictionary = row["attack"]
	var back := clampf((heard_s - float(attack["hold_s"])) / float(attack["back_s"]), 0.0, 1.0)
	return maxf(grown, lerpf(float(attack["db"]), float(row["start_db"]), back))


static func keeps_level(sound: String) -> bool:
	return bool(COUNTDOWNS.get(sound, {}).get("keeps_level", false))


static func fight_part(kind: String, sound: String, shot := false) -> Dictionary:
	var part: Dictionary = FIGHT_PARTS.get("%s/%s" % [kind, sound], FIGHT_PARTS.get(sound, {}))
	return {"share": shot} if part.has("share_shots") else part


static func again_row(sound: String, shot: bool, fight: bool) -> Dictionary:
	var row: Dictionary = AGAIN.get(sound, {})
	return {} if (row.get("road", false) and fight) or (row.get("shots", false) and not shot) else row


# The `n`th repeat, 0 is the first of a run.
static func again_db(row: Dictionary, n: int) -> float:
	if n <= 0:
		return 0.0
	var steps := maxi(0, n - int(row.get("free", 0)) + 1)
	return maxf(float(row.get("least_db", 0.0)), float(row.get("step_db", 0.0)) * steps) - float(row.get("sway_db", 0.0)) * fposmod(n * AGAIN_LEVEL_STEP, 1.0)


static func again_pitch(row: Dictionary, n: int) -> float:
	return 1.0 if n <= 0 else pow(2.0, float(row.get("sway_st", 0.0)) * (2.0 * fposmod(n * AGAIN_PITCH_STEP, 1.0) - 1.0) / 12.0)


static func blow_db(force: float) -> float:
	if force >= HARD_BLOW_FORCE:
		return BLOW_DB["hard"]
	return lerpf(BLOW_DB["soft"], BLOW_DB["firm"], maxf(force, 0.0) / HARD_BLOW_FORCE)


static func rank_of(sound: String, warning: bool) -> int:
	if warning:
		return RANK_WARNING
	return RANK_BLOW if lane_of(sound, false) == "hits" else RANK_SMALL

# While no fight is on, the packs of one faction that arrive within this many seconds of its last call make no call.
const PACK_CALL_APART_S := 20.0
# But a pack that arrives this near to the ball always calls.
const PACK_CALL_NEAR_M := 40.0
const VOICE_DEFAULT := 3
const VOICE_LIMIT := {"pack_notice": 1, "weapon_zap": 2, "scrap_tick": 3, "cog_tick": 3, "hit_thwack": 3, "kill_pop": 3, "enemy_arrive": 2, "beacon_hum": 1, "sluice_siren_two_tone": 1, "steam_whistle_rise": 1, "ride_cable_clink": 2, "ride_rolling_metal": 1,
	"synergy_hit": 1, "breach_crack": 2, "bomb_blast_1": 1, "bomb_blast_2": 1, "bomb_blast_3": 1, "shell_spring": 1, "rebound_spring_snap": 1, "boss_weak_hit": 2,
	"hop": 2, "land_thud": 2, "hurt": 2, "hurt_little": 2, "blow_slid": 1, "babble": 1, "rarity_tick": 2, "panel_note": 3, "clank": 2, "grapple_clink": 2,
	"foley_w1_gate": 1, "foley_w1_contraption": 1, "foley_w2_gate": 1, "foley_w2_contraption": 1, "foley_w3_gate": 1, "foley_w3_contraption": 1, "foley_w4_gate": 1, "foley_w4_contraption": 1,
	"swarm_buzz": 2, "kill_chain_tier": 1, "achievement_chime": 1, "rescue_fanfare": 1,
	"menu_move": 2, "menu_confirm": 1, "menu_back": 1, "verb_fail": 1, "gauge_dry_click": 1, "marble_tick_ladder": 3,
	"drop_thud": 1, "fender_skin": 2, "drop_whiff": 1, "guard_creak": 1, "beacon_open_chime": 1, "callout_warden_chime": 1,
	"motif_accumulate": 1, "pin_double_thwack": 2,
	"motif_accumulate_sable": 1, "motif_accumulate_rivet": 1, "motif_accumulate_kest": 1, "motif_accumulate_tarn": 1,
	"motif_accumulate_tally": 1, "motif_accumulate_cannon": 1, "motif_accumulate_patch": 1,
	"bat_return_clang": 2,
	"kindness_chime": 1, "quick_sync_horn": 1, "shift_over_sigh": 1,
	"ball_blow": 3, "last_blow": 3, "kill_crack": 3, "timber_crack": 2, "hit_tick": 1, "reclaim_tick": 1, "shot_click": 1, "cable_click": 1, "near_air": 1, "land_tap": 1, "boost_air": 1, "smash_breath": 1,
	"rail_rise": 1, "rail_sink": 1,
	"wf_sable_spark": 3, "wf_sable_turret": 3, "wf_sable_vent": 2, "wf_imp_arc": 2,
	"wf_rivet_shot": 3, "wf_rivet_hot": 3, "wf_imp_machinist": 2,
	"wf_kest_lob": 3, "wf_kest_dud_click": 2, "wf_imp_ordnance": 2,
	"wf_tarn_shear": 3, "wf_tarn_bleed": 2, "wf_imp_shear": 2,
	"wf_tally_stamp": 3, "wf_tally_jam": 2, "wf_imp_stamp": 2,
	"wf_cannon_pulse": 3, "wf_cannon_vent": 2, "wf_imp_breech": 2,
	"wf_patch_fork": 3, "wf_imp_splice": 2}
const MIN_GAP_MS := {"pack_notice": 1500, "weapon_zap": 120, "scrap_tick": 115, "cog_tick": 135, "enemy_arrive": 200, "hit_thwack": 75, "land_thud": 80, "kill_pop": 45,
	"synergy_hit": 380, "breach_crack": 160, "shell_spring": 220, "rebound_spring_snap": 220, "boss_weak_hit": 140,
	"hurt": 90, "hurt_little": 90, "blow_slid": 150, "armor_deflect": 150, "hop": 40, "womp": 45, "armor_holds": 150, "armor_gives": 150, "mind_sable": 600, "mind_rivet": 600, "mind_kest": 600, "mind_tarn": 600, "mind_tally": 600, "mind_cannon": 600, "mind_patch": 600,
	"grapple_clink": 60, "ride_cable_clink": 60, "ride_rolling_metal": 250, "ride_hop_lift": 60, "ride_ledge_scuff": 60, "line_bite": 60, "slam_boom": 60, "core_slam": 60,
	"grown_sub": 60, "grown_crack": 60, "grown_tail": 120, "grown_rattle": 120,
	"achievement_chime": 400, "rescue_fanfare": 400, "clank": 140,
	"foley_w1_gate": 400, "foley_w1_contraption": 400, "foley_w2_gate": 400, "foley_w2_contraption": 400, "foley_w3_gate": 400, "foley_w3_contraption": 400, "foley_w4_gate": 400, "foley_w4_contraption": 400,
	"bat_return_clang": 70, "rarity_tick": 45,
	"menu_move": 45, "menu_confirm": 90, "menu_back": 90, "verb_fail": 150, "gauge_dry_click": 120, "marble_tick_ladder": 60,
	"ball_blow": 75, "kill_crack": 45, "timber_crack": 60, "hit_tick": 75, "reclaim_tick": 60, "shot_click": 120, "cable_click": 110, "near_air": 120, "land_tap": 80,
	"rail_rise": 250, "rail_sink": 250,
	"drop_thud": 120, "fender_skin": 60, "drop_whiff": 200, "guard_creak": 300, "beacon_open_chime": 400, "callout_warden_chime": 300,
	"flood_drop": 60, "fleet_anvil_brass_drop": 60, "lightning_strike": 60, "rockfall_boom": 60, "crater_crump_sub_boom": 60,
	"steam_whistle_percussion_drop": 60, "ancient_family_drop": 60, "motif_line": 60, "pin_double_thwack": 90,
	"motif_line_sable": 60, "motif_line_rivet": 60, "motif_line_kest": 60, "motif_line_tarn": 60, "motif_line_tally": 60, "motif_line_cannon": 60, "motif_line_patch": 60,
	"sluice_valve_open": 60, "kindness_chime": 400, "quick_sync_horn": 200, "shift_over_sigh": 250,
	"wf_sable_spark": 55, "wf_sable_turret": 55, "wf_sable_vent": 90, "wf_imp_arc": 65,
	"wf_rivet_shot": 55, "wf_rivet_hot": 55, "wf_imp_machinist": 65,
	"wf_kest_lob": 60, "wf_kest_dud_click": 90, "wf_imp_ordnance": 75,
	"wf_tarn_shear": 60, "wf_tarn_bleed": 90, "wf_imp_shear": 65,
	"wf_tally_stamp": 55, "wf_tally_jam": 90, "wf_imp_stamp": 65,
	"wf_cannon_pulse": 70, "wf_cannon_vent": 90, "wf_imp_breech": 75,
	"wf_patch_fork": 55, "wf_imp_splice": 65}

const MENU_FLOWS := ["title", "class_select"]
const OVER_FLOWS := ["summary", "dead", "victory"]
const FIGHT_TRACKS := ["miniboss", "warden"]


static func in_play(flow: String) -> bool:
	return flow != "" and not flow in MENU_FLOWS and not flow in OVER_FLOWS


static func resolve(flow: String, camp_open: bool, track: String, boss_phase: int, shop: bool, combat: bool, won := false) -> String:
	if flow in MENU_FLOWS or flow == "":
		return "camp" if camp_open else "menu"
	if flow == "victory" or (flow == "summary" and won):
		return "victory"
	if flow in OVER_FLOWS:
		return "run_over"
	if flow == "boss":
		return "boss_%d" % clampi(boss_phase, 1, 4)
	if track in FIGHT_TRACKS:
		return "miniboss"
	if shop:
		return "shop"
	return "combat" if combat else "roam"


static func state_db(state: String, bus: String, boss := "") -> float:
	var step := float((BOSS_STEPS.get(boss, {}) as Dictionary).get(state, 0.0)) if bus == "Music" else 0.0
	return float(STATES.get(state, {}).get(bus, 0.0)) + step


static func boss_breath(boss: String, phase: int) -> Dictionary:
	var row: Dictionary = BOSS_BREATH.get(boss, {})
	return row if not row.is_empty() and phase >= int(row["from_phase"]) else {}


# What a park's band gets back from its row while it comes down from a landing: arrival 1 is full, 0 the row.
static func arrival_db(state: String, bus: String, arrival: float) -> float:
	return -state_db(state, bus) * arrival if bus == "Music" and state in ["roam", "combat"] else 0.0


# `above` counts the sounding voices of a higher rank, `beside` those of the same rank.
static func crowd_db(rank: int, above: int, beside: int) -> float:
	if rank >= RANK_WARNING:
		return 0.0
	var db := -CROWD_DB_PER_ABOVE * (mini(above, CROWD_BLOW_ABOVE) if rank == RANK_BLOW else above)
	if beside > CROWD_FREE[rank]:
		db -= CROWD_DB_PER_DOUBLING * log(float(beside) / CROWD_FREE[rank]) / log(2.0)
	return maxf(CROWD_FLOOR_DB, db)


static func glide(now: float, want: float, delta: float, fast := false) -> float:
	if want < now or fast:
		if want > now:
			return minf(want, now + GLIDE_DOWN_DB_S * delta)
		return maxf(want, now - GLIDE_DOWN_DB_S * delta)
	return minf(want, now + GLIDE_UP_DB_S * delta)
