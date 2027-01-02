extends SceneTree

# PLANT --plant-whole-map -> [packs come to a ball beside its round]
# PLANT --plant-no-distance -> [none is sent while something of it is near, and none arrives near it]
# PLANT --plant-quiet-beacon -> [0: in the big fight packs come to a ball near a crew, and arrive no nearer to the crew]
# PLANT --plant-deaf -> [0: the crew minds a machine near it while the beacon charges, and only then]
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
const GreatPath := preload("res://src/world/great_path.gd")
const GrooveWalk := preload("res://src/world/groove_walk.gd")

# The crew of a stage (world/crews.gd) works where its row says, on the ground there, and is drawn with all it sets alight.
# The director sends no pack near it, and goes on sending everywhere else.

const HILL := 30.0
const DT := 0.0125
const A_SECOND := 80
const WATCHED_S := 90.0
const STEP := 1.0 / 30.0
# One throw of the dice sends a handful of machines to some places, too few to compare two crowds. So many throws do.
const THROWS := 24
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


# Whether the crews go on working while a director is watched.
var _at_work := true


func _sender(row: Dictionary, dice: int) -> Director:
	var director := Director.new(dice)
	director.author(row, ParkDefs)
	director.use_row(row)
	director.play_rect = Rect2(-600, -640, 1200, 1240)
	return director


# What a director sends in so many seconds, the ball at rest or rolling at `rolls`: every arrival with when and where it was
# announced, whether the ball counted as near then, and how near a crew it was when it was announced and when it came.
func _watch(row: Dictionary, host: Crews, from: Vector2, seconds: float, rolls := Vector2.ZERO, director: Director = null, big_fight := false) -> Dictionary:
	if director == null:
		director = _sender(row, 7)
	var out := {"came": [], "said": [], "in_calm": 0, "off_m": INF, "calm_s": 0.0, "director": director}
	var came_list: Array = out.came
	var said_list: Array = out.said
	var known := 0
	var at := from
	for i in int(seconds / STEP):
		var rows: Array = []
		if host != null:
			if _at_work:
				host._physics_process(STEP)
			rows = host.whereabouts()
		if T.plant_active("--plant-whole-map"):
			rows = rows.map(func(one: Dictionary) -> Dictionary: return one.merged({"calm_m": {"in": 5000.0, "out": 5000.0}}, true))
		if T.plant_active("--plant-no-distance"):
			rows = []
		at += rolls * STEP
		director.mind_the_crews(STEP, rows, at, big_fight)
		out.calm_s += STEP * float(director.near_a_crew())
		for came: Dictionary in director.advance(STEP, 0, at, rolls, Vector2(0, 1)):
			came_list.append([i * STEP, came.at])
			known -= 1
			out.off_m = minf(out.off_m, _off(host, came.at))
		for said: Dictionary in director.arrivals.slice(known):
			said_list.append([i * STEP, said.at])
			out.in_calm += int(_calm(host, at))
			out.off_m = minf(out.off_m, _off(host, said.at))
		known = director.arrivals.size()
	return out


func _off(host: Crews, at: Vector2) -> float:
	var off := INF
	for one: Dictionary in host.whereabouts() if host != null else []:
		off = minf(off, Vector2(one.at).distance_to(at))
	return off


func _calm(host: Crews, at: Vector2) -> bool:
	return _off(host, at) < CrewDefs.CALM_M.in


func _host(_row: Dictionary, places: Array, rounds: Array) -> Crews:
	var ball := Ball.new()
	ball.at = Vector3(0, -500, 0)
	var works := HeatWorks.new()
	root.add_child(works)
	works.setup(ball, [])
	works.set_physics_process(false)
	var host := Crews.new()
	root.add_child(host)
	host.set_physics_process(false)
	host.setup(ball, works, places, func(_x: float, _z: float) -> float: return HILL, 5)
	host.roll(ball, rounds, func(_x: float, _z: float) -> float: return HILL, 5)
	return host


func _check_director() -> void:
	var with_crews := 0
	for row: Dictionary in ParkDefs.ALL:
		var places := CrewDefs.at_work(row.map)
		var rounds := CrewDefs.rounds(row.map)
		if places.is_empty() and rounds.is_empty():
			var alone := 0
			for from: Vector2 in FROM:
				alone += Array(_watch(row, null, from, WATCHED_S).came).size()
			var _r1 := _t.check("others are still sent to %s" % row.map, alone > 0)
			continue
		with_crews += 1
		if not places.is_empty():
			_check_standing(row, _host(row, places, []))
		if not rounds.is_empty():
			_check_moving(row, _host(row, [], rounds))
	var _r2 := _t.check("some stage has a crew", with_crews > 0)
	# A crew ten kilometres off changes nothing, not even the dice.
	var plain: Dictionary = ParkDefs.ALL.filter(func(row: Dictionary) -> bool: return CrewDefs.at_work(row.map).is_empty())[0]
	var far := _host(plain, CrewDefs.PLACES.keys().slice(0, 1), [])
	far.position.x = 10000.0
	var _r3 := _t.eq("a map without a crew near sends the same packs to the same places", _watch(plain, far, FROM[0], WATCHED_S).came, _watch(plain, null, FROM[0], WATCHED_S).came)


func _lap_s(round_row: Dictionary) -> float:
	var path: GreatPath = round_row.stone.path
	return path.lap_s()


func _fits(round_row: Dictionary) -> bool:
	var walk: GrooveWalk = round_row.crew.walk
	return walk.fits()


# Crews that keep to their place.
func _check_standing(row: Dictionary, host: Crews) -> void:
	for i in host.crews.size():
		var calm: Dictionary = host.crews[i].row.calm_m
		var spot := Vector2(host.crews[i].cart_at.x, host.crews[i].cart_at.z)
		var away := _way_out(spot)
		var around := _watch(row, host, spot + away * 95.0, WATCHED_S)
		var _r4 := _t.check("%d: packs come to a ball near a crew's place, but none near the crew" % i, Array(around.came).size() > 3 and around.off_m >= calm.in, "%d came, nearest %.1f m" % [Array(around.came).size(), around.off_m])
		spot = Vector2(host.crews[i].cart_at.x, host.crews[i].cart_at.z)
		_at_work = false
		# From outside the ball counts as near at "in", from inside until "out".
		var between := _watch(row, host, spot + away * (calm.out - 1.0), 30.0)
		var _r5 := _t.check("%d: between the two distances packs still come to who has not been in" % i, Array(between.said).size() > 0)
		var inside := _watch(row, host, spot + away * 20.0, WATCHED_S)
		var _r6 := _t.check("%d: nobody is sent while the ball is near a crew" % i, Array(inside.said).is_empty() and Array(inside.came).is_empty(), "%d" % Array(inside.said).size())
		var director: Director = inside.director
		var _r7 := _watch(row, host, spot + away * (calm.in + 4.0), 10.0, Vector2.ZERO, director)
		var _r8 := _t.check("%d: nor until it is farther off than it came in" % i, director.arrivals.is_empty() and director.near_a_crew())
		var after := _watch(row, host, spot + away * 95.0, director.interval() * 0.9, Vector2.ZERO, director)
		var times := {}
		for said: Array in after.said:
			times[said[0]] = true
		var _r9 := _t.check("%d: the pack that waited comes once, and no second with it" % i, times.size() == 1, str(after.said))
		# How many come depends on the ground there as well: as many as with nobody at work, or nearly.
		var alone := 0
		var beside := 0
		var off_m := INF
		for dice: int in THROWS:
			alone += Array(_watch(row, null, spot + away * 20.0, WATCHED_S, Vector2.ZERO, _sender(row, dice)).came).size()
			var fight := _watch(row, host, spot + away * 20.0, WATCHED_S, Vector2.ZERO, _sender(row, dice), not T.plant_active("--plant-quiet-beacon"))
			beside += Array(fight.came).size()
			off_m = minf(off_m, fight.off_m)
		var _r10 := _t.check("%d: in the big fight packs come to a ball near a crew, and arrive no nearer to the crew" % i, alone > 0 and beside >= alone * 0.7 and off_m >= calm.in, "%d came, %d with no crew there, nearest %.1f m" % [beside, alone, off_m])
		_at_work = true
	_check_minds(host)


# A machine beside a crew: nobody minds it on an ordinary day, in the big fight they do, and one far off never.
func _check_minds(host: Crews) -> void:
	var machine := Node3D.new()
	root.add_child(machine)
	machine.add_to_group("enemy")
	for i in host.crews.size():
		var crew: Stokers = host.crews[i]
		var told := []
		for big: bool in [false, true]:
			for off: float in [crew.row.watch.near_m * 0.6, crew.row.watch.near_m * 2.0]:
				crew.reset()
				host.big_fight = big and not T.plant_active("--plant-deaf")
				machine.global_position = crew.to_global(crew.cart_at) + Vector3(off, 0, 0)
				for _tick in A_SECOND:
					host._physics_process(DT)
				told.append(crew.state == Stokers.WATCH)
		var _r11 := _t.check("%d: the crew minds a machine near it while the beacon charges, and only then" % i, told == [false, false, true, false], str(told))
	host.big_fight = false
	machine.free()


# A great ball and its crew: they are where they are now, not all over their round.
func _check_moving(row: Dictionary, host: Crews) -> void:
	for one: Dictionary in host.rounds:
		var road: Vector3 = one.roads[0].at
		var lap: float = _lap_s(one)
		var near := _watch(row, host, Vector2(road.x, road.z) + Vector2(road.x, road.z).normalized() * 75.0, lap * 3.0)
		var _r12 := _t.check("packs come to a ball beside its round", Array(near.came).size() > 3, "%d in %.0f s" % [Array(near.came).size(), lap * 3.0])
		var _r13 := _t.check("none is sent while something of it is near, and none arrives near it", near.in_calm == 0 and near.off_m >= one.calm_m.in - 1.0, "%d, nearest %.1f m" % [near.in_calm, near.off_m])
		# On the way across it, a kilometre long.
		var over := _watch(row, host, Vector2(road.x, road.z).normalized() * (road.length() + 400.0), 40.0, -Vector2(road.x, road.z).normalized() * 20.0)
		var _r14 := _t.check("rolling over its road: packs before and after, none near it", Array(over.came).size() > 3 and over.in_calm == 0 and over.off_m >= one.calm_m.in - 1.0, "%d came, %d in it, nearest %.1f m" % [Array(over.came).size(), over.in_calm, over.off_m])


# From the crew towards the middle of the map, or away from it if the crew is there already.
func _way_out(from: Vector2) -> Vector2:
	return -from.normalized() if from.length() > 200.0 else from.normalized()


func _check_stage() -> void:
	var ball := Ball.new()
	var works := HeatWorks.new()
	root.add_child(works)
	works.setup(ball, [])
	works.set_physics_process(false)
	var ground := func(_x: float, _z: float) -> float: return HILL
	var host := Crews.new()
	root.add_child(host)
	host.set_physics_process(false)
	host.setup(ball, works, CrewDefs.PLACES.keys(), ground, 5)
	var _r15 := _t.eq("a crew at every place", host.crews.size(), CrewDefs.PLACES.size())
	var crew: Stokers = host.crews[0]
	var place: Dictionary = CrewDefs.PLACES.top_yard
	var off := Geometry2D.get_closest_point_to_segment(Vector2(crew.cart_at.x, crew.cart_at.z), place.from, place.to).distance_to(Vector2(crew.cart_at.x, crew.cart_at.z))
	var _r16 := _t.check("its cart stands on its line and on the ground", off < 0.1 and is_equal_approx(crew.cart_at.y, HILL), "%.2f m off, %s" % [off, crew.cart_at])
	var heard := {}
	var view := StokerView.new()
	view.show_crew(crew, func(_at: Vector3, _db: float, _pitch: float, sound: String) -> void: heard[sound] = true, 1)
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
	var _r17 := _t.check("something burns", most > 0 and works.rows.size() == crew.fires.size(), "%d fires, %d rows" % [most, works.rows.size()])
	var _r18 := _t.eq("and all of it is drawn", view.burning.size(), crew.fires.size())
	var _r19 := _t.check("they are heard", heard.has("smash_whistle") or heard.has("pins_crash"), str(heard.keys()))
	host.queue_free()
	await process_frame
	await process_frame
	var _r20 := _t.check("the view goes with its crew", not is_instance_valid(view))


# The great balls of the maps with their crews, drawn: somebody who stands on the road is warned, then thrown.
func _check_rounds() -> void:
	var ball := Ball.new()
	var host := Crews.new()
	root.add_child(host)
	host.set_physics_process(false)
	host.roll(ball, CrewDefs.ROUNDS.keys(), func(_x: float, _z: float) -> float: return HILL, 5)
	var _r21 := _t.eq("a great ball for every row", host.rounds.size(), CrewDefs.ROUNDS.size())
	for one: Dictionary in host.rounds:
		var _r22 := _t.check("the great ball is fast enough for its crew", _fits(one))
		var heard := {}
		var hear := func(_at: Vector3, _db: float, _pitch: float, sound: String) -> void: heard[sound] = true
		var view := GreatView.new()
		view.show_signs(one.stone, hear, ball.ball_position, func(_x: float, _z: float) -> float: return HILL)
		view.show_ball(func(_much: float, _long: float) -> void: pass, one.roads)
		var folk := SweeperView.new()
		folk.show_crew(one.crew, hear, func(_much: float, _long: float) -> void: pass, 1)
		var thrown := []
		var clock := {"now": 0.0}
		var _r23 := host.thrown.connect(func(velocity: Vector3, hurts: float) -> void: thrown.append([velocity, hurts, clock.now]))
		ball.at = one.roads[0].at + Vector3.UP
		if T.plant_active("--plant-soft-ball"):
			ball.at += Vector3.UP * 40.0
		var shown_at := INF
		for i in int(_lap_s(one) / DT):
			clock.now = i * DT
			host._physics_process(DT)
			view._process(DT)
			folk._process(DT)
			if view.signs.any(func(sign_row: Dictionary) -> bool: return sign_row.shown > 0.0) and shown_at == INF:
				shown_at = clock.now
			if not thrown.is_empty():
				break
		var _r24 := _t.check("the great ball throws whoever stands on the road, and it hurts", thrown.size() == 1 and Vector3(thrown[0][0]).length() > 15.0 and thrown[0][1] > 0.0, str(thrown))
		var _r25 := _t.check("the signs beside the road have shown it before", thrown.size() == 1 and thrown[0][2] - shown_at > 0.9, "%.2f s" % (thrown[0][2] - shown_at if not thrown.is_empty() else 0.0))
		var _r26 := _t.check("bells and the rumble are heard", heard.has("bay_bell_ring") and heard.has("rockfall_boom"), str(heard.keys()))
	host.queue_free()
	await process_frame
