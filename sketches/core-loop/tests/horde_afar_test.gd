# smoke: fixed-fps=90
extends SceneTree

# Rule: a machine that is drawn in full takes every third step when it is far from the ball, and that one three times as
# long. So it keeps its look, its walls and its pace. Near the ball, or with few others about, it takes every step.

const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const Game := preload("res://src/game.gd")
const HordeSoA := preload("res://src/combat/horde_soa.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# Level round the place where the ball comes in.
const STAGE := 2
# Degrees in one step.
const ROCKS_AT_MOST := 4.0

var _t := T.new("horde_afar_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Without a screen no machine is drawn walking, unless asked.
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_game.world.director.paused = true
	for tick in 120:
		await physics_frame
	for few in [true, false]:
		await _case(few)
	await _too_few()
	_game.free()
	await process_frame
	quit(_t.verdict())


func _on_ground(at: Vector3) -> Vector3:
	at.y = _game.world.terrain.height(at.x, at.z) + 1.5
	return at


# How the body stands on its wheels.
func _pose_of(skeleton: Skeleton3D) -> Quaternion:
	return skeleton.get_bone_pose_rotation(0)


func _place(enemy: Enemy, at: Vector3) -> void:
	enemy.global_position = _on_ground(at)


func _clear() -> void:
	for e in get_nodes_in_group("enemy"):
		_game.combat.spatial_hash.remove(e)
		e.free()
	await physics_frame


func _case(few: bool) -> void:
	await _clear()
	var here: Vector3 = _game.player.shown_position()
	var name := "small crowd" if few else "big crowd"
	var leader := _game.combat.spawn_enemy("foreman", _on_ground(here + Vector3.FORWARD * 100.0)) as Enemy
	var boss := _game.combat.spawn_enemy("miniboss", _on_ground(here + Vector3.FORWARD * 110.0)) as Enemy
	var walkers := []
	for side in [-1.0, 1.0]:
		var elite := _game.combat.spawn_enemy("hooker", _on_ground(here + Vector3(20.0 * side, 1.0, -105.0))) as Enemy
		elite.apply_elite_cue(EliteAffixes.for_world(1, 0))
		walkers.append(elite)
	for i in 10 if few else 28:
		_game.combat.spawn_enemy("chaser", _on_ground(here + Vector3.FORWARD.rotated(Vector3.UP, 0.2 * i) * 30.0))
	for tick in 40:
		await physics_frame
	_t.check("%s: a leader far off takes no full step" % name, leader.is_afar() and not leader.is_physics_processing(), str(leader.lod_tier))
	_t.check("%s: it keeps its look and its walls" % name, leader.lod_tier == Enemy.LodTier.NEAR and not leader.is_proxy_rendered())
	_t.check("%s: a boss far off keeps every step" % name, boss.is_physics_processing() and not boss.is_afar())
	for tick in 60:
		await physics_frame
	var starts := walkers.map(func(e): return e.global_position)
	var drawn := walkers.map(func(e): return e.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D)
	var poses := drawn.map(_pose_of)
	var jerk := 0.0
	for tick in 90:
		await physics_frame
		for i in drawn.size():
			var pose := _pose_of(drawn[i])
			jerk = maxf(jerk, rad_to_deg(pose.angle_to(poses[i])))
			poses[i] = pose
	_t.check("%s: its drawing rocks evenly from step to step" % name, jerk > 0.01 and jerk < ROCKS_AT_MOST, "%.2f degrees" % jerk)
	var paces := []
	for i in walkers.size():
		paces.append(starts[i].distance_to(walkers[i].global_position) / walkers[i].walk_speed)
	_t.check("%s: a far elite walks at its own pace" % name, walkers.all(func(e): return e.is_afar()) and paces.max() > 0.9 and paces.max() < 1.1, str(paces))
	_place(leader, here + Vector3.FORWARD * (HordeSoA.AFAR_M + HordeSoA.AFAR_BACK_M) * 0.5)
	for tick in 20:
		await physics_frame
	_t.check("%s: between the two distances it stays as it was" % name, leader.is_afar())
	_place(leader, here + Vector3.FORWARD * (HordeSoA.AFAR_BACK_M - 15.0))
	for tick in 20:
		await physics_frame
	_t.check("%s: near the ball it is itself again" % name, not leader.is_afar() and leader.is_physics_processing() and leader.lod_tier == Enemy.LodTier.NEAR)


func _too_few() -> void:
	await _clear()
	var here: Vector3 = _game.player.shown_position()
	var leader := _game.combat.spawn_enemy("foreman", _on_ground(here + Vector3.FORWARD * 100.0)) as Enemy
	var others := []
	for i in 10:
		others.append(_game.combat.spawn_enemy("chaser", _on_ground(here + Vector3.FORWARD.rotated(Vector3.UP, 0.2 * i) * 30.0)))
	for tick in 20:
		await physics_frame
	var was: bool = leader.is_afar()
	for e in others:
		_game.combat.spatial_hash.remove(e)
		e.free()
	for tick in 10:
		await physics_frame
	_t.check("the last ones left take every step", was and not leader.is_afar() and leader.is_physics_processing())
