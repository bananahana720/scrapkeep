extends SceneTree

const Palette := preload("res://src/core/palette.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

# Sable's second turn, both sides, each with both first turns, on a flat floor in the real game.
# - "live fence": a wire joins the last two poles or the last two walls launched from, machines on it are
#   shocked again and again, others are not, and one end alone is no wire;
# - "storm drum": rolling fills it, slowness empties it, the first ram lets all of it go once.
# PLANT --plant-no-turn -> [rolling fills the drum, turn_s_pass at 60 Hz], [rolling fills the drum, turn_s_standing at 60 Hz]: both sides are played without the turn

const SABLE := "pylon_engineer"
const STANDING := "turn_s_standing"
const PASS := "turn_s_pass"
const FENCE := "turn_s_fence"
const DRUM := "turn_s_drum"
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("craft_turn_sable_two_test")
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
	var def: Resource = ClassDef.by_id(SABLE)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(SABLE)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("Sable is owed two turns in world 3", CraftTurns.due(SABLE, 3), 2)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for first in [STANDING, PASS]:
			await _fence(hz, first)
			await _drum(hz, first)
	Engine.physics_ticks_per_second = rate
	_near_the_camera()
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _take(first: String, turn: String) -> void:
	_player.tree.restore_turns([] if T.plant_active("--plant-no-turn") else [first, turn])
	_source.hold = {}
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


func _fence(hz: int, first: String) -> void:
	var named := "%s at %d Hz" % [first, hz]
	await _take(first, FENCE)
	_combat.sable.reset()
	_combat.poles.fold()
	await _roll(0.0)
	var a := START + Vector3(-20.0, -1.0, -60.0)
	var b := START + Vector3(20.0, -1.0, -60.0)
	for end in [a, b]:
		_t.check("one end is no wire, %s" % named, _combat.sable.fence().is_empty())
		if first == STANDING:
			_combat.poles.stand(end, Vector3.UP)
		else:
			_combat.sable.launched_from(end + Vector3.UP * 6.0)
	var on := _machine(START + Vector3(0.0, -0.5, -60.0))
	var off := _machine(START + Vector3(0.0, -0.5, -48.0))
	await _wait(0.2)
	_t.eq("two ends are one, %s" % named, _combat.sable.fence().size(), 2)
	_t.check("and the wire is seen, %s" % named, _combat.sable.wire_shown())
	_t.eq("the strip under it is the cream of a strike, %s" % named, _player.indicator.shapes.get("sable_fence", {}).get("color"), Palette.LEDGER_CREAM)
	var once: float = on.max_hp - on.hp
	_t.check("a machine on it is shocked, %s" % named, once > 0.0)
	await _wait(Weapons.FENCE_TICK * 2.0)
	_t.check("and again while it stays, %s" % named, on.max_hp - on.hp > once * 1.9, "%.1f after %.1f" % [on.max_hp - on.hp, once])
	_t.eq("one beside it is not, %s" % named, off.hp, off.max_hp)
	_combat.poles.fold()
	_combat.sable.reset()
	await _wait(0.1)
	_t.check("no ends, no wire, %s" % named, not _combat.sable.wire_shown())
	if first == STANDING:
		_combat.poles.throw(START, Vector3.FORWARD)
		await _wait(0.25)
		_combat.poles.throw(START, Vector3.RIGHT)
		_t.eq("two quick throws are two poles, %s" % named, _combat.poles.nodes.size(), 2)


func _drum(hz: int, first: String) -> void:
	var named := "%s at %d Hz" % [first, hz]
	await _take(first, DRUM)
	_combat.sable.reset()
	await _roll(35.0)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	await _wait(1.0)
	var part: float = _combat.sable.charge()
	_t.check("rolling fills the drum, %s" % named, part > 0.2 and part < 0.8, "%.2f" % part)
	await _wait(3.5)
	_t.check("up to full, %s" % named, is_equal_approx(_combat.sable.charge(), 1.0), "%.2f" % _combat.sable.charge())
	_t.check("and a full one crackles, %s" % named, _combat.effects.live_mark_count() > 1)
	var ahead: Vector3 = _player.ball_position() + Vector3(0.0, 0.5, -14.0)
	_machine(ahead)
	var beside := _machine(ahead + Vector3(8.0, 0.0, 0.0))
	await _wait(0.8)
	_t.check("the hit reaches one that was not touched, %s" % named, beside.hp < beside.max_hp)
	_t.check("and empties the drum, %s" % named, _combat.sable.charge() < 0.5, "%.2f" % _combat.sable.charge())
	_source.hold = {"move": Vector2(0.0, 1.0)}
	await _roll(35.0)
	await _wait(1.5)
	_source.hold = {}
	await _roll(0.0)
	await _wait(Weapons.DRUM_RUNS_OUT + 0.2)
	_t.eq("an empty one is quiet, %s" % named, _combat.effects.live_mark_count(), 0)
	_t.check("standing still it runs out, %s" % named, is_zero_approx(_combat.sable.charge()), "%.2f" % _combat.sable.charge())


# A pole that stands in the camera is not drawn. Between the two distances it stays as it is.
func _near_the_camera() -> void:
	_combat.poles.fold()
	var pole = _combat.poles.stand(START, Vector3.UP)
	var camera := root.get_camera_3d()
	var seen := []
	for gap in [9.0, 7.0, 5.0, 7.0, 9.0]:
		pole.global_position = camera.global_position + Vector3(gap, 1.0, 0.0)
		_combat.poles.step(0.01)
		seen.append(pole.visible)
	_t.eq("a pole near the camera does not flicker", seen, [true, true, false, false, true])
	_combat.poles.fold()
