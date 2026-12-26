# smoke: solo timeout=900s fixed-fps=120
extends SceneTree

# A ball that lands behind a pipe in the Lamp Warden's bowl is shown the way round it. For every lit mouth and each of the
# other two pipes a ball is set down on the far side of that pipe, slowed down and beside its rock, and steered at the
# mark with the stick alone. It is out from behind the pipe within OUT_S and in the lit one within IN_S, at 60, 90 and
# 120 steps a second.
# PLANT --plant-straight-through -> [60 Hz: no ball is kept behind a pipe]
# Evidence limit: the landing is placed and the steering is a simple one. How the mark looks is for a drawn run.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const FLAT := Vector3(1, 0, 1)
const RATES := [60, 90, 120]
const OUT_S := 6.0
const IN_S := 20.0
const BESIDE_M := 15.0
const DOWN_M := [2.0, 14.0]

var t := T.new("caisson_way_round_test")
var _game
var _warden
var _fight


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(4, Vector3.ZERO, false)
	_warden = _game.flow.warden
	for i in 900:
		if _warden.mount_driver.caisson != null:
			break
		await physics_frame
	_fight = _warden.mount_driver.caisson
	var rate := Engine.physics_ticks_per_second
	if t.check("the park uses the caisson", _fight != null):
		_fight.leads_round = not T.plant_active("--plant-straight-through")
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			await _behind(hz)
	Engine.physics_ticks_per_second = rate
	StageLocks.active = locks
	_game.free()
	quit(t.verdict())


func _behind(hz: int) -> void:
	var lost := []
	var kept := []
	var tried := 0
	var longest := 0.0
	var slowest := 0.0
	for to in _fight.ways.size():
		for by in _fight.ways.size():
			if by == to:
				continue
			var way = _fight.ways[by]
			var side: float = -signf((_fight.mouth(to) - way.start).dot(way.first.x))
			for down: float in DOWN_M:
				var at: Vector3 = way.start + way.first.x * side * BESIDE_M + way.first.z * down
				var spot := await _anew(at, 1)
				_fight.lit = to
				_fight.pointed = to
				_game.player.reset_to(spot, Vector3.ZERO)
				tried += 1
				var took := -1.0
				var out := -1.0
				for i in roundi(IN_S * hz):
					_game.run.hp = _game.run.max_hp
					_fight.lit = to
					_fight.pointed = to
					_steer()
					await physics_frame
					var here: Vector3 = _game.player.shown_position() - way.start
					if out < 0.0 and (here.dot(way.first.x) * side < 0.0 or here.dot(way.first.z) < -way.mouth_m):
						out = float(i) / hz
					if _fight.riding == to:
						took = float(i) / hz
						break
				slowest = maxf(slowest, out)
				if out < 0.0 or out > OUT_S:
					kept.append("to %d past %d, %d m down: %.1f s" % [to, by, int(down), out])
				if took < 0.0:
					var ball: Vector3 = _game.player.shown_position() - _fight.centre
					lost.append("to %d past %d, %d m down: ends at %.0f,%.0f" % [to, by, int(down), ball.x, ball.z])
				longest = maxf(longest, took)
				_call_home()
	print("ROUND %d Hz: %d balls, %d kept, out after %.1f s at most, %d lost, in after %.1f s at most" % [hz, tried, kept.size(), slowest, lost.size(), longest])
	t.check("%d Hz: no ball is kept behind a pipe" % hz, tried == 12 and kept.is_empty(), "%d of %d, %s" % [kept.size(), tried, kept])
	t.check("%d Hz: every ball that landed behind a pipe finds the lit mouth" % hz, tried == 12 and lost.is_empty(), "%d of %d, %s" % [lost.size(), tried, lost])


func _anew(at: Vector3, left := 1) -> Vector3:
	_warden.close_guard()
	_warden.posture_model().chunks = left
	_warden.hp = _warden.max_hp
	_fight.rig.drain(left)
	_fight.lose(left)
	var spot := _over(at)
	_game.player.source.hold = {}
	var hz := Engine.physics_ticks_per_second
	for i in roundi(1.8 * hz):
		if i % (hz / 4) == 0:
			_game.player.reset_to(spot, Vector3.ZERO)
		_game.run.hp = _game.run.max_hp
		_fight.rig.call_off()
		await physics_frame
	_fight.lose(left)
	_fight.rig.call_off()
	return spot


func _over(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 1.3)


func _steer() -> void:
	var ball: Vector3 = _game.player.shown_position()
	if _fight.lit < 0 and not _fight.wants_knock():
		_game.player.source.hold = {}
		return
	var at: Vector3 = _fight.approach(_fight.lit, ball) + _fight.ways[_fight.lit].first.z * 4.0 if _fight.lit >= 0 else _fight.centre
	_hold((at - ball) * FLAT - _game.player.planar_velocity() * 0.34)


func _hold(wish: Vector3) -> void:
	var yaw: float = _game.camera.yaw
	wish = wish.normalized()
	_game.player.source.hold = {"move": Vector2(wish.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), wish.dot(Vector3(-sin(yaw), 0.0, -cos(yaw))))}


func _call_home() -> void:
	for foe in get_nodes_in_group("enemy"):
		if foe != _warden and not foe.is_dead():
			foe.withdraw()
