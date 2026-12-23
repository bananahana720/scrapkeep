# smoke: fixed-fps=60
# PLANT --plant-look -> [phase 2 leaves the course alone]
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

# The lens steers: forward is where it looks. So nothing but the player may turn it while the ball
# rolls. The ball rolls away from Brindle with forward held and no hand on the look, and the fight
# changes phase behind it. Its course is compared, tick by tick, with the same roll without the change.

const SPEED := 14.0
const START_R := 8.0
const WATCH := 1.3
const LIMIT_DEG := 1.0

var _t := T.new("phase_keeps_course_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.spawner = _game.combat
	_boss = _game.boss
	var source := Intent.Scripted.new()
	_game.player.source = source
	_game.bot_driven = false
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	source.hold = {"move": Vector2(0.0, 1.0)}
	var free: Dictionary = await _roll(0)
	_t.check("the roll is a real one: it covers ground and Brindle is out of the picture", free.metres > SPEED * WATCH * 0.7 and free.unseen, str(free.metres))
	for phase in [2, 3, 4]:
		var told: Dictionary = await _roll(phase)
		var worst := 0.0
		for i in mini(free.course.size(), told.course.size()):
			worst = maxf(worst, rad_to_deg(absf(free.course[i].angle_to(told.course[i]))))
		_t.check("phase %d leaves the course alone" % phase, told.phase == phase and worst <= LIMIT_DEG and absf(told.turned) < 0.001,
			"phase %d, course off by %.2f degrees, lens turned %.2f degrees" % [told.phase, worst, rad_to_deg(told.turned)])
	quit(_t.verdict())


func _roll(phase: int) -> Dictionary:
	_game.flow.retry_stage()
	_game.run.heal(1000.0)
	await physics_frame
	var ship: Vector3 = _boss.ship.global_position
	var centre: Vector3 = _boss.arena.global_position
	var away: Vector3 = (centre - ship).slide(Vector3.UP).normalized()
	var at: Vector3 = centre - away * START_R
	at.y = _boss.arena.ground(at) + 1.0
	Harness.put_ball(_game, at, away * SPEED)
	_game.camera.snap(away)
	var yaw: float = _game.camera.yaw
	var unseen: bool = not _game.camera.in_view(ship)
	if phase > 0:
		_boss.jump_to_phase(phase)
		if T.plant_active("--plant-look"):
			_game.camera.glance_at(_boss.ship, 0.7)
	var course: Array[Vector2] = []
	for i in ceili(WATCH * Engine.physics_ticks_per_second):
		await physics_frame
		var way: Vector3 = _game.player.planar_velocity()
		course.append(Vector2(way.x, way.z))
	return {"course": course, "phase": _boss.phase, "turned": angle_difference(yaw, _game.camera.yaw), "unseen": unseen,
		"metres": (_game.player.ball_position() - at).slide(Vector3.UP).length()}
