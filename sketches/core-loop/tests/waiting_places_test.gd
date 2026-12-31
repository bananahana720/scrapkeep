# smoke: fixed-fps=90
extends SceneTree

# Places round the ball for machines waiting their turn (src/combat/waiting_places.gd): fourteen that
# start on one spot each get one of their own and stay 5 m apart, 7 m from a heavy one, while each
# walks to and fro a moment after another. A place travels with the ball, is not handed round, is
# free again once nobody asks for it, and is never in the way out, past a wall, over an edge, in
# water or up on a block.
# PLANT --plant-heap -> [no two ever closer than they may be]
# PLANT --plant-blind -> [a wall: every place can be walked to]

const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Ground := preload("res://src/combat/ground.gd")
const T := preload("res://tests/support/t.gd")

const NEAR_M := 9.5
const UNSEEN_LAYER := 2

var _t: T


# What combat/ground.gd reads: the game's terrain, and no arena.
class Ctx:
	var flow = null
	var terrain


class Wet:
	var wet_west_of := -INF

	func material_at(point: Vector3) -> Dictionary:
		return {"material": "water" if point.x < wet_west_of else "stone"}


class Body:
	extends Node3D
	var kind := "chaser"
	var half_height := 1.0
	var terrain = null


func _initialize() -> void:
	_t = T.new("waiting_places_test")
	if _t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	WaitingPlaces.forget()
	for case: String in ["a wall", "an edge", "water", "a block"]:
		await _barred(case)
	await _flooded()
	# Last, because it leaves a way out open.
	await _open_floor()
	quit(_t.verdict())


func _open_floor() -> void:
	var floor_body := _solid(Vector3(0.0, -1.0, 0.0), Vector3(200.0, 2.0, 200.0))
	await physics_frame
	await physics_frame
	var bodies: Array = []
	for i in 14:
		bodies.append(_body("plated_brute" if i < 2 else "chaser", Vector3(12.0, 1.0, 0.0)))
	var ball := Vector3(0.0, 1.0, 0.0)
	var places := bodies.map(func(b: Body) -> Vector3: return _ask(b, ball))
	_t.check("every one of fourteen has a place", places.all(func(p: Vector3) -> bool: return p != Vector3.INF))

	var tight := ""
	var far_off := ""
	var apart_in_step := 0.0
	for tick in ceili(WaitingPlaces.SWAY_S * Engine.physics_ticks_per_second):
		var now := bodies.map(func(b: Body) -> Vector3: return _ask(b, ball))
		for i in now.size():
			var out: float = now[i].distance_to(ball)
			if out < NEAR_M - 0.01 or out > NEAR_M + WaitingPlaces.RING_STEP_M + 0.01:
				far_off = "%d at %.1f m" % [i, out]
			for k in range(i + 1, now.size()):
				var least := WaitingPlaces.HEAVY_APART_M if i < 2 or k < 2 else WaitingPlaces.APART_M
				if now[i].distance_to(now[k]) < least - 0.01:
					tight = "%d and %d %.1f m apart" % [i, k, now[i].distance_to(now[k])]
		# Two on one ring that walk in step keep the same angle between them.
		var between: float = (now[2] - ball).signed_angle_to(now[3] - ball, Vector3.UP)
		if tick == 0:
			apart_in_step = between
		elif absf(between - apart_in_step) > 0.02:
			apart_in_step = INF
		await physics_frame
	_t.check("no two ever closer than they may be", tight == "", tight)
	_t.check("all on one of the two rings", far_off == "", far_off)
	_t.check("they do not walk as one", apart_in_step == INF)

	WaitingPlaces.forget()
	var beyond := bodies.map(func(b: Body) -> Vector3: return WaitingPlaces.place(b, ball, PackPressure.HOLD_M - 1.0)) \
			.filter(func(p: Vector3) -> bool: return p != Vector3.INF and p.distance_to(ball) > PackPressure.HOLD_M)
	_t.eq("one that waits far out has no place past holding distance", beyond.size(), 0)
	WaitingPlaces.forget()

	places = bodies.map(func(b: Body) -> Vector3: return _ask(b, ball))
	var moved := Vector3(20.0, 1.0, 5.0)
	var held := true
	for i in range(bodies.size() - 1, -1, -1):
		bodies[i].global_position = places[(i + 5) % places.size()]
		held = held and (_ask(bodies[i], moved) - moved).is_equal_approx(places[i] - ball)
	_t.check("its place travels with the ball and nobody swaps", held)

	for i in ceili(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
		_ask(bodies[0], ball)
	var late := _body("chaser", _ask(bodies[0], ball).rotated(Vector3.UP, PI))
	var got := _ask(late, ball)
	_t.check("a place nobody asks for is free again", got.distance_to(late.global_position) < 1.5, "%.1f m off" % got.distance_to(late.global_position))

	for i in ceili(1.5 * Engine.physics_ticks_per_second):
		LandingBook.watch(ball, 0.0, false, 1, true)
		await physics_frame
	LandingBook.choose_exit(Vector3.ZERO, [], func(_yaw: float) -> float: return 100.0)
	_t.check("the stopped ball has its way out", LandingBook.exit_open())
	WaitingPlaces.forget()
	var blocking := bodies.filter(func(b: Body) -> bool: return LandingBook.in_exit(_ask(b, ball)))
	_t.eq("no place is in the way out", blocking.size(), 0)
	for node: Node in bodies + [late, floor_body]:
		node.free()


# Something bars one side of the ball, and three machines stand looking that way.
func _barred(case: String) -> void:
	WaitingPlaces.forget()
	var blind := T.plant_active("--plant-blind")
	var layer := UNSEEN_LAYER if blind else 1
	var wet := Wet.new()
	var ctx := Ctx.new()
	ctx.terrain = wet
	var ground := Ground.new(ctx)
	var solids: Array = []
	var floor_end := 100.0 if case != "an edge" or blind else 8.0
	solids.append(_solid(Vector3(0.0, -1.0, (floor_end - 100.0) * 0.5), Vector3(200.0, 2.0, floor_end + 100.0)))
	var toward := Vector3.RIGHT
	var barred := func(_p: Vector3) -> bool: return false
	match case:
		"a wall":
			solids.append(_solid(Vector3(6.3, 2.0, 0.0), Vector3(0.6, 4.0, 16.0), layer))
			barred = func(p: Vector3) -> bool: return p.x > 6.0 and absf(p.z) * 6.0 < p.x * 8.0
		"an edge":
			toward = Vector3.BACK
			barred = func(p: Vector3) -> bool: return p.z > 8.0
		"water":
			toward = Vector3.LEFT
			wet.wet_west_of = -INF if blind else -8.0
			barred = func(p: Vector3) -> bool: return p.x < -8.0
		"a block":
			solids.append(_solid(Vector3(12.0, 1.5, 0.0), Vector3(8.0, 3.0, 16.0), layer))
			barred = func(p: Vector3) -> bool: return p.x > 8.0 and absf(p.z) < 8.0
	await physics_frame
	await physics_frame
	var ball := Vector3(0.0, 1.0, 0.0)
	var bodies: Array = []
	for i in 3:
		var body := _body("chaser", toward * 4.0 + Vector3(0.0, 1.0, 0.0))
		body.terrain = ground
		bodies.append(body)
	var places := bodies.map(func(b: Body) -> Vector3: return _ask(b, ball))
	var wrong := places.filter(func(p: Vector3) -> bool: return p == Vector3.INF or barred.call(p))
	_t.check("%s: every place can be walked to" % case, wrong.is_empty(), str(wrong))
	for node: Node in bodies + solids:
		node.free()


# Water wherever a place could be: they wade, and do not stand in a heap for want of dry ground.
func _flooded() -> void:
	WaitingPlaces.forget()
	var wet := Wet.new()
	wet.wet_west_of = INF
	var ctx := Ctx.new()
	ctx.terrain = wet
	var ground := Ground.new(ctx)
	var floor_body := _solid(Vector3(0.0, -1.0, 0.0), Vector3(200.0, 2.0, 200.0))
	await physics_frame
	await physics_frame
	var ball := Vector3(0.0, 1.0, 0.0)
	var bodies: Array = []
	for i in 3:
		var body := _body("chaser", Vector3(12.0, 1.0, 0.0))
		body.terrain = ground
		bodies.append(body)
	var places := bodies.map(func(b: Body) -> Vector3: return _ask(b, ball))
	_t.check("a flood: every one still has a place", places.all(func(p: Vector3) -> bool: return p != Vector3.INF), str(places))
	for node: Node in bodies + [floor_body]:
		node.free()


func _solid(at: Vector3, size: Vector3, layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	body.collision_layer = layer
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	root.add_child(body)
	return body


func _body(kind: String, at: Vector3) -> Body:
	var body := Body.new()
	body.kind = kind
	root.add_child(body)
	body.global_position = at
	return body


func _ask(body: Body, ball: Vector3) -> Vector3:
	if T.plant_active("--plant-heap"):
		WaitingPlaces.forget()
	return WaitingPlaces.place(body, ball, NEAR_M)
