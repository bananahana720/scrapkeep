# smoke: solo timeout=600s fixed-fps=360
extends SceneTree

# A chaser that sees a fast ball coming leans, hops out of the way and lands off
# balance. The lean shows where it will go, a slow ball is never dodged, the hook
# beats it, and in a pack most rams still hit.
# PLANT --plant-timid -> [it lets a slow ball come]
# PLANT --plant-all-at-once -> [a pack of four: three of four straight rams hit]
# PLANT --plant-same-way -> [never the same way twice in a row]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SideStep := preload("res://src/combat/side_step.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const LINE_M := 30.0

var _t := T.new("side_step_test")
var _game
var _player
var _base := Vector3.ZERO
var _rams := 0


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
	_player.struck.connect(func(_enemy, kind, _force): _rams += int(kind == "ram"))
	_base = _game.ctx.terrain.spawn_point(1) + Vector3(20.0, 0.0, 40.0)
	_ways()
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for speed in [13.0, 20.0, 30.0]:
			await _straight(hz, speed)
		await _slow(hz)
	Engine.physics_ticks_per_second = 90
	await _followed()
	await _hooked()
	await _pack()
	Engine.physics_ticks_per_second = hz_before
	_game.free()
	quit(_t.verdict())


func _ways() -> void:
	var runs := []
	for again in 2:
		SideStep.begin_stage(5, 1)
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


# Rolls straight at one chaser and hands back what it did.
func _roll(speed: float, more := Callable(), hold_s := 3.0) -> Dictionary:
	await _clear()
	var enemy: Node3D = _spawn(Vector3.ZERO)
	for i in 20:
		await physics_frame
	return await _ram(enemy, speed, more, hold_s)


func _ram(enemy: Node3D, speed: float, more := Callable(), hold_s := 3.0) -> Dictionary:
	var out := {"states": [], "way": Vector3.ZERO, "moved": Vector3.ZERO, "rams": 0, "nearest": INF, "open": 0.0, "did": []}
	var at := enemy.global_position
	_rams = 0
	_player.reset_to(_ground(at - Vector3.RIGHT * LINE_M, 1.1), Vector3.RIGHT * speed)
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
			break
		out.nearest = minf(out.nearest, _flat(enemy.global_position - _player.ball_position()).length())
		if out.did.is_empty() or out.did.back() != enemy.state_name():
			out.did.append(enemy.state_name())
		var phase: int = enemy.aside_phase()
		if phase != SideStep.Phase.NONE and (out.states.is_empty() or out.states.back() != phase):
			out.states.append(phase)
			if phase == SideStep.Phase.LEAN:
				out.way = enemy.aside_way()
				leaned = enemy.global_position
			elif phase == SideStep.Phase.OPEN:
				out.moved = enemy.global_position - leaned
		out.open += float(phase == SideStep.Phase.OPEN) / Engine.physics_ticks_per_second
	out.rams = _rams
	return out


func _straight(hz: int, speed: float) -> void:
	var did := await _roll(speed)
	var label := "%d Hz, %.0f m/s" % [hz, speed]
	print("side_step %s: %s, nearest %.1f m, rams %d, open %.2f s" % [label, did.did, did.nearest, did.rams, did.open])
	_t.eq("%s: it leans, hops and stands open" % label, did.states, [SideStep.Phase.LEAN, SideStep.Phase.HOP, SideStep.Phase.OPEN])
	_t.eq("%s: a ball that keeps straight on misses it" % label, did.rams, 0)
	_t.check("%s: it hops the way it leaned" % label, did.moved.length() > 2.0 and did.moved.normalized().dot(did.way) > 0.9, "%s after %s" % [did.moved, did.way])
	_t.check("%s: it stands open for 0.8 s or longer" % label, did.open >= 0.75, "%.2f s" % did.open)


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
			if enemy.aside_phase() == SideStep.Phase.LEAN:
				to += enemy.aside_way() * 3.4
			return Vector3(to.x, 0.0, to.z).normalized())
		print("side_step followed: %s, nearest %.1f m, rams %d" % [did.did, did.nearest, did.rams])
		hits += mini(did.rams, 1)
	_t.check("who follows the lean rams it", hits >= 3, "%d of 4" % hits)


func _hooked() -> void:
	await _clear()
	var enemy: Node3D = _spawn(Vector3.ZERO)
	for i in 20:
		await physics_frame
	_player.grapple_to(enemy.global_position, Vector3.LEFT, enemy)
	var did := await _ram(enemy, 16.0, func(_enemy: Node3D, _tick: int) -> Vector3:
		_player.kit.on_body = true
		return Vector3.RIGHT, 2.2)
	_t.eq("on the hook it cannot jump aside", did.states, [])
	_player.release_grapple()


func _pack() -> void:
	var hits := 0
	var tries := 0
	for turn in 3:
		await _clear()
		for i in 4:
			var enemy: Node3D = _spawn(Vector3(0, 0, i * 9.0))
			enemy.set_meta(AttackBudget.PACK_META, 4)
		for i in 20:
			await physics_frame
		for enemy in get_nodes_in_group("enemy").duplicate():
			if T.plant_active("--plant-all-at-once"):
				SideStep.begin_stage(turn, 1)
			tries += 1
			var did := await _ram(enemy, 20.0)
			print("side_step pack: %s, nearest %.1f m, rams %d" % [did.did, did.nearest, did.rams])
			hits += mini(did.rams, 1)
	_t.check("a pack of four: three of four straight rams hit", hits * 4 >= tries * 3, "%d of %d" % [hits, tries])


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
