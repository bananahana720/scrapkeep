extends SceneTree
# smoke: fixed-fps=90 timeout=300s

# The three crews that shoot a line. A standing ball is jerked once and never held. A slow ball rolling away
# is jerked and hurt and keeps its speed and its way. A ball at speed tears
# the machine off and tows it: the ball rolls exactly as it does alone, the machine stays on its line,
# bowls over what it meets and is let go after three to four seconds. It clanks once and rattles as long as
# it hangs there, and its lamp flickers.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Crew := preload("res://src/combat/cable_crew.gd")
const Motion := preload("res://src/presentation/enemy_motion.gd")
const T := preload("res://tests/support/t.gd")

const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const KINDS := {"hooker": "tether_snap", "winch_drone": "cable_snap", "anchor_crew": "deck_winch"}
const START := Vector2(-45.0, -40.0)
const SPEED := 20.0
const WARN_LIMIT_S := 5.0


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var t := T.new("cable_crew_test")
var game
var hz := 90
var hits := 0


func _initialize() -> void:
	SimClock.ticks = true
	Motion.headless_idle = true
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_hooker")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	hz = Engine.physics_ticks_per_second
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _frames(roundi(hz * 0.2))
	hits = 0


func _ground(x: float, z: float) -> Vector3:
	return game.ctx.terrain.drop_point(x, z, 1.05)


func _spawn(kind: String, x: float, z: float):
	var at := _ground(x, z)
	at.y = game.ctx.terrain.height(x, z) + 1.2
	var unit = game.combat.spawn_enemy(kind, at)
	unit.hit_player.connect(func(_amount: float, _shove: Vector3): hits += 1)
	unit.hp = 100000.0
	unit.max_hp = 100000.0
	await _frames(2)
	return unit


func _standing(kind: String) -> void:
	await _clear()
	game.player.reset_to(_ground(START.x, START.y))
	await _frames(roundi(hz * 0.5))
	var unit = await _spawn(kind, START.x, START.y + 10.0)
	unit.prime_attack()
	var warned := 0.0
	for tick in roundi(WARN_LIMIT_S * hz):
		await physics_frame
		warned += 1.0 / hz if unit.phase == unit.Phase.WARN else 0.0
		if unit.jerked > 0:
			break
	t.eq("%s jerks a standing ball once" % kind, [unit.jerked, unit.towed, hits], [1, 0, 1])
	t.check("%s after a full warning" % kind, warned >= 0.9, "%.2f s" % warned)
	await _frames(2)
	var thrown: Vector3 = game.player.planar_velocity()
	t.check("%s and shoves it" % kind, thrown.length() > 6.0, "%.1f m/s" % thrown.length())
	unit.set_physics_process(false)
	var gained := 0.0
	var speed := thrown.length()
	for tick in hz:
		await physics_frame
		var now: float = game.player.planar_velocity().length()
		gained = maxf(gained, now - speed)
		speed = now
	t.check("%s with no pull after it" % kind, gained < 0.3, "most gained in one step %.2f m/s" % gained)
	t.eq("%s holds nothing" % kind, game.combat.fleet.holds.catches, 0)


func _rolling_away(kind: String) -> void:
	await _clear()
	game.player.reset_to(_ground(START.x, START.y))
	var unit = await _spawn(kind, START.x, START.y + 6.0)
	unit.prime_attack()
	game.player.reset_to(_ground(START.x, START.y), Vector3(0.0, 0.0, -7.0))
	var before := Vector3.ZERO
	for tick in roundi(WARN_LIMIT_S * hz):
		before = game.player.planar_velocity()
		await physics_frame
		if unit.jerked + unit.towed > 0:
			break
	t.eq("%s jerks a ball rolling slowly away" % kind, [unit.jerked, unit.towed, hits], [1, 0, 1])
	t.check("%s while it still rolls" % kind, before.length() > 3.0, "%.1f m/s" % before.length())
	await _frames(roundi(hz * 0.6))
	var after: float = game.player.planar_velocity().dot(before.normalized())
	t.check("%s and it rolls on the same way" % kind, after > before.length() - 2.0, "%.1f m/s before, %.1f after" % [before.length(), after])


func _heard(cue: String) -> int:
	return game.presentation.audio.cue_log.filter(func(entry): return entry[0] == cue).size()


# Where the ball is and how fast, tick by tick, on a straight roll.
func _roll(unit, watch_s: float) -> Array:
	game.player.reset_to(_ground(START.x, START.y), Vector3(SPEED, 0.0, 0.0))
	if unit != null:
		unit.take_in_tow()
	var out := []
	for tick in roundi(watch_s * hz):
		await physics_frame
		out.append([game.player.ball_position(), game.player.planar_velocity()])
		if unit != null:
			var far: float = unit.global_position.distance_to(game.player.ball_position())
			out[-1].append_array([far, unit.towing()])
	return out


func _towed(kind: String) -> void:
	await _clear()
	var alone := await _roll(null, 2.0)
	await _clear()
	var unit = await _spawn(kind, START.x - 6.0, START.y + 6.0)
	game.presentation.audio.cue_log.clear()
	# Its drawn body moves as it does in the game, and with it its lamp.
	EnemyClips.headless = true
	EnemyClips.seat(unit)
	var with := await _roll(unit, 2.0)
	var off := 0.0
	var slower := 0.0
	var longest := 0.0
	for tick in alone.size():
		off = maxf(off, alone[tick][0].distance_to(with[tick][0]))
		slower = maxf(slower, (alone[tick][1] - with[tick][1]).length())
		if tick > hz / 2:
			longest = maxf(longest, with[tick][2])
	t.check("%s in tow leaves the ball's speed and line alone" % kind, off < 0.05 and slower < 0.05, "%.3f m and %.3f m/s off" % [off, slower])
	t.check("%s stays on its line" % kind, with[-1][3] and longest < Crew.TOW_LENGTH + 2.5, "at most %.1f m behind" % longest)
	var ticks := with.size()
	# A machine carries a lamp of its own.
	var lamp := unit.find_child("CrewLamp", true, false) as Node3D
	var burns := func() -> float: return lamp.energy() if lamp != null else unit.machine.lamp()
	var warns := func() -> float: return lamp.danger() if lamp != null else maxf(unit.machine.lamp(), 0.0)
	var blinks := 0
	var red := 0.0
	var was: float = burns.call()
	while unit.towing() and ticks < hz * 6:
		await physics_frame
		ticks += 1
		blinks += 1 if absf(burns.call() - was) > 0.5 else 0
		was = burns.call()
		red = maxf(red, warns.call() if unit.towing() else 0.0)
	EnemyClips.headless = false
	t.check("%s flickers with its lamp, not in red" % kind, blinks >= 8 and red == 0.0, "%d changes, red %.2f" % [blinks, red])
	var knocks := _heard("tow_rattle")
	t.check("%s clanks once and rattles behind the ball" % kind, _heard("tow_clank") == 1 and knocks >= 12, "%d and %d" % [_heard("tow_clank"), knocks])
	t.check("%s is let go after three to four seconds" % kind, ticks >= hz * 3 and ticks <= hz * 4, "%.2f s" % (float(ticks) / hz))
	await _frames(2)
	t.check("%s and lies open" % kind, unit.recovering() and unit.torn_off() and unit.get_collision_layer_value(3), "recovering %s, down %s, solid %s" % [unit.recovering(), unit.torn_off(), unit.get_collision_layer_value(3)])
	await _frames(roundi(hz * (Crew.GET_UP_S + 0.2)))
	t.eq("%s is silent once the line is broken" % kind, _heard("tow_rattle"), knocks)
	t.check("%s stands up again" % kind, not unit.torn_off() and unit.global_basis.y.normalized().dot(Vector3.UP) > 0.99, "up %.2f" % unit.global_basis.y.normalized().dot(Vector3.UP))
	t.check("%s is a discovery" % kind, game.combat.discovered.has(KINDS[kind]), "")


# It aims where a rolling ball will be, so a roll past it is caught.
func _caught_rolling(kind: String) -> void:
	await _clear()
	game.player.reset_to(_ground(START.x, START.y), Vector3(16.0, 0.0, 0.0))
	var unit = await _spawn(kind, START.x + 22.0, START.y + 9.0)
	unit.prime_attack()
	for tick in roundi(hz * 2.5):
		if unit.phase == unit.Phase.ROAM:
			unit.prime_attack()
		await physics_frame
		if unit.towed + unit.jerked > 0:
			break
	t.eq("%s is torn off by a ball rolling past" % kind, [unit.towed, unit.jerked, hits], [1, 0, 0])


func _way_to_ball(unit) -> Vector3:
	var way: Vector3 = game.player.ball_position() - unit.global_position
	way.y = 0.0
	return way


# A hooker behind a rolling ball, its line pulled taut.
func _on_taut_line():
	await _clear()
	game.player.reset_to(_ground(START.x, START.y))
	var unit = await _spawn("hooker", START.x - 6.0, START.y)
	game.player.reset_to(_ground(START.x, START.y), Vector3(SPEED, 0.0, 0.0))
	unit.take_in_tow()
	for tick in hz * 2:
		await physics_frame
		if tick > hz / 2 and _way_to_ball(unit).length() > Crew.TOW_LENGTH - 0.3:
			break
	return unit


func _bowls_over() -> void:
	var unit = await _on_taut_line()
	var way := _way_to_ball(unit)
	# On the taut line, nearer to the ball: that one is gone already, and the machine comes along behind it.
	var at: Vector3 = game.player.ball_position() - way.normalized() * 2.8
	var other = await _spawn("chaser", at.x, at.z)
	other.set_physics_process(false)
	var before: float = other.hp
	var apart := INF
	for tick in hz / 2:
		await physics_frame
		apart = minf(apart, unit.global_position.distance_to(other.global_position))
	unit.take_damage(unit.hp * 2.0)
	t.check("whatever strikes it, it stays on the line", unit.towing() and not unit.is_dead(), "")
	t.check("a machine in tow bowls over what it meets", unit.bowled > 0 and other.hp < before, "%d hits, %.0f damage, %.1f m apart at the nearest, %.1f m of line" % [unit.bowled, before - other.hp, apart, way.length()])
	var gone: WeakRef = weakref(unit)
	await _frames(hz * 3)
	t.check("and falls apart when the line breaks", gone.get_ref() == null or gone.get_ref().is_dead(), "")


# What it hits may be destroyed by it. The tow goes on past the wreck.
func _bowls_to_bits() -> void:
	var unit = await _on_taut_line()
	var fell := []
	game.events.enemy_killed.connect(func(kind: String, _at: Vector3, _worth: int): fell.append(kind))
	var at: Vector3 = game.player.ball_position() - _way_to_ball(unit).normalized() * 2.8
	at.y = unit.global_position.y
	var kite = game.combat.spawn_enemy("kite_drone", at)
	kite.set_physics_process(false)
	kite.hp = 1.0
	var gone: WeakRef = weakref(kite)
	var after := 0
	var longest := 0.0
	for tick in hz:
		await physics_frame
		if fell.is_empty():
			continue
		after += 1
		longest = maxf(longest, unit.global_position.distance_to(game.player.ball_position()))
		if after >= hz / 2:
			break
	t.eq("a machine in tow destroys the kite it meets", [fell, unit.bowled], [["kite_drone"], 1])
	t.check("and stays on its line after it", after >= hz / 2 and unit.towing() and longest < Crew.TOW_LENGTH + 2.5, "%d steps on, at most %.1f m behind" % [after, longest])
	t.check("with nothing left of the kite", gone.get_ref() == null or gone.get_ref().is_dead(), "")


func _run() -> void:
	await _boot()
	for kind in KINDS:
		await _standing(kind)
		await _rolling_away(kind)
		await _towed(kind)
		await _caught_rolling(kind)
	await _bowls_over()
	await _bowls_to_bits()
	game.free()
	quit(t.verdict())
