extends RefCounted

const Threat := preload("res://src/combat/threat_grammar.gd")
const Palette := preload("res://src/core/palette.gd")
const Worlds := preload("res://src/core/worlds.gd")
const RosterDig := preload("res://src/combat/roster_dig.gd")
const RosterHighdraft := preload("res://src/combat/roster_highdraft.gd")
const RosterSpecials := preload("res://src/combat/roster_specials.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")

const FLEET := "fleet"
const REACTOR := "reactor"
const SWARM := "swarm"
const MIND := "mind"

const AFFIX_TAGS := {"target_stamp": "klaxon", "rail_strike": "build_riser", "rear_blast": "shatter"}

const ANCIENT_LIGHT := Palette.ANCIENT
const ANCIENT_ENAMEL := Palette.VERDIGRIS

const FACTIONS := {
	FLEET: {"era": "fleet", "voice": "clank", "arrival": "fleet_motif"},
	REACTOR: {"era": "ancient", "voice": "reactor_tick", "arrival": "reactor_tick"},
	SWARM: {"era": "ancient", "voice": "swarm_buzz", "arrival": "swarm_lock"},
	MIND: {"era": "ancient", "voice": "mind_quote", "arrival": "mind_quote"},
}

const WARDEN_FAMILIES := [REACTOR, SWARM, MIND]
const WARDEN_NAMES := {REACTOR: {"": "Gate Warden", "meltdown": "Pump Warden"}, SWARM: {"": "Hoist Warden", "brood": "Lamp Warden"}, MIND: {"": "Ballast Warden", "choir": "Crown Warden"}}
# Which head stands for a family at the edge of the picture. A body may name another in its "head" meta.
const WARDEN_HEADS := {REACTOR: "reactor", SWARM: "hive", MIND: "hand"}

const T_INSTANT := Threat.Type.INSTANT
const T_PROJECTILE := Threat.Type.PROJECTILE
const T_LANE := Threat.Type.LANE

const BASE_ROWS := {
	"chaser": {"faction": FLEET, "role": "punisher", "mechanic": "lunge_lane", "telegraph": T_LANE, "world": 1, "holds": false,
		"breaks": [], "tag": "", "tests": "speed",
		"work": {"act": "race", "sound": "field_pump_relay_active", "alert": 32.0},
		"job": "Was a pipe pig that scraped the penstocks clear.",
		"line": "Runs you down and lunges along a committed lane; a hard hit in the wind-up breaks the lunge."},
	"lobber": {"faction": FLEET, "role": "punisher", "mechanic": "batted_shell", "telegraph": T_PROJECTILE, "world": 1, "holds": false,
		"breaks": [], "tag": "", "tests": "weapon",
		"work": {"act": "stack", "sound": "cave_in_debris", "alert": 34.0},
		"job": "Was a leak plugger that threw bungs at a breach.",
		"line": "Lobs a shell at where you will be; roll into it fast and you bat it home."},
	"miniboss": {"name": "Drop Hammer", "faction": FLEET, "role": "punisher", "mechanic": "vented_window", "telegraph": T_INSTANT, "holds": false,
		"breaks": [], "tag": "", "tests": "contact",
		"line": "Leaps and charges, then sticks vented with its plating off: dodge, then punish the window."},
	"vault": {"faction": FLEET, "role": "cache", "mechanic": "next_stage_plating", "telegraph": -1, "holds": false,
		"breaks": [], "tag": "", "tests": "contact",
		"line": "Never fights; its plating is the next Warden's, so cracking it says your build is ahead."},
	"warden": {"faction": REACTOR, "role": "warden", "mechanic": "beacon_seal", "telegraph": T_INSTANT, "holds": false,
		"breaks": [], "tag": "", "tests": "contact",
		"line": "Seals the beacon: break it anywhere with enough punch, or through its family's weak point."},

	"mag_trapper": {"faction": FLEET, "role": "controller", "mechanic": "mag_pit", "telegraph": T_INSTANT, "world": 1, "holds": false,
		"breaks": ["speed", "smash"], "tag": "hold_pit", "tag_next": "tag_mag_pit", "hold": "hold_pit", "tests": "heft",
		"job": "Was the rack magnet that lifted scrap off the intake.",
		"line": "Drags scrap and small machines under a magnet disc, then throws the pile outwards. Roll into the pile first and it flies your way."},
	"hooker": {"faction": FLEET, "role": "controller", "mechanic": "anchor_tether", "telegraph": T_LANE, "holds": false,
		"breaks": ["speed"], "tag": "hold_tether", "tag_next": "tag_tether_crack", "hold": "hold_tether", "tests": "speed",
		"world": 1,
		"work": {"act": "fish", "front_is_z": true, "sound": "field_mooring_reel_active", "alert": 34.0},
		"job": "Was a mooring winch that hauled barges in.",
		"line": "Shoots a line at you. Stand still and it jerks you; roll and the whole rig comes off its feet and drags behind you."},
	"netcaster": {"faction": FLEET, "world": 0, "role": "controller", "mechanic": "air_net", "telegraph": T_INSTANT, "holds": true,
		"breaks": ["jump", "glide", "smash"], "tag": "hold_net", "tag_next": "tag_net_crackle", "hold": "zap_hum", "tests": "air",
		"line": "Raises an electric net that grabs only an airborne ball; double jump, glide or smash tears it."},
	"bola_thrower": {"faction": FLEET, "world": 0, "role": "punisher", "mechanic": "bola_wrap", "telegraph": T_PROJECTILE, "holds": true,
		"breaks": ["jump", "boost", "smash", "hook"], "tag": "hold_bola", "tag_next": "tag_bola_whoop", "hold": "hold_bola", "tests": "air",
		"line": "Throws a slow arcing bola at where you will be; it wraps you, stings, and drags you down out of the air."},
	"plated_brute": {"stays": true, "faction": FLEET, "role": "punisher", "mechanic": "extra_plate", "telegraph": T_INSTANT, "world": 1, "holds": false,
		"breaks": ["smash"], "tag": "womp", "tag_next": "tag_plate_clang", "tests": "contact",
		"work": {"act": "door", "sound": "field_pump_relay_fit", "alert": 28.0},
		"job": "Was a stoplog setter that shut bays with steel.",
		"line": "A mini-Warden: its plate takes one extra breaking hit before the body does, and it slams the ground."},
	"deflector": {"faction": FLEET, "world": 0, "role": "controller", "mechanic": "reflect_shield", "telegraph": T_LANE, "holds": false,
		"breaks": ["jump"], "tag": "vault_drop", "tag_next": "tag_shield_boing", "tests": "contact",
		"line": "Braces a dish shield that throws you back at restitution 0.9; jump off the rebound for a x1.8 vault."},
	"winch_drone": {"faction": FLEET, "role": "controller", "mechanic": "winch_pull", "telegraph": T_LANE, "world": 1, "holds": false,
		"breaks": ["speed"], "tag": "scrap_rip", "tag_next": "tag_winch_ratchet", "hold": "scrap_rip", "tests": "weapon",
		"line": "Hovers out of ramming reach and jerks a slow ball to its pack. Take its cable at speed and it flies behind you like a kite."},
	"gyro_jammer": {"faction": FLEET, "world": 0, "role": "controller", "mechanic": "gyro_drift", "telegraph": T_INSTANT, "holds": true,
		"breaks": ["jump", "boost", "smash", "hook"], "tag": "hold_riser", "tag_next": "tag_gyro_warble", "hold": "hold_riser", "tests": "steer",
		"line": "Throws your gyroscope off inside its field: steering drifts side to side until you move out or break it."},
	"jolt_layer": {"faction": FLEET, "role": "controller", "mechanic": "static_jam", "telegraph": T_INSTANT, "holds": false,
		"breaks": ["speed", "jump"], "tag": "", "tests": "speed", "script": "res://src/combat/jolt_layer.gd", "world": 0,
		"job": "Was the fish fence layer.",
		"line": "Unrolls a live cable mat that jolts a slow ball: charges and casts drop and specials jam; roll fast, jump or hook out."},
	"swatter": {"faction": FLEET, "world": 0, "role": "punisher", "mechanic": "paddle_bat", "telegraph": T_INSTANT, "holds": true,
		"breaks": ["jump", "boost"], "tag": "hit_thwack", "tag_next": "tag_paddle_swat", "hold": "", "tests": "steer",
		"line": "Swings a low paddle arm that bats you along its sweep; jump the paddle, or boost to ride the knock."},
	"ramp_flipper": {"faction": FLEET, "role": "controller", "mechanic": "tilt_fling", "telegraph": T_INSTANT, "holds": false,
		"breaks": ["speed", "jump"], "tag": "vault_rise", "tag_next": "tag_ramp_creak", "hold": "", "tests": "steer", "world": 1,
		"job": "Was a flap tender that tipped the overflow.",
		"line": "A sluice flap that throws off whatever stands on it. Keep rolling and it is only a ramp."},
	"boom_tender": {"stays": true, "faction": FLEET, "role": "controller", "mechanic": "boom_pin", "telegraph": T_LANE, "holds": false,
		"breaks": ["speed"], "tag": "", "hold": "", "tests": "speed", "script": "res://src/combat/boom_tender.gd", "world": 1,
		"job": "Was a boom tender that strung floats to catch drift.",
		"line": "Brings a boom of five floats down on whatever stands still. It sticks in the ground: roll through the floats, or up the boom and over."},
	"catch_trap": {"faction": FLEET, "world": 0, "role": "controller", "mechanic": "cup_hold", "telegraph": T_INSTANT, "holds": true,
		"breaks": ["boost", "smash", "hook"], "tag": "ice_form", "tag_next": "tag_cup_snap", "hold": "ice_form", "tests": "speed",
		"job": "Was the fish lift.",
		"line": "A cup that closes over a ball rolling onto it and holds it dead still; boost or smash out, or break it first."},

	"linker": {"faction": FLEET, "world": 0, "role": "kill_first", "mechanic": "dish_guard", "telegraph": -1, "holds": false,
		"breaks": [], "tag": "", "tests": "air", "script": "res://src/combat/linker.gd",
		"job": "Was a shield tender that kept the weather off a weld.",
		"line": "Holds a dish over a partner that shrugs off hits through it; cut the cable, come over the top or kill the Linker."},

	"reactor_relic": {"faction": REACTOR, "role": "punisher", "mechanic": "meltdown_vent", "telegraph": T_INSTANT, "world": 1, "holds": false,
		"breaks": [], "tag": "reactor_erupt", "tag_next": "reactor_erupt", "tests": "speed",
		"line": "Opens meltdown vents that charge to a Geiger tick and erupt, leaving a fallout crater that burns for seconds."},
	"swarm_remnant": {"faction": SWARM, "role": "punisher", "mechanic": "formation_dive", "telegraph": T_LANE, "world": 2, "event_only": true, "holds": false,
		"breaks": [], "tag": "swarm_lock", "tag_next": "swarm_lock", "tests": "contact",
		"line": "Weak drones that lock into a formation and dive; bowl through it and they scatter and follow you."},
	"mind_hand": {"faction": MIND, "role": "punisher", "mechanic": "habit_brace", "telegraph": T_LANE, "world": 3, "holds": false,
		"breaks": [], "tag": "mind_quote", "tag_next": "mind_quote", "tests": "habit",
		"line": "Reads the habit you use most this run, quotes your tune back wrong, then braces against that one verb."},
}

const THREAT_REINFORCEMENTS := {
	"reactor_relic": ["hooker", "ramp_flipper", "boom_tender", "mag_trapper", "plated_brute", "reactor_relic"],
	"swarm_remnant": ["lamp_swarm"],
	"mind_hand": ["mind_hand"],
}

const CHASSIS_CLASSES := ["crawler", "emplacement", "heavy", "hover", "swarm", "burrower", "cache"]
const MOVE_CLASSES := ["fixed", "ground", "airborne"]

const RUN_TO_MEDIAN_RATIO := 2.35
const FAST_ENEMY_RATIO := 1.2

const CHASSIS := {
	"chaser": {"chassis": "crawler", "move_class": "ground", "threat_feature": "Lance snout that levels before the lunge"},
	"lobber": {"chassis": "emplacement", "move_class": "fixed", "lead_size": 1.5, "crew_size": 1.2, "threat_feature": "Mortar tube tipping up toward the ball"},
	"miniboss": {"chassis": "heavy", "move_class": "ground", "threat_feature": "Plating that lifts off before the charge"},
	"vault": {"chassis": "cache", "move_class": "fixed", "threat_feature": "Cracked panel showing the next Warden's plating"},
	"warden": {"chassis": "heavy", "move_class": "fixed", "threat_feature": "Beacon seal lens at its core"},
	"mag_trapper": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Disc launcher spinning up on its boom"},
	"hooker": {"chassis": "emplacement", "move_class": "fixed", "lead_size": 1.6, "crew_size": 1.1, "threat_feature": "Harpoon barrel aimed along its lane"},
	"netcaster": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Net mast whose crown crackles"},
	"bola_thrower": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Whirling bola arm at full swing"},
	"plated_brute": {"chassis": "heavy", "move_class": "fixed", "lead_size": 2.1, "crew_size": 1.35, "threat_feature": "Slab plate raised overhead before the slam"},
	"deflector": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Dish shield braced face-on to the ball"},
	"winch_drone": {"chassis": "hover", "move_class": "airborne", "threat_feature": "Winch drum hanging under the hull"},
	"gyro_jammer": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Gyro ring wobbling around its field"},
	"swatter": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Low paddle arm cocked at the sweep edge"},
	"ramp_flipper": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Floor plate tilting on its hinge"},
	"catch_trap": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Cup petals opening over the floor"},
	"linker": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Dish on a long sideways boom braced over another enemy"},
	"reactor_relic": {"chassis": "heavy", "move_class": "fixed", "threat_feature": "Vent slits glowing before the eruption"},
	"swarm_remnant": {"chassis": "swarm", "move_class": "airborne", "threat_feature": "Drones snapping into one lined-up formation"},
	"mind_hand": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Raised arm whose lens locks on the ball"},
	"burrower": {"chassis": "burrower", "move_class": "ground", "threat_feature": "Floor ring swelling under a ball on the floor"},
	"drill_crew": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Drill bit lowered over the bore point"},
	"lamp_swarm": {"chassis": "swarm", "move_class": "airborne", "lead_size": 1.8, "crew_size": 1.15, "threat_feature": "Floodlight heads opening their shutters in a ring"},
	"powder_car": {"chassis": "crawler", "move_class": "ground", "lead_size": 1.3, "crew_size": 1.05, "threat_feature": "Three powder kegs in a rack and a T handle that climbs over them"},
	"tail_loader": {"chassis": "crawler", "move_class": "ground", "lead_size": 1.35, "crew_size": 1.1, "threat_feature": "Long belt tail rising over its back with a load of rock running up it"},
	"pourer": {"chassis": "crawler", "move_class": "ground", "lead_size": 1.3, "crew_size": 1.0, "threat_feature": "A glowing pot that tips over its front lip"},
	"big_drum": {"chassis": "crawler", "move_class": "ground", "lead_size": 1.25, "crew_size": 1.0, "threat_feature": "A drum as tall as itself that tips its skin up to face the ball"},
	"five_stamp": {"chassis": "heavy", "move_class": "ground", "lead_size": 1.0, "crew_size": 1.0, "threat_feature": "Five iron stamps that rise over their frame, one of them late to fall"},
	"toller": {"chassis": "crawler", "move_class": "ground", "lead_size": 1.3, "crew_size": 1.0, "threat_feature": "A bronze bell standing mouth up on its frame"},
	"line_cutter": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Cutter ring spinning up at its rim"},
	"anchor_crew": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Winch post with the line paid out along its lane"},
	"kite_drone": {"chassis": "hover", "move_class": "airborne", "threat_feature": "Mark lamp painting the dive spot below"},
	"dispatcher": {"chassis": "cache", "move_class": "fixed", "threat_feature": "Pneumatic tube curling down off a box on a mast"},
	"foreman": {"chassis": "emplacement", "move_class": "fixed", "lead_size": 1.25, "crew_size": 1.0, "threat_feature": "Steam-horn mast over a punch clock, tethered to its crew"},
	"prop_crew": {"chassis": "crawler", "move_class": "ground", "lead_size": 1.5, "crew_size": 1.2, "threat_feature": "Timber prop holding a cracked roof frame over its pack"},
	"pit_jaw": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Toothed jaw ring flush with the floor, its lips parting"},
	"splitter": {"chassis": "crawler", "move_class": "ground", "threat_feature": "Three welded pods whose seams flare white as one buds off"},
	"splitter_pod": {"chassis": "crawler", "move_class": "ground", "threat_feature": "Lit seams blinking faster as the fuse burns"},
	"jolt_layer": {"chassis": "emplacement", "move_class": "fixed", "threat_feature": "Cable spool under a coil that swells before each jolt"},
	"boom_tender": {"chassis": "emplacement", "move_class": "fixed", "lead_size": 2.0, "crew_size": 1.35, "threat_feature": "Float lamps lighting one by one out along the boom"},
}

const COUNTERS := ["mag_trapper", "bola_thrower", "hooker", "plated_brute", "netcaster", "deflector", "winch_drone",
	"gyro_jammer", "swatter", "ramp_flipper", "catch_trap"]
const PACK_LEADERS := ["foreman", "dispatcher", "linker"]
const ANCIENTS := ["reactor_relic", "swarm_remnant", "mind_hand"]
static var SPECIALS: Array = ["linker"] + RosterSpecials.ROWS.keys().filter(func(id): return RosterSpecials.ROWS[id].get("priority", "") != "spawned")
const FAMILY_ANCIENT := {REACTOR: "reactor_relic", SWARM: "swarm_remnant", MIND: "mind_hand"}

static var ROWS: Dictionary = _all_rows()


static func _all_rows() -> Dictionary:
	var rows := BASE_ROWS.duplicate()
	for table in [RosterDig.ROWS, RosterHighdraft.ROWS, RosterSpecials.ROWS]:
		for id in table:
			assert(not rows.has(id), "roster id declared twice: %s" % id)
			rows[id] = table[id]
	for id in rows:
		rows[id] = rows[id].merged(CHASSIS.get(id, {}))
	return rows


static func chassis_problems(entry: Dictionary) -> Array:
	var problems := []
	if not String(entry.get("chassis", "")) in CHASSIS_CLASSES:
		problems.append("chassis")
	if not String(entry.get("move_class", "")) in MOVE_CLASSES:
		problems.append("move_class")
	if String(entry.get("threat_feature", "")).strip_edges() == "":
		problems.append("threat_feature")
	return problems


static func built(kind: String) -> bool:
	var path := String(row(kind).get("script", ""))
	return path == "" or ResourceLoader.exists(path)


static func world_kinds(world: int) -> Array:
	var kinds: Array = []
	for id in ROWS:
		if int(ROWS[id].get("world", 0)) == world:
			kinds.append(id)
	return kinds


# Built and playable, but no park sends them.
static func homeless() -> Array:
	return ROWS.keys().filter(func(id: String) -> bool: return ROWS[id].has("world") and int(ROWS[id]["world"]) == 0)


static func is_world_kind(id: String) -> bool:
	return int(row(id).get("world", 0)) >= 1


static func has(id: String) -> bool:
	return ROWS.has(id)


static func row(id: String) -> Dictionary:
	return ROWS.get(id, {})


static func name_of(id: String) -> String:
	return String(row(id).get("name", id.replace("_", " ").capitalize()))


static func warden_name(family: String, variant := "") -> String:
	var names: Dictionary = WARDEN_NAMES.get(family, {})
	return String(names.get(variant, names.get("", "Warden")))


static func job_of(id: String) -> String:
	return String(row(id).get("job", ""))


static func faction_of(id: String) -> String:
	return String(row(id).get("faction", FLEET))


static func faction(name: String) -> Dictionary:
	return FACTIONS.get(name, FACTIONS[FLEET])


static func is_ancient(name: String) -> bool:
	return faction(name)["era"] == "ancient"


static func is_reinforcement(id: String) -> bool:
	return id in COUNTERS or id in ANCIENTS or id in SPECIALS


static func warden_family(stage: int) -> String:
	return world_warden_family(StageDefs.world_of(stage))


static func world_warden_family(world: int) -> String:
	return WARDEN_FAMILIES[clampi(world, 1, WARDEN_FAMILIES.size()) - 1]


## A death that is its own sight: the machine comes down, so nothing is stamped over it.
static func is_warden_or_boss(kind: String) -> bool:
	return String(row(kind).get("role", "")) == "warden" or is_boss_piece(kind) or is_boss(kind)


static func is_boss(kind: String) -> bool:
	return Worlds.BOSSES.values().any(func(boss: Dictionary) -> bool: return String(boss["kind"]) == kind)


static func is_boss_piece(kind: String) -> bool:
	if ROWS.has(kind):
		return false
	for row in Worlds.BOSSES.values():
		if kind.begins_with(String(row["kind"]) + "_"):
			return true
	return false


static func voiced(id: String, motif: String) -> String:
	if id == "mind_quote":
		return "mind_" + (motif if motif != "" else "sable")
	return id


static func mechanic_owners() -> Dictionary:
	var owners := {}
	for id in ROWS:
		var mechanic: String = ROWS[id]["mechanic"]
		if not owners.has(mechanic):
			owners[mechanic] = []
		owners[mechanic].append(id)
	return owners
