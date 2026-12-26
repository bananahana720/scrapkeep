extends RefCounted


const UNLOCK := "first_win"
const STAGE_ROOMS_PRE_WIN := true
const LOG_WORD_CAP := 40
const Achievements := preload("res://src/core/achievements.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const ROOMS := {
	"spillway_break_room": {
		"world": 1, "map": "park_flume", "site": "siphon_turn_bank", "at": [-98, 158], "skill": "momentum",
		"name": "Pump Crew Break Room",
		"log": "Shift log, after hours: found the pump crew's break room behind the bench wash. Kettle still warm. Nobody admits to the kettle.",
	},
	"dig_off_book_adit": {
		"world": 2, "map": "park_pit", "site": "barge_apron", "at": [-336, 248], "skill": "abilities",
		"name": "Off-Book Adit",
		"log": "Survey tag: sealed adit by the barge apron, on no plan. Inside, a chalk tally of every shift that came back. Someone added yours.",
	},
	"highdraft_lookout": {
		"world": 3, "map": "park_islands", "site": "stray_rock", "at": [-128, 184], "skill": "grapple",
		"name": "Uncharted Lookout",
		"log": "Rigging note: a hut on a stray rock under the big deck's edge, never charted. One chair, facing where the Mind sits. Cushion worn. Visitor log signed: later.",
	},
}

# A room stands at the end of the lane at `at`. `aside` moves it across that lane, to its door's left, off what runs there.
const STAGE_ROOMS := {
	"spillway_dam_vault": {
		"world": 1, "map": "park_dam", "site": "crest_rail", "at": [136, 659], "face": [-1, 0], "aside": 9.5, "skill": "momentum",
		"front": "vault_shutter", "housing": "w1_pier",
		"name": "Crest Vault",
		"log": "Maintenance tally: crest locker bolted shut after the high-water shift. Wrenches still hung by size. Nobody logged the last check-in.",
	},
	"dig_cenote_alcove": {
		"world": 2, "map": "park_sinkhole", "site": "west_cenote", "at": [-296, -232], "skill": "abilities",
		"front": "plank_dam",
		"name": "Cenote Core Alcove",
		"log": "Bore log, deep shift: cut an alcove into the west cenote wall to cool the lamps. Left two chalk marks and a spare lamp wick.",
	},
	"highdraft_storm_bunker": {
		"front": "own", "size": [4.6, 5.4, 3.2], "face": [1, 1],
		"world": 3, "map": "park_crown", "site": "kite_raft", "at": [-208, -218], "skill": "grapple",
		"name": "Crown Storm Bunker",
		"log": "Wind watch: storm shelter bolted under the kite lines when the anemometer snapped. Door latch still holds. Somebody left the thermos capped.",
	},
}

const TUNE := "secret-after-hours"

const PAINTS := {
	"pylon_engineer": "paint_sable_overtime",
	"runner_gunner": "paint_rivet_inside_job",
	"demolitions_caster": "paint_kest_knock_back",
	"tarn": "paint_tarn_unissued",
	"tally": "paint_tally_carbon",
	"remembered_cannon": "paint_cannon_velvet",
	"line_splicer": "paint_patch_chalk",
}
const PAINT_ROWS := {
	"pylon_engineer": "secret_paint_sable",
	"runner_gunner": "secret_paint_rivet",
	"demolitions_caster": "secret_paint_kest",
	"tarn": "secret_paint_tarn",
	"tally": "secret_paint_tally",
	"remembered_cannon": "secret_paint_cannon",
	"line_splicer": "secret_paint_patch",
}
const ROOM_PAY := {"rarities": ["rare"]}

const FIND_KINDS := ["crack", "radio"]
const DRIP_HEAR_M := 22.0
const RADIO_HEAR_M := 40.0
const FIND_PAY := {"rarities": ["rare"]}

const FINDS := {
	"dam_turbine_hall": {
		"world": 1, "map": "park_dam", "kind": "crack", "front": "brick_infill", "housing": "w1_fin_cave",
		"spots": [{"site": "service_ledge", "at": [-176, 494], "face": [-1, -1]}, {"site": "headrace_bank_west", "at": [80, 176], "face": [1, 0]}],
		"name": "Turbine Hall Seep",
		"log": "Maintenance note: the old turbine hall was bricked up after the flood. The bricks were not asked. Water found the way first.",
		"codex": {"id": "spillway_turbine_seep", "category": "world", "name": "Where the Water Got In",
			"hint": "A wet streak on dry rock. Water knows where the walls are thin.",
			"clue": "A seeping, dripping cracked face on the service ledge or above the end of the canal + a ram at speed",
			"text": "Follow the seep. Behind the dam's cracked faces the crew walled up rooms the flood had already found."},
	},
	"dam_shift_radio": {
		"world": 1, "map": "park_dam", "kind": "radio", "front": "barred_window", "housing": "w1_pump_hut",
		"spots": [{"site": "slot_cut_north", "at": [-78, -196], "face": [1, 0]}, {"site": "slot_cut_south", "at": [-78, -20], "face": [1, 0]}],
		"name": "Night Shift Radio",
		"log": "Night shift: radio left on in the spare room so the dam has company. Station went off air years ago. Radio did not.",
		"codex": {"id": "spillway_shift_radio", "category": "world", "name": "Still On Air",
			"hint": "Music where nobody works any more. Roll toward it.",
			"clue": "A tune through a cracked wall in one of the two blind cuts in the slot's west wall + a ram at speed",
			"text": "The pump crews walled their radios in with the spares. Some of them are still playing the lost tape."},
	},
	"flume_trestle_seep": {
		"world": 1, "map": "park_flume", "kind": "crack", "front": "gate_boards", "housing": "w1_fin_cave",
		"spots": [{"site": "mesa_spill", "at": [-512, -528], "face": [0, -1]}, {"site": "east_butte", "at": [-148, -222], "face": [-1, 0], "front": "crust_wall"}],
		"name": "Spill Cellar",
		"log": "Flume log: cellar under the spill flooded twice, sealed once. Crew kept the key. Lock was never fitted.",
		"codex": {"id": "spillway_flume_seep", "category": "world", "name": "Spill Cellar",
			"hint": "A dripping face where the flume runs over. Something is under the spill.",
			"clue": "A seeping, dripping cracked face off the flume's lines + a ram at speed",
			"text": "The flume leaks into the cellars it was built over. A cracked face that drips is a door."},
	},
	"flume_crew_radio": {
		"world": 1, "map": "park_flume", "kind": "radio", "front": "barred_window", "housing": "w1_pump_hut",
		"spots": [{"site": "weir_mesa", "at": [-488, -608], "face": [1, 0]}, {"site": "bluff_outcrop_3", "at": [168, 350], "face": [0, 1], "front": "gate_boards"}],
		"name": "Pond Shift Wireless",
		"log": "Pond shift: the wireless stays tuned to the dance hour. Requests are taken. None played since the Mind clocked in.",
		"codex": {"id": "spillway_crew_radio", "category": "world", "name": "Requests Taken",
			"hint": "A dance tune from inside the rock, off the canal's lines.",
			"clue": "A tune through a cracked wall by the weir pond or in the rock beside the round hollow by the big flume + a ram at speed",
			"text": "The flume crew listened while they worked. Their wireless is still behind the wall, still taking requests."},
	},
}
# W2/W3 field finds live in WORLD_FINDS so W1 FINDS contracts (spillway_finds_test) remain isolated.
const WORLD_FINDS := ParkDefs.WORLD_FINDS
# Finds that stand elsewhere than ParkDefs says ("was"), because every park's bake depends on that file. This one stood on
# the way to two rails. The next bake of all parks takes "spots" into ParkDefs, and then this table goes.
const MOVED_FINDS := {
	"sinkhole_caisson_radio": {
		"was": [{"site": "bore_apron", "at": [135, 165], "face": [-1, 0]}, {"site": "great_room", "at": [-50, -68], "face": [1, 0]}],
		"spots": [{"site": "bore_apron", "at": [151, 165], "face": [-1, 0]}, {"site": "great_room", "at": [-22, -88], "face": [0, 1]}],
	},
}
const DOOR := {
	"boss": "brindle", "under_s": 720.0, "world": 1, "map": "park_dam", "site": "intake_chute",
	"at": [92, -352], "face": [1, -1], "front": "valve_door",
	"name": "Shift Clock Door",
	"log": "Shift note: crews who clock Brindle out before the whistle get the side door. Do not tell the slow shift.",
	"codex": {"id": "spillway_clock_door", "category": "world", "name": "Before the Whistle",
		"hint": "Some doors only open for a fast shift.",
		"clue": "Rout Brindle in under 12 minutes; the next run finds a clock door by the drop-in",
		"text": "The Spillway crews kept a side door for the shift that beat the whistle. Clock Brindle out early and it is unlocked next run."},
}
const DOOR_RUNS := "door.runs_started"
const DOOR_FOR := "door.brindle_clock_run"

const WARDS := {
	"dam_ledge_ward": {"world": 1, "site": "lobber_ledge", "at": [-192, 450]},
	"flume_hollow_ward": {"world": 1, "site": "trestle_hollow", "at": [-32, 10]},
	"pit_wash_ward": {"world": 2, "site": "pit", "at": [-180, -230]},
	"sinkhole_cone_ward": {"world": 2, "site": "east_drift_11", "at": [120, -8]},
	"islands_wing_ward": {"world": 3, "site": "loom_deck", "at": [-150, 60]},
	"crown_bajada_ward": {"world": 3, "site": "landing", "at": [-62, -530]},
}

const PLATE_NUDGES := {
	"dam_era_gate_flags": [-4, 9],
	"dam_dedication_plaque": [0, 10],
	"ancient_eye_marks": [1.5, 0],
	"dam_era_lookout_log": [8, -8],
}

const WORLD_CODEX := {1: ["spillway_turbine_seep", "spillway_shift_radio", "spillway_flume_seep", "spillway_crew_radio",
	"spillway_gallery_cache", "flume_weir_cache", "flume_grade_cache", "spillway_clock_door"]}
const STAGE_WORLD_CODEX := {
	1: ["spillway_turbine_seep", "spillway_shift_radio", "spillway_flume_seep", "spillway_crew_radio",
		"spillway_gallery_cache", "flume_weir_cache", "flume_grade_cache", "spillway_clock_door"],
	2: ["dig_pit_seep", "dig_hoist_radio", "dig_cenote_seep", "dig_tube_radio"],
	3: ["highdraft_truss_seep", "highdraft_roost_radio", "highdraft_meander_seep", "highdraft_crown_radio"],
}
const WORLD_NAMES := {1: "Spillway", 2: "The Dig", 3: "The Highdraft"}


static func all_rooms() -> Dictionary:
	var out: Dictionary = ROOMS.duplicate(true)
	for id in STAGE_ROOMS:
		out[id] = STAGE_ROOMS[id].duplicate(true)
	return out


static func room_by_id(id: String) -> Dictionary:
	if ROOMS.has(id):
		return ROOMS[id]
	return STAGE_ROOMS.get(id, {})


static func shut_paint(id: String, profile) -> bool:
	return PAINTS.values().has(id) and not (profile != null and profile.has_cosmetic(id))


# A row the page does not list: a first-win secret, or one that only a pilot without a ready body can earn. An
# earned one is always listed.
static func shut_row(id: String, profile) -> bool:
	if profile != null and profile.earned(id):
		return false
	return PAINT_ROWS.values().has(id) or out_of_reach(id, profile)


static func out_of_reach(id: String, profile) -> bool:
	return not (profile != null and profile.earned(id)) and ClassDef.waits_for_body(Achievements.rider_of(id))


# A row that is nothing but a paint for a pilot without a ready body. Its card stays owed until somebody can wear it.
static func card_waits(id: String) -> bool:
	return PAINT_ROWS.values().has(id) and ClassDef.waits_for_body(PAINT_ROWS.find_key(id))


static func open(profile, sitting := false) -> bool:
	return sitting or (profile != null and profile.earned(UNLOCK))


static func tune_open(profile, sitting := false) -> bool:
	return open(profile, sitting)


static func copy_front(dst: Dictionary, row: Dictionary, parent: Dictionary = {}) -> void:
	var housing := String(row.get("housing", parent.get("housing", "")))
	if not housing.is_empty():
		dst["housing"] = housing
	var front := String(row.get("front", parent.get("front", "")))
	if front.is_empty():
		return
	dst["front"] = front
	if bool(row.get("workshop", parent.has("workshop"))):
		dst["workshop"] = true
	if row.has("size"):
		dst["size"] = row["size"]
	elif parent.has("size"):
		dst["size"] = parent["size"]


static func room_sites(map_id: String, profile, sitting := false) -> Array:
	var out := []
	if not STAGE_ROOMS_PRE_WIN and not open(profile, sitting):
		return out
	for id in ROOMS:
		var r: Dictionary = ROOMS[id]
		if r["map"] == map_id:
			var row := {"id": "cracked_cache", "row": id, "site": r["site"], "secret": id,
				"at": Vector2(float(r["at"][0]), float(r["at"][1])), "pay": ROOM_PAY.duplicate(true)}
			if r.has("face"):
				row["face"] = Vector2(float(r["face"][0]), float(r["face"][1])).normalized()
			if r.has("aside"):
				row["aside"] = float(r["aside"])
			copy_front(row, r)
			out.append(row)
	return out


static func stage_room_sites(map_id: String, profile, sitting := false) -> Array:
	var out := []
	if not STAGE_ROOMS_PRE_WIN and not open(profile, sitting):
		return out
	var combined := all_rooms()
	for id in combined:
		var r: Dictionary = combined[id]
		if r["map"] == map_id:
			var row := {"id": "cracked_cache", "row": id, "site": r["site"], "secret": id,
				"at": Vector2(float(r["at"][0]), float(r["at"][1])), "pay": ROOM_PAY.duplicate(true)}
			if r.has("face"):
				row["face"] = Vector2(float(r["face"][0]), float(r["face"][1])).normalized()
			if r.has("aside"):
				row["aside"] = float(r["aside"])
			copy_front(row, r)
			out.append(row)
	return out


static func held(profile, sitting := false) -> Dictionary:
	var out := {"rooms": [], "tunes": [], "paints": []}
	if open(profile, sitting):
		out["rooms"] = ROOMS.keys()
		out["tunes"] = [TUNE]
	for pilot in PAINTS:
		if profile != null and profile.has_cosmetic(PAINTS[pilot]):
			out["paints"].append(PAINTS[pilot])
	return out


static func open_for_sitting(profile) -> void:
	if profile == null:
		return
	for pilot in PAINTS:
		profile.unlock_cosmetic(PAINTS[pilot])


static func _find_site(id: String, kind: String, spot: Dictionary, parent: Dictionary = {}) -> Dictionary:
	var out := {"id": "cracked_cache", "row": id, "site": spot.site, "find": id, "kind": kind,
		"at": Vector2(spot.at[0], spot.at[1]), "pay": FIND_PAY.duplicate(true),
		"face": Vector2(spot.face[0], spot.face[1]).normalized()}
	copy_front(out, spot, parent)
	return out


static func find_sites(map_id: String, seed: int, rows := FINDS) -> Array:
	var out := []
	for id in rows:
		var f: Dictionary = rows[id]
		if f.map == map_id:
			out.append(_find_site(id, f.kind, find_spot(id, seed, rows), f))
	return out


static func ward_sites(park: Dictionary) -> Array:
	var rows := {}
	for row: Dictionary in park.get("park_rows", []):
		rows[String(row["id"])] = true
	var out := []
	for id in WARDS:
		var w: Dictionary = WARDS[id]
		if rows.has(w["site"]):
			out.append({"id": id, "world": int(w.get("world", 1)), "site": w["site"], "at": Vector2(float(w["at"][0]), float(w["at"][1]))})
	return out


static func plate_sites(park: Dictionary) -> Array:
	var notes := {}
	for note in LoreRows.ROWS:
		if note.has("fragment"):
			notes[note.fragment] = note.id
	var out := []
	for row: Dictionary in [park.get("landmark", {})] + park.get("park_rows", []):
		var fragment := String(row.get("fragment", ""))
		if not notes.has(fragment):
			continue
		var at: Array = row.get("bay_dock", {}).get("at", row.get("beacon", row["at"]))
		out.append({"fragment": fragment, "note": notes[fragment], "row": row.id,
			"at": Vector2(at[0], at[1]) + _nudge(fragment)})
	return out


static func _nudge(fragment: String) -> Vector2:
	var nudge: Array = PLATE_NUDGES.get(fragment, [0, 0])
	return Vector2(float(nudge[0]), float(nudge[1]))


static func all_finds() -> Dictionary:
	var out: Dictionary = FINDS.duplicate(true)
	for id in WORLD_FINDS:
		out[id] = WORLD_FINDS[id].duplicate(true)
	for id in MOVED_FINDS:
		out[id]["spots"] = MOVED_FINDS[id]["spots"].duplicate(true)
	return out


static func find_entry(id: String) -> Dictionary:
	if FINDS.has(id):
		return FINDS[id]
	return WORLD_FINDS.get(id, {})


static func find_spot(id: String, seed: int, rows := {}) -> Dictionary:
	var entry: Dictionary = rows[id] if rows.has(id) else find_entry(id)
	var spots: Array = MOVED_FINDS.get(id, entry)["spots"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d" % [id, seed])
	return spots[rng.randi_range(0, spots.size() - 1)]


static func world_count(world: int, known: Callable) -> Dictionary:
	var ids: Array = WORLD_CODEX.get(world, [])
	var got := 0
	for id in ids:
		if known.call(id):
			got += 1
	return {"world": world, "name": WORLD_NAMES.get(world, "World %d" % world), "found": got, "total": ids.size()}


static func stage_world_count(world: int, known: Callable) -> Dictionary:
	var ids: Array = STAGE_WORLD_CODEX.get(world, [])
	var got := 0
	for id in ids:
		if known.call(id):
			got += 1
	return {"world": world, "name": WORLD_NAMES.get(world, "World %d" % world), "found": got, "total": ids.size()}


static func note_rout(profile, boss: String, run_time: float) -> bool:
	if profile == null or boss != DOOR["boss"] or run_time >= float(DOOR["under_s"]):
		return false
	profile.set_stat(DOOR_FOR, profile.stat(DOOR_RUNS) + 1.0)
	return true


static func roll_door(profile) -> void:
	if profile != null:
		profile.add_stat(DOOR_RUNS)


static func door_open(profile) -> bool:
	return profile != null and profile.stat(DOOR_FOR) >= 1.0 and profile.stat(DOOR_FOR) == profile.stat(DOOR_RUNS)


static func door_sites(map_id: String, profile) -> Array:
	var door: Dictionary = DOOR
	if door["map"] != map_id or not door_open(profile):
		return []
	var out := {"id": "cracked_cache", "row": "timed_door", "site": door["site"], "door": true,
		"at": Vector2(float(door["at"][0]), float(door["at"][1])), "pay": FIND_PAY.duplicate(true),
		"face": Vector2(float(door["face"][0]), float(door["face"][1])).normalized()}
	copy_front(out, door)
	return [out]


static func patch_wire_sites(map_id: String, run_seed: int, codex = null, run = null) -> Array:
	var out := []
	var known_fn := Callable(codex, "known") if codex != null and codex.has_method("known") else Callable()
	for node_id in PilotStory.PATCH_TRAIL:
		var node: Dictionary = PilotStory.PATCH_TRAIL[node_id]
		if node.kind != "wire" or not node.spots.has(map_id):
			continue
		if not PilotStory.entry_visible(String(node_id), known_fn):
			continue
		var spot := PilotStory.patch_spot(node_id, run_seed, map_id, PilotStory.patch_past(run, node_id))
		if spot.is_empty():
			continue
		out.append(_find_site(node_id, node.kind, spot, node))
	return out
