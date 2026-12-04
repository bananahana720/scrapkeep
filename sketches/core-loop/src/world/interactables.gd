extends RefCounted

const Palette := preload("res://src/core/palette.gd")

const REACH := 6.0
const LOCK_REACH := 18.0
const RELEASE_REACH := 24.0
const FACING_DEG := 60.0
const GLYPH_REACH := 30.0
const HOLD_SECONDS := 0.35
const LANE_LENGTH := 12.0
const PROMPT_WORDS := 5

const FAMILIES := {
	"travel": {"icon": "obj_launch", "shape": "arrow", "color": Palette.AMBER, "accent": Palette.SAND,
		"cost": "none", "consent": "roll", "verb": "Ride",
		"arm": {"sound": "ui_tick", "sound_next": "gauge_tick"},
		"fire": {"sound": "launch_roar", "sound_next": "launch_arpeggio"}},
	"fight": {"icon": "thr_instant", "shape": "cross", "color": Palette.HAZARD, "accent": Palette.COPPER,
		"cost": "none", "consent": "hold", "verb": "Fight",
		"arm": {"sound": "clank", "sound_next": "brass_anvil"},
		"fire": {"sound": "build_riser", "sound_next": "miniboss_riser"},
		"won": {"sound": "found_chime", "sound_next": "ambush_cleared"},
		"lost": {"sound": "event_end"}},
	"secret": {"icon": "obj_vault", "shape": "diamond", "color": Palette.VERDIGRIS, "accent": Palette.CHARCOAL,
		"cost": "none", "consent": "press", "verb": "Open",
		"arm": {"sound": "found_chime"},
		"fire": {"sound": "vault_rise", "sound_next": "codex_discovery_burst"}},
	"ally": {"icon": "cat_defense", "shape": "ring", "color": Palette.ANCIENT, "accent": Palette.ARC,
		"cost": "scrap", "consent": "hold", "verb": "Wake",
		"arm": {"sound": "zap_hum", "sound_next": "cherenkov_flicker"},
		"fire": {"sound": "beacon_hum", "sound_next": "class_motif_sine"}},
	"bet": {"icon": "trg_timed", "shape": "star", "color": Palette.COPPER, "accent": Palette.HAZARD,
		"cost": "cores", "consent": "hold", "verb": "Double",
		"arm": {"sound": "rivet_hihat_roll", "sound_next": "drum_roll"},
		"fire": {"sound": "bench_clank", "sound_next": "slot_clunk"},
		"won": {"sound": "synergy_hit", "sound_next": "crit_crack"},
		"lost": {"sound": "womp", "sound_next": "dry_refusal"}},
}

const PLACEMENTS := {
	"spillway": [
		{"id": "east_altar", "device": "ambush_altar", "at": Vector2(78.0, -96.0), "face": Vector2(-1.0, 0.0)},
		{"id": "plinth_cache", "device": "cracked_cache", "at": Vector2(-5.0, -156.0), "face": Vector2(0.0, 1.0)},
		{"id": "rim_crate", "device": "bet_crate", "at": Vector2(-14.0, 21.0), "face": Vector2(0.0, -1.0)},
	],
}


static func row(family: String) -> Dictionary:
	return FAMILIES.get(family, FAMILIES["secret"])


static func color(family: String) -> Color:
	return row(family)["color"]


static func sound(family: String, beat: String) -> Dictionary:
	return row(family).get(beat, {})


static func prompt(family: String, terms: String) -> String:
	var words := (String(row(family)["verb"]) + ": " + terms).split(" ", false)
	return " ".join(words.slice(0, PROMPT_WORDS))
