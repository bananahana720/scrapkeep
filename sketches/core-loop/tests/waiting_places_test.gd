extends SceneTree

# Places round the ball for machines waiting their turn (src/combat/waiting_places.gd): fourteen that
# start on one spot each get one of their own, 5 m apart and 7 m from a heavy one. A place travels
# with the ball, is not handed round, is free again once nobody asks for it, and is never in the way out.
# PLANT --plant-heap -> [no two places closer than they may be]

const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const NEAR_M := 9.5

var _t := T.new("waiting_places_test")


class Body:
	extends Node3D
	var kind := "chaser"
	var half_height := 1.0
	var terrain = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	WaitingPlaces.forget()
	var bodies: Array = []
	for i in 14:
		var body := Body.new()
		body.kind = "plated_brute" if i < 2 else "chaser"
		root.add_child(body)
		body.global_position = Vector3(12.0, 1.0, 0.0)
		bodies.append(body)
	var ball := Vector3(0.0, 1.0, 0.0)
	var places := bodies.map(func(b: Body) -> Vector3: return _ask(b, ball))
	_t.check("every one of fourteen has a place", places.all(func(p: Vector3) -> bool: return p != Vector3.INF))
	var tight := ""
	var far_off := ""
	for i in places.size():
		var out: float = places[i].distance_to(ball)
		if out < NEAR_M - 0.01 or out > NEAR_M + WaitingPlaces.RING_STEP_M + 0.01:
			far_off = "%d at %.1f m" % [i, out]
		for k in range(i + 1, places.size()):
			var least := WaitingPlaces.HEAVY_APART_M if i < 2 or k < 2 else WaitingPlaces.APART_M
			if places[i].distance_to(places[k]) < least - 0.01:
				tight = "%d and %d %.1f m apart" % [i, k, places[i].distance_to(places[k])]
	_t.check("no two places closer than they may be", tight == "", tight)
	_t.check("all on one of the two rings", far_off == "", far_off)
	var moved := Vector3(20.0, 1.0, 5.0)
	var held := true
	for i in range(bodies.size() - 1, -1, -1):
		bodies[i].global_position = places[(i + 5) % places.size()]
		held = held and (_ask(bodies[i], moved) - moved).is_equal_approx(places[i] - ball)
	_t.check("its place travels with the ball and nobody swaps", held)

	for i in ceili(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
		_ask(bodies[0], ball)
	var late := Body.new()
	root.add_child(late)
	late.global_position = _ask(bodies[0], ball).rotated(Vector3.UP, PI)
	var got := _ask(late, ball)
	_t.check("a place nobody asks for is free again", got.distance_to(late.global_position) < 1.0, "%.1f m off" % got.distance_to(late.global_position))

	for i in ceili(1.5 * Engine.physics_ticks_per_second):
		LandingBook.watch(ball, 0.0, false, 1, true)
		await physics_frame
	LandingBook.choose_exit(Vector3.ZERO, [], func(_yaw: float) -> float: return 100.0)
	_t.check("the stopped ball has its way out", LandingBook.exit_open())
	WaitingPlaces.forget()
	var blocking := bodies.filter(func(b: Body) -> bool: return LandingBook.in_exit(_ask(b, ball)))
	_t.eq("no place is in the way out", blocking.size(), 0)
	quit(_t.verdict())


func _ask(body: Body, ball: Vector3) -> Vector3:
	if T.plant_active("--plant-heap"):
		WaitingPlaces.forget()
	return WaitingPlaces.place(body, ball, NEAR_M)
