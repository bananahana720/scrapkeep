extends SceneTree

# PLANT --plant-packs-too -> [nobody else is sent where a crew works]

const T := preload("res://tests/support/t.gd")
const Crews := preload("res://src/world/crews.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")
const Director := preload("res://src/world/director.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Stokers := preload("res://src/world/stokers.gd")
const StokerView := preload("res://src/presentation/stoker_view.gd")

# The crew of a stage (world/crews.gd) works where its row says, on the ground there, and is drawn with all it sets alight.
# The director sends nobody else to that map, and goes on sending to every other.

const HILL := 30.0
const WATCHED_S := 90.0
# Where the ball is while they wait for somebody: no one place is outside every map's quiet ground.
const FROM := [Vector2(0, 300), Vector2(300, 0), Vector2(-300, 0), Vector2(0, -200)]


class Rows:
	func f(_key: String) -> float:
		return 26.0


class Ball:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO}
	var kit = null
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
	for i in 60 * 5:
		ball.at += ball.state.velocity / 60.0
		if i == 60 * 4:
			ball.at = crew.cart_at + Vector3(14, 1, 0)
			ball.state.velocity = Vector3(-30, 0, 0)
		works.step(1.0 / 60.0)
		for one in host.crews:
			one.step(1.0 / 60.0)
		view._process(1.0 / 60.0)
		most = maxi(most, crew.fires.size())
	_t.check("something burns", most > 0 and works.rows.size() == crew.fires.size(), "%d fires, %d rows" % [most, works.rows.size()])
	_t.eq("and all of it is drawn", view.fires_shown(), crew.fires.size())
	_t.check("they are heard", heard.has("smash_whistle") or heard.has("pins_crash"), str(heard.keys()))
	host.queue_free()
	await process_frame
	await process_frame
	_t.check("the view goes with its crew", not is_instance_valid(view))
