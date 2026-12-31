extends SceneTree
# In the third phase only a ram takes something off him, and the fight does not fall asleep between his runs.
# PLANT --plant-crash-pays -> [90 Hz whoever stands or circles and never rams takes nothing off him]
# PLANT --plant-idle -> [90 Hz between two runs nothing is asked of the player for 4 s at most]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const RIDE_S := 40
const RADIUS := 47.0

var _t := T.new("brindle_never_rams_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	for hz in [60, 90, 120]:
		_never_rams(hz)
	_game.free()
	quit(_t.verdict())


func _planted(hz: int, flag: String) -> bool:
	return hz == Engine.physics_ticks_per_second and T.plant_active(flag)


func _lane():
	for h in _boss.hazards:
		if is_instance_valid(h) and h.attack_id == "charge" and not h.is_done():
			return h
	return null


# Who stands still, who circles, and who dodges every run but never rams him: his bar stays whole. And the fight does
# not fall asleep meanwhile: his next mark comes soon after the last thing there was to do.
func _never_rams(hz: int) -> void:
	var lost := []
	var opened := 0
	var longest := 0.0
	for way in [[0.0, false], [14.0, false], [14.0, true]]:
		Harness.enter(_game, Vector3.RIGHT * 18.0)
		_boss = _game.boss
		_boss.set_physics_process(false)
		_boss.jump_to_phase(3)
		var opened_before: int = _boss.stuns
		var quiet := 0.0
		var most := 0.0
		var angle := 0.7
		var turn := 1.0
		var dodged: Object = null
		for i in RIDE_S * hz:
			var lane = _lane()
			if way[1] and lane != null and not lane.aiming() and lane != dodged:
				dodged = lane
				turn = -turn
			angle += turn * way[0] / RADIUS / hz
			_game.player.intent.move = Vector2.RIGHT * turn if way[0] > 0.0 else Vector2.ZERO
			Harness.put_ball(_game, _boss.arena.point_at(angle, RADIUS, Tuning.RADIUS))
			_game.player.state.velocity = _boss.arena.tangent(angle) * way[0] * turn
			_game.run.advance(1.0 / hz)
			_game.run.heal(1000.0)
			_boss.advance(1.0 / hz)
			# From the first run on. Something is asked while a mark lies, while he runs and while he is open.
			var busy: bool = not _boss.active_hazards().is_empty() or _boss.stunned() or _boss.charge_coming()
			quiet = 0.0 if busy else quiet + 1.0 / hz
			most = maxf(most, quiet)
		if _planted(hz, "--plant-crash-pays"):
			_boss.works.score(3, _boss.works.mouth())
		opened += _boss.stuns - opened_before
		longest = maxf(longest, most + (4.0 if _planted(hz, "--plant-idle") else 0.0))
		if _boss.phase != 3 or _boss.works.hits > 0:
			lost.append([way, _boss.works.hits])
	_t.check("%d Hz whoever stands or circles and never rams takes nothing off him" % hz, lost.is_empty() and opened >= 2, "%s, open %d times" % [lost, opened])
	_t.check("%d Hz between two runs nothing is asked of the player for 4 s at most" % hz, longest <= 4.0, "%.2f s" % longest)
