extends SceneTree

# smoke: timeout=600s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-no-foot -> [no ball is held at the foot of the climb]

# No ball is held for good at the foot of the climb on the last floor of the Waking. It is rolled at the low part
# from inside, from outside and lengthwise under the planks, and dropped and slammed onto them. It keeps its way for
# three seconds with forward held. Then it steers for the foot, by nothing but its look and forward, and must get away
# from where it was within five seconds.
# Printed besides: how much speed a glancing hit on the wall of the foot leaves.
# Evidence limit: a player of one idea. It says nothing about the picture.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const Intent := preload("res://src/movement/intent.gd")
const Sieve := preload("res://src/presentation/arena_waking_sieve.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [5.0, 15.0, 30.0]
const KEEPS_WAY := 3.0
const FREE_IN := 5.0
const AWAY := 4.0

var t: T
var game
var boss
var ball
var f: Floors
var hands := Intent.Scripted.new()
var held: Array[String] = []


func _suite_name() -> String:
	return "waking_foot_test"


func _initialize() -> void:
	t = T.new(_suite_name())
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	ball.source = hands
	boss.jump_to_phase(4)
	f = boss.floors
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
	if T.plant_active("--plant-no-foot"):
		_no_foot()
	await _judge()
	Engine.physics_ticks_per_second = 90
	game.free()
	quit(t.verdict())


func _judge() -> void:
	for hz: int in [90] if T.plant_active("--plant-no-foot") else [90, 60, 120]:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			for angle: float in [0.5, 1.0, 1.45]:
				await _try("inside", _at(angle, 9.0), _out(angle), speed, hz)
				await _try("outside", _at(angle, 30.0), -_out(angle), speed, hz)
			for off: float in [-4.5, 0.6, 4.5]:
				var from := _at(2.8, Floors.ENTRY + off)
				await _try("lengthwise", from, (_at(1.9, Floors.ENTRY + off) - from).normalized(), speed, hz)
		for fall: float in [21.0, 45.0, 80.0]:
			for angle: float in [0.6, 1.04, 1.5]:
				for off: float in [-5.26, 0.0, 6.0]:
					await _try("dropped", _at(angle, Floors.ENTRY + off) + Vector3.UP * 7.0, Vector3.DOWN, fall, hz)
	t.check("no ball is held at the foot of the climb", held.is_empty(), "%d held: %s" % [held.size(), "; ".join(held.slice(0, 12))])
	Engine.physics_ticks_per_second = 90
	for degrees: float in [15.0, 30.0]:
		for side: float in [-1.0, 1.0]:
			var kept := await _glance(degrees, side)
			print("foot: a hit of %.0f degrees on the %s wall leaves %.0f %% of the speed" % [degrees, "inner" if side < 0.0 else "outer", kept * 100.0])
			t.check("the wall of the foot turns a ball along itself, %.0f degrees, side %.0f" % [degrees, side], kept > 0.6, "%.2f" % kept)


func _out(angle: float) -> Vector3:
	return f.ramp_line.rotated(Vector3.UP, angle)


func _at(angle: float, far: float) -> Vector3:
	return _out(angle) * far + Vector3.UP * 1.02


func _rel() -> Vector3:
	return ball.shown_position() - boss.arena_center()


func _look(way: Vector3) -> void:
	game.ctx.camera.yaw = atan2(-way.x, -way.z)


func _calm() -> void:
	f.next_attack = INF
	f.stray = -INF
	f.climb_slabs = Floors.CLIMB_SLABS.size()
	f.riding = false
	f.built_angle = 0.0
	f.ride_angle = 0.0


# Rolls to the lane before the foot, and from there up the planks. True once it rides.
func _climbs(seconds: float) -> bool:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		if f.riding:
			return true
		var here := _rel()
		var far := Vector2(here.x, here.z).length()
		var before := wrapf(f.ramp_angle(here), -PI, PI)
		var lined_up := before > -0.8 and before < 0.1 and absf(far - Floors.ENTRY) < 5.0
		_look((_at(0.3 if lined_up else -0.25, Floors.ENTRY) - here) * Vector3(1, 0, 1))
		hands.hold = {"move": Vector2(0, 1)}
		await physics_frame
	return f.riding


# Steers for the foot of the climb. True once the ball rides, or is `away` metres from where it was.
func _gets_away(away: float, seconds: float) -> bool:
	var was := _rel()
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		var here := _rel()
		if f.riding or (here - was).length() > away:
			return true
		var to := (_at(-0.22, Floors.ENTRY) - here) * Vector3(1, 0, 1)
		if to.length() < 3.0:
			return true
		_look(to)
		hands.hold = {"move": Vector2(0, 1)}
		await physics_frame
	return false


func _try(kind: String, from: Vector3, way: Vector3, speed: float, hz: int) -> void:
	_calm()
	ball.reset_to(boss.arena_center() + from, way * speed)
	var flat := way * Vector3(1, 0, 1)
	var fastest := 0.0
	if flat.length() > 0.1:
		_look(flat)
		hands.hold = {"move": Vector2(0, 1)}
	else:
		hands.hold = {}
	var was := from
	for i in ceili(KEEPS_WAY * hz):
		await physics_frame
		# One that has rolled on far from the foot has shown what it can.
		if i % hz == hz - 1:
			fastest = (_rel() - was).length()
			was = _rel()
			if fastest > 6.0 and f.ramp_angle(was) > 2.4:
				break
	_calm()
	var stood := _rel()
	if not await _gets_away(AWAY, FREE_IN):
		var here := _rel()
		held.append("%s %d Hz %.0f m/s from r %.1f, %.2f rad: r %.2f, %.3f rad, %.2f m up" % [kind, hz, speed, (from * Vector3(1, 0, 1)).length(),
			f.ramp_angle(from), (here * Vector3(1, 0, 1)).length(), f.ramp_angle(here), here.y])
		print("held: ", held.back(), ", stood at ", stood)
	hands.hold = {}


# The share of its speed a ball has half a second after it met the wall of the foot at this slant.
func _glance(degrees: float, side: float) -> float:
	_calm()
	var angle := 0.95
	var along := _out(angle).rotated(Vector3.UP, PI * 0.5)
	var into := _out(angle) * -side
	var way := (along * cos(deg_to_rad(degrees)) + into * sin(deg_to_rad(degrees))).normalized()
	var meets := _at(angle, Floors.ENTRY + side * (Floors.RAMP_WIDTH * 0.5 + 1.0))
	hands.hold = {}
	ball.reset_to(boss.arena_center() + meets - way * 3.0, way * 15.0)
	for i in roundi(0.7 * Engine.physics_ticks_per_second):
		await physics_frame
	return ball.planar_velocity().length() / 15.0


# The climb with its low end left open: a ball that rolls under the planks is pinned there.
func _no_foot() -> void:
	var shape: ConcavePolygonShape3D = root.find_children("ClimbFaces", "CollisionShape3D", true, false)[0].shape
	var faces := shape.get_faces()
	faces.resize(faces.size() - Sieve.foot_faces().size())
	shape.set_faces(faces)
