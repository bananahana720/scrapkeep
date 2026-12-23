extends SceneTree

# PLANT --plant-packs-too -> [nobody else is sent where a crew works]
# PLANT --plant-soft-ball -> [the great ball throws whoever stands on the road, and it hurts]

const T := preload("res://tests/support/t.gd")
const Crews := preload("res://src/world/crews.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")
const Director := preload("res://src/world/director.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Stokers := preload("res://src/world/stokers.gd")
const StokerView := preload("res://src/presentation/stoker_view.gd")
const SweeperView := preload("res://src/presentation/sweeper_view.gd")
const GreatView := preload("res://src/presentation/great_view.gd")

# The crew of a stage (world/crews.gd) works where its row says, on the ground there, and is drawn with all it sets alight.
# The director sends nobody else to that map, and goes on sending to every other.

const HILL := 30.0
const DT := 0.0125
const A_SECOND := 80
const WATCHED_S := 90.0
# Where the ball is while they wait for somebody: no one place is outside every map's quiet ground.
const FROM := [Vector2(0, 300), Vector2(300, 0), Vector2(-300, 0), Vector2(0, -200)]


class Rows:
	func f(_key: String) -> float:
		return 26.0


class Ball:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO}
	var kit := {"hooked": false, "anchor_body": null, "slamming": false}
	var tuning := Rows.new()

	func drive_heading() -> Vector3:
		return Vector3.ZERO

	func ball_position() -> Vector3:
		return at

	func shown_position() -> Vector3:
		return at

	func add_external_accel(_more: Vector3) -> void:
		pass


var _t := T.new("crews_test")


func _initialize() -> void:
	await process_frame
	_check_director()
	await _check_stage()
	await _check_rounds()
	quit(_t.verdict())


func _sent(row: Dictionary) -> int:
	var sent := 0
	for from: Vector2 in FROM:
		var director := Director.new(7)
		director.author(row, ParkDefs)
		director.use_row(row)
		if T.plant_active("--plant-packs-too"):
			director.author(row.merged({"map": ""}, true), ParkDefs)
		for i in int(WATCHED_S * 30.0):
			sent += director.advance(1.0 / 30.0, 0, from, Vector2(0, 10), Vector2(0, 1)).size()
		sent += director.arrivals.size()
	return sent


func _check_director() -> void:
	var with_crews := 0
	for row: Dictionary in ParkDefs.ALL:
		var here := CrewDefs.at_work(row.map)
		if here.is_empty():
			_t.check("others are still sent to %s" % row.map, _sent(row) > 0)
			continue
		with_crews += 1
		_t.eq("nobody else is sent where a crew works", _sent(row), 0)
	_t.check("some stage has a crew", with_crews > 0)


func _check_stage() -> void:
	var ball := Ball.new()
	var works := HeatWorks.new()
	root.add_child(works)
	works.setup(ball, [])
	works.set_physics_process(false)
	var ground := func(_x, _z): return HILL
	var host := Crews.new()
	root.add_child(host)
	host.set_physics_process(false)
	host.setup(ball, works, CrewDefs.PLACES.keys(), ground, 5)
	_t.eq("a crew at every place", host.crews.size(), CrewDefs.PLACES.size())
	var crew: Stokers = host.crews[0]
	var place: Dictionary = CrewDefs.PLACES.top_yard
	var off := Geometry2D.get_closest_point_to_segment(Vector2(crew.cart_at.x, crew.cart_at.z), place.from, place.to).distance_to(Vector2(crew.cart_at.x, crew.cart_at.z))
	_t.check("its cart stands on its line and on the ground", off < 0.1 and is_equal_approx(crew.cart_at.y, HILL), "%.2f m off, %s" % [off, crew.cart_at])
	var heard := {}
	var view := StokerView.new()
	view.show_crew(crew, func(_at, _db, _pitch, sound): heard[sound] = true, 1)
	# A ball that comes by at the side is thrown at, and then the cart is rammed.
	ball.at = crew.cart_at + Vector3(30, 1, 25)
	ball.state.velocity = Vector3(0, 0, -14)
	var most := 0
	for i in A_SECOND * 5:
		ball.at += ball.state.velocity * DT
		if i == A_SECOND * 4:
			ball.at = crew.cart_at + Vector3(14, 1, 0)
			ball.state.velocity = Vector3(-30, 0, 0)
		works.step(DT)
		for one in host.crews:
			one.step(DT)
		view._process(DT)
		most = maxi(most, crew.fires.size())
	_t.check("something burns", most > 0 and works.rows.size() == crew.fires.size(), "%d fires, %d rows" % [most, works.rows.size()])
	_t.eq("and all of it is drawn", view.fires_shown(), crew.fires.size())
	_t.check("they are heard", heard.has("smash_whistle") or heard.has("pins_crash"), str(heard.keys()))
	host.queue_free()
	await process_frame
	await process_frame
	_t.check("the view goes with its crew", not is_instance_valid(view))


# The great balls of the maps with their crews, drawn: somebody who stands on the road is warned, then thrown.
func _check_rounds() -> void:
	var ball := Ball.new()
	var host := Crews.new()
	root.add_child(host)
	host.set_physics_process(false)
	host.roll(ball, CrewDefs.ROUNDS.keys(), func(_x, _z): return HILL, 5)
	_t.eq("a great ball for every row", host.rounds.size(), CrewDefs.ROUNDS.size())
	for one: Dictionary in host.rounds:
		_t.check("the great ball is fast enough for its crew", one.crew.walk.fits())
		var heard := {}
		var hear := func(_at, _db, _pitch, sound): heard[sound] = true
		var view := GreatView.new()
		view.show_signs(one.stone, hear, ball.ball_position, func(_x, _z): return HILL)
		view.show_ball(func(_much, _long): pass, one.roads)
		var folk := SweeperView.new()
		folk.show_crew(one.crew, hear, func(_much, _long): pass, 1)
		var thrown := []
		var clock := {"now": 0.0}
		host.thrown.connect(func(velocity, hurts): thrown.append([velocity, hurts, clock.now]))
		ball.at = one.roads[0].at + Vector3.UP
		if T.plant_active("--plant-soft-ball"):
			ball.at += Vector3.UP * 40.0
		var shown_at := INF
		for i in int(one.stone.path.lap_s() / DT):
			clock.now = i * DT
			host._physics_process(DT)
			view._process(DT)
			folk._process(DT)
			if view.signs_shown() > 0 and shown_at == INF:
				shown_at = clock.now
			if not thrown.is_empty():
				break
		_t.check("the great ball throws whoever stands on the road, and it hurts", thrown.size() == 1 and thrown[0][0].length() > 15.0 and thrown[0][1] > 0.0, str(thrown))
		_t.check("the signs beside the road have shown it before", thrown.size() == 1 and thrown[0][2] - shown_at > 0.9, "%.2f s" % (thrown[0][2] - shown_at if not thrown.is_empty() else 0.0))
		_t.check("bells and the rumble are heard", heard.has("bay_bell_ring") and heard.has("rockfall_boom"), str(heard.keys()))
	host.queue_free()
	await process_frame
