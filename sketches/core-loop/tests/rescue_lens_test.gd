# smoke: timeout=600s fixed-fps=60 (two real parks, the real ball and the game's own camera, headless)
extends SceneTree

# A ball that fell out of a park is set back on ground it stood on. The view starts afresh there and does not come along from
# the place where the ball was lost. The pictures that follow show the ball: the lens is not in the ground, and nothing the
# game draws stands between the two. A hollow building with the lens in it is not drawn
# (lens_indoors), and neither is the rock of a wall it stands in, once the cut is whole. Those hide nothing.
# PLANT --plant-old-lens -> [the view starts afresh over the ball], [no picture from inside the ground], [nothing drawn hides the ball], a lens that comes along
#   from the place where the ball was lost
# PLANT --plant-drawn-box -> [nothing drawn hides the ball], a hollow building counted as if it were drawn

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")
const BackPlaces := preload("res://src/world/back_places.gd")

const STAGES := [1, 2]
const PLACES := 8
const VIEWS := 4
const PITCH := -0.2
const PICTURES := 20
const SPEED := 14.0
# The ball is lost this far off and this far under the ground.
const OFF_M := 40.0
const UNDER_M := 80.0
const BACK_M := 25.0
const IN_GROUND_M := 0.1
const FALL_S := 4.0
# So high over the ball the point stands that the lens turns about, in a view that starts afresh.
const OVER_M := 0.8
const OVER_SLACK_M := 0.1


class Eye:
	extends Node
	var look: Callable

	func _process(_delta: float) -> void:
		look.call()


var _t := T.new("rescue_lens_test")
var _game
var _seen := 0
var _left := 0
var _label := ""
var _lost_eye := Vector3.INF
var _stale := []
var _under := []
var _hidden := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	# After everything that moves the lens in a picture.
	var eye := Eye.new()
	eye.look = _look
	eye.process_priority = 1000
	root.add_child(eye)
	for stage: int in STAGES:
		await _stage(stage)
	_game.free()
	quit(_t.verdict())


func _stage(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	while not _game.ctx.terrain.is_ready(stage):
		await physics_frame
	await _frames(60)
	_game.run.set_max_hp(99999.0)
	_seen = 0
	_stale.clear()
	_under.clear()
	_hidden.clear()
	var places := _places(stage)
	var falls := 0
	for at: Vector3 in places:
		for view in VIEWS:
			falls += int(await _fall(at, TAU * view / VIEWS))
	_t.eq("stage %d: every lost ball is set back" % stage, falls, places.size() * VIEWS)
	_t.eq("stage %d: every picture after it is looked at" % stage, _seen, falls * PICTURES)
	_t.check("stage %d: the view starts afresh over the ball" % stage, _stale.is_empty(), "%d: %s" % [_stale.size(), str(_stale.slice(0, 3))])
	_t.check("stage %d: no picture from inside the ground" % stage, _under.is_empty(), "%d: %s" % [_under.size(), str(_under.slice(0, 3))])
	_t.check("stage %d: nothing drawn hides the ball" % stage, _hidden.is_empty(), "%d: %s" % [_hidden.size(), str(_hidden.slice(0, 3))])


# The start, the park's named places and a few more that the park itself takes for good ground.
func _places(stage: int) -> Array[Vector3]:
	var terrain = _game.ctx.terrain
	var map = terrain.map()
	var graph = load("res://src/world/activities.gd").shared_graph("res://assets/park/%s/graph.bin" % map.park["map"])
	var spots: Array[Vector2] = [Vector2(_game.player.ball_position().x, _game.player.ball_position().z)]
	for row: Dictionary in BackPlaces.of(map.park["map"]):
		spots.append(row["at"])
	var rng := RandomNumberGenerator.new()
	rng.seed = stage
	while spots.size() < PLACES:
		var node := rng.randi_range(0, graph.px.size() - 1)
		if SafeGround.good(graph, map.play_rect, node):
			spots.append(Vector2(graph.px[node], graph.pz[node]))
	var out: Array[Vector3] = []
	for spot in spots:
		out.append(terrain.drop_point(spot.x, spot.y, 1.05))
	return out


# The ball rolls over a good place, is lost far off under the ground and comes back. True when it did.
func _fall(at: Vector3, yaw: float) -> bool:
	var player = _game.player
	var way := Vector3(sin(yaw), 0.0, cos(yaw))
	player.reset_to(at, Vector3.ZERO)
	_game.camera.snap(way, PITCH)
	await _frames(20)
	for step in 2:
		_game.ctx.terrain.rolled(1.0, at + way * step, way * SPEED, true)
	var lost := at - way * OFF_M
	lost.y = _game.ctx.terrain.floor_height(lost.x, lost.z) - UNDER_M
	player.reset_to(lost, Vector3.DOWN * 30.0)
	_label = "%.0v looking %.0v" % [at, way]
	for i in roundi(FALL_S * Engine.physics_ticks_per_second):
		var was: Vector3 = player.ball_position()
		_lost_eye = _game.camera.cam.global_position
		await physics_frame
		if player.ball_position().distance_to(was) > BACK_M:
			_left = PICTURES
			while _left > 0:
				await process_frame
			return true
	return false


func _look() -> void:
	if _left <= 0:
		return
	_left -= 1
	_seen += 1
	var ball: Vector3 = _game.player.shown_position()
	var eye: Vector3 = _game.camera.cam.global_position
	var over: float = _game.camera.global_position.y - ball.y
	if T.plant_active("--plant-old-lens"):
		eye = eye.lerp(_lost_eye, float(_left) / PICTURES)
		over = _lost_eye.y - ball.y
	if _left == PICTURES - 1 and absf(over - OVER_M) > OVER_SLACK_M:
		_stale.append("%s, %.1f m over the ball" % [_label, over])
	var pictures = _game.get_node("Presentation")
	var whole_cut: bool = pictures.cliff_cut().w >= 1.0
	var ground: float = _game.ctx.terrain.height(eye.x, eye.z)
	if not whole_cut and ground - eye.y > IN_GROUND_M:
		_under.append("%s, picture %d, %.1f m deep" % [_label, PICTURES - _left, ground - eye.y])
	var ray := PhysicsRayQueryParameters3D.create(ball, eye)
	ray.exclude = [_game.player.body().get_rid()]
	var hit: Dictionary = _game.camera.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or whole_cut and String(hit.collider.name).begins_with("Tile"):
		return
	var gone: Node3D = null if T.plant_active("--plant-drawn-box") else pictures.unseen_building()
	if gone == null or not (gone == hit.collider or gone.is_ancestor_of(hit.collider)):
		_hidden.append("%s, picture %d, %s at %.0v" % [_label, PICTURES - _left, hit.collider.name, hit.position])


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
