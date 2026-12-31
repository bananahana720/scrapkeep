extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Sticky := preload("res://src/combat/sticky.gd")
const T := preload("res://tests/support/t.gd")

# Kest's first turn, both sides, on a flat floor in the real game.
# - "ride the blast": a tap throws the ball on along its own way, on the floor and in the air, never
#   slower and never past the launch ceiling, at 60, 90 and 120 Hz, and it hurts machines less;
# - "wait for it": no charge goes off by fuse, by touch or by being one too many, a machine carries
#   the one it touches, and the line sets all of them off in a roll, wherever they are.
# PLANT --plant-no-turn -> [five charges lie out], [in the air: one tap, one throw at 60 Hz]: both sides are played without the turn

const KEST := "demolitions_caster"
const RIDE := "turn_k_ride"
const WAIT := "turn_k_wait"
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("craft_turn_kest_test")
var _game
var _player
var _combat
var _source := Intent.Scripted.new()
var _blasts: Array = []
var _throws := 0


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
	var def: Resource = ClassDef.by_id(KEST)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(KEST)
	_game.events.sticky_detonated.connect(func(at: Vector3, _crit: bool): _blasts.append(at))
	_game.events.rocket_jumped.connect(func(_at: Vector3, _speed: float): _throws += 1)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("Kest is owed a turn in world 2", CraftTurns.due(KEST, 2), 1)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _ride(hz)
	Engine.physics_ticks_per_second = rate
	await _hurt()
	await _wait_for_it()
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _take(turn: String) -> void:
	_player.tree.restore_turns([] if T.plant_active("--plant-no-turn") else [turn])
	_source.hold = {}
	await _wait(0.2)
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_combat.sticky.clear()
	_player.chain.reset()
	_player.abilities.refill()
	_player.abilities.selected = "weapon"
	_blasts.clear()
	_throws = 0


func _machine(kind: String, at: Vector3) -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy(kind, at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.set_physics_process(false)
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _roll(speed: float) -> void:
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await physics_frame
	_player.set_velocity_now(Vector3.FORWARD * speed)
	_player.state.velocity = Vector3.FORWARD * speed
	await physics_frame


func _click(held: float) -> void:
	_source.press = {"fire_pressed": true, "fire_held": true}
	_source.hold = {"fire_held": true}
	await _wait(held)
	_source.hold = {}
	_source.press = {"fire_released": true}
	await physics_frame


func _tap_thrown(hz: int, what: String) -> void:
	var before: Vector3 = _player.state.velocity
	var throws := _throws
	await _click(0.08)
	for i in 3:
		await physics_frame
	var after: Vector3 = _player.state.velocity
	_t.eq("%s: one tap, one throw at %d Hz" % [what, hz], _throws - throws, 1)
	_t.check("%s: faster along its way at %d Hz" % [what, hz], -after.z >= -before.z + 3.0, "%s, then %s" % [before, after])
	_t.check("%s: not steered at %d Hz" % [what, hz], absf(after.x) < 0.5, "%s" % after)


func _ride(hz: int) -> void:
	await _take(RIDE)
	await _roll(30.0)
	await _tap_thrown(hz, "on the floor")
	_t.check("off the floor at %d Hz" % hz, _player.state.velocity.y > 1.0, "%s" % _player.state.velocity)
	await _wait(0.7)
	_player.set_velocity_now(Vector3(0.0, 0.0, -30.0))
	_player.reset_to(START + Vector3.UP * 30.0)
	await physics_frame
	_player.set_velocity_now(Vector3(0.0, -4.0, -30.0))
	await physics_frame
	await _tap_thrown(hz, "in the air")
	await _wait(0.7)
	await _roll(Augments.LAUNCH_CEILING + 5.0)
	var before: float = -_player.state.velocity.z
	await _click(0.05)
	await physics_frame
	var after: float = -_player.state.velocity.z
	_t.check("past the ceiling a blast adds nothing and takes nothing at %d Hz" % hz, absf(after - before) < 1.5, "%.1f, then %.1f" % [before, after])
	await _wait(0.7)


func _hurt() -> void:
	var lost := []
	for turn in ["", RIDE]:
		await _take(turn)
		_player.tree.restore_turns([] if turn == "" or T.plant_active("--plant-no-turn") else [turn])
		var target := _machine("chaser", START + Vector3(0.0, 0.0, -12.0))
		await physics_frame
		_combat.detonate_charge({"pos": target.global_position, "radius": 3.0, "damage": 100.0, "crit": false})
		lost.append(100000.0 - target.hp)
	_t.check("a ridden blast hurts less", lost[1] < lost[0] * 0.75 and lost[1] > 0.0, "%s" % [lost])


func _wait_for_it() -> void:
	await _take(WAIT)
	await _roll(0.0)
	var walker := _machine("chaser", START + Vector3(0.0, 0.0, -300.0))
	for i in 5:
		await _click(0.3)
		await _wait(0.75)
	await _wait(2.5)
	var lying: int = _combat.sticky.live().size()
	_t.eq("five charges lie out", lying, 5)
	_t.eq("none went off alone", _blasts.size(), 0)
	if lying == 0:
		return
	var spot: Vector3 = _combat.sticky.live()[0]["pos"]
	walker.global_position = spot + Vector3.UP * 0.5
	await _wait(0.2)
	_t.eq("a touch does not set one off", _blasts.size(), 0)
	walker.global_position = START + Vector3(25.0, 0.0, 25.0)
	await _wait(0.2)
	var carried: Array = _combat.sticky.live().filter(func(c): return c["pos"].distance_to(walker.global_position) < 3.0)
	_t.check("the machine carries what it touched", not carried.is_empty(), "%d" % carried.size())
	var hp: float = walker.hp
	_player.abilities.selected = "special"
	await _wait(0.1)
	await _click(0.1)
	_player.abilities.selected = "weapon"
	await _wait(0.03)
	var early := _blasts.size()
	await _wait(0.6)
	_t.eq("one press sets all off", _blasts.size(), 5)
	_t.check("as a roll, not in one tick", early < 5, "%d at first" % early)
	_t.check("also the one carried away behind the ball", walker.hp < hp, "%.1f" % (hp - walker.hp))
	_t.eq("nothing is left lying", _combat.sticky.live().size(), 0)
	await _called_is_no_snap()
	_blasts.clear()
	for i in Sticky.WAIT_LIVE + 2:
		_combat.sticky.throw(START, START + Vector3(5.0 + i, -1.0, 0.0), 11.0, 3.0, 1.2, false)
	await _wait(1.4)
	_t.eq("one too many is lifted, not blown", _blasts.size(), 0)
	_t.eq("and no more lie out than may", _combat.sticky.live().size(), Sticky.WAIT_LIVE)


# A called charge is worth what it carries. The snap's bonus is for a throw inside the snap window.
func _called_is_no_snap() -> void:
	var target := _machine("chaser", START + Vector3(30.0, 0.0, -30.0))
	await physics_frame
	var worth := []
	for snapped in [false, true]:
		var hp: float = target.hp
		_combat.detonate_charge({"pos": target.global_position, "radius": 3.0, "damage": 100.0, "crit": false}, snapped)
		worth.append(hp - target.hp)
	var before: float = target.hp
	_combat.sticky.throw(target.global_position + Vector3.UP * 2.0, target.global_position, 100.0, 3.0, 1.2, false)
	await _wait(1.0)
	_combat.sticky.call_all(target.global_position)
	await _wait(0.6)
	var called: float = before - target.hp
	_t.check("called, a charge gets no snap bonus", called > 0.0 and called < worth[0] * 1.05 and worth[1] > worth[0] * 1.2,
		"called %.1f, plain %.1f, snapped %.1f" % [called, worth[0], worth[1]])
	target.queue_free()
