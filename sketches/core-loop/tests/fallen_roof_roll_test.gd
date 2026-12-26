extends SceneTree

# The fallen roofs of the great room in the real park: each piece's solid follows the ground under it, so none leaves a foot in
# the air below a brow, and a rolling ball keeps its speed over them. Each ball is compared with the same ball while the
# pieces are not solid. One physics rate only: --rate=60, 90 or 120.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const PitProps := preload("res://src/world/pit_props.gd")

const STAGE := 4
const SLABS := ["great_roof_crew", "great_roof_east"]
const RATES := [60, 90, 120]
const PIECES := 12
const WAYS := 12
const BESIDE := [-1.5, 0.0, 1.5]
const FROM_M := 8.0
const SPEED := 14.0
# A control ball slower than this met the park's own steep ground and tells nothing about the pieces.
const ROLLS := 0.4
const KEPT := 0.95
const KEEPING := 0.97
const LEAST := 0.8
const PROUD_M := 0.15

var _t := T.new("fallen_roof_roll_test")
var _game: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await _until(func() -> bool: return _game.flow != null)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(20)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _ticks(4)
	_game.player.reset_to(_on_ground(-20.0, 30.0), Vector3.ZERO)
	for id: String in _falls().parts_of(SLABS[0]):
		_dest().hit_piece(id, "ram", 1000.0, _dest().bounds_of(id).get_center(), Vector3.FORWARD, 14.0)
	var down: bool = await _until(func() -> bool:
		return SLABS.all(func(id: String) -> bool: return _falls().state_of(id) == "down"))
	await _ticks(90)
	var pieces := _pieces()
	if _t.check("both roofs are down and their pieces are solid", down and pieces.size() == PIECES, "%d pieces" % pieces.size()):
		var proud := pieces.filter(func(b: StaticBody3D) -> bool: return _proud(b) > PROUD_M)
		_t.check("no piece's solid stands more than %.2f m over the ground" % PROUD_M, proud.is_empty(),
			str(pieces.map(func(b: StaticBody3D) -> float: return snappedf(_proud(b), 0.01))))
		var usual := Engine.physics_ticks_per_second
		for rate: int in _rates():
			Engine.physics_ticks_per_second = rate
			await _check_rolls(pieces, rate)
		Engine.physics_ticks_per_second = usual
		_check_plant(pieces)
	_game.queue_free()
	await process_frame
	await process_frame
	quit(_t.verdict())


func _rates() -> Array:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			return [int(arg.trim_prefix("--rate="))]
	return RATES


func _pieces() -> Array:
	var out := []
	for id: String in SLABS:
		for body: StaticBody3D in _falls().get_node("Load_" + id).find_children("*", "StaticBody3D", true, false):
			if body.collision_layer == 1 and (_shape(body) is ConcavePolygonShape3D or _shape(body) is ConvexPolygonShape3D):
				out.append(body)
	return out


func _shape(body: StaticBody3D) -> Shape3D:
	return (body.get_child(0) as CollisionShape3D).shape


# How far the solid's corners stand over the ground right below them.
func _proud(body: StaticBody3D) -> float:
	var shape := _shape(body)
	var points: PackedVector3Array = shape.points if shape is ConvexPolygonShape3D else shape.get_faces()
	var most := -INF
	for p in points:
		var at := body.global_transform * p
		most = maxf(most, at.y - _game.ctx.terrain.height(at.x, at.z))
	return most


func _check_rolls(pieces: Array, rate: int) -> void:
	var bare := await _roll(pieces, false)
	var over := await _roll(pieces, true)
	var kept := []
	for i in bare.size():
		if bare[i].slowest >= SPEED * ROLLS:
			kept.append(over[i].last / bare[i].last)
	var keeping := kept.filter(func(k: float) -> bool: return k >= KEPT).size()
	_t.check("at %d a second balls roll over the pieces with their speed" % rate, keeping >= kept.size() * KEEPING,
		"%d of %d keep %.2f" % [keeping, kept.size(), KEPT])
	_t.check("at %d a second no piece holds a ball" % rate, kept.min() >= LEAST, "least %.2f" % kept.min())


func _roll(pieces: Array, solid: bool) -> Array:
	for body: StaticBody3D in pieces:
		body.collision_layer = 1 if solid else 0
	await _ticks(2)
	var rides := []
	for body: StaticBody3D in pieces:
		for k in WAYS:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / WAYS)
			for beside: float in BESIDE:
				var at := body.global_position - way * FROM_M + way.cross(Vector3.UP) * beside
				rides.append(_ball(_on_ground(at.x, at.z), way * SPEED))
	for tick in int(2.0 * FROM_M / SPEED * Engine.physics_ticks_per_second):
		await physics_frame
		for ride in rides:
			ride.last = ride.ball.state.velocity.length()
			ride.slowest = minf(ride.slowest, ride.last)
	for ride in rides:
		ride.ball.queue_free()
		ride.events.queue_free()
	await _ticks(2)
	return rides


func _ball(at: Vector3, speed: Vector3) -> Dictionary:
	var events := Events.new()
	_game.world.add_child(events)
	var ball := Player.new()
	_game.world.add_child(ball)
	ball.setup(Tuning.new(), events, at)
	ball.source = Intent.Scripted.new()
	ball.set_process(false)
	ball.reset_to(at, speed)
	ball.body().collision_layer = 0
	return {"ball": ball, "events": events, "slowest": INF, "last": 0.0}


# Planted fault: one stiff heap in place of a piece leaves its foot in the air where the ground falls away.
func _check_plant(pieces: Array) -> void:
	var stiff := ConvexPolygonShape3D.new()
	stiff.points = PitProps.low_heap(0.45, 0.0)
	for body: StaticBody3D in pieces:
		(body.get_child(0) as CollisionShape3D).shape = stiff
	var most: float = pieces.map(_proud).max()
	_t.check("plant: a stiff heap stands in the air on the uneven side", most > 1.0, "%.2f m" % most)


func _falls() -> Node:
	return _game.world.falls


func _dest() -> Node:
	return _game.ctx.destructibles


func _on_ground(x: float, z: float, lift := 1.05) -> Vector3:
	return Vector3(x, _game.ctx.terrain.height(x, z) + lift, z)


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _until(done: Callable, ticks := 900) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return done.call()
