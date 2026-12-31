# smoke: solo timeout=300s fixed-fps=360
extends SceneTree
# guards: src/combat/enemy.gd _step_off _shares_place_with waits_to_part
# guards: src/world/director.gd advance

# Two machines never stand in one place, where a player sees one and is struck by two: not beyond the door
# of their camp, a later wave included, not on a perch, and not while they circle a ball that stands. A dispatcher
# comes where its warning stood.
# PLANT --plant-shared-place -> [a crew of eight finds eight places beyond one door]
# PLANT --plant-shared-perch -> [a second dispatcher takes another perch]

const HandsOff := preload("res://tests/support/hands_off.gd")
const ArrivalPlaces := preload("res://src/world/arrival_places.gd")
const Director := preload("res://src/world/director.gd")
const PerchPoints := preload("res://src/world/perch_points.gd")
const T := preload("res://tests/support/t.gd")

const CLOSE_M := 0.6
const HEAP_AT_M := 14.0
const SETTLE_S := 3
const WATCH_S := 8
const DOOR_AT_M := 70.0
const STRIKE_AT_M := 5.0
const STRIKE_S := 6

var _t := T.new("one_place_each_test")
var _yard := HandsOff.new()


class Stander extends Node3D:
	var radius := 1.0

	func stands_at() -> Vector3:
		return position

	func is_dead() -> bool:
		return false


class Ground:
	var tops: Array = []

	func perch_near(point: Vector3, salt := 0) -> Vector3:
		return PerchPoints.pick(tops, point, func(_x: float, _z: float) -> float: return 0.0, [], salt)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_beyond_the_door()
	_on_a_perch()
	await _yard.boot(self)
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		await _round_a_ball(hz)
	await _out_of_one_camp()
	await _where_the_warning_stood()
	Engine.physics_ticks_per_second = hz_before
	_yard.game.free()
	quit(_t.verdict())


func _beyond_the_door() -> void:
	var crew := []
	var least := INF
	for i in 8:
		var unit := Stander.new()
		unit.radius = 2.4 if i % 4 == 0 else 1.0
		unit.position = ArrivalPlaces.beyond(unit, Vector3.ZERO, Vector3.FORWARD, [] if T.plant_active("--plant-shared-place") else crew)
		for other in crew:
			least = minf(least, unit.position.distance_to(other.position) - unit.radius - other.radius)
		crew.append(unit)
	_t.check("a crew of eight finds eight places beyond one door", least >= -0.001, "%.2f m between the closest two bodies" % least)
	_t.check("the first of them walks straight out", crew[0].position.is_equal_approx(Vector3.FORWARD * ArrivalPlaces.FIRST_M))
	for unit in crew:
		unit.free()


func _on_a_perch() -> void:
	var ground := Ground.new()
	ground.tops = [Vector3(16.0, 8.0, 0.0), Vector3(-16.0, 8.0, 0.0), Vector3(0.0, 8.0, 18.0)]
	var taken := []
	var apart := true
	for i in ground.tops.size():
		var top := ArrivalPlaces.perch(ground, Vector3.ZERO, 3, [] if T.plant_active("--plant-shared-perch") else taken)
		apart = apart and top.is_finite() and not top in taken
		taken.append(top)
	_t.check("a second dispatcher takes another perch", apart, str(taken))
	var masts := []
	for i in 9:
		var foot := ArrivalPlaces.mast(Vector2(5.0, 5.0), [] if T.plant_active("--plant-shared-perch") else masts)
		masts.append(Vector3(foot.x, 0.0, foot.y))
	_t.eq("nine masts for one spot stand in nine places", _closer_than_at(masts, ArrivalPlaces.PERCH_APART_M), 0)
	_t.eq("with every perch held there is none", ArrivalPlaces.perch(ground, Vector3.ZERO, 3, ground.tops), Vector3.INF)


# Four chasers begin on one spot beside a ball that stands, with no Warden awake.
func _round_a_ball(hz: int) -> void:
	_yard.held = true
	await _yard.begin(hz, false, ["chaser", "chaser", "chaser", "chaser"])
	for enemy in _yard.pack:
		_yard.put_off(enemy, HEAP_AT_M)
		enemy.global_position = _yard.pack[0].global_position
	var pairs := 0
	var close := 0
	for i in (SETTLE_S + WATCH_S) * hz:
		await _yard.tick()
		if i < SETTLE_S * hz:
			continue
		var walking := _yard.pack.filter(func(e) -> bool: return is_instance_valid(e) and not e.is_dead() and _yard.free_to_go(e))
		pairs += walking.size() * (walking.size() - 1) / 2
		close += _closer_than(walking, CLOSE_M)
	_t.check("%d Hz: chasers that circle a ball do not run as one" % hz, pairs > 0 and close <= pairs * 0.02,
		"%d of %d pairs closer than %.1f m" % [close, pairs, CLOSE_M])
	# On one spot again, this time near enough to strike at once. A new pack: moving one that touches the ball
	# would look like a solid at 400 m/s, and the game stops for that.
	await _yard.begin(hz, false, ["chaser", "chaser", "chaser", "chaser"])
	var begun := [0, 0]
	for enemy in _yard.pack:
		enemy.attack_phase.connect(func(facts: Dictionary):
			if facts.phase == enemy.PHASE_WINDUP:
				begun[0] += 1
				begun[1] += int(_yard.pack.any(func(other) -> bool: return other != enemy and _closer_than([enemy, other], CLOSE_M) > 0)))
	for enemy in _yard.pack:
		_yard.put_off(enemy, STRIKE_AT_M)
		enemy.global_position = _yard.pack[0].global_position
	for i in STRIKE_S * hz:
		await _yard.tick()
	_t.check("%d Hz: no chaser begins a warning inside another" % hz, begun[0] >= 2 and begun[1] == 0, "%d of %d warnings" % [begun[1], begun[0]])


# Two waves of one camp and two dispatchers for one spot, sent the way the game sends them.
func _out_of_one_camp() -> void:
	await _yard.begin(90, false, [])
	var world = _yard.game.world
	var ball: Vector3 = _yard.game.player.ball_position()
	var middle: Vector3 = _yard.game.ctx.terrain.spawn_point(1)
	var way := Vector2(middle.x - ball.x, middle.z - ball.z).normalized()
	var door := Vector2(ball.x, ball.z) + way * DOOR_AT_M
	world.process_mode = Node.PROCESS_MODE_INHERIT
	# Only a camp that still stands sends anybody.
	var camp: String = world.director.homes.filter(func(home) -> bool: return world.director.home_live(home.id))[0].id
	for wave in 2:
		for i in 3:
			world.director.arrivals.append({"kind": Director.KIND_NAMES.find("lobber"), "at": door, "exit": door, "forward": -way, "home": camp,
				"left": 0.05 + 0.22 * i, "pack": 900 + wave, "role": "", "vignette": ""})
		# At the camp's own door, where the game sends it too: with no perch near, its mast stands in their way.
		world.director.arrivals.append({"kind": Director.KIND_NAMES.find("dispatcher"), "at": door, "left": 0.05, "pack": 910 + wave, "role": "", "vignette": ""})
		for i in 3 * 90:
			await _yard.tick()
	var here := get_nodes_in_group("enemy").filter(func(e) -> bool: return int(e.get_meta("pack_seq", -1)) >= 900)
	for kind in {"lobber": 6, "dispatcher": 2}:
		var some := here.filter(func(e) -> bool: return e.kind == kind)
		_t.eq("every %s of both waves came" % kind, some.size(), {"lobber": 6, "dispatcher": 2}[kind])
		_t.eq("no two of them stand in one place: %s" % kind, _closer_than(some, 1.5), 0)


# Two dispatchers for one spot with two perches near. The first dies while the second is on its way: the better
# perch is free again, but the second comes where it was announced.
func _where_the_warning_stood() -> void:
	await _yard.begin(90, false, [])
	var world = _yard.game.world
	var terrain = _yard.game.ctx.terrain
	var ball: Vector3 = _yard.game.player.ball_position()
	var at := Vector2.INF
	# Outwards from the ball in a spiral.
	for step in 1200:
		var spot := Vector2(ball.x, ball.z) + Vector2.from_angle(2.4 * step) * (45.0 + 12.0 * sqrt(step))
		var one := ArrivalPlaces.perch(terrain, Vector3(spot.x, 0.0, spot.y), 1, [])
		if one.is_finite() and ArrivalPlaces.perch(terrain, Vector3(spot.x, 0.0, spot.y), 1, [one]).is_finite():
			at = spot
			break
	_t.check("a spot with two perches near", at.is_finite(), str(at))
	if not at.is_finite():
		return
	world.process_mode = Node.PROCESS_MODE_INHERIT
	var first := await _send_dispatcher(at, 920)
	var second := await _send_dispatcher(at, 921, first.unit)
	_t.check("the second is announced on another perch", first.told.distance_to(second.told) > ArrivalPlaces.PERCH_APART_M, "%s and %s" % [first.told, second.told])
	_t.check("a dispatcher comes where its warning stood", second.unit != null and second.unit.perch_top.is_equal_approx(second.told),
		"told %s, came %s" % [second.told, second.unit.perch_top if second.unit != null else null])


# Where it was announced and the machine that came. `falls` dies in between.
func _send_dispatcher(at: Vector2, pack: int, falls: Node3D = null) -> Dictionary:
	var arrival := {"kind": Director.KIND_NAMES.find("dispatcher"), "at": at, "left": 0.5, "pack": pack, "role": "", "vignette": ""}
	_yard.game.world.director.arrivals.append(arrival)
	for i in 5:
		await _yard.tick()
	if falls != null:
		falls.free()
	for i in 90:
		await _yard.tick()
	var came := get_nodes_in_group("enemy").filter(func(e) -> bool: return int(e.get_meta("pack_seq", -1)) == pack)
	return {"told": arrival.get("perch", Vector3.INF), "unit": came[0] if came.size() == 1 else null}


func _closer_than(some: Array, metres: float) -> int:
	return _closer_than_at(some.map(func(unit) -> Vector3: return unit.global_position), metres)


func _closer_than_at(places: Array, metres: float) -> int:
	var count := 0
	for a in places.size():
		for b in range(a + 1, places.size()):
			var gap: Vector3 = places[a] - places[b]
			count += int(Vector2(gap.x, gap.z).length() < metres)
	return count
