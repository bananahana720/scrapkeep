extends SceneTree
# guards: src/combat/patch_kit.gd _arrive _on_line_tied _throw_bale

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

# Patch's first turn, both sides, on a flat floor in the real game. Two hooks in a row lay no wire.
# - "into each other": hooking another machine throws the last one into it, both and those near are
#   hurt, a wall does nothing, the ball keeps its speed;
# - "hang them up": hooking a machine and then a wall sends the machine to the wall, where it hangs for
#   some seconds and then drops, two machines do nothing; at 60, 90 and 120 Hz.
# PLANT --plant-no-turn -> [the last one flies at 60 Hz], [the machine flies to the wall at 60 Hz]: both sides are played without the turn

const PATCH := "line_splicer"
const CRASH := "turn_p_crash"
const PIN := "turn_p_pin"
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("craft_turn_patch_test")
var _game
var _player
var _combat
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id(PATCH)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(PATCH)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("Patch is owed a turn in world 2", CraftTurns.due(PATCH, 2), 1)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _crash(hz)
		await _pin(hz)
	Engine.physics_ticks_per_second = rate
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _take(turn: String) -> void:
	_player.tree.restore_turns([] if T.plant_active("--plant-no-turn") else [turn])
	_source.hold = {}
	_combat.patch.reset()
	_player.release_grapple()
	await _wait(0.2)
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_player.chain.reset()
	_player.abilities.refill()


func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy("chaser", at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _roll(speed: float) -> void:
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await physics_frame
	_player.set_velocity_now(Vector3.FORWARD * speed)
	_player.state.velocity = Vector3.FORWARD * speed


func _hook(body: Node3D, at := Vector3.INF) -> void:
	_player.grapple_to(body.global_position if body != null else at, Vector3.ZERO, body)


func _crash(hz: int) -> void:
	await _take(CRASH)
	await _roll(25.0)
	var first := _machine(START + Vector3(12.0, -0.5, -20.0))
	var next := _machine(START + Vector3(-12.0, -0.5, -40.0))
	var beside := _machine(START + Vector3(-15.0, -0.5, -40.0))
	await _wait(0.05)
	_hook(first)
	await _wait(0.05)
	_player.release_grapple()
	_hook(null, START + Vector3(30.0, 20.0, -30.0))
	await _wait(0.05)
	_t.check("a wall throws nothing at %d Hz" % hz, _combat.patch.flying().is_empty())
	_player.release_grapple()
	_hook(first)
	await _wait(0.05)
	_player.release_grapple()
	var speed: float = _player.planar_velocity().length()
	_hook(next)
	await _wait(0.05)
	_player.release_grapple()
	_t.eq("the last one flies at %d Hz" % hz, _combat.patch.flying(), [first])
	await _wait(1.6)
	var gap := first.global_position.distance_to(next.global_position)
	_t.check("into the next at %d Hz" % hz, first.hp < first.max_hp and next.hp < next.max_hp, "%.1f m apart" % gap)
	_t.check("hurting the one beside it at %d Hz" % hz, beside.hp < beside.max_hp)
	_t.check("the ball is not slowed at %d Hz" % hz, _player.planar_velocity().length() > speed - 6.0,
		"%.1f from %.1f" % [_player.planar_velocity().length(), speed])
	var broken := _machine(START + Vector3(20.0, -0.5, -20.0))
	_hook(broken)
	await _wait(0.05)
	broken.hp = 1.0
	_combat.apply_kit_hit(broken, "arc", 50.0, Vector3.UP, {"knock": 0.0, "source": "line", "impact": "arc"})
	await _wait(0.05)
	_player.release_grapple()
	var hurt: float = next.hp
	_hook(next)
	await _wait(0.05)
	_player.release_grapple()
	_t.eq("a broken one flies as a bale at %d Hz" % hz, _combat.patch.bales().size(), 1)
	await _wait(1.6)
	_t.check("and hits just as hard at %d Hz" % hz, hurt - next.hp > Weapons.TIE_DAMAGE * 0.9, "%.1f" % (hurt - next.hp))
	_t.check("then it is gone at %d Hz" % hz, _combat.patch.bales().is_empty())
	await _target_breaks_first(hz)


# The target breaks while the other one is still in the air: it comes down there and hangs nowhere.
func _target_breaks_first(hz: int) -> void:
	for whole in [true, false]:
		await _take(CRASH)
		await _roll(0.0)
		var first := _machine(START + Vector3(12.0, -0.5, -10.0))
		var next := _machine(START + Vector3(-12.0, -0.5, -40.0))
		var beside := _machine(START + Vector3(-14.5, -0.5, -40.0))
		await _wait(0.05)
		_hook(first)
		await _wait(0.05)
		if not whole:
			first.hp = 1.0
			_combat.apply_kit_hit(first, "arc", 50.0, Vector3.UP, {"knock": 0.0, "source": "line", "impact": "arc"})
			await _wait(0.05)
		_player.release_grapple()
		_hook(next)
		await _wait(0.05)
		_player.release_grapple()
		var what := "machine" if whole else "bale"
		_t.eq("the %s is in the air at %d Hz" % [what, hz], _combat.patch.flying().size() + _combat.patch.bales().size(), 1)
		next.remove_from_group("enemy")
		next.free()
		await _wait(1.6)
		_t.check("its target gone, the %s still hits what stands there at %d Hz" % [what, hz], beside.hp < beside.max_hp)
		_t.check("and hangs nowhere at %d Hz" % hz, _combat.patch.pinned().is_empty() and _combat.patch.bales().is_empty())


func _pin(hz: int) -> void:
	await _take(PIN)
	await _roll(25.0)
	var first := _machine(START + Vector3(12.0, -0.5, -20.0))
	var next := _machine(START + Vector3(-12.0, -0.5, -40.0))
	var wall := START + Vector3(20.0, 9.0, -34.0)
	await _wait(0.05)
	_hook(first)
	await _wait(0.05)
	_player.release_grapple()
	_hook(next)
	await _wait(0.05)
	_t.check("two machines do nothing at %d Hz" % hz, _combat.patch.flying().is_empty())
	_player.release_grapple()
	_hook(first)
	await _wait(0.05)
	_player.release_grapple()
	_hook(null, wall)
	await _wait(0.05)
	_player.release_grapple()
	_t.eq("the machine flies to the wall at %d Hz" % hz, _combat.patch.flying(), [first])
	await _wait(1.8)
	_t.eq("hangs there at %d Hz" % hz, _combat.patch.pinned(), [first])
	_t.check("where the hook sat at %d Hz" % hz, first.global_position.distance_to(wall) < 4.0, "%s" % (first.global_position - wall))
	_t.check("and is hurt at %d Hz" % hz, first.hp < first.max_hp)
	await _wait(Weapons.PIN_SECONDS)
	_t.check("then it drops at %d Hz" % hz, _combat.patch.pinned().is_empty() and first.global_position.y < wall.y - 3.0,
		"%.1f" % (first.global_position.y - START.y))
