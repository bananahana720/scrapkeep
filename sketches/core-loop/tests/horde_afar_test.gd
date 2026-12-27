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
		await _comes_back(few)
	await _too_few()
	await _crowd_changes()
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
	var spots := starts.duplicate()
	var leap := 0.0
	for tick in 90:
		await physics_frame
		for i in drawn.size():
			leap = maxf(leap, spots[i].distance_to(walkers[i].global_position) * Engine.physics_ticks_per_second / walkers[i].walk_speed)
			spots[i] = walkers[i].global_position
			var pose := _pose_of(drawn[i])
			jerk = maxf(jerk, rad_to_deg(pose.angle_to(poses[i])))
			poses[i] = pose
	_t.check("%s: its drawing rocks evenly from step to step" % name, jerk > 0.01 and jerk < ROCKS_AT_MOST, "%.2f degrees" % jerk)
	_t.check("%s: it glides and never leaps" % name, leap > 0.9 and leap < 1.2, "%.2f of a step" % leap)
	var paces := []
	for i in walkers.size():
		paces.append(starts[i].distance_to(walkers[i].global_position) / walkers[i].walk_speed)
	_t.check("%s: a far elite walks at its own pace" % name, walkers.all(func(e): return e.is_afar()) and paces.max() > 0.9 and paces.max() < 1.1, str(paces))
	_place(leader, here + Vector3.FORWARD * (HordeSoA.AFAR_M + HordeSoA.AFAR_BACK_M) * 0.5)
	for tick in 20:
		await physics_frame
	_t.check("%s: between the two distances it stays as it was" % name, leader.is_afar())
	# Between the two distances nobody sends it off again, so it has to go on by itself. Soon it stops to strike.
	_place(walkers[0], here + Vector3.FORWARD * (HordeSoA.AFAR_M - 2.0))
	for tick in 60:
		await physics_frame
	var stood: Vector3 = walkers[0].global_position
	var slept: bool = walkers[0].is_afar()
	walkers[0].apply_elite_cue(EliteAffixes.for_world(1, 1))
	for tick in 60:
		await physics_frame
	var walked := stood.distance_to(walkers[0].global_position)
	_t.check("%s: one that gets another badge far off walks on" % name, slept and walked > 0.3, "%.2f m" % walked)
	_place(leader, here + Vector3.FORWARD * (HordeSoA.AFAR_BACK_M - 15.0))
	for tick in 20:
		await physics_frame
	_t.check("%s: near the ball it is itself again" % name, not leader.is_afar() and leader.is_physics_processing() and leader.lod_tier == Enemy.LodTier.NEAR)


# It walks in by itself. Nothing but its place tells that it is near again, and no change-over shows on its drawing.
func _comes_back(few: bool) -> void:
	await _clear()
	# The crowd bites, and a lost run stops everybody.
	_game.run.hp = 9999.0
	var name := "small crowd" if few else "big crowd"
	var home: Vector3 = _game.player.shown_position()
	var elite := _game.combat.spawn_enemy("hooker", _on_ground(home + Vector3.FORWARD * 55.0)) as Enemy
	elite.apply_elite_cue(EliteAffixes.for_world(1, 0))
	for i in 12 if few else 34:
		var other = _game.combat.spawn_enemy("chaser", _on_ground(home + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 34.0) * 35.0))
		other.hp = 1e7
	for tick in 90:
		_game.player.reset_to(home, Vector3.ZERO)
		await physics_frame
	var off := home + Vector3.BACK * 22.0
	var skeleton: Skeleton3D = elite.machine.skeleton
	var pose := _pose_of(skeleton)
	var jerk := 0.0
	var was_afar := false
	var back_at := 0.0
	for tick in 450:
		_game.player.reset_to(off, Vector3.ZERO)
		await physics_frame
		var now := _pose_of(skeleton)
		jerk = maxf(jerk, rad_to_deg(now.angle_to(pose)))
		pose = now
		if was_afar and not elite.is_afar():
			back_at = elite.global_position.distance_to(off)
		was_afar = elite.is_afar()
	_t.check("%s: one that walks in takes every step again at its distance" % name, absf(back_at - HordeSoA.AFAR_BACK_M) < 0.5, "%.2f m" % back_at)
	_t.check("%s: neither change-over jerks its drawing" % name, jerk > 0.01 and jerk < ROCKS_AT_MOST, "%.2f degrees" % jerk)
	_place(elite, home + Vector3.FORWARD * (HordeSoA.AFAR_M + 20.0))
	for tick in 90:
		_game.player.reset_to(home, Vector3.ZERO)
		await physics_frame
	var from := elite.global_position
	var afar := elite.is_afar()
	var drawn := 0.0
	elite.knock(Vector3.BACK, 12.0 * elite.weight)
	for tick in 60:
		_game.player.reset_to(home, Vector3.ZERO)
		await physics_frame
		drawn += absf(elite.machine.drawn_speed()) / Engine.physics_ticks_per_second
	var went := from.distance_to(elite.global_position)
	_t.check("%s: one that is knocked far off is drawn as fast as it goes" % name, afar and went > 2.0 and absf(drawn - went) < went * 0.15, "%.2f of %.2f m" % [drawn, went])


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


# While it is far off the crowd dies away, comes back and dies away again. It walks on evenly and its drawing stays calm.
func _crowd_changes() -> void:
	await _clear()
	_game.run.hp = 9999.0
	var home: Vector3 = _game.player.shown_position()
	var elite := _game.combat.spawn_enemy("hooker", _on_ground(home + Vector3.FORWARD * 115.0)) as Enemy
	elite.apply_elite_cue(EliteAffixes.for_world(1, 0))
	var others := []
	for size in [12, 6, 34, 6]:
		var before: int = others.size()
		while others.size() > size:
			var e = others.pop_back()
			_game.combat.spatial_hash.remove(e)
			e.free()
		while others.size() < size:
			var e = _game.combat.spawn_enemy("chaser", _on_ground(home + Vector3.FORWARD.rotated(Vector3.UP, TAU * others.size() / 34.0) * 35.0))
			e.hp = 1e7
			others.append(e)
		var pose := _pose_of(elite.machine.skeleton)
		var at := elite.global_position
		var jerk := 0.0
		var least := INF
		var most := 0.0
		for tick in 60:
			_game.player.reset_to(home, Vector3.ZERO)
			await physics_frame
			var now := _pose_of(elite.machine.skeleton)
			jerk = maxf(jerk, rad_to_deg(now.angle_to(pose)))
			pose = now
			var paces: float = at.distance_to(elite.global_position) * Engine.physics_ticks_per_second / elite.walk_speed
			at = elite.global_position
			least = minf(least, paces)
			most = maxf(most, paces)
		if before > 0:
			var name := "the crowd goes from %d to %d" % [before, size]
			_t.check("%s: a far one walks on evenly" % name, least > 0.9 and most < 1.1 and elite.is_afar() == (size > 6), "%.2f to %.2f of a step" % [least, most])
			_t.check("%s: its drawing does not twitch" % name, jerk > 0.001 and jerk < ROCKS_AT_MOST, "%.2f degrees" % jerk)
