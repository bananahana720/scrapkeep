# smoke: timeout=300s
extends SceneTree

# The Islands' Warden is hit when the ball touches the hand that is drawn, and not before. Down in the bowl he holds his
# open palm out against the ball. A ball aimed up to 4 m beside his middle meets it; one that passes 2 m clear of the
# hand, one that turns away and one that drives off does not. The ball's own path is the same with him and without.
# The last blow empties the bar at once and carries him off along the ball's line.
# PLANT --plant-air -> [the blow falls when the ball touches the drawn hand] [a ball that passes clear of the hand is no ram]
# PLANT --plant-fetch -> [a ball that passes clear of the hand is no ram]
# PLANT --plant-any-way -> [a ball that drives away from him is no ram]
# PLANT --plant-high -> [a ball aimed at him meets him]
# PLANT --plant-push -> [the ball's path is the same without him]
const T := preload("res://tests/support/t.gd")
const Picture := preload("res://tests/support/picture_body.gd")
const Warden := preload("res://src/combat/warden.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Body := preload("res://assets/models/warden_mind.glb")

const GROUND := 46.0
const SPEEDS := [14.0, 20.0, 28.0]
const AIMED := [-4.0, -3.1, -2.2, -1.3, -0.4, 0.4, 1.3, 2.2, 3.1, 4.0]
const CLEAR := [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5]
# So long before it would reach him the ball is put on its line.
const LEAD_S := 1.0
# Half a metre into the picture at most, and never more than this much air before it.
const AIR := 0.5

class Bowl:
	func height(_x: float, _z: float) -> float:
		return GROUND

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		out.resize(points.size())
		out.fill(GROUND)
		return out

class Fleet:
	var ctx = null
	var heard := Events.new()

	func events() -> Events:
		return heard

	func discover(_id: String, _at: Vector3) -> void:
		pass

var t := T.new("island_ram_test")
var _world: Node3D
var _player: Player
var _hand: Warden
var _driver
var _drawn: Picture
var _struck: Array[int] = []
var _hz := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	physics_interpolation = false
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_hz = hz
		await _yardstick(AIMED if hz == rate else [-4.0, 0.0, 4.0], CLEAR if hz == rate else [-6.7, 6.7])
		await _turns_away()
		await _same_path()
		await _last_blow()
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _build(with_him: bool) -> void:
	_world = Node3D.new()
	root.add_child(_world)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900, 2, 900)
	shape.shape = box
	deck.add_child(shape)
	_world.add_child(deck)
	deck.position = Vector3(0, GROUND - 1.0, 520)
	_player = Player.new()
	var events := Events.new()
	_world.add_child(events)
	_world.add_child(_player)
	_player.source = Intent.Scripted.new()
	_player.setup(Tuning.new(), events, Vector3(0, GROUND + 1.0, 420))
	_hand = null
	if not with_him:
		return
	_hand = Warden.new()
	_world.add_child(_hand)
	_hand.setup(_player, Bowl.new(), _world, Callable(), 1.0, {"stage": 5, "family": "mind",
			"park_landmark": true, "harpoon_anchor": true, "mounting": "under_island", "anchor": [0, 66, 520]})
	var picture := Body.instantiate() as Node3D
	picture.position.y = -Warden.HALF_HEIGHT
	_hand.add_child(picture)
	_hand.wear_solid(picture.find_child("Skeleton3D", true, false) as Skeleton3D)
	_drawn = Picture.new(picture, _world)
	_hand.fleet = Fleet.new()
	_world.add_child(_hand.fleet.heard)
	_struck.clear()
	_hand.fleet.heard.enemy_struck.connect(func(_enemy: Node3D, _kind: String, _force: float) -> void: _struck.append(Engine.get_physics_frames()))
	_driver = _hand.mount_driver
	if T.plant_active("--plant-air"):
		_driver.skin = Islands.EYE
	if T.plant_active("--plant-fetch"):
		_driver.keeps_m = 40.0
	if T.plant_active("--plant-any-way"):
		_driver.ram_mps = -INF
	if T.plant_active("--plant-high"):
		_driver.palm_height = 9.0


# He comes down for a ball that rolls this way, and waits. Then the ball starts again on a line so far beside his middle.
func _start(rope: int, speed: float, beside: float) -> Dictionary:
	var way := Vector3.BACK.rotated(Vector3.UP, 0.7 * rope)
	_player.reset_to(Vector3(0, GROUND + 1.0, 520) - way * 88.0, way * 28.0)
	_driver.gone[rope] = true
	for i in _hz * 5:
		await physics_frame
		if _driver.stands_ready():
			break
	var wait: Dictionary = _driver.meets()
	way = wait.way
	var at: Vector3 = wait.at - way * speed * LEAD_S + way.cross(Vector3.UP) * beside
	at.y = GROUND + 1.0
	_player.reset_to(at, way * speed)
	return wait


# How far the ball is from what is drawn, in steps of a quarter of a metre. Beyond 3 m it is 3 m.
func _air() -> float:
	_drawn.follow()
	for step in 13:
		if _drawn.near(_player.shown_position(), Tuning.RADIUS + 0.25 * step):
			return 0.25 * step
	return 3.0


func _rolls_past(seconds: float) -> Dictionary:
	var before: int = _driver.hits
	var least := INF
	for i in int(seconds * _hz):
		await physics_frame
		least = minf(least, _hand.nearest_point(_player.shown_position()).distance_to(_player.shown_position()) - Tuning.RADIUS)
		if _driver.hits > before:
			return {"hit": true, "air": _air(), "least": least}
	return {"hit": false, "air": INF, "least": least}


func _yardstick(aimed: Array, clear: Array) -> void:
	for speed: float in SPEEDS:
		var met := 0
		var worst := 0.0
		var missed: Array[float] = []
		for beside: float in aimed:
			_build(true)
			await _start(0, speed, beside)
			var end := await _rolls_past(LEAD_S * 2.2)
			if end.hit:
				met += 1
				worst = maxf(worst, end.air)
			else:
				missed.append(beside)
			_world.free()
		t.check("%d Hz, %.0f m/s: a ball aimed at him meets him" % [_hz, speed], met >= aimed.size() * 0.9, "%d of %d, missed at %s" % [met, aimed.size(), missed])
		t.check("%d Hz, %.0f m/s: the blow falls when the ball touches the drawn hand" % [_hz, speed], met > 0 and worst <= AIR, "%.2f m of air at most" % worst)
		var wrong: Array[float] = []
		var nearest := INF
		for beside: float in clear:
			_build(true)
			await _start(0, speed, beside)
			var end := await _rolls_past(LEAD_S * 1.6)
			nearest = minf(nearest, end.least)
			if end.hit:
				wrong.append(beside)
			_world.free()
		t.check("%d Hz, %.0f m/s: a ball that passes clear of the hand is no ram" % [_hz, speed], wrong.is_empty(), "counted at %s, nearest %.1f m" % [wrong, nearest])


func _turns_away() -> void:
	_build(true)
	var wait := await _start(0, 28.0, 0.0)
	# 14 m before him it turns off to the side.
	for i in int(0.5 * _hz):
		await physics_frame
	var side: Vector3 = wait.way.cross(Vector3.UP)
	_player.reset_to(_player.shown_position(), (side * 0.9 + wait.way * 0.436) * 28.0)
	var end := await _rolls_past(0.9)
	t.check("%d Hz: a ball that turns away before him is no ram" % _hz, not end.hit, "%.1f m of air at least" % end.least)
	_world.free()
	_build(true)
	wait = await _start(0, 28.0, 0.0)
	# It lies against the back of his hand and drives off.
	var behind: Vector3 = _hand.global_position + wait.way * 12.0
	behind.y = GROUND + 1.0
	behind = _hand.nearest_point(behind) + wait.way * Tuning.RADIUS
	behind.y = GROUND + 1.0
	_player.reset_to(behind, wait.way * 28.0)
	end = await _rolls_past(0.4)
	t.check("%d Hz: a ball that drives away from him is no ram" % _hz, not end.hit and end.least < 0.6, "%.2f m of air at least" % end.least)
	_world.free()


func _path(with_him: bool, from: Vector3, v: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	_player.reset_to(from, v)
	for i in int(2.2 * _hz):
		await physics_frame
		if with_him and T.plant_active("--plant-push") and _driver.hits == 1 and i % 7 == 0:
			_player.crowd_control("knock", Vector3.UP * 0.5 * _hz)
		out.append(_player.body().global_position)
		out.append(_player.state.velocity)
	return out


func _same_path() -> void:
	_build(true)
	await _start(0, 28.0, 1.0)
	var from := _player.shown_position()
	var v := _player.state.velocity
	var with_him := await _path(true, from, v)
	var hits: int = _driver.hits
	t.eq("%d Hz: one ram, one blow, told once" % _hz, [hits, _struck.size()], [1, 1])
	_world.free()
	_build(false)
	for i in 12:
		await physics_frame
	var alone := await _path(false, from, v)
	t.check("%d Hz: the ball's path is the same without him" % _hz, with_him == alone,
			"%.4f m apart at the end" % with_him[-2].distance_to(alone[-2]))
	_world.free()


func _last_blow() -> void:
	_build(true)
	var bars: Array[int] = []
	for rope in 3:
		await _start(rope, 24.0, 0.0)
		var end := await _rolls_past(LEAD_S * 2.2)
		if not t.check("%d Hz: ram %d counts" % [_hz, rope + 1], end.hit):
			_world.free()
			return
		bars.append(_hand.chunks_left())
		if rope < 2:
			for i in int(2.2 * _hz):
				await physics_frame
	t.eq("%d Hz: each blow takes its part of the bar at once, the last one too" % _hz, bars, [2, 1, 0])
	var way := _player.state.velocity.normalized()
	var aside := 0.0
	var low := INF
	var alive := 0
	for i in int(3.0 * _hz):
		await physics_frame
		if not is_instance_valid(_hand) or _hand.is_dead():
			break
		alive += 1
		if i > 0.2 * _hz and i < 1.5 * _hz:
			var to := _hand.global_position - _player.shown_position()
			aside = maxf(aside, rad_to_deg(to.slide(Vector3.UP).angle_to(way)))
			low = minf(low, to.y)
	t.check("%d Hz: he flies off along the ball's line, in sight for 1.5 s" % _hz, aside < 6.0 and low > -1.0, "%.1f degrees aside, %.1f m up at least" % [aside, low])
	t.near("%d Hz: the fight ends when he has fallen" % _hz, float(alive) / _hz, Islands.FALL, 0.1)
	_world.free()
