# smoke: timeout=400s fixed-fps=90
extends SceneTree

# A chaser of a pack lunges at where the ball will be. Round a ball that circles it that place is
# always out of its reach, so once the ball has rolled 25 m within reach and turned most of the way
# round, it strikes at the ball itself. That blow warns as long and reaches as far as any other, the
# wait starts again after it, and no more of them strike at once. A ball that rolls straight past the
# pack never sets it off, not even one so slow that a chaser keeps beside it. A ball that circles faster than
# its reach can lead is struck at all the same, where the reach ends. --only=60, 90 or 120 runs one step rate.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Roster := preload("res://src/combat/roster.gd")
const T := preload("res://tests/support/t.gd")

# Cruise, and too fast for a blow within reach to be led all the way.
const ROUND := [14.0, 22.0]
# The least blows at the ball itself while it circles at that pace.
const BLOWS := [3, 2]
const RING_M := 9.0
const CIRCLES_S := 15.0
const RUN_UP := 26.0
const SIDES := [-7.0, -2.0, 4.0]
# The slowest pace that still counts as rolling, cruise, and flat out.
const PAST := [8.0, 14.0, 25.0]

var _t := T.new("chaser_circled_test")
var _game
var _yard


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.YARD_TABLE
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	_yard = Yard.hook(_game, "run_down")
	_game.player.source = Intent.Scripted.new()
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		if not _asked(hz):
			continue
		Engine.physics_ticks_per_second = hz
		for pace: float in PAST:
			await _straight_past(hz, pace)
		for i in ROUND.size():
			await _round(hz, ROUND[i], BLOWS[i])
	Engine.physics_ticks_per_second = hz_before
	Roster.ROWS["chaser"].erase("outlasts_fast_ram")
	quit(_t.verdict())


func _asked(hz: int) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			return int(arg.trim_prefix("--only=")) == hz
	return true


func _again(at: Vector2) -> Array:
	_yard.pack.clear()
	_game.flow.retry_stage()
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(99999.0)
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.y, 1.0))
	for i in roundi(1.6 * Engine.physics_ticks_per_second):
		_game.player.set_velocity_now(Vector3(0.0, _game.player.state.velocity.y, 0.0))
		await physics_frame
	# None dies, so that every one of them is there to the end. A fast ram would break one whatever its health.
	Roster.ROWS["chaser"]["outlasts_fast_ram"] = true
	for enemy in _yard.pack:
		enemy.hp = 1.0e6
	return _yard.pack.filter(func(enemy): return enemy.kind == "chaser")


func _straight_past(hz: int, pace: float) -> void:
	var set_off := 0
	var near := INF
	for side: float in SIDES:
		var chasers := await _again(YardMap.MIDDLE + Vector2(side, -RUN_UP))
		for i in roundi(2.0 * RUN_UP / pace * hz):
			_game.player.set_velocity_now(Vector3(0.0, _game.player.state.velocity.y, pace))
			await physics_frame
			for enemy in chasers:
				var off: Vector3 = enemy.global_position - _game.player.ball_position()
				near = minf(near, Vector2(off.x, off.z).length())
				set_off += int(enemy.circled())
	_t.check("%d Hz: a ball that rolls straight past at %.0f m/s sets nobody off" % [hz, pace], set_off == 0 and near < Chaser.LUNGE_RANGE,
		"%d times, nearest %.1f m" % [set_off, near])


func _round(hz: int, pace: float, blows: int) -> void:
	var chasers := await _again(YardMap.MIDDLE + Vector2(RING_M, 0.0))
	var was := {}
	var since := {}
	var turned := {}
	var warned: Array[float] = []
	var lanes: Array[float] = []
	var kept := 0
	var most := 0
	var gaps: Array[float] = []
	var ended := {}
	for i in roundi(CIRCLES_S * hz):
		var at: Vector3 = _game.player.ball_position()
		var out := Vector3(at.x - YardMap.MIDDLE.x, 0.0, at.z - YardMap.MIDDLE.y)
		var way := (out.normalized().cross(Vector3.UP) - out.normalized() * clampf((out.length() - RING_M) * 0.2, -0.7, 0.7)).normalized() * pace
		_game.player.set_velocity_now(Vector3(way.x, _game.player.state.velocity.y, way.z))
		var before := {}
		for enemy in chasers:
			before[enemy] = enemy.circled()
		await physics_frame
		most = maxi(most, chasers.filter(func(enemy): return enemy.telegraph() != null).size())
		for enemy in chasers:
			var state: String = enemy.state_name()
			var last: String = was.get(enemy, "chase")
			if state != last:
				if last == "chase" and state in ["gather", "windup"]:
					turned[enemy] = before[enemy]
					since[enemy] = i
					if before[enemy] and ended.has(enemy):
						gaps.append((i - int(ended[enemy])) / float(hz))
				if state == "lunge" and turned.get(enemy, false):
					warned.append((i - int(since[enemy])) / float(hz))
					lanes.append(enemy.telegraph().length)
				if state == "chase":
					ended[enemy] = i
					kept += int(enemy.circled())
			was[enemy] = state
	var label := "%d Hz: round a pack at %.0f m/s, " % [hz, pace]
	var full := Chaser.SideStep.GATHER_S + Chaser.WINDUP
	_t.check(label + "chasers strike at the ball itself", warned.size() >= blows, "%d blows" % warned.size())
	_t.check(label + "with the full warning", warned.all(func(s): return absf(s - full) < 0.04), "%s, want %.2f" % [warned, full])
	_t.check(label + "over the full length", lanes.all(func(m): return absf(m - Chaser.LUNGE_LENGTH) < 0.01), str(lanes))
	_t.check(label + "and wait as long again after each", kept == 0 and gaps.all(func(s): return s >= Chaser.CIRCLED_M / pace - 0.05), "%d kept, gaps %s" % [kept, gaps])
	_t.check(label + "never more than two marks at once", most <= AttackBudget.MARKS_OF_A_PACK, "%d" % most)
