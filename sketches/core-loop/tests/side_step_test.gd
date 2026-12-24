# smoke: solo timeout=600s fixed-fps=360
extends SceneTree

# A chaser that sees a fast ball coming leans, hops out of the way and lands off
# balance. The lean shows where it will go and a ball that keeps straight on
# always misses. It stays open until the ball has come back once. A slow ball is
# never dodged, the hook beats it, and in a pack most rams still hit.
# --only=60, 90, 120, rest, or one of rest's cases (sides, followed, comes_back, backs_up, waits, hooked, pack) runs one part.
# PLANT --plant-one-side -> [ten seeds, aimed near its middle: it goes both ways]
# PLANT --plant-any-ball -> [a ball that only backs up does not close it]
# The body is told each pose by name, once.
# PLANT --plant-at-once -> [60 Hz: it attacks again, 0.9 s or more after standing open]
# PLANT --plant-by-heart -> [another try at the stage gives others]
# PLANT --plant-old-pose -> [a body without a pose lets go of the last one]
# PLANT --plant-timid -> [it lets a slow ball come]
# PLANT --plant-all-at-once -> [60 Hz, pack 1: at most one of four jumps aside]
# PLANT --plant-same-way -> [never the same way twice in a row]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SideStep := preload("res://src/combat/side_step.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")
const BodyWords := preload("res://src/combat/body_words.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const LINE_M := 30.0

var _t := T.new("side_step_test")
var _game
var _player
var _base := Vector3.ZERO
var _rams := 0
# The one the ball is aimed at, and the rams that met it and not one of its mates.
var _aimed_at: Node3D
var _rams_on_it := 0
var _hurt := 0.0
var _struck: Array[String] = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	var hz_before := Engine.physics_ticks_per_second
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 60:
		await physics_frame
	_game.run.set_max_hp(99999.0)
	_player.struck.connect(func(enemy, kind, _force):
		_struck.append(kind)
		_rams += int(kind == "ram")
		_rams_on_it += int(kind == "ram" and enemy == _aimed_at))
	_game.events.player_hit.connect(func(amount, _source): _hurt += amount)
	_base = _game.ctx.terrain.spawn_point(1) + Vector3(20.0, 0.0, 40.0)
	_ways()
	_words()
	for hz in [60, 90, 120]:
		if not _asked(str(hz)):
			continue
		Engine.physics_ticks_per_second = hz
		for pick in SideStep.WAYS.size():
			for speed in [13.0, 20.0, 30.0]:
				await _straight(hz, speed, pick)
		await _slow(hz)
		await _gathers(hz)
	Engine.physics_ticks_per_second = hz_before
	for part in ["sides", "followed", "comes_back", "backs_up", "waits", "hooked", "pack"]:
		if _asked("rest") or _asked(part):
			await call("_" + part)
	_game.free()
	quit(_t.verdict())


func _asked(part: String) -> bool:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	return only == "" or only == part


func _ways() -> void:
	var runs := []
	for retries in [0, 0, 1]:
		SideStep.begin_stage(5, 1, 0 if T.plant_active("--plant-by-heart") else retries)
		var step := SideStep.new()
		var picks := []
		for i in 40:
			var pick := step.next_way()
			if not T.plant_active("--plant-same-way"):
				step.take(pick)
			picks.append(pick)
		runs.append(picks)
	var twice := range(1, 40).filter(func(i): return runs[0][i] == runs[0][i - 1]).size()
	_t.eq("never the same way twice in a row", twice, 0)
	_t.eq("the same run gives the same answers", runs[0], runs[1])
	_t.check("another try at the stage gives others", runs[0] != runs[2], "")


class Body extends Node3D:
	var heard := []

	func answer(pose_name: String, left := false) -> bool:
		if pose_name == "crouch" and not T.plant_active("--plant-old-pose"):
			heard.append("no crouch")
			return false
		heard.append(pose_name + (" left" if left else ""))
		return true


func _words() -> void:
	var body := Body.new()
	var words := BodyWords.new()
	for pose in ["", "lean", "lean", "hop", "crouch", "crouch", ""]:
		words.tell(body, pose, pose != "")
	_t.eq("each pose is told once, with its side", body.heard.slice(0, 2), ["lean left", "hop left"])
	_t.eq("a body without a pose lets go of the last one", body.heard.slice(2, 4), ["no crouch", ""])
	words.tell(null, "lean")
	body.free()


# Rolls straight at one chaser and hands back what it did.
func _roll(speed: float, more := Callable(), hold_s := 3.0, pick := 0) -> Dictionary:
	await _clear()
	var enemy: Node3D = _spawn(Vector3.ZERO)
	for i in 20:
		await physics_frame
	enemy.aside.plan(pick)
	return await _ram(enemy, speed, more, hold_s)


func _ram(enemy: Node3D, speed: float, more := Callable(), hold_s := 3.0, beside := 0.0) -> Dictionary:
	var out := {"states": [], "way": Vector3.ZERO, "moved": Vector3.ZERO, "rams": 0, "rams_on_it": 0, "hurt": 0.0, "beaten": false, "struck": [], "nearest": INF, "open": 0.0, "did": [], "poses": []}
	var at := enemy.global_position
	_rams = 0
	_aimed_at = enemy
	_rams_on_it = 0
	_hurt = 0.0
	_struck.clear()
	_player.reset_to(_ground(at - Vector3.RIGHT * LINE_M + Vector3.BACK * beside, 1.1), Vector3.RIGHT * speed)
	var leaned := Vector3.INF
	var heading := Vector3.RIGHT
	for i in roundi(hold_s * Engine.physics_ticks_per_second):
		if _player.ball_position().x < at.x + 6.0 and _rams == 0:
			# A straight ram: aimed at the machine until it leans, and then straight on.
			if more.is_valid():
				heading = more.call(enemy, i)
			elif out.states.is_empty():
				heading = _flat(enemy.global_position - _player.ball_position()).normalized()
			_player.set_velocity_now(heading * speed + Vector3.UP * _player.state.velocity.y)
		await physics_frame
		if not is_instance_valid(enemy) or enemy.is_dead():
			out.beaten = true
			break
		out.nearest = minf(out.nearest, _flat(enemy.global_position - _player.ball_position()).length())
		if out.did.is_empty() or out.did.back() != enemy.state_name():
			out.did.append(enemy.state_name())
		var phase: int = enemy.aside.phase
		if phase != SideStep.Phase.NONE and (out.states.is_empty() or out.states.back() != phase):
			out.states.append(phase)
			if phase == SideStep.Phase.LEAN:
				out.way = enemy.aside.way
				leaned = enemy.global_position
			elif phase == SideStep.Phase.OPEN:
				out.moved = enemy.global_position - leaned
		if (phase != SideStep.Phase.NONE or not out.poses.is_empty()) and (out.poses.is_empty() or out.poses.back() != enemy.aside.pose_name()):
			out.poses.append(enemy.aside.pose_name())
		out.open += float(phase == SideStep.Phase.OPEN) / Engine.physics_ticks_per_second
	out.rams = _rams
	out.rams_on_it = _rams_on_it
	out.hurt = _hurt
	out.struck = _struck.duplicate()
	return out


func _straight(hz: int, speed: float, pick: int) -> void:
	var did := await _roll(speed, Callable(), LINE_M / speed + 0.6, pick)
	var label := "%d Hz, %.0f m/s, way %d" % [hz, speed, pick]
	print("side_step %s: %s, nearest %.2f m, moved %.1f m, rams %d" % [label, did.did, did.nearest, did.moved.length(), did.rams])
	_t.eq("%s: it leans, hops and stands open" % label, did.states, [SideStep.Phase.LEAN, SideStep.Phase.HOP, SideStep.Phase.OPEN])
	_t.eq("%s: a ball that keeps straight on misses it" % label, did.rams, 0)
	_t.check("%s: it hops the way it leaned" % label, did.moved.length() > 2.0 and did.moved.normalized().dot(did.way) > 0.9, "%s after %s" % [did.moved, did.way])


# Aimed a little beside its middle, as a player does. Half a ball is still chance, and either side gets it clear.
func _sides() -> void:
	var right := 0
	for turn in 10:
		await _clear()
		SideStep.begin_stage(turn, 1)
		var enemy: Node3D = _spawn(Vector3(0.0, 0.0, 0.2))
		for i in 20:
			await physics_frame
		if T.plant_active("--plant-one-side"):
			enemy.aside.plan(0)
		var did := await _ram(enemy, 16.0, func(_enemy, _tick) -> Vector3: return Vector3.RIGHT, 2.4, -0.2)
		right += int(did.way.z > 0.0)
		_t.eq("seed %d: it hops clear" % turn, [did.states.slice(0, 3), did.rams], [[SideStep.Phase.LEAN, SideStep.Phase.HOP, SideStep.Phase.OPEN], 0])
	print("side_step sides: %d of 10 to the ball's right" % right)
	_t.check("ten seeds, aimed near its middle: it goes both ways", right >= 2 and right <= 8, "%d of 10 to the right" % right)
	for pick in SideStep.WAYS.size():
		for luck in [1.0, -1.0]:
			for speed in [13.0, 30.0]:
				await _clear()
				var enemy: Node3D = _spawn(Vector3.ZERO)
				for i in 20:
					await physics_frame
				enemy.aside.plan(pick, luck)
				var did := await _ram(enemy, speed, func(_enemy, _tick) -> Vector3: return Vector3.RIGHT, LINE_M / speed + 0.6, -0.4)
				var label := "way %d, %s, %.0f m/s" % [pick, "short side" if luck > 0.0 else "across the ball", speed]
				print("side_step sides: %s: %.1f m, nearest %.2f m" % [label, did.moved.length(), did.nearest])
				_t.check(label + ": it hops there and gets clear", did.way.z * luck > 0.0 and did.rams == 0 and did.states.has(SideStep.Phase.OPEN), "%s, rams %d" % [did.way, did.rams])


# Braking beside it and rolling back past it is not another go at it.
func _backs_up() -> void:
	await _clear()
	var enemy: Node3D = _spawn(Vector3.ZERO)
	for i in 20:
		await physics_frame
	enemy.aside.plan(0)
	_player.reset_to(_ground(enemy.global_position - Vector3.RIGHT * LINE_M, 1.1), Vector3.RIGHT * 15.0)
	var at := enemy.global_position
	var back := 12.0 if T.plant_active("--plant-any-ball") else 8.0
	var pace := 15.0
	var turned := false
	var open := 0
	for i in 7 * Engine.physics_ticks_per_second:
		turned = turned or _player.ball_position().x > at.x + 3.0
		if turned:
			pace = move_toward(pace, -back, 60.0 / Engine.physics_ticks_per_second)
		_player.set_velocity_now(Vector3(pace, _player.state.velocity.y, 0.0))
		await physics_frame
		open += int(enemy.aside.phase == SideStep.Phase.OPEN)
		if open > 0 and enemy.aside.phase != SideStep.Phase.OPEN:
			break
	var seconds := open / float(Engine.physics_ticks_per_second)
	_t.check("a ball that only backs up does not close it", seconds > SideStep.OPEN_S - 0.1, "open for %.2f s" % seconds)


func _slow(hz: int) -> void:
	var speed := 13.0 if T.plant_active("--plant-timid") else 8.0
	var did := await _roll(speed, Callable(), 3.6)
	_t.eq("%d Hz: it lets a slow ball come" % hz, did.states, [])


# The lean tells: whoever turns to where it will land gets it.
func _followed() -> void:
	var hits := 0
	for i in 4:
		var did := await _roll(16.0, func(enemy: Node3D, _tick: int) -> Vector3:
			var to: Vector3 = enemy.global_position - _player.ball_position()
			if enemy.aside.phase == SideStep.Phase.LEAN:
				to += enemy.aside.way * 3.4
			return Vector3(to.x, 0.0, to.z).normalized())
		print("side_step followed: %s, nearest %.1f m, rams %d" % [did.did, did.nearest, did.rams])
		hits += mini(did.rams, 1)
	_t.check("who follows the lean rams it", hits >= 3, "%d of 4" % hits)


# The ball shoots past, turns at once and comes back: it still finds it open.
func _comes_back() -> void:
	var passed := [0]
	var did := await _roll(15.0, func(enemy: Node3D, _tick: int) -> Vector3:
		var to := _flat(enemy.global_position - _player.ball_position())
		if enemy.aside.phase == SideStep.Phase.NONE and passed[0] == 0:
			return to.normalized()
		passed[0] += 1
		# Straight on past it and a half turn, two seconds together.
		if passed[0] < roundi(1.6 * Engine.physics_ticks_per_second):
			return Vector3.RIGHT if to.x > -4.0 else Vector3.RIGHT.rotated(Vector3.UP, PI * clampf((passed[0] / float(Engine.physics_ticks_per_second) - 0.9) / 0.7, 0.0, 1.0))
		return to.normalized(), 6.0)
	print("side_step comes back: %s, nearest %.1f m, rams %d, open %.2f s" % [did.did, did.nearest, did.rams, did.open])
	# Straight from standing open into the stagger of a ram, with nothing of its own in between.
	_t.eq("who turns round finds it open", did.did.slice(0, 3), ["chase", "aside", "recover"])
	_t.check("and rams it", did.rams > 0, "%d rams" % did.rams)


func _waits() -> void:
	var did := await _roll(20.0, Callable(), 6.5)
	_t.check("it stands open for two and a half seconds when nobody comes back", absf(did.open - SideStep.OPEN_S) < 0.1, "%.2f s" % did.open)
	_t.eq("its poses come in order", did.poses, ["lean", "hop", "open", "crouch", ""])


# Whoever brakes after the lean gets an attack, but never straight out of standing open.
func _gathers(hz: int) -> void:
	await _clear()
	var enemy: Node3D = _spawn(Vector3.ZERO)
	for i in 20:
		await physics_frame
	enemy.aside.plan(0)
	if T.plant_active("--plant-at-once"):
		enemy.aside.gather = 0.0
	var at := enemy.global_position
	_player.reset_to(_ground(at - Vector3.RIGHT * LINE_M, 1.1), Vector3.RIGHT * 15.0)
	var pace := 15.0
	var up := -1
	var blow := -1
	var low := 0
	for i in 9 * hz:
		if enemy.state_name() == "aside" or up >= 0:
			pace = maxf(5.0, pace - 24.0 / hz)
		_player.set_velocity_now(Vector3(pace, _player.state.velocity.y, 0.0))
		var was: String = enemy.state_name()
		await physics_frame
		if was == "aside" and enemy.state_name() != "aside":
			up = i
		low += int(enemy.state_name() == "gather")
		if up >= 0 and was == "windup" and enemy.state_name() == "lunge":
			blow = i
			break
	var waited := (blow - up) / float(hz)
	print("side_step gathers: %d Hz, %.2f s low, %.2f s from standing open to the blow" % [hz, low / float(hz), waited])
	_t.check("%d Hz: it gathers itself before the lane" % hz, absf(low / float(hz) - SideStep.GATHER_S) < 0.03, "%.2f s" % (low / float(hz)))
	_t.check("%d Hz: it attacks again, 0.9 s or more after standing open" % hz, up >= 0 and blow > up and waited >= 0.89, "%.2f s" % waited)


func _hooked() -> void:
	await _clear()
	var enemy: Node3D = _spawn(Vector3.ZERO)
	for i in 20:
		await physics_frame
	# A new speed lets the line go, so the ball rolls by itself once the hook is in.
	var at := enemy.global_position
	_player.reset_to(_ground(at - Vector3.RIGHT * 24.0, 1.1), Vector3.RIGHT * 16.0)
	await physics_frame
	_player.grapple_to(enemy.global_position, Vector3.LEFT, enemy)
	var held := 0
	var dodged := false
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		if not OnTheHook.holds(enemy):
			break
		held += 1
		dodged = dodged or enemy.aside.phase != SideStep.Phase.NONE
	_t.check("the hook holds it while the ball comes", held > Engine.physics_ticks_per_second / 2, "%d ticks" % held)
	_t.check("on the hook it cannot jump aside", not dodged, "")
	_player.release_grapple()


# One may jump aside, then its pack stands its ground for a while. Every ram meets
# fresh chasers, the rammed one always on the same flat ground. One that lunges back into the ball has not got out of the way.
func _pack() -> void:
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for turn in 3:
			await _one_pack(hz, turn)
	Engine.physics_ticks_per_second = hz_before


func _one_pack(hz: int, turn: int) -> void:
	var aside := 0
	var stood := 0
	var hit := 0
	await _clear()
	for ram in 4:
		for old in get_nodes_in_group("enemy"):
			old.queue_free()
		_player.reset_to(_ground(_base - Vector3.RIGHT * LINE_M * 2.0, 1.1))
		await physics_frame
		var rank: Array = []
		for i in 4:
			rank.append(_spawn(Vector3(0, 0, (i - ram) * 9.0)))
			rank[i].set_meta(AttackBudget.PACK_META, 4)
		for i in roundi(hz / 3.0):
			await physics_frame
		if T.plant_active("--plant-all-at-once"):
			SideStep.begin_stage(turn, ram)
		var did := await _ram(rank[ram], 20.0, Callable(), 1.9)
		print("side_step pack: %s, nearest %.1f m, struck %s, %d on it, beaten %s, ball hurt %.0f" % [did.did, did.nearest, did.struck, did.rams_on_it, did.beaten, did.hurt])
		if not did.states.is_empty():
			aside += 1
			continue
		stood += 1
		hit += int(did.rams_on_it > 0 or did.beaten or did.hurt > 0.0)
	_t.check("%d Hz, pack %d: at most one of four jumps aside" % [hz, turn + 1], aside <= 1, "%d jumped" % aside)
	_t.check("%d Hz, pack %d: every other one is hit" % [hz, turn + 1], stood >= 3 and hit == stood, "%d of %d" % [hit, stood])


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _spawn(off: Vector3) -> Node3D:
	var enemy: Node3D = _game.combat.spawn_enemy("chaser", _ground(_base + off, 1.6), "", Vector3.INF, 50.0)
	return enemy


func _ground(at: Vector3, lift: float) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, lift)


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	AttackBudget.reset_tree(self)
	SideStep.begin_stage(3, 1)
	_player.reset_to(_ground(_base - Vector3.RIGHT * LINE_M * 2.0, 1.1))
	for i in 5:
		await physics_frame
