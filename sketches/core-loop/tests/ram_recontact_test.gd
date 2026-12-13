extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var _game
var _marks := []
var _t := T.new("ram_recontact_test")


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	var start_hz := Engine.physics_ticks_per_second
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _advance(0.6)
	_game.player.struck.connect(_mark)
	var base: Vector3 = _game.ctx.terrain.spawn_point(1) + Vector3(20.0, 0.0, 40.0)
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var travel := []
		for heft in [1.0, 3.2, 4.6]:
			travel.append(await _pass(base, heft, hz))
		_t.check("grown shell throws farther at %d Hz" % hz,
			travel[1] >= 1.9 * travel[0] and travel[1] <= 2.6 * travel[0] and travel[2] > travel[1]
			and travel[2] <= 3.0 * travel[0], str(travel))
	Engine.physics_ticks_per_second = start_hz
	_game.free()
	quit(_t.verdict())


func _advance(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _mark(enemy: Node3D, kind: String, _force: float) -> void:
	if kind == "ram":
		_marks.append([Engine.get_physics_frames(), enemy.is_hitstop_frozen()])


func _pass(at: Vector3, heft: float, hz: int) -> float:
	var player = _game.player
	var terrain = _game.ctx.terrain
	var combat = _game.combat
	combat.heft_override = heft
	player.heft_of = func(): return heft
	var victim: Node3D = combat.spawn_enemy("chaser", terrain.drop_point(at.x, at.z, 1.6))
	victim.live = func(): return false
	victim.hp = 1000.0
	victim.max_hp = 1000.0
	await _advance(0.1)
	# Each pass starts with the full one-second hitstop budget.
	_game.presentation.juice.reset_stops()
	var origin := victim.global_position
	var velocity := Vector3.RIGHT * 16.0
	var point: Vector3 = terrain.drop_point(at.x - 7.0, at.z, 1.6) + Vector3.UP * 0.2
	_marks.clear()
	player.reset_to(point, velocity)
	for i in hz:
		player.set_velocity_now(velocity + Vector3.UP * player.state.velocity.y)
		await physics_frame
		if not _marks.is_empty():
			break
	var saw_freeze := false
	for i in roundi(1.2 * hz):
		await physics_frame
		saw_freeze = saw_freeze or victim.is_hitstop_frozen()
	_t.check("one ram through hitstop at %d Hz, heft %.1f" % [hz, heft],
		saw_freeze and _marks.size() == 1 and not _marks[0][1], "strikes %s" % str(_marks))
	var delta := victim.global_position - origin
	victim.queue_free()
	await physics_frame
	return Vector2(delta.x, delta.z).length()
