extends SceneTree

const MachineShadow := preload("res://src/core/machine_shadow.gd")
const SalvageCast := preload("res://src/combat/salvage_cast.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Director := preload("res://src/world/director.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const SfxBudget := preload("res://src/presentation/sfx_budget.gd")
const T := preload("res://tests/support/t.gd")

const PACK_ORDER := ["grounded", "strung", "netted", "rebound", "reeled", "wobble", "flung", "cupped"]

var _t := T.new("enemy_draw_tally")
var _game
var _spawned: Array[Node3D] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await process_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	for _i in 15:
		await physics_frame

	var home: Vector3 = _game.ctx.terrain.beacon_point(1) + Vector3(0.0, 0.0, 22.0)
	var ball: Vector3 = _game.ctx.terrain.drop_point(home.x, home.z, 2.4)
	_game.player.reset_to(ball)
	_clear_existing_enemies()
	await process_frame

	_spawn_horde(25, ball)
	for _i in 8:
		await physics_frame

	var tally := _count_enemy_draws()
	print("ENEMY_DRAW_TALLY ", JSON.stringify(tally))
	var extra_kinds := {}
	for e in get_nodes_in_group("enemy"):
		if not (e in _spawned):
			var ek := String(e.get("kind")) if "kind" in e else String(e.name)
			extra_kinds[ek] = int(extra_kinds.get(ek, 0)) + 1
	if not extra_kinds.is_empty():
		print("EXTRA_ENEMIES ", JSON.stringify(extra_kinds))
	_t.eq("100 live mobs spawned", int(tally["live_mobs"]), 100)
	_t.eq("Dense pack fills all 24 near slots", int(tally["near_mobs"]), 24)
	_t.eq("All 24 near fighters have a live collision shape and a visible rig", int(tally["near_fighters"]), 24)
	_t.check("Enemy draws < 120 on 100 mobs", int(tally["total_enemy_draws"]) < 120,
		"draws=%d (nodes=%d, proxy=%d)" % [int(tally["total_enemy_draws"]), int(tally["node_draws"]), int(tally["proxy_draws"])])

	# Verify SpatialHash parity against brute-force radius query
	var near_hash: Array = _game.combat.spatial_hash.query_radius(ball, 20.0, 0.0)
	var near_brute: Array = []
	for e in get_nodes_in_group("enemy"):
		if is_instance_valid(e) and not e.is_queued_for_deletion() and not e.is_dead():
			var d2 := Vector2(e.global_position.x - ball.x, e.global_position.z - ball.z).length_squared()
			if d2 <= 400.0:
				near_brute.append(e)
	_t.eq("SpatialHash query_radius matches brute-force count", near_hash.size(), near_brute.size())

	# Verify HordePool enemy recycle, status rig pooling, and pooled DeathScatter
	var chaser: Node3D = _game.ctx.spawner.spawn_enemy("chaser", ball + Vector3(5.0, 0.0, 0.0))
	await physics_frame
	chaser.set_diegetic_status("slag", true)
	chaser.set_diegetic_status("frost", true)
	await physics_frame
	var had_rig: bool = chaser.status_rig() != null
	var tags := {"yard_crew": true, "pack_seq": 987, "elite_pack": true, "hazard_struck": true,
		"armour_read": "cracked", "panel_reel_at": 0.5, "sandbox_slot": true}
	for key in tags:
		chaser.set_meta(key, tags[key])
	chaser.take_damage(chaser.hp + 10.0)
	await physics_frame
	_t.check("Status rig and chaser recycled into HordePool on death",
		had_rig and _game.combat.horde_pool.pooled_enemy_count("chaser") >= 1 and _game.combat.horde_pool.pooled_status_rig_count() >= 1,
		"pooled_chaser=%d pooled_rigs=%d" % [_game.combat.horde_pool.pooled_enemy_count("chaser"), _game.combat.horde_pool.pooled_status_rig_count()])
	var reacquired: Node3D = _game.ctx.spawner.spawn_enemy("chaser", ball + Vector3(6.0, 0.0, 0.0))
	_t.check("Re-acquired pooled chaser reuses existing instance cleanly",
		reacquired == chaser and not reacquired.is_dead() and reacquired.is_in_group("enemy"))
	if is_instance_valid(reacquired):
		_spawned.append(reacquired)
		var left := tags.keys().filter(func(key): return reacquired.has_meta(key))
		_t.eq("A new life carries no old crew, hazard or hit credit", left, [])

	# Verify SfxBudget caps threat voices at THREAT_HARD_CAP while protecting <= 10
	var sfx := SfxBudget.new()
	var playing := {}
	var is_playing := func(id: int) -> bool: return playing.has(id)
	var evicted_count := 0
	for id in range(1, 25):
		var ev := sfx.reserve("threat", is_playing)
		for old_id in ev:
			playing.erase(old_id)
			evicted_count += 1
		playing[id] = true
		sfx.record("threat", id)
	_t.check("SfxBudget caps threat voices cleanly",
		sfx.live_ids("threat").size() <= SfxBudget.THREAT_HARD_CAP and evicted_count > 0,
		"live=%d evicted=%d cap=%d" % [sfx.live_ids("threat").size(), evicted_count, SfxBudget.THREAT_HARD_CAP])

	_reset()
	await process_frame
	quit(_t.verdict())


func _clear_existing_enemies() -> void:
	for enemy in get_nodes_in_group("enemy"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemy")
			if _game.combat != null:
				_game.combat.spatial_hash.remove(enemy)
			enemy.queue_free()
	if _game.combat != null:
		_game.combat.horde_pool.clear()
		_game.combat.spatial_hash.clear()


func _spawn_horde(total_packs: int, ball: Vector3) -> void:
	var terrain = _game.ctx.terrain
	var swarm_racks := 0
	for i in total_packs:
		var row: Dictionary = Director.PACKS[PACK_ORDER[i % PACK_ORDER.size()]]
		var ring := i / 12
		var count_in_ring := mini(12, total_packs - ring * 12)
		var angle := TAU * float(i % 12) / float(maxi(count_in_ring, 1)) + float(ring) * 0.25
		var radius := 15.0 + 7.0 * float(ring)
		var centre := ball + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var kinds: Array = []
		if i < 22:
			var fourth := "chaser"
			if i % 10 == 1 and swarm_racks < 2:
				fourth = "swarm_remnant"
				swarm_racks += 1
			kinds = [row["controller"], row["punisher"], "chaser", fourth]
		elif i == 22:
			kinds = [row["controller"], row["punisher"]]
		else:
			continue
		for k in kinds.size():
			var spot := centre + Vector3.RIGHT * (float(k) - 1.5) * 2.2
			var at: Vector3 = terrain.drop_point(spot.x, spot.z, 2.4)
			var enemy: Node3D = _game.ctx.spawner.spawn_enemy(String(kinds[k]), at)
			if enemy != null:
				_spawned.append(enemy)


func _count_enemy_draws() -> Dictionary:
	var live_mobs := 0
	var near_mobs := 0
	var near_fighters := 0
	var mid_mobs := 0
	var far_mobs := 0
	var node_draws := 0
	for enemy in get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		live_mobs += 1
		var draws := _enemy_surfaces(enemy) if enemy is Node3D and enemy.is_visible_in_tree() else 0
		node_draws += draws
		var tier := int(enemy.get("lod_tier")) if "lod_tier" in enemy else 0
		if tier == EnemyBase.LodTier.NEAR:
			near_mobs += 1
			if draws > 0 and enemy is EnemyBase and not enemy.is_proxy_rendered() and _has_collision(enemy):
				near_fighters += 1
		elif tier == EnemyBase.LodTier.MID:
			mid_mobs += 1
		else:
			far_mobs += 1
	for batch in get_nodes_in_group(SalvageCast.TreadBatch.GROUP):
		if batch.is_visible_in_tree():
			node_draws += _geometry_surfaces(batch)
	var proxy_draws: int = _game.combat.horde_pool.far_proxy_draw_count()
	return {
		"live_mobs": live_mobs,
		"near_mobs": near_mobs,
		"near_fighters": near_fighters,
		"mid_mobs": mid_mobs,
		"far_mobs": far_mobs,
		"node_draws": node_draws,
		"proxy_draws": proxy_draws,
		"total_enemy_draws": node_draws + proxy_draws,
	}


func _has_collision(enemy: EnemyBase) -> bool:
	if not enemy.get_collision_layer_value(3) or not enemy.get_collision_mask_value(1):
		return false
	for owner_id in enemy.get_shape_owners():
		if not enemy.is_shape_owner_disabled(owner_id) and enemy.shape_owner_get_shape_count(owner_id) > 0:
			return true
	return false


func _enemy_surfaces(enemy: Node) -> int:
	var n := 0
	for node in enemy.find_children("*", "GeometryInstance3D", true, false):
		var geo := node as GeometryInstance3D
		if not geo.is_visible_in_tree():
			continue
		n += _geometry_surfaces(geo)
	return n


func _geometry_surfaces(geo: GeometryInstance3D) -> int:
	var n := 0
	var mesh: Mesh = null
	if geo is MeshInstance3D:
		mesh = (geo as MeshInstance3D).mesh
	elif geo is MultiMeshInstance3D and (geo as MultiMeshInstance3D).multimesh != null:
		mesh = (geo as MultiMeshInstance3D).multimesh.mesh
	if mesh == null:
		return 0
	var shadow_passes := 2 if MachineShadow.shades(geo) else 1
	for s in mesh.get_surface_count():
		var mat := geo.material_override if geo.material_override != null else (
			(geo as MeshInstance3D).get_active_material(s) if geo is MeshInstance3D else mesh.surface_get_material(s))
		var mat_passes := 1
		var walk := mat
		while walk != null and walk.next_pass != null:
			mat_passes += 1
			walk = walk.next_pass
		n += mat_passes * shadow_passes
	return n


func _reset() -> void:
	for enemy in _spawned:
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemy")
			enemy.queue_free()
	_spawned.clear()
	if _game != null and is_instance_valid(_game):
		if _game.combat != null:
			_game.combat.horde_pool.detach()
			_game.combat.spatial_hash.clear()
		_game.queue_free()
		_game = null
	SalvageCast.Contacts.reset_for_tests()
	EnemyBase.reset_for_tests()
	Chaser.reset_for_tests()
	EnemyModelKit.reset_for_tests()
	HordePool.reset_for_tests()
