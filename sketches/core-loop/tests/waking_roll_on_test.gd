extends SceneTree

# smoke: timeout=300s fixed-fps=15 (every wait is counted in physics frames)

# PLANT --plant-old-rim -> [the way of the ball is foretold at 90 Hz]

# The last scene foretells where a ball left alone rolls, and places things by it. Twelve balls roll on the
# real floor, from the last bolt and along the bank, at three clock rates, and are held against it.
# Evidence limit: nobody at the controls. A player who steers goes elsewhere.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const Stage := preload("res://src/boss/waking_stage.gd")
const T := preload("res://tests/support/t.gd")

const SECONDS := 7.0
# How far off the place may be, in metres, in the middle of all moments of one ball.
const OFF := 6.0

var t: T
var game


func _initialize() -> void:
	t = T.new("waking_roll_on_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	for hz: int in [90, 60, 120]:
		Engine.physics_ticks_per_second = hz
		var off: Array[float] = []
		for side in 6:
			off.append(await _path(side, 26.0 if side % 2 == 0 else 14.0, false, hz))
			off.append(await _path(side, 24.0 if side % 2 == 1 else 12.0, true, hz))
		print("roll_on at %d Hz, metres off: %s" % [hz, " ".join(off.map(func(x): return "%.1f" % x))])
		t.check("the way of the ball is foretold at %d Hz" % hz, off.filter(func(x): return x <= OFF).size() >= 11, str(off))
	Engine.physics_ticks_per_second = 90
	game.free()
	quit(t.verdict())


func _path(side: int, speed: float, along_bank: bool, hz: int) -> float:
	Harness.boot(game)
	Harness.enter_world(game, 2)
	var boss = Harness.module(game, 2)
	boss.jump_to_phase(4)
	for i in 30:
		await physics_frame
	var f: Floors = boss.floors
	var from := f.ramp_at(Floors.RAMP_ARC) + Vector3.UP
	var way := (from * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, TAU * side / 6.0)
	if along_bank:
		from = way * 31.0
		from.y = boss.ground_height_at(boss.arena_center() + from) - boss.arena_center().y + 1.0
		way = way.cross(Vector3.UP)
	game.player.reset_to(boss.arena_center() + from, way * speed)
	game.ctx.camera.snap(way)
	boss.seat_bolt()
	var real := PackedVector2Array()
	for i in ceili(SECONDS * hz) + 2:
		await physics_frame
		if i % roundi(Stage.STEP * hz) == 0:
			var at: Vector3 = game.player.shown_position() - boss.arena_center()
			real.append(Vector2(at.x, at.z))
	print("PATH %d %s %.3f %.3f %.3f %.3f %s" % [hz, "bank" if along_bank else "bolt", from.x, from.z, way.x * speed, way.z * speed,
		" ".join(Array(real).map(func(at): return "%.2f,%.2f" % [at.x, at.y]))])
	if T.plant_active("--plant-old-rim"):
		way *= 0.2
	var told := Stage.roll_on(from, way * speed, SECONDS)
	var off: Array[float] = []
	# The scene picks its places 0.9 seconds after the hit.
	for i in range(2, mini(real.size(), told.size())):
		off.append(real[i].distance_to(told[i]))
	off.sort()
	return off[off.size() / 2]
