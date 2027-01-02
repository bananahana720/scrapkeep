extends RefCounted


const FULL_ALPHA := true
const BRINDLE_COBALT_PICK := true

const ENDING_LOG_1 := [
	"Shift log: Brindle routed. Head house drum turns without anyone on the handwheel.",
	"Intake clear. Old flood marks inside the housing are one hand higher.",
]
const ENDING_LOG_2 := [
	"Shift board: the Waking is stilled. Nobody has knocked since.",
	"Pit inspected. Seven lamps back on the rack. We only issued six.",
]
const ENDING_LOG_3 := [
	"Highdraft watch: the Mind is quiet. We hear a washer rolling across the deck.",
	"West cable holds its note. Nobody answers from the next island.",
]

const ROWS := [
	{"id": 1, "name": "Spillway Works", "boss": "brindle", "final": false, "scenery": "spillway_scenery", "world_one_rules": true, "sign": "steel", "ending_log": ENDING_LOG_1, "hotwire_cap": 1, "panel_drop": {"chance": 0.32, "pity": 0.06}},
	{"id": 2, "name": "The Dig", "boss": "waking", "final": false, "scenery": "dig_scenery", "world_one_rules": false, "sign": "boards", "ending_log": ENDING_LOG_2, "hotwire_cap": 2, "panel_drop": {"chance": 0.07, "pity": 0.015}, "park_keep_time_keys": ["energy", "exposure", "saturation", "fill", "sun_energy", "sun_color", "ambient", "grade"], "park_proto_variants": true},
	{"id": 3, "name": "The Highdraft", "boss": "mind", "final": true, "scenery": "highdraft_scenery", "world_one_rules": false, "sign": "pennant", "wind": Vector3(110, 0, -30), "ending_log": ENDING_LOG_3, "hotwire_cap": 2, "panel_drop": {"chance": 0.07, "pity": 0.015}, "park_dusk_sun_color": Color("f0b478")},
]

# "stands": the phases in which a boss keeps his place, each with the drawn part of him that moves in it.
# "opens": the phases that open calmly, each with the seconds until its first threat, ten at most, and the drawn part
# that meanwhile shows what is coming.
const BOSSES := {
	"brindle": {"name": "Admiral Brindle", "title": "SPILLWAY RECLAIMED", "script": "res://src/boss/boss.gd", "big_hit": 1.5, "kind": "brindle", "music": "brindle",
		"built": true, "bar": {"closed": true}, "card_icon": "fac_fleet", "card_event_tint": true, "help_lines": 12, "help_beside_fire": true,
		"victory": "Back on the crew's books, kettle and all.", "epitaph": "The crane's stopped and we've hung the ham on it."},
	"waking": {"name": "The Waking", "title": "THE WAKING STILLED", "script": "res://src/boss/waking.gd", "big_hit": 1.6, "kind": "waking", "music": "waking",
		"built": true, "card_icon": "obj_warden", "card_event_tint": false,
		"bar": {"closed": true}, "obj_closed": "Crack a floor plate", "obj_open": "Slam the cracked plate",
		"opens": {1: {"s": 8.0, "shows": "WakingEyeHead"}},
		"stands": {2: "WakingCrownBack", 3: "WakingBroom", 4: "WakingFallingSlab"},
		"victory": "The Waking is stilled.", "epitaph": "Don't slam anything, the big one's only just nodded off."},
	"mind": {"name": "The Mind", "title": "THE MIND QUIETED", "script": "res://src/boss/mind.gd", "big_hit": 1.6, "kind": "mind", "music": "mind",
		"built": true, "card_icon": "obj_warden", "card_event_tint": false,
		"bar": {"closed": true}, "obj_closed": "Break the Mind's guard", "obj_open": "Smash the Mind's core",
		"stands": {1: "HaloVane", 2: "HaloVane", 3: "HaloVane"},
		"victory": "The Mind is quiet.", "stays": true, "stamp": "HIRED", "quiet_hits": true, "finale_lift_semitones": 2, "quiet_phase": 4,
		"epitaph": "Quarter past nothing by the big clock, second pot on."},
}

# Worlds that no list shows, and their fights. Whoever lists the worlds does not see them; whoever asks for one by number does.
# "foe_signs": EdgeMarkers.foe_signs.
const HELD_ROWS := [
	{"id": 4, "name": "The Embers", "boss": "great", "final": true, "scenery": "embers_scenery", "world_one_rules": false, "ending_log": [], "hotwire_cap": 2, "panel_drop": {"chance": 0.07, "pity": 0.015}, "foe_signs": true},
]
# Its script comes with the table that has the stages (game.gd). "quiet_end": no caption and no music after it. "pack": the band that plays, instead of the one of "music".
const HELD_BOSSES := {
	"great": {"name": "The Great Ball", "title": "", "big_hit": 1.6, "kind": "great",
		"music": "mind", "pack": "2-2", "built": false, "bar": {"closed": true}, "quiet_end": true, "seen": "all_home", "victory": "", "epitaph": "The great ball."},
}

# How the bar of a begun fight leaves the screen: the ball farther than `leave_m` from the machine's home
# for `leave_s`; within `back_m` it counts as back. In a closed arena only the end of the fight takes it.
# A boss's or a stage's own row says otherwise under "bar".
const FIGHT_BAR := {"closed": false, "leave_m": 160.0, "back_m": 145.0, "leave_s": 10.0}

const DEFAULT_LOOK_KEY := "spillway"

# World-aware cool sky-rim & crisp bevel profiles anchored to the PR-01 3-world color script.
# Every entry keeps a cool blue-biased sky rim (sky.b > sky.r) opposing warm sunlit/furnace keys.
const RIM_STYLES := {
	"spillway": {"sky": Color("b4cff0"), "glow": 0.58, "bevel_crisp": 0.72, "rim_shadow_boost": 0.22,
		"rim_scale": 1.0, "edge_scale": 1.0},
	"dig": {"sky": Color("82b8ee"), "glow": 0.82, "bevel_crisp": 0.78, "rim_shadow_boost": 0.42,
		"rim_scale": 1.08, "edge_scale": 1.08},
	"highdraft": {"sky": Color("9cc8f4"), "glow": 0.70, "bevel_crisp": 0.74, "rim_shadow_boost": 0.30,
		"rim_scale": 1.04, "edge_scale": 1.02},
	"camp": {"sky": Color("a4c8ec"), "glow": 0.56, "bevel_crisp": 0.68, "rim_shadow_boost": 0.20,
		"rim_scale": 0.96, "edge_scale": 1.0},
	"brindle": {"sky": Color("a8cce8"), "glow": 0.60, "bevel_crisp": 0.70, "rim_shadow_boost": 0.22,
		"rim_scale": 0.98, "edge_scale": 1.0},
	"waking": {"sky": Color("7eb6f0"), "glow": 0.86, "bevel_crisp": 0.80, "rim_shadow_boost": 0.45,
		"rim_scale": 1.10, "edge_scale": 1.08},
	"mind": {"sky": Color("8ea8f2"), "glow": 0.74, "bevel_crisp": 0.76, "rim_shadow_boost": 0.34,
		"rim_scale": 1.05, "edge_scale": 1.0},
}

# Unified 3-world illustrated contrast and cool-shadow / warm-key ratios anchored to PR-01 boards.
const LOOK_CONTRAST := {
	"spillway": 1.06,
	"dig": 1.11,
	"highdraft": 1.09,
	"camp": 1.06,
	"brindle": 1.07,
	"waking": 1.10,
	"mind": 1.08,
}


# Pinball pieces beside or across a road. Flipper: `at` is the hinge, `way_deg` the way the road runs past it (0 is +z)
# and so the way the bat throws; the road lies to the hinge's right. `crew` works in the bat's reach (camp_acts.gd).
# Vault: `at` is the middle of its door, `cogs` lie ahead of whoever rolls in, `bolt_cogs` more for every bolt knocked out before.
const SET_PIECES := {
	"park_dam": {"floats": {}},
	"park_flume": {"flipper": {"id": "flume_flipper", "at": [-434.0, -597.7], "way_deg": 24.0,
		"crew": {"id": "flipper", "at": Vector2(-442.9, -598.1), "way": Vector2(0.93, 0.36), "kinds": ["chaser", "chaser", "chaser"],
			"sets_up_m": 150.0, "alert": 25.0, "until": 4.7, "ends": "spill"}}},
	"park_pit": {"vault": {"id": "pit_vault", "at": [0, -334], "way_deg": 0.0, "bolts": 5, "cogs": 60, "bolt_cogs": 20, "throw_m": [16.0, 44.0]}},
}


# The phase in which a boss's band leaves the stage, or 0.
static func boss_quiet_phase(boss_id: String) -> int:
	return int(BOSSES.get(boss_id, {}).get("quiet_phase", 0))


static func boss_finale_lift(boss_id: String) -> int:
	return int(BOSSES.get(boss_id, {}).get("finale_lift_semitones", 0))


const ENDING := {
	"title": "RETURN TRIP ENTERED",
	"log": {
		1: ENDING_LOG_1,
		2: ENDING_LOG_2,
		3: ENDING_LOG_3,
	},
	"close": [
		"Moss has a needle through my glove. Says supper won't mend it.",
		"Tally laid the three leaves beside the repair sheet. The torn edges fit.",
	],
	# The pilot who has to be home for each closing line to be true, or "" for any run.
	"close_about": ["", "tally"],
	# What the table turns to as each line is read, by node name; "" for nothing in particular. "empty"
	# is for the line about the place nobody filled.
	"log_to": {1: ["Drum", "FloodMarks"], 2: ["", "LampRack"], 3: ["Washer", ""]},
	"close_to": ["MindAtTable", "Person_tally"],
	"empty_to": "EmptyPlace",
	"sign": "Return trip entered. We filled in the time ourselves. Filed by the bay crew.",
	"free_roll": {"skippable": true, "blocking": false},
}

# ENDING.close_to for line `slot` of ending_close(home). With `home` empty, the slot after the last line
# gives ENDING.empty_to. Any other slot gives "".
static func ending_close_to(home: Array, slot: int) -> String:
	var lines := ending_close(home)
	if slot >= 0 and slot < lines.size():
		return String(ENDING.close_to[ENDING.close.find(lines[slot])])
	return String(ENDING.empty_to) if home.is_empty() and slot == lines.size() else ""


# The closing lines that match the table.
static func ending_close(home: Array) -> Array[String]:
	var lines: Array[String] = []
	for i in ENDING.close.size():
		var about := String(ENDING.close_about[i])
		if about == "" or about in home:
			lines.append(String(ENDING.close[i]))
	return lines


static func row(world: int) -> Dictionary:
	for r in ROWS + HELD_ROWS:
		if int(r["id"]) == world:
			return r
	return {}


# An "ending_log" that is there and empty: no pictures and no lines after its fight.
static func ends_untold(world: int) -> bool:
	return row(world).get("ending_log") == []


# What a run that ends in a later world has done for good, "" for none: the line of the boss with "stays".
static func done_before(world: int) -> String:
	for earlier in range(world - 1, 0, -1):
		var boss := boss_of(earlier)
		if boss.get("stays", false):
			return String(boss.get("victory", ""))
	return ""


static func is_final(world: int) -> bool:
	return bool(row(world).get("final", false))


static func scenery_of(world: int) -> String:
	return String(row(world).get("scenery", ""))


static func uses_world_one_rules(world: int) -> bool:
	return bool(row(world).get("world_one_rules", false))


static func hotwire_cap(world: int) -> int:
	return int(row(world).get("hotwire_cap", int(ROWS[0]["hotwire_cap"]) if world <= int(ROWS[0]["id"]) else int(ROWS.back()["hotwire_cap"])))


static func panel_drop(world: int) -> Dictionary:
	return row(world).get("panel_drop", {})


static func park_keep_time_keys(world: int) -> Array:
	return row(world).get("park_keep_time_keys", [])


static func park_proto_variants(world: int) -> bool:
	return bool(row(world).get("park_proto_variants", false))


static func park_dusk_sun_color(world: int) -> Variant:
	var r := row(world)
	return r.get("park_dusk_sun_color") if r.has("park_dusk_sun_color") else null


static func boss_of(world: int) -> Dictionary:
	var r := row(world)
	if r.is_empty():
		return {}
	return BOSSES.get(String(r["boss"]), HELD_BOSSES.get(String(r["boss"]), {}))


static func world_of(defs: Array, stage: int) -> int:
	return int(defs[clampi(stage, 1, defs.size()) - 1].get("world", 1))


static func first_of(defs: Array, world: int) -> int:
	for d in defs:
		if int(d.get("world", 1)) == world:
			return int(d["stage"])
	return 0


static func last_of(defs: Array, world: int) -> int:
	var found := 0
	for d in defs:
		if int(d.get("world", 1)) == world:
			found = int(d["stage"])
	return found


static func local(defs: Array, stage: int) -> int:
	return clampi(stage, 1, defs.size()) - first_of(defs, world_of(defs, stage)) + 1


static func worlds(defs: Array) -> Array:
	var out := []
	for d in defs:
		var w := int(d.get("world", 1))
		if w not in out:
			out.append(w)
	return out


static func is_world_last(defs: Array, stage: int) -> bool:
	return stage >= last_of(defs, world_of(defs, stage))


static func is_run_last(defs: Array, stage: int) -> bool:
	return stage >= defs.size()
