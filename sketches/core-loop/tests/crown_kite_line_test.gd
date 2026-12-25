# smoke: solo fixed-fps=90 timeout=600s
# PLANT --plant-forgotten -> [after Continue: the kite winch still lies broken]
# PLANT --plant-still-flies -> [the kites are off the line over the bowl]
extends SceneTree

# The Crown's kite winch, in the real game. While it turns, storm kites come to the bowl and three hang on the line
# over the way in. Once it is broken no kite comes there, the rest of the crew still does, and the line hangs empty.
# Continue finds all of that as it was left. A new visit to the park finds the winch whole again.
# The line has no body, and its poles give way to the ball.

const Continued := preload("res://tests/support/continued_run.gd")
const KiteLine := preload("res://src/world/crown_kite_line.gd")
const T := preload("res://tests/support/t.gd")

const CROWN := 6
const WINCH := "camp_" + KiteLine.HOME
const BOWL := Vector2(0, 425)
const WATCH_S := 40.0
const PACE := 30.0

var _t := T.new("crown_kite_line_test")
var _c
var _game
var _came := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_c = Continued.new(self, "crown_kite_line_test")
	await _c.start(CROWN)
	_game = _c.game
	_t.check("the winch turns and three kites hang on the line", _line().flying == KiteLine.KITES and _winch() == "intact", _winch())
	_t.check("the line has no body", _line().find_children("*", "CollisionObject3D", true, false).is_empty())
	await _watch()
	_t.check("kites come to the bowl while it turns", _came.get("kite_drone", 0) > 0, str(_came))
	_game.world.flatten_home(KiteLine.HOME, false)
	await _c.ticks(3)
	_t.check("the winch breaks", _winch() == "shattered", _winch())
	if T.plant_active("--plant-still-flies"):
		_line().flying = KiteLine.KITES
	_t.check("the kites are off the line over the bowl", _line().flying == 0)
	await _nobody_flies("once it is broken")
	if T.plant_active("--plant-forgotten"):
		_game.ctx.given.begin()
	_game.flow.keep_now()
	_t.check("the run continues", await _c.again())
	_game = _c.game
	await _c.built()
	_t.check("after Continue: the kite winch still lies broken", _winch() != "intact", _winch())
	_t.check("after Continue: the line is still empty", _line().flying == 0)
	await _nobody_flies("after Continue")
	for side in [-1, 1]:
		await _through_the_pole(side)
	_t.check("a line without its poles is gone", not _line().stands)
	_game.flow.enter_stage(CROWN, Vector3.ZERO, false)
	await _c.built()
	_t.check("a new visit finds the winch whole and the kites up", _winch() == "intact" and _line().flying == KiteLine.KITES and _line().stands, _winch())
	_c.close()
	quit(_t.verdict())


func _line():
	return _game.world.crown_works.kite_line


func _winch() -> String:
	return _game.ctx.destructibles.state_of(WINCH)


func _nobody_flies(when: String) -> void:
	await _watch()
	_t.check("no kite comes to the bowl, " + when, not _came.has("kite_drone"), str(_came))
	var crew := 0
	for kind in _came:
		crew += _came[kind]
	_t.check("there is still somebody to fight, " + when, crew >= 8 and _came.size() >= 2, str(_came))


# Who comes while the ball circles in the bowl.
func _watch() -> void:
	_game.run.set_max_hp(1.0e6)
	_game.player.reset_to(_game.ctx.terrain.drop_point(BOWL.x, BOWL.y, 1.05))
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _game.flow.warden:
			enemy.queue_free()
	await _c.ticks(2)
	_came.clear()
	_game.events.enemy_spawned.connect(_count)
	for i in int(WATCH_S * Engine.physics_ticks_per_second):
		_game.run.hp = _game.run.max_hp
		# A player clears the bowl, so that the next ones find room.
		if i % 450 == 449:
			for enemy in get_nodes_in_group("enemy"):
				if enemy != _game.flow.warden:
					enemy.queue_free()
		await physics_frame
	_game.events.enemy_spawned.disconnect(_count)


func _count(enemy: Node3D, kind: String) -> void:
	if enemy == _game.flow.warden:
		return
	_came[kind] = _came.get(kind, 0) + 1


func _through_the_pole(side: int) -> void:
	_game.ctx.calm = true
	var at: Vector3 = _game.ctx.terrain.drop_point(side * KiteLine.POLE_X, KiteLine.AT_Z - 14.0, 1.05)
	_game.player.reset_to(at, Vector3(0, 0, PACE))
	for i in 70:
		await physics_frame
	var body: RigidBody3D = _game.player.body()
	_t.check("a pole gives way to the ball, side %d" % side, _game.ctx.destructibles.state_of("kite_line_pole_%d" % side) != "intact")
	_t.check("and costs it no more than the meadow does, side %d" % side, body.linear_velocity.z > PACE * 0.9, "%.1f" % body.linear_velocity.z)
