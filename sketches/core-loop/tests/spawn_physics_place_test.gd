extends SceneTree

# A spawned enemy's body enters the physics space where it stands (combat.gd spawn_enemy).
# Jolt reads a kinematic body moved after it entered as a velocity over the next step, so an
# enemy entered at the world origin and then moved to its spawn point pushed whatever stood at
# the origin along that move: item_fuzz seed 2751 had a miniboss spawned 24 m ahead shove a
# ball rolling there out at 500 m/s (243.9 m/s planar, against the 60 m/s ceiling).
# Every kind the spawner makes, the vault and the Warden (which settle themselves in setup)
# included, is on the physics server where its node stands the moment spawn_enemy returns.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const T := preload("res://tests/support/t.gd")

const BASE_KINDS := ["chaser", "lobber", "miniboss", "vault", "warden"]
# Kinds fleet makes from a roster row's script rather than its SCRIPTS table.
const ROSTER_KINDS := ["jolt_layer", "linker", "boom_tender"]
const FAR := Vector3(37.0, 0.0, -41.0)

var _t := T.new("spawn_physics_place_test")
var _game
var _ticks := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_ticks += 1
	if _ticks == 1:
		var ctx = _game.ctx
		ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		_game.flow.press_start()
		_game.flow.choose_class(0)
		_game.run.set_max_hp(99999.0)
		return false
	if _ticks == 12:
		_check_kinds()
		_reuse_beside_ball.call_deferred()
	return false


func _reuse_beside_ball() -> void:
	var combat = _game.combat
	var slot := Vector3(28.0, 200.0, 0.0)
	var old = combat.spawn_enemy("chaser", slot)
	old.set_hitstop_frozen(true)
	await physics_frame
	await physics_frame
	_game.set_meta("horde_active", true)
	old.take_damage(99999.0)
	await process_frame
	await process_frame
	_game.player.set_frozen(false)
	_game.player.reset_to(slot + Vector3.LEFT * 1.3)
	for i in 3:
		await physics_frame
	var fresh = combat.spawn_enemy("chaser", slot + Vector3.LEFT * 18.0)
	_t.check("The same hull returns across the ball", fresh == old and fresh.global_position.x < _game.player.ball_position().x)
	var server: Transform3D = PhysicsServer3D.body_get_state(fresh.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM)
	_t.check("A recycled body enters at its new position", server.origin.distance_to(fresh.global_position) < 0.01, str(server.origin))
	var peak := 0.0
	for i in 4:
		await physics_frame
		peak = maxf(peak, _game.player.planar_velocity().length())
	_t.check("The departing wreck cannot launch a ball beside it", peak < 1.0, "peak %.2f m/s" % peak)
	quit(_t.verdict())


func _check_kinds() -> void:
	var ctx = _game.ctx
	var kinds: Array = BASE_KINDS.duplicate()
	for kind in Fleet.SCRIPTS.keys() + Fleet.LAZY_SCRIPTS.keys() + ROSTER_KINDS:
		if not kind in kinds and ctx.spawner.fleet.makes(kind):
			kinds.append(kind)
	var bodies := 0
	var misplaced: Array = []
	for kind in kinds:
		var at: Vector3 = ctx.terrain.drop_point(FAR.x, FAR.z, 2.4)
		var enemy: Node3D = ctx.spawner.spawn_enemy(kind, at)
		if not enemy is CollisionObject3D:
			enemy.queue_free()
			continue
		bodies += 1
		var node: Vector3 = enemy.global_position
		var server: Vector3 = PhysicsServer3D.body_get_state((enemy as CollisionObject3D).get_rid(),
			PhysicsServer3D.BODY_STATE_TRANSFORM).origin
		if server.distance_to(node) > 0.01:
			misplaced.append("%s node %s server %s" % [kind, node, server])
		enemy.queue_free()
	_t.check("every spawned body is on the physics server where its node stands", bodies >= BASE_KINDS.size() and misplaced.is_empty(),
		"%d bodies of %d kinds; misplaced %s" % [bodies, kinds.size(), misplaced])

