extends SceneTree

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

# Where a run puts the ball down in each park, and where its beacon stands: solid ground that the physics world and the
# ground plan agree on, dry, inside the floor a player may use. The beacon's ground is level too, since a fight is
# fought round it. A start may lie on a slope (HOLDS, about 25 degrees), because a park can open on a ride down.

const PROBE_UP := 40.0
const PROBE_DOWN := 200.0
const SAME_M := 0.3
const LEVEL := 0.95
const HOLDS := 0.90
const PARKS_APART_M := 25.0

var _t := T.new("park_places_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	var starts: Array[Vector3] = []
	for stage in range(1, _game.ctx.stages.COUNT + 1):
		_game.ctx.terrain.use(stage)
		for i in 3:
			await physics_frame
		_check_park(stage)
		starts.append(_game.ctx.terrain.spawn_point(stage))
	_t.check("the first two parks are entered at different places", starts[0].distance_to(starts[1]) > PARKS_APART_M,
		"%.0f m apart" % starts[0].distance_to(starts[1]))
	var code: int = _t.verdict()
	_game.free()
	quit(code)


func _check_park(stage: int) -> void:
	var terrain = _game.ctx.terrain
	var map = terrain.map()
	var park := String(_game.ctx.stages.of(stage)["map"])
	_check_place("%s: the start" % park, map, terrain.spawn_point(stage), terrain, HOLDS)
	_check_place("%s: the beacon" % park, map, terrain.beacon_point(stage), terrain, LEVEL)


func _check_place(place: String, map, at: Vector3, terrain, flat: float) -> void:
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, at.y + PROBE_UP, at.z), Vector3(at.x, at.y - PROBE_DOWN, at.z), 1))
	if not _t.check("%s stands on something solid" % place, not hit.is_empty(), "%s" % at):
		return
	var ground: float = terrain.height(at.x, at.z)
	_t.check("%s: the solid ground is where the map says" % place, absf(hit.position.y - ground) < SAME_M,
		"solid at %.2f m, map at %.2f m" % [hit.position.y, ground])
	_t.check("%s: flat enough" % place, hit.normal.y >= flat, "normal y %.3f, wanted %.2f" % [hit.normal.y, flat])
	_t.check("%s is inside the floor" % place, map.play_rect.has_point(Vector2(at.x, at.z)), "%s in %s" % [at, map.play_rect])
	var dry: bool = map.basin.is_empty() or Vector2(at.x, at.z).distance_to(map.basin["centre"]) > map.basin["radius"]
	_t.check("%s is dry" % place, dry)
