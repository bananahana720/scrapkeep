# smoke: timeout=900s
extends SceneTree
# guards: src/world/ground_lie.gd mesh view
# guards: src/world/park/park_recipes.gd place_parts _lay_down
# guards: src/world/pit_props.gd _laid_set

# The low pieces of the Sinkhole where they lie in the real park, on its own uneven ground: a rolling ball keeps its speed over
# each of them, from every side, and none throws it up. Each ball is compared with the same ball while the piece is not solid.
# The ground falls and rises by metres here, so the speed is the one the ball would have at the height it started from: a hill
# only lends it, a step or a steep face takes it for good.
# low_solids_test rolls the same pieces on a bare floor, where a piece that stands out of falling ground looks well.
# One physics rate at a time, 90 or --rate=60 or 120; --piece= rolls one piece alone.
# --plant-stiff gives every piece its shape from the level floor, which stands out of the ground where that falls away.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")

const STAGE := 4
const LIP := "skylight_lip"
const LIPS := 3
const SET_VIEW := "*Collapsed*"
const LIFT_M := 1.05
const SPEEDS := [14.0, 26.0]
const WAYS := 16
const BESIDE := [-6.0, -3.0, 0.0, 3.0, 6.0]
const FROM_M := 17.0
# Measured until the ball is this far past the piece: what stands behind it is not the piece's doing.
const PAST_M := 4.0
# A control ball that lost more than this met a wall of the park and tells nothing about the piece.
const ROLLS := 0.8
const KEPT := 0.95
const KEEPING := 0.95
const LEAST := 0.9
# A loss counts against the piece only where the ball touches it: a ball that goes another way over the piece may meet a
# bank or a camp's things that the other ball passed.
const TOUCH_M := 1.15
const KNOCK_MPS := 0.1
const PIECE_LAYER := 1 << 20
const CAMP := "Destructible_"
# A swell of 1 in 6 lifts a ball of 26 m/s at 4 to 5 m/s; a step or a steep face throws it at 10 and more.
const THROW_MPS := 6.0
# The ground has sharp brows of its own. One ball in twenty may meet one at another moment, but no higher than this.
const THROW_MOST_MPS := 8.0
const PROUD_M := 0.7
const COUNTED := 30

var _t := T.new("low_piece_roll_test")
var _game: Node
var _middle_of := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(20)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _ticks(60)
	var pieces := _lips()
	_t.check("the skylights' edges lie in the park", pieces.size() == LIPS, str(pieces.keys()))
	var sets := _sets()
	for id: String in sets:
		for part: String in _falls().parts_of(id):
			_dest().hit_piece(part, "ram", 1000.0, _dest().bounds_of(part).get_center(), Vector3.FORWARD, 14.0)
	for i in 900:
		if sets.all(func(id: String) -> bool: return _falls().state_of(id) == "down"):
			break
		await physics_frame
	await _ticks(30)
	for id: String in sets:
		pieces[id] = _heap_of(id)
	_t.check("the timber sets are down and solid", not sets.is_empty() and sets.all(func(id: String) -> bool: return pieces[id] != null), str(sets))
	pieces = _only(pieces)
	# A camp's things stand on one of the pieces; a ball that meets one says nothing about the piece.
	for body: PhysicsBody3D in _game.find_children(CAMP + "*", "PhysicsBody3D", true, false):
		body.collision_layer = 0
	if T.plant_active("--plant-stiff"):
		_stiffen(pieces)
	for id: String in pieces:
		_t.check("%s stands no more than %.1f m over the ground" % [id, PROUD_M], _proud(pieces[id]) <= PROUD_M, "%.2f m" % _proud(pieces[id]))
	var usual := Engine.physics_ticks_per_second
	var rate := int(_asked("--rate=")) if not _asked("--rate=").is_empty() else usual
	Engine.physics_ticks_per_second = rate
	for id: String in pieces:
		await _check_rolls(id, pieces[id], rate)
	Engine.physics_ticks_per_second = usual
	_game.queue_free()
	await process_frame
	await process_frame
	quit(_t.verdict())


func _only(pieces: Dictionary) -> Dictionary:
	var asked := _asked("--piece=")
	if asked.is_empty():
		return pieces
	_t.check("the piece asked for is one of them", pieces.has(asked), asked if pieces.has(asked) else str(pieces.keys()))
	return {asked: pieces[asked]} if pieces.has(asked) else {}


func _asked(flag: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(flag):
			return arg.trim_prefix(flag)
	return ""


func _lips() -> Dictionary:
	var out := {}
	for body: StaticBody3D in _game.find_children("Collider", "StaticBody3D", true, false):
		if String(body.get_parent().get_meta("park_recipe", "")) == LIP:
			out[String(body.get_parent().name)] = body
	return out


func _sets() -> Array:
	return _falls().ids().filter(func(id: String) -> bool: return _falls().get_node("Load_" + id).find_child(SET_VIEW, true, false) != null)


func _heap_of(id: String) -> StaticBody3D:
	for body: StaticBody3D in _falls().get_node("Load_" + id).find_children("*", "StaticBody3D", true, false):
		if body.collision_layer == 1 and (_shape(body) is ConvexPolygonShape3D or _shape(body) is ConcavePolygonShape3D):
			return body
	return null


func _shape(body: StaticBody3D) -> Shape3D:
	return (body.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D).shape


func _points(shape: Shape3D) -> PackedVector3Array:
	return shape.points if shape is ConvexPolygonShape3D else shape.get_faces()


# How far the solid's corners stand over the ground right below them.
func _proud(body: StaticBody3D) -> float:
	var most := -INF
	for p in _points(_shape(body)):
		var at := body.global_transform * p
		most = maxf(most, at.y - _game.ctx.terrain.height(at.x, at.z))
	return most


func _stiffen(pieces: Dictionary) -> void:
	for id: String in pieces:
		var body: StaticBody3D = pieces[id]
		if String(body.get_parent().get_meta("park_recipe", "")) != LIP:
			continue
		var level: Node3D = Recipes.place({"id": id, "recipe": LIP, "at": [0.0, 0.0], "y": 0.0, "yaw_deg": 0.0, "size": [4.0, 0.5, 18.0]}, _game)
		(body.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D).shape = level.find_children("*", "CollisionShape3D", true, false)[0].shape
		level.free()


func _check_rolls(id: String, body: StaticBody3D, rate: int) -> void:
	var bare := await _roll(body, false)
	var over := await _roll(body, true)
	var kept := []
	var thrown := []
	var told := []
	var keeping := 0
	for i in bare.size():
		if bare[i].slowest < bare[i].speed * ROLLS:
			continue
		var left := maxf(over[i].last / bare[i].last, 1.0 - over[i].taken / over[i].speed)
		var up: float = over[i].up - bare[i].up
		keeping += 1 if left >= KEPT else 0
		kept.append(left)
		thrown.append(up)
		if left < KEPT or up > THROW_MPS:
			told.append("%.0f m/s from %d deg, %+.0f m beside: %.0f%%, up %.1f" % [over[i].speed, over[i].turn, over[i].beside, left * 100.0, up])
	_t.check("%s at %d a second: balls keep their speed over it" % [id, rate],
		kept.size() >= COUNTED and keeping >= kept.size() * KEEPING and kept.min() >= LEAST,
		"%d of %d keep %.2f, least %.2f; %s" % [keeping, kept.size(), KEPT, kept.min() if not kept.is_empty() else 0.0, told.slice(0, 12)])
	var high := thrown.filter(func(up: float) -> bool: return up > THROW_MPS).size()
	_t.check("%s at %d a second: no ball is thrown up" % [id, rate], not thrown.is_empty() and thrown.max() <= THROW_MOST_MPS and high <= thrown.size() * (1.0 - KEEPING),
		"%d of %d over %.0f, most %.1f m/s" % [high, thrown.size(), THROW_MPS, thrown.max() if not thrown.is_empty() else 0.0])


func _roll(body: StaticBody3D, solid: bool) -> Array:
	body.collision_layer = (1 | PIECE_LAYER) if solid else 0
	await _ticks(2)
	_middle_of[body] = _middle(body)
	var rides := []
	for speed: float in SPEEDS:
		for k in WAYS:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / WAYS)
			for beside: float in BESIDE:
				var at: Vector3 = _middle_of[body] - way * FROM_M + way.cross(Vector3.UP) * beside
				var ride := _ball(Vector3(at.x, _game.ctx.terrain.height(at.x, at.z) + LIFT_M, at.z), way * speed)
				ride.merge({"speed": speed, "turn": roundi(360.0 * k / WAYS), "beside": beside, "way": way, "past": _far(body, way) + PAST_M, "ticks": int(3.0 * FROM_M / speed * Engine.physics_ticks_per_second)})
				rides.append(ride)
	for tick in rides.map(func(r: Dictionary) -> int: return r.ticks).max():
		await physics_frame
		for ride in rides:
			var gone: Vector3 = ride.ball.shown_position() - ride.at
			if tick < ride.ticks and gone.dot(ride.way) < FROM_M + ride.past:
				var v: Vector3 = ride.ball.state.velocity
				var before: float = ride.last
				ride.last = sqrt(maxf(v.length_squared() + 2.0 * ride.falls * gone.y, 0.0))
				if before - ride.last > KNOCK_MPS and _touches(ride.ball.shown_position()):
					ride.taken += before - ride.last
				ride.slowest = minf(ride.slowest, ride.last)
				ride.up = maxf(ride.up, v.y)
	for ride in rides:
		ride.ball.queue_free()
		ride.events.queue_free()
	body.collision_layer = 1
	await _ticks(2)
	return rides


# How far the piece reaches from its middle this way.
func _far(body: StaticBody3D, way: Vector3) -> float:
	var far := 0.0
	for p in _points(_shape(body)):
		far = maxf(far, (body.global_transform * p - _middle_of[body]).dot(way))
	return far


func _middle(body: StaticBody3D) -> Vector3:
	var box := AABB(body.global_transform * _points(_shape(body))[0], Vector3.ZERO)
	for p in _points(_shape(body)):
		box = box.expand(body.global_transform * p)
	return box.get_center()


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
	return {"ball": ball, "events": events, "at": at, "falls": ball.tuning.f("gravity"), "slowest": INF, "last": 0.0, "taken": 0.0, "up": -INF}


func _touches(at: Vector3) -> bool:
	var asked := PhysicsShapeQueryParameters3D.new()
	asked.shape = SphereShape3D.new()
	(asked.shape as SphereShape3D).radius = TOUCH_M
	asked.transform.origin = at
	asked.collision_mask = PIECE_LAYER
	return not _game.get_world_3d().direct_space_state.intersect_shape(asked, 1).is_empty()


func _falls() -> Node:
	return _game.world.falls


func _dest() -> Node:
	return _game.ctx.destructibles


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
