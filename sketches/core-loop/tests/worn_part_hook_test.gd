extends SceneTree
# guards: src/movement/player_ball.gd grapple_to
# smoke: timeout=180s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Augments := preload("res://src/movement/augments.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")

# The hook and a part an enemy wears (Augments.WORN).
# (a) twenty hooks at the middle of a moving guard all bite its body, though the part is often inside the
#     part's own cone; planted: aimed at the part itself, the same guard gives the part;
# (b) a part behind its wearer, or behind another body, is not bitten;
# (c) the part tears off, no line stands, the chain goes on without a miss, the ball keeps its speed, and
#     the body can be hooked at once; a part that fell off between the aim and the press is no hold;
# (d) Ctrl held or pressed as the part comes loose does not brake, the next press does. Planted: the same
#     press without a torn part brakes.

const FLAT_SHELF := Vector3(-45.0, 15.0, 6.0)
const PART_UP := 1.9
const PACE := 16.0
const TEAR_TICK := 2

var t := preload("res://tests/support/t.gd").new("worn_part_hook_test")
var _game
var _player
var _guard: Node3D
var _part: Node3D
var _source := Intent.Scripted.new()
var _bitten: Array = []
var _states: Array = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _never() -> bool:
	return false


func _on_shelf(dx: float, dz: float, lift: float) -> Vector3:
	return _game.ctx.terrain.drop_point(FLAT_SHELF.x + dx, FLAT_SHELF.z + dz, lift)


func _aim(point: Vector3) -> Dictionary:
	var eye: Vector3 = _player.ball_position() + Vector3(0.0, 0.8, 4.0)
	return _game.aim_along(eye, (point - eye).normalized())


func _wear() -> void:
	_part = Node3D.new()
	_guard.add_child(_part)
	_part.position = Vector3(0.0, PART_UP, -0.5)
	_part.add_to_group(Augments.WORN_GROUP)
	_guard.set_meta(Augments.WORN, [_part])


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _sim(0.6)
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	var def: Resource = ClassDef.by_id("pylon_engineer")
	_game.run.class_def = def
	_player.fit_class(def)
	_player.abilities.refill()
	_game.events.harpoon_bit.connect(func(body: Node3D, _at: Vector3): _bitten.append(body))
	_game.events.line_state_changed.connect(func(state: String, _target: Node3D, _at: Vector3, _cause: String): _states.append(state))
	_guard = _game.ctx.spawner.spawn_enemy("plated_brute", _on_shelf(0, -18, 1.5))
	_guard.live = _never
	_wear()
	await _sim(0.2)
	await _body_stays_the_body()
	await _in_sight()
	await _tears_off()
	await _ctrl()
	_game.free()
	quit(t.verdict())


# High in the air, so no ground hides anything and only the aim decides.
func _body_stays_the_body() -> void:
	var ball := Vector3(0, 180, 0)
	var tempted := 0
	var parts := 0
	var planted := 0
	for i in 20:
		var gap := lerpf(8.0, 42.0, i / 19.0)
		var way := Vector3.FORWARD.rotated(Vector3.UP, 0.02 * i)
		_player.reset_to(ball)
		_guard.global_position = ball + way * gap
		await physics_frame
		_player.reset_to(ball)
		var middle := _guard.global_position
		_guard.global_position += way.cross(Vector3.UP) * 5.0 / Engine.physics_ticks_per_second
		var aim := _aim(middle)
		var eye: Vector3 = _player.ball_position() + Vector3(0.0, 0.8, 4.0)
		if rad_to_deg((middle - eye).angle_to(_part.global_position - eye)) < Harpoon.WORN_CONE_DEG:
			tempted += 1
		parts += 1 if aim.get("body") != _guard else 0
		planted += 1 if _aim(_part.global_position).get("body") == _part else 0
	t.eq("(a) hooks at a moving guard's middle that miss its body", parts, 0)
	t.check("(a) the part was inside its cone in some of them", tempted >= 3, str(tempted))
	t.eq("(a) planted: aimed at the part, it is the part", planted, 20)


func _in_sight() -> void:
	var ball := Vector3(0, 180, 0)
	_player.reset_to(ball)
	_guard.global_position = ball + Vector3.FORWARD * 20.0
	_part.global_position = _guard.global_position + Vector3.FORWARD * 3.0
	await physics_frame
	_player.reset_to(ball)
	t.check("(b) not through its wearer", _aim(_part.global_position).get("body") != _part)
	_part.global_position = _guard.global_position + Vector3(9.0, 0.0, 0.0)
	t.check("(b) beside its wearer it is bitten", _aim(_part.global_position).get("body") == _part)
	var other: Node3D = _game.ctx.spawner.spawn_enemy("plated_brute", ball + (_part.global_position - ball) * 0.5)
	other.live = _never
	await physics_frame
	_player.reset_to(ball)
	t.check("(b) not through another body", _aim(_part.global_position).get("body") != _part)
	other.queue_free()
	_part.position = Vector3(0.0, PART_UP, -0.5)
	await physics_frame


func _stand(ball: Vector3, velocity := Vector3.ZERO) -> void:
	_source.hold = {}
	_player.reset_to(ball, velocity)
	_guard.global_position = ball + Vector3(0.0, 0.5, -20.0)
	await physics_frame
	_bitten.clear()
	_states.clear()


func _tears_off() -> void:
	await _stand(Vector3(0, 180, 0), Vector3(PACE, 0.0, 0.0))
	var aim := _aim(_part.global_position)
	t.eq("(c) aimed at the part", aim.get("body"), _part)
	var misses: int = _player.chain.misses
	var links: int = _player.chain.links
	var before: Vector3 = _player.body().linear_velocity
	_player.grapple_to(aim["point"], aim["normal"], aim["body"])
	t.eq("(c) bitten once", _bitten, [_part])
	t.eq("(c) the ball's velocity", _player.body().linear_velocity, before)
	t.check("(c) no line stands", not _player.kit.hooked)
	t.check("(c) one more link and no miss", _player.chain.links == links + 1 and _player.chain.misses == misses and _player.chain.active())
	t.eq("(c) the line bites and lets go", _states, ["chain_link", "latched_body", "let_go"])
	await physics_frame
	await physics_frame
	var planar: Vector3 = _player.planar_velocity()
	t.check("(c) two ticks on it rolls as fast", absf(planar.length() - PACE) < 0.3, str(planar))
	aim = _aim(_guard.global_position)
	t.check("(c) the body can be hooked at once", aim.get("body") == _guard and _player.kit.rewind_left <= 0.0)
	_player.grapple_to(aim["point"], aim["normal"], aim["body"])
	t.check("(c) and holds a line", _player.kit.hooked and _player.kit.anchor_body == _guard)
	t.check("(c) which carries the chain on", _player.chain.links == links + 2 and _player.chain.misses == misses)
	_player.release_grapple()
	await _stand(Vector3(0, 180, 0), Vector3(PACE, 0.0, 0.0))
	aim = _aim(_part.global_position)
	_part.remove_from_group(Augments.WORN_GROUP)
	before = _player.body().linear_velocity
	_player.grapple_to(aim["point"], aim["normal"], aim["body"])
	t.eq("(c) aimed at the part, which then fell off: nothing is hooked or bitten", [aim["body"], _player.kit.hooked, _bitten, _states], [_part, false, [], []])
	t.eq("(c) and the ball rolls on", _player.body().linear_velocity, before)
	_part.add_to_group(Augments.WORN_GROUP)


# Speed left after a short roll on the flat shelf, with Ctrl as `keys` says for the seconds since the part
# came loose (before it, they are negative).
func _roll(tear: bool, keys: Callable) -> float:
	await _stand(_on_shelf(-4.0, 0.0, 1.05), Vector3(PACE, 0.0, 0.0))
	await _sim(0.2)
	var hz := Engine.physics_ticks_per_second
	for i in roundi(0.4 * hz):
		_source.hold = {"brake_held": keys.call(float(i - TEAR_TICK) / hz)}
		if i == TEAR_TICK and tear:
			_player.grapple_to(_part.global_position, Vector3.UP, _part)
		await physics_frame
	var left: float = _player.planar_velocity().length()
	_source.hold = {}
	await _sim(0.05)
	return left


func _ctrl() -> void:
	var free: float = await _roll(true, func(_since: float): return false)
	var let_go: float = await _roll(true, func(since: float): return since < 0.0)
	var held: float = await _roll(true, func(_since: float): return true)
	var pressed: float = await _roll(true, func(since: float): return since > 0.06)
	var again: float = await _roll(true, func(since: float): return since > 0.02 and since < 0.08 or since > 0.12)
	var braked: float = await _roll(false, func(since: float): return since > 0.06)
	var said := "free %.2f let go %.2f held %.2f pressed %.2f again %.2f braked %.2f" % [free, let_go, held, pressed, again, braked]
	t.check("(d) planted: without a torn part Ctrl brakes", braked < free - 0.5, said)
	t.check("(d) held as the part comes loose, it is as if let go", absf(held - let_go) < 0.15 and held > braked + 0.5, said)
	t.check("(d) pressed just after, it brakes nothing", absf(pressed - free) < 0.15, said)
	t.check("(d) the next press brakes", again < free - 0.5, said)
