extends RefCounted

# What each picture in assets/arrival shows: the park's baked map and its light, or a boss's arena and its light.
# scripts/arrival-pictures.mjs writes it into record.json beside the pictures; arrival_pictures_test compares.

const Parks := preload("res://src/core/park_defs.gd")
const Worlds := preload("res://src/core/worlds.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")

const FOLDER := "res://assets/arrival/"
const RECORD := FOLDER + "record.json"
const BAKES := ["bake.json", "terrain3d_bake.json", "cliffs.json", "works.json"]
# The files that build what stands in the arena. How the fight goes is not in the picture.
const ARENAS := {
	"brindle": ["src/boss/arena.gd", "src/presentation/arena_bowl_dress.gd"],
	"waking": ["src/boss/waking_floors.gd", "src/boss/waking_stage.gd", "src/presentation/arena_waking_dress.gd"],
	"mind": ["src/boss/mind_room.gd", "src/boss/mind_dress.gd", "src/presentation/arena_mind_dress.gd"],
}


static func names() -> Array:
	return Parks.PARKS.map(func(park): return park.map) + ARENAS.keys()


# The park's stage, or for a boss the last stage of the world it ends.
static func stage_of(name: String) -> int:
	for stage in range(1, Parks.PARKS.size() + 1):
		var row: Dictionary = Parks.of(stage)
		if row.map == name:
			return stage
		if Parks.is_world_last(stage) and Worlds.row(Parks.world_of(stage)).boss == name:
			return stage
	return 0


static func shows(name: String) -> Dictionary:
	if ARENAS.has(name):
		return {"arena": _sha(ARENAS[name].map(func(file): return _text("res://" + file))),
			"light": light_sha(WorldLook.arena_look(name))}
	var park_text := _text("res://src/world/park/%s.json" % name)
	var baked := [park_text]
	for file in BAKES:
		var path := "res://assets/park/%s/%s" % [name, file]
		if FileAccess.file_exists(path):
			baked.append(JSON.stringify(JSON.parse_string(_text(path)).get("files", {}), "", true))
	var park: Dictionary = JSON.parse_string(park_text)
	var stage := stage_of(name)
	var spawn: Array = park.spawn.at
	var look: Dictionary = WorldLook.stage_look(stage, Parks.world_of(stage), name, park)
	look = WorldLook.district_look(look, WorldLook.district_at(park, Vector3(spawn[0], 0.0, spawn[1])))
	return {"map": _sha(baked), "light": light_sha(look)}


static func light_sha(look: Dictionary) -> String:
	return _sha([JSON.stringify(look, "", true)])


static func read() -> Dictionary:
	return JSON.parse_string(_text(RECORD)) if FileAccess.file_exists(RECORD) else {}


# One line for each picture that no longer shows the game: its name, what changed, and the command.
static func stale(record: Dictionary, today: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for name: String in today:
		var kept: Dictionary = record.get(name, {})
		var changed: Array = today[name].keys().filter(func(part): return kept.get(part) != today[name][part])
		if not changed.is_empty():
			lines.append("%s.jpg: %s changed. Run: node scripts/arrival-pictures.mjs %s" % [name, " and ".join(changed), name])
	return lines


static func today() -> Dictionary:
	var all := {}
	for name: String in names():
		all[name] = shows(name)
		all[name]["picture"] = FileAccess.get_sha256(FOLDER + name + ".jpg")
	return all


static func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


static func _sha(texts: Array) -> String:
	return "\n".join(PackedStringArray(texts)).sha256_text()
