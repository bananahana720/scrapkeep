extends RefCounted

const ClassDef := preload("res://src/core/class_def.gd")

# How far the hook chain counts in the first world, in the second, and so on. The last is behind the last door.
# The same for every pilot, whether or not they have a turn there.
const CHAIN_CAPS := [6, 9, 12, 16, 24]

# Which tool a press belongs to. The key to open and use things belongs to none.
const TOOL_OF := {"fire": "weapon", "boost": "movement", "cl_bay_2": "special", "haul": "smash", "harpoon": "line"}

# A pilot's craft turns once when a world falls. A turn is a pair, both sides change what the
# buttons do, and both sides cost something. A pilot without rows here keeps the plain upgrades.
# "dead" names the upgrades a side makes useless; the tree stops offering those, and the card of the
# side shows the ones the pilot holds, struck out. "dead_once" names those an earlier build listed: only a saved
# run asks for them.
# "press" is what makes the move happen, in order: a verb of bindings.gd or one of its actions. A side
# without it works by rolling.
const ROWS := {
	"pylon_engineer": [
		{"after_world": 1, "pair": [
			{"id": "turn_s_standing", "name": "Leave Them Standing", "effect": "Throw poles and hook them. Three stay standing.",
				"key": "movement", "icon": "ab_sable_mount", "tags": ["mobility", "traps"],
				"press": ["interact"], "rig": "pole_rack", "knob": {"throw_poles": true}, "dead": ["s_siege_plate"]},
			{"id": "turn_s_pass", "name": "Never Let Go", "effect": "Touch a wall and fly on, faster.",
				"key": "movement", "icon": "ab_sable_vault", "tags": ["mobility", "air"],
				"press": ["interact"], "rig": "coil", "knob": {"mount_pass": true},
				"dead": ["s_arc_nest", "s_bulwark", "s_overwatch", "s_auto_gauge", "s_turret_fan", "s_fortress"]},
		]},
		{"after_world": 2, "pair": [
			{"id": "turn_s_fence", "name": "Live Fence", "effect": "A live wire joins your last two places.",
				"key": "special", "icon": "ab_sable_special", "tags": ["traps", "sustain"],
				"rig": "fence_post", "knob": {"live_fence": true}, "dead": []},
			{"id": "turn_s_drum", "name": "Storm Drum", "effect": "Speed charges you. The first hit releases it.",
				"key": "special", "icon": "ab_sable_special", "tags": ["burst", "mobility"],
				"rig": "storm_drum", "knob": {"storm_drum": true}, "dead": [], "dead_once": ["s_echo_gauge", "s_live_wire"]},
		]},
		{"after_world": 3, "pair": [
			{"id": "turn_s_ride", "name": "Ride the Wire", "effect": "Your wire is a road. Jump off far.",
				"key": "special", "icon": "ab_sable_move", "tags": ["mobility", "air"],
				"rig": "trolley", "knob": {"ride_wire": true}, "dead": []},
			{"id": "turn_s_home", "name": "Call Them Home", "effect": "Your slam pulls lightning from all your places.",
				"key": "smash", "icon": "ab_sable_smash", "tags": ["burst", "air"],
				"press": ["haul"], "rig": "crown_rod", "knob": {"call_home": true}, "dead": []},
		]},
		{"after_world": 4, "at_door": true, "pair": [
			{"id": "turn_s_yard", "name": "The Whole Yard", "effect": "Every hook into the park leaves a pole.",
				"key": "line", "icon": "ab_sable_special", "tags": ["traps", "mobility"],
				"press": ["harpoon"], "rig": "yard_claws", "knob": {"yard_poles": true}, "dead": []},
			{"id": "turn_s_storm", "name": "Be the Storm", "effect": "At top speed you go through machines.",
				"key": "movement", "icon": "ab_sable_move", "tags": ["mobility", "burst"],
				"rig": "storm_fins", "knob": {"be_storm": true}, "dead": []},
		]},
	],
	"runner_gunner": [
		{"after_world": 1, "pair": [
			{"id": "turn_r_through", "name": "Straight Through", "effect": "Sprint through machines. Each one refills it.",
				"key": "movement", "icon": "ab_rivet_move", "tags": ["close", "mobility"],
				"press": ["boost"], "rig": "ram_horn", "knob": {"sprint_through": true, "sprint_punch": 1.5}, "dead": ["r_run_gun", "r_ram_fins"]},
			{"id": "turn_r_trigger", "name": "Hold the Trigger", "effect": "Laser hits keep you sprinting.",
				"key": "movement", "icon": "ab_rivet_weapon", "tags": ["ranged", "mobility"],
				"press": ["boost", "fire"], "rig": "barrels", "knob": {"sprint_feed": true}, "dead": ["r_shrug", "r_iron_will", "r_push_back"]},
		]},
		{"after_world": 2, "pair": [
			{"id": "turn_r_rail", "name": "Own Rail", "effect": "Sprint straight and leave a rail to ride.",
				"key": "movement", "icon": "ab_rivet_move", "tags": ["mobility", "sustain"],
				"rig": "rail_spool", "knob": {"own_rail": true}, "dead": []},
			{"id": "turn_r_road", "name": "Burning Road", "effect": "Your sprint leaves fire behind you.",
				"key": "movement", "icon": "ab_rivet_move", "tags": ["traps", "mobility"],
				"rig": "tar_pot", "knob": {"burn_road": true}, "dead": []},
		]},
		{"after_world": 3, "pair": [
			{"id": "turn_r_train", "name": "The Train", "effect": "Riding a rail or your line, you flatten all.",
				"key": "line", "icon": "ab_rivet_move", "tags": ["burst", "mobility"],
				"rig": "smoke_stack", "knob": {"ride_train": true}, "dead": []},
			{"id": "turn_r_gears", "name": "Shift Up", "effect": "Break machines in a sprint. Each one shifts up.",
				"key": "movement", "icon": "ab_rivet_move", "tags": ["close", "mobility"],
				"press": ["boost"], "rig": "gear_stack", "knob": {"sprint_gears": true}, "dead": []},
		]},
		{"after_world": 4, "at_door": true, "pair": [
			{"id": "turn_r_cart", "name": "Runaway Cart", "effect": "Leave a rail and a cart races on.",
				"key": "line", "icon": "ab_rivet_special", "tags": ["burst", "mobility"],
				"rig": "buffers", "knob": {"ride_cart": true}, "dead": []},
			{"id": "turn_r_sides", "name": "Guns Left and Right", "effect": "Sprinting, guns fire to both sides.",
				"key": "movement", "icon": "ab_rivet_weapon", "tags": ["ranged", "mobility"],
				"press": ["boost"], "rig": "side_guns", "knob": {"sprint_sides": true}, "dead": []},
		]},
	],
	"demolitions_caster": [
		{"after_world": 1, "pair": [
			{"id": "turn_k_ride", "name": "Ride the Blast", "effect": "Tap, and your own blast throws you onward.",
				"key": "weapon", "icon": "ab_kest_glide", "tags": ["air", "mobility"],
				"press": ["fire"], "rig": "nozzle", "knob": {"blast_ride": true, "rocket_auto": true}, "dead": ["k_blast_jumper"]},
			{"id": "turn_k_wait", "name": "Wait for It", "effect": "Charges wait. Your line sets off all.",
				"key": "weapon", "icon": "ab_kest_weapon", "tags": ["traps", "burst"],
				"press": ["cl_bay_2", "fire"], "rig": "charge_stack", "knob": {"sticky_wait": true},
				"dead": ["k_tripwire", "k_trapper", "k_heavy_charge", "k_hitchhiker", "k_scorched", "k_daisy_chain"]},
		]},
	],
	"tarn": [
		{"after_world": 1, "pair": [
			{"id": "turn_t_carry", "name": "Keep Hold", "effect": "Your clamp holds on. Fire throws the machine.",
				"key": "special", "icon": "ab_tarn_special", "tags": ["close", "burst"],
				"press": ["cl_bay_2", "fire"], "rig": "jaw", "knob": {"clamp_carry": true}, "dead": ["t_clamp_fever"]},
			{"id": "turn_t_leap", "name": "Claw to Claw", "effect": "Claw onto a machine, then onto the next.",
				"key": "movement", "icon": "ab_tarn_move", "tags": ["close", "mobility"],
				"press": ["boost"], "rig": "grapnel", "knob": {"claw_leap": true}, "dead": ["t_stalker", "t_vice_grip", "t_aftershock", "t_unbroken"]},
		]},
	],
	"tally": [
		{"after_world": 1, "pair": [
			{"id": "turn_l_tag", "name": "Tag One", "effect": "Tag a machine. The others gather on it.",
				"key": "special", "icon": "ab_tally_gather", "tags": ["traps", "burst"],
				"press": ["cl_bay_2", "fire"], "rig": "tag_plate", "knob": {"plate_ride": true}, "dead": ["tl_plate_rack", "tl_plate_stack"]},
			{"id": "turn_l_circuit", "name": "Own Circuit", "effect": "Beacons stay. Each one throws you onward.",
				"key": "special", "icon": "ab_tally_move", "tags": ["mobility", "traps"],
				"press": ["cl_bay_2", "fire"], "rig": "circuit_ring", "knob": {"plate_track": true}, "charges": {"special": 1}, "cooldown": {"special": 0.5}, "dead": []},
		]},
	],
	"remembered_cannon": [
		{"after_world": 1, "pair": [
			{"id": "turn_c_kick", "name": "Shoot to Go", "effect": "Every shot throws you onward. Shorter lanes.",
				"key": "weapon", "icon": "ab_cannon_move", "tags": ["mobility", "close"],
				"press": ["fire"], "rig": "stub_gun", "knob": {"lane_kick": true}, "dead": []},
			{"id": "turn_c_load", "name": "One Big Shot", "effect": "Rolling loads the gun. Fire it once.",
				"key": "weapon", "icon": "ab_cannon_weapon", "tags": ["ranged", "burst"],
				"press": ["fire"], "rig": "shell_rack", "knob": {"lane_load": true},
				"dead": [], "dead_once": ["c_quick_lane", "c_lane_fever", "c_plate_fever", "c_lane_tempo", "c_rush_fever"]},
		]},
		{"after_world": 2, "pair": [
			{"id": "turn_c_back", "name": "Both Ways", "effect": "Every shot also fires behind you.",
				"key": "weapon", "icon": "ab_cannon_weapon", "tags": ["ranged", "close"],
				"press": ["fire"], "rig": "tail_gun", "knob": {"lane_back": true}, "dead": []},
			{"id": "turn_c_breech", "name": "Kick and Shoot", "effect": "After a recoil your next shot hits double.",
				"key": "movement", "icon": "ab_cannon_move", "tags": ["burst", "mobility"],
				"press": ["boost", "fire"], "rig": "breech", "knob": {"kick_loads": true}, "dead": []},
		]},
		{"after_world": 3, "pair": [
			{"id": "turn_c_row", "name": "Line Them Up", "effect": "More machines in your shot, harder it hits.",
				"key": "weapon", "icon": "ab_cannon_weapon", "tags": ["ranged", "burst"],
				"press": ["fire"], "rig": "long_sight", "knob": {"lane_row": true}, "dead": []},
			{"id": "turn_c_again", "name": "Kick Again", "effect": "Hit with the recoil and kick again.",
				"key": "movement", "icon": "ab_cannon_move", "tags": ["mobility", "sustain"],
				"press": ["boost"], "rig": "recoil_springs", "knob": {"kick_again": true}, "dead": []},
		]},
		{"after_world": 4, "at_door": true, "pair": [
			{"id": "turn_c_twice", "name": "Twice Over", "effect": "Every shot strikes the same place twice.",
				"key": "weapon", "icon": "ab_cannon_weapon", "tags": ["ranged", "burst"],
				"press": ["fire"], "rig": "twin_chambers", "knob": {"lane_twice": true}, "dead": []},
			{"id": "turn_c_ahead", "name": "Clear the Way", "effect": "Your recoil blasts the way ahead free.",
				"key": "movement", "icon": "ab_cannon_move", "tags": ["mobility", "burst"],
				"press": ["boost"], "rig": "bow_guns", "knob": {"kick_ahead": true}, "dead": []},
		]},
	],
	"line_splicer": [
		{"after_world": 1, "pair": [
			{"id": "turn_p_crash", "name": "Into Each Other", "effect": "Hook another machine. The last one hits it.",
				"key": "line", "icon": "ab_patch_line", "tags": ["burst", "air"],
				"press": ["harpoon"], "rig": "two_weights", "knob": {"tie_crash": true}, "dead": []},
			{"id": "turn_p_pin", "name": "Hang Them Up", "effect": "Hook a machine, then a wall. It hangs.",
				"key": "line", "icon": "ab_patch_line", "tags": ["traps", "burst"],
				"press": ["harpoon"], "rig": "wall_spike", "knob": {"tie_pin": true}, "dead": []},
		]},
	],
}

# The same turn for the rogue (the dial tarn.rogue): one side gives back the clamp, which that kit starts without.
const OTHER_ROWS := {"tarn_rogue": [
	{"after_world": 1, "pair": [
		{"id": "turn_t_carry", "name": "Keep Hold", "effect": "Your claw clamps a machine. Fire throws it.",
			"key": "special", "icon": "ab_tarn_special", "tags": ["close", "burst"],
			"press": ["cl_bay_2", "fire"], "rig": "jaw", "swap": {"special": "clamp"}, "knob": {"clamp_carry": true}, "dead": []},
		{"id": "turn_t_leap", "name": "Claw to Claw", "effect": "Claw onto a machine, then onto the next.",
			"key": "movement", "icon": "ab_tarn_move", "tags": ["close", "mobility"],
			"press": ["boost"], "rig": "grapnel", "knob": {"claw_leap": true}, "dead": ["t_stalker", "t_aftershock", "t_sweep_volley", "t_unbroken"]},
	]},
]}


static func rows(class_id: String, table: Dictionary = ROWS) -> Array:
	if is_same(table, ROWS):
		return OTHER_ROWS.get(ClassDef.grows_by(class_id), table.get(class_id, []))
	return table.get(class_id, [])


# How many turns a pilot has earned on reaching this world. A row "at_door" is earned at the door of
# its world's last fight.
static func due(class_id: String, world: int, table: Dictionary = ROWS, at_door := false) -> int:
	return rows(class_id, table).filter(func(row):
		return int(row["after_world"]) < world or (at_door and bool(row.get("at_door", false)) and int(row["after_world"]) == world)).size()


static func chain_cap(world: int, at_door := false) -> int:
	var door := at_door and world == CHAIN_CAPS.size() - 1
	return CHAIN_CAPS[clampi(world if door else world - 1, 0, CHAIN_CAPS.size() - 1 if door else CHAIN_CAPS.size() - 2)]


static func pair(class_id: String, number: int, table: Dictionary = ROWS) -> Array:
	var list := rows(class_id, table)
	return list[number - 1]["pair"] if number >= 1 and number <= list.size() else []


static func node(class_id: String, id: String, table: Dictionary = ROWS) -> Dictionary:
	for row in rows(class_id, table):
		for side in row["pair"]:
			if side["id"] == id:
				return side
	return {}


static func press(id: String, table: Dictionary = ROWS) -> Array:
	for class_id in table:
		var side := node(class_id, id, table)
		if not side.is_empty():
			return side.get("press", [])
	return []


# The tool in the display whose key starts the move, else the one the turn is fitted to. "" is no turn.
static func tool(id: String, table: Dictionary = ROWS) -> String:
	for class_id in table:
		var side := node(class_id, id, table)
		if not side.is_empty():
			return TOOL_OF.get(side.get("press", [""])[0], side["key"])
	return ""


static func dead(class_id: String, taken: Array, table: Dictionary = ROWS, once := false) -> Array:
	var out := []
	for id in taken:
		var side := node(class_id, String(id), table)
		out.append_array(side.get("dead", []))
		if once:
			out.append_array(side.get("dead_once", []))
	return out


static func problems(table: Dictionary = ROWS) -> Array[String]:
	var out: Array[String] = []
	var seen := {}
	for class_id in table:
		var last := 0
		for row in table[class_id]:
			if int(row["after_world"]) <= last:
				out.append("%s: turns are not in world order" % class_id)
			last = int(row["after_world"])
			if row["pair"].size() != 2:
				out.append("%s: a turn is a choice of two" % class_id)
			for side in row["pair"]:
				var id := String(side.get("id", ""))
				if id == "" or seen.has(id):
					out.append("%s: missing or repeated id '%s'" % [class_id, id])
				seen[id] = true
				if side.get("knob", {}).is_empty():
					out.append("%s: changes nothing" % id)
	return out
