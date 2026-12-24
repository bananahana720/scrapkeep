extends RefCounted

# A park as the player meets it: the whole game, entered at one stage, with everything built that the game puts there. A
# bench that builds only the terrain has no water tubes, launchers, wrecks or cages, for those come from other modules.
# Calm: no machine arrives.

const Continued := preload("res://tests/support/continued_run.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const WAIT_FRAMES := 6000
const WORLD := 1

var game
var terrain
var stage := 0
var _run


func _init(tree: SceneTree, folder: String) -> void:
	_run = Continued.new(tree, folder)


static func stage_of(map: String) -> int:
	return 1 + ParkDefs.PARKS.find_custom(func(row: Dictionary) -> bool: return row["map"] == map)


# How often the park's own question for room got as far as looking. 0 on a terrain that has no such question.
static func asked(at_terrain) -> int:
	return at_terrain.rooms_asked if "rooms_asked" in at_terrain else 0


# Whether everything stood within the time.
func enter(at_stage: int) -> bool:
	stage = at_stage
	await _run.start(stage)
	game = _run.game
	game.ctx.calm = true
	terrain = game.ctx.terrain
	for i in WAIT_FRAMES:
		if stands():
			await _run.built()
			return true
		await _run.frames(1)
	return false


func stands() -> bool:
	return terrain.is_ready(stage) and terrain.rows_ready(stage) and not game.world.preparing_machines(stage) \
		and (terrain.map().contraptions.is_empty() or game.world.contraptions.has(stage))


# Every solid thing of the world that is not the ground or a row of the park's own, counted by the script that made it.
func added() -> Dictionary:
	var out := {}
	var rows: Node = terrain.park_rows(stage)
	for body: CollisionObject3D in game.find_children("*", "PhysicsBody3D", true, false):
		if body.collision_layer & WORLD == 0 or String(body.name).begins_with("Tile") or rows != null and rows.is_ancestor_of(body):
			continue
		var from: Node = body
		while from.get_script() == null and from.get_parent() != null:
			from = from.get_parent()
		var name := String(from.get_script().resource_path).get_file() if from.get_script() != null else "no script"
		out[name] = out.get(name, 0) + 1
	return out


func close() -> void:
	_run.close()
	game = null
	terrain = null
