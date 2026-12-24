extends SceneTree

# The native library must turn a far mob to the same bits as the script on every glibc.
# float32 atan2f, sinf and cosf round differently from one glibc version to the next.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const HordeSoA := preload("res://src/combat/horde_soa.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")

const MOBS := 48
const TICKS := 64

var _t := T.new("horde_native_bearing_test")
var _game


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
	_game.combat.horde_lod_enabled = false
	_game.combat.set_physics_process(false)
	var home: Vector3 = _game.ctx.terrain.beacon_point(1) + Vector3(0.0, 0.0, 22.0)
	var ball: Vector3 = _game.ctx.terrain.drop_point(home.x, home.z, 2.4)
	_game.player.reset_to(ball)

	var native := await _bearings(ball, true)
	var script := await _bearings(ball, false)
	_t.check("the native library steps the crowd", bool(native["active"]) and not bool(script["active"]))
	_t.check("the crowd turns often enough to show a rounding gap", int(native["turns"]) >= MOBS * 3,
		"turns=%d" % int(native["turns"]))
	_t.check("far mobs are drawn through the shared buffer", native["drawn"].size() > MOBS * TICKS,
		"values=%d" % native["drawn"].size())
	_t.eq("mesh bearings are bit-identical to the script", _apart(native["yaw"], script["yaw"]), 0)
	_t.eq("drawn rows are bit-identical to the script", _apart(native["drawn"], script["drawn"]), 0)

	_clear_enemies()
	_game.free()
	EnemyBase.reset_for_tests()
	quit(_t.verdict())


func _apart(a: PackedFloat32Array, b: PackedFloat32Array) -> int:
	if a.size() != b.size() or a.is_empty():
		return maxi(1, absi(a.size() - b.size()))
	var gaps := 0
	for i in a.size():
		if a[i] != b[i]:
			gaps += 1
	return gaps


func _clear_enemies() -> void:
	for e in get_nodes_in_group("enemy"):
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			_game.combat.spatial_hash.remove(e)
			e.free()
	_game.combat.horde_pool.clear()
	_game.combat.spatial_hash.clear()


func _bearings(ball: Vector3, use_native: bool) -> Dictionary:
	_clear_enemies()
	EnemyBase.reset_for_tests()
	while Engine.get_physics_frames() % 240 != 0:
		await physics_frame
	_game.player.reset_to(ball)
	var index := SpatialHash.new()
	var mobs: Array = []
	for i in MOBS:
		var side := TAU * float(i) / float(MOBS)
		var away := 118.0 + float(i % 5) * 4.0
		var at: Vector3 = _game.ctx.terrain.drop_point(ball.x + cos(side) * away, ball.z + sin(side) * away, 1.5)
		var mob: EnemyBase = _game.combat.spawn_enemy("chaser", at)
		mob.hp = 10000.0
		mob.max_hp = 10000.0
		mob.track_movement(index)
		mobs.append(mob)
	index.rebuild(mobs)
	_game.combat.horde_pool.cache_dressing("chaser", mobs[0].crowd_model_root())
	var soa := HordeSoA.new()
	soa.native_disabled = not use_native
	var preset: Dictionary = _game.combat.LOD_PRESETS[_game.combat.lod_preset]
	var live := Callable(_game.combat, "blows_live")
	var candidates: Array[EnemyBase] = []
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var out := {"active": false, "turns": 0, "yaw": PackedFloat32Array(), "drawn": PackedFloat32Array()}
	var before := {}
	for tick in TICKS:
		await physics_frame
		var aim := ball + Vector3(sin(float(tick) * 0.21) * 70.0, 0.0, cos(float(tick) * 0.13) * 70.0)
		soa.step_combat(_game.combat, dt, mobs, preset, 0, 0, _game.player, aim, live, true, true,
			_game.ctx.terrain, _game.combat.horde_pool, index, candidates, [], [])
		out["active"] = bool(out["active"]) or soa.is_native_active()
		for i in MOBS:
			var mesh: Node3D = mobs[i].soa_steers_mesh()
			var yaw := mesh.rotation.y if mesh != null else NAN
			if before.has(i) and before[i] != yaw:
				out["turns"] += 1
			before[i] = yaw
			out["yaw"].append(yaw)
		var buffers := {}
		for mob: EnemyBase in mobs:
			if mob.soa_proxy_buffer() != null:
				buffers[mob.soa_proxy_buffer()] = true
		for buffer in buffers:
			out["drawn"].append_array(buffer.raw_buffer())
	soa.clear()
	return out
