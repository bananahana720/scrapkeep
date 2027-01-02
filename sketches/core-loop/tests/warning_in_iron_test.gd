# smoke: fixed-fps=90
extends SceneTree
# guards: src/combat/enemy.gd _settle_in_iron

# In a crowd most machines decide only now and then (horde_soa.gd). The player must not feel that in an attack: one of
# many strikes as well as one alone, and its warning is never shorter.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const T := preload("res://tests/support/t.gd")

const KINDS := ["chaser"]
const MANY := 12
const ASIDE_M := 14.0
const LONG_S := 12.0
const ROLLS_MPS := 9.0
# One step of the slowest rate counts as none.
const SAME_S := 0.018

var _t := T.new("warning_in_iron_test")
var _game: Game
var _began := {}
var _took := {}


@warning_ignore_start("integer_division", "unsafe_method_access", "unsafe_property_access")
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	# A run that nobody plays has no peace at its start.
	_game.bot_driven = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, _game.ctx.terrain.entry_heading(1) * ROLLS_MPS, false)
	while not _game.player.state.grounded or _game.player.planar_velocity().length() < 2.0:
		await physics_frame
	_game.world.director.paused = true
	_clear()
	var at: Vector3 = _game.player.ball_position()
	var way: Vector3 = _game.player.planar_velocity().normalized() * ROLLS_MPS
	for kind: String in KINDS:
		var alone: Dictionary = await _warnings(kind, 1, at, way)
		var crowd: Dictionary = await _warnings(kind, MANY, at, way)
		var _alone: bool = _t.check("%s strikes alone" % kind, not alone.is_empty())
		var _crowded: bool = _t.check("%s strikes in a crowd too" % kind, not crowd.is_empty())
		for row: String in crowd:
			if alone.has(row):
				var _long: bool = _t.check("%s %s: the warning is no shorter in a crowd" % [kind, row], crowd[row] >= alone[row] - SAME_S,
					"%.3f s, alone %.3f s" % [crowd[row], alone[row]])
	await _comes_near_in_iron(at, way)
	_game.free()
	quit(_t.verdict())


# Without its Warden a park counts as won, and then nobody strikes.
func _clear() -> void:
	for enemy: Node in get_nodes_in_group("enemy"):
		if enemy.kind != "warden":
			enemy.free()


# One of the outer ranks walks through what stands on the land. It warns there, and then turns near inside iron.
func _comes_near_in_iron(at: Vector3, way: Vector3) -> void:
	var lasted := []
	for iron: bool in [false, true]:
		_took.clear()
		var spot := at + way.normalized() * ASIDE_M
		var enemy: Enemy = _game.combat.spawn_enemy("ramp_flipper", _game.ctx.terrain.drop_point(spot.x, spot.z, 1.6))
		enemy.hp = 1000000.0
		var _joined: int = enemy.attack_phase.connect(_told)
		var block: StaticBody3D = null
		for i in roundi(LONG_S * Engine.physics_ticks_per_second):
			await physics_frame
			_hold_ball(at, way)
			if iron and block == null and enemy.is_telegraphing():
				enemy.set_lod_tier(Enemy.LodTier.MID)
				block = _block(enemy.global_position + Vector3.BACK * 0.6)
				await physics_frame
				_hold_ball(at, way)
				enemy.set_lod_tier(Enemy.LodTier.NEAR)
			if not _took.is_empty():
				break
		if block != null:
			var _stood: bool = _t.check("the iron stood in a machine that warned", enemy.iron_exit.inside or enemy.global_position.distance_to(block.global_position) > 0.7)
			block.free()
		lasted.append(_took.values().min() if not _took.is_empty() else INF)
		_clear()
		await physics_frame
	var _same: bool = _t.check("one that turns near inside iron strikes when its warning said", absf(lasted[1] - lasted[0]) <= SAME_S, "%.3f s, in the open %.3f s" % [lasted[1], lasted[0]])


func _block(at: Vector3) -> StaticBody3D:
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 6.0, 4.0)
	var shape := CollisionShape3D.new()
	shape.shape = box
	var body := StaticBody3D.new()
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
	return body


func _hold_ball(at: Vector3, way: Vector3) -> void:
	_game.player.reset_to(at, way)
	_game.run.hp = _game.run.max_hp


# The shortest warning of each attack of `many` machines round a ball that rolls in one place.
func _warnings(kind: String, many: int, at: Vector3, way: Vector3) -> Dictionary:
	_began.clear()
	_took.clear()
	for i in many:
		var spot := at + way.normalized().rotated(Vector3.UP, TAU * i / many) * (ASIDE_M + i % 2)
		var enemy: Enemy = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(spot.x, spot.z, 1.6))
		enemy.hp = 1000000.0
		var _joined: int = enemy.attack_phase.connect(_told)
	for i in roundi(LONG_S * Engine.physics_ticks_per_second):
		await physics_frame
		_hold_ball(at, way)
	_clear()
	await physics_frame
	return _took.duplicate()


func _told(facts: Dictionary) -> void:
	var now := Engine.get_physics_frames()
	if facts.phase == Enemy.PHASE_WINDUP:
		_began[facts.instance] = now
	elif facts.phase == Enemy.PHASE_STRIKE and _began.has(facts.instance):
		var lasted := float(now - int(_began[facts.instance])) / Engine.physics_ticks_per_second
		_took[facts.row] = minf(lasted, _took.get(facts.row, INF))
