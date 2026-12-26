extends SceneTree

const MachineBody := preload("res://src/presentation/machine_body.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const RatStride := preload("res://src/combat/rat_stride.gd")
const T := preload("res://tests/support/t.gd")
const SAMPLES := [0.0, 0.5, 1.0]
const FULL_SHIFT := Vector3(0.0, 0.3, 0.7)
const FULL_PITCH := 42.0
const PART_NAMES := ["ChaserBody", "ChaserFin", "ChaserClaws"]
var _game
var _t := T.new("enemy_chaser_windup_test")


func _initialize() -> void:
	# The pack rat and the owl still stand behind the "machines off" switch. This is their test.
	MachineBody.enabled = false
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _spawn():
	var enemy = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(-100.0, -90.0, 1.6))
	enemy.hp = 100000.0
	return enemy


func _relative(enemy, part_name: String) -> Transform3D:
	var part: Dictionary = enemy._pose_parts[part_name]
	return part.node.transform * (part.rest as Transform3D).affine_inverse()


func _rest(enemy) -> bool:
	for part_name in PART_NAMES:
		if not _relative(enemy, part_name).is_equal_approx(Transform3D.IDENTITY):
			return false
	return enemy._mesh.scale == Vector3.ONE and is_zero_approx(enemy._mesh.rotation.x)


func _brace(enemy) -> bool:
	var body := _relative(enemy, "ChaserBody")
	return body.origin.is_equal_approx(FULL_SHIFT) and is_equal_approx(body.basis.get_euler().x, deg_to_rad(FULL_PITCH))


func _samples() -> void:
	var enemy = _spawn()
	enemy.set_physics_process(false)
	enemy._begin_windup(Vector3.FORWARD)
	var values := []
	var rests := true
	var endpoints := true
	for progress in SAMPLES:
		enemy._clock = enemy.wind_s * progress
		enemy._pose()
		var body := _relative(enemy, "ChaserBody")
		var fin: Node3D = enemy._pose_parts["ChaserFin"].node
		var fin_rest: Transform3D = enemy._pose_parts["ChaserFin"].rest
		var relative_flare: Basis = body.basis.inverse() * fin.basis * fin_rest.basis.inverse()
		values.append([body.origin.length(), rad_to_deg(body.basis.get_euler().x), rad_to_deg(relative_flare.get_euler().x)])
		if progress == 0.0:
			rests = _rest(enemy)
		if progress == 1.0:
			endpoints = _brace(enemy) and is_equal_approx(values[-1][2], 32.0)
	var monotonic := true
	var previous := [0.0, 0.0, 0.0]
	for i in 61:
		enemy._clock = enemy.wind_s * float(i) / 60.0
		enemy._pose()
		var body := _relative(enemy, "ChaserBody")
		var fin: Node3D = enemy._pose_parts["ChaserFin"].node
		var metrics := [body.origin.length(), body.basis.get_euler().x, fin.rotation.x]
		for j in 3:
			monotonic = monotonic and metrics[j] + 0.000001 >= previous[j]
		previous = metrics
		monotonic = monotonic and _relative(enemy, "ChaserClaws").is_equal_approx(Transform3D.IDENTITY)
	_t.check("WC-1 e01_brace_back", rests and endpoints and monotonic and values[0][0] < values[1][0] and values[1][0] < values[2][0],
		"progress 0, 0.5, 1: [travel m, nose deg, fin flare deg] %s; rest %s; monotonic %s" % [values, rests, monotonic])
	_t.check("WC-2 range", values[2][0] >= 0.35 and values[2][2] >= 25.0,
		"body %.6f m; hinged fin %.3f deg relative to body (enemy space)" % [values[2][0], values[2][2]])
	# PC-2: head-on the 18 degree brace hid in the silhouette; the rear-up now travels 0.762 m and pitches 42 degrees.
	_t.check("PC-2 rear-up travel", absf(values[2][0] - 0.7616) < 0.001 and absf(values[1][0] - 0.3808) < 0.001
		and absf(values[2][1] - 42.0) < 0.001 and absf(values[1][1] - 21.0) < 0.001,
		"travel %.4f m and nose %.3f deg at progress 1; %.4f m and %.3f deg at 0.5" % [values[2][0], values[2][1], values[1][0], values[1][1]])
	_t.check("pose row", EventKinds.attack_row("E01")["pose"] == "e01_brace_back")
	var shoes: RatStride.PawPair = enemy.visual_root().get_node("ChaserBody/Paws")
	var left := shoes.paw_pose(0)
	var right := shoes.paw_pose(1)
	var steel := shoes.multimesh.mesh.surface_get_material(0) as ShaderMaterial
	_t.check("spring stance widens on the floor", right.origin.x - left.origin.x >= 1.2
		and is_equal_approx(left.origin.y, -1.5) and is_equal_approx(right.origin.y, -1.5))
	_t.check("painted paws share metal outside the body flash", shoes.multimesh.instance_count == 2 and steel != null
		and steel.get_shader_parameter("use_vertex_color")
		and steel.get_shader_parameter("mat_metallic") > 0.0
		and not enemy.shader_instances().has(shoes))
	if DisplayServer.get_name() != "headless":
		_t.check("both rendered paws follow their stance",
			shoes.multimesh.get_instance_transform(0).is_equal_approx(left)
			and shoes.multimesh.get_instance_transform(1).is_equal_approx(right))
	_t.check("no scale squash", enemy._mesh.scale == Vector3.ONE)
	enemy.free()


func _stride(rate: int) -> void:
	var enemy = _spawn()
	var claws := enemy.find_child("ChaserClaws", true, false) as MeshInstance3D
	var frame := Node3D.new()
	root.add_child(frame)
	var pair: RatStride.PawPair = enemy.visual_root().get_node("ChaserBody/Paws")
	var boots := RatStride.new(frame, pair.multimesh.mesh, claws)
	var arms := claws.mesh.surface_get_blend_shape_arrays(0)
	var reaches := [false, false]
	var twists := [false, false]
	var lagged := 0
	var since_plant := 0.0
	var shoes: RatStride.PawPair = frame.get_node("Paws")
	var delta := 1.0 / rate
	var support := -1
	var changes := 0
	var pin := Vector3.ZERO
	var drift := 0.0
	var loaded := true
	for tick in rate * 2:
		frame.position.z -= 4.8 * delta
		boots.pose(delta, frame.position, true, 0.0, 0.0, 1.0)
		var left := shoes.paw_pose(0)
		var right := shoes.paw_pose(1)
		if tick * delta > 0.25:
			var lead := int(right.origin.z > left.origin.z)
			if claws.get_blend_shape_value(lead) > 0.97:
				var forward := 1.0 if lead == 1 else -1.0
				var tips := Vector2.ZERO
				for point in arms[lead][Mesh.ARRAY_VERTEX]:
					if point.x * forward > 0.6:
						tips.x = minf(tips.x, point.z)
					elif point.x * forward < -0.6:
						tips.y = maxf(tips.y, point.z)
				reaches[lead] = tips.x < -0.9 and tips.y > 0.6 and claws.get_blend_shape_value(1 - lead) == 0.0
				twists[lead] = twists[lead] or boots.shoulders.basis.z.x * forward > 0.24
				since_plant = 0.0
			elif since_plant < 0.05 and boots.ears.origin.y < -0.12:
				lagged += 1
				since_plant = INF
			since_plant += delta
		if tick * delta < 0.25 or absf(left.origin.y - right.origin.y) < 0.3:
			continue
		var planted := int(right.origin.y < left.origin.y)
		var paw := left if planted == 0 else right
		if support != planted:
			support = planted
			changes += 1
			pin = frame.to_global(paw.origin)
		drift = maxf(drift, pin.distance_to(frame.to_global(paw.origin)))
		loaded = loaded and is_equal_approx(paw.origin.y, -1.5) and boots.weight.y < -0.08 \
			and (boots.weight.x < -0.21 if planted == 0 else boots.weight.x > 0.21) \
			and (paw * Vector3(0.0, 1.15, 0.0)).y < -0.50 \
			and boots.shoulders.basis.x.y * paw.origin.x < -0.07
	_t.check("%d Hz rat steps carry the shell over the planted paw" % rate, changes >= 7 and loaded and drift < 0.005,
		"supports %d, drift %.4f m" % [changes, drift])
	_t.check("%d Hz shoulder yoke turns into each reach" % rate, twists == [true, true], str(twists))
	_t.check("%d Hz shoulders reach opposite the paws and ears dip after landing" % rate,
		reaches.all(func(reach): return reach) and lagged >= 6, "arms %s lag %d" % [reaches, lagged])
	boots.pose(delta, frame.position, false, 0.0, 1.0, 1.0)
	_t.check("%d Hz pounce clears shoulder swing and ear lag" % rate, boots.ears == Transform3D.IDENTITY and boots.shoulders == Transform3D.IDENTITY
		and claws.get_blend_shape_value(0) == 0.0 and claws.get_blend_shape_value(1) == 0.0)
	_t.check("%d Hz paws trail the pounce" % rate, shoes.paw_pose(0).origin.z > 0.5 and shoes.paw_pose(1).origin.z > 0.9
		and shoes.paw_pose(1).origin.y > shoes.paw_pose(0).origin.y and shoes.paw_pose(0).origin.y > -1.4)
	boots.reset()
	_t.check("%d Hz reset clears stride and kick" % rate, shoes.paw_pose(0).origin == RatStride.SOLES[0]
		and shoes.paw_pose(1).origin == RatStride.SOLES[1] and boots.weight == Vector3.ZERO)
	frame.free()
	enemy.free()


func _cycle() -> void:
	var enemy = _spawn()
	var fired := [-1]
	enemy.attack_phase.connect(func(facts: Dictionary):
		if facts.phase == "strike":
			fired[0] = Engine.get_physics_frames())
	enemy._begin_windup(Vector3.FORWARD)
	enemy._pose()
	var began := Engine.get_physics_frames()
	var first_full := -1
	var release := -1
	var snap_at := -1
	var release_braced := false
	var pivot_identity := true
	var early := false
	for i in 180:
		await physics_frame
		var frame := Engine.get_physics_frames()
		enemy._pose()
		pivot_identity = pivot_identity and enemy.reaction_pivot.transform == Transform3D.IDENTITY
		if _brace(enemy) and first_full < 0:
			first_full = frame
			early = enemy.state == enemy.State.WINDUP and not is_equal_approx(enemy._clock / enemy.wind_s, 1.0)
		if enemy.state == enemy.State.LUNGE and release < 0:
			release = frame
			release_braced = _brace(enemy)
		if enemy.state == enemy.State.LUNGE and enemy._clock >= 0.08 and snap_at < 0:
			var body := _relative(enemy, "ChaserBody")
			if is_equal_approx(body.basis.get_euler().x, deg_to_rad(-12.0)) and body.origin.z < 0.0:
				snap_at = frame
	_t.check("WC-3 release", release_braced and first_full >= 0 and release >= 0 and absi(release - first_full) <= 1 and not early and fired[0] >= 0 and absi(fired[0] - first_full) <= 1,
		"first full %d; lunge %d; strike fact %d; braced at release %s; early %s" % [first_full, release, fired[0], release_braced, early])
	# Written out here, so that it does not follow the chaser's own number.
	_t.near("a ball that stands is warned for 0.9 s", float(release - began) / Engine.physics_ticks_per_second, 0.9, 1.5 / Engine.physics_ticks_per_second)
	_t.check("forward snap under 0.1 s", snap_at >= 0 and float(snap_at - release) / Engine.physics_ticks_per_second < 0.1,
		"nose-down reached after %d physics frames" % (snap_at - release))
	_t.check("WC-4 cycle rest", _rest(enemy), "all three parts at rest after recover")
	_t.check("WC-6 unhit pivot", pivot_identity, "identity through 180 physics frames")
	enemy.free()


func _armed():
	var enemy = _spawn()
	enemy._begin_windup(Vector3.FORWARD)
	await _frames(18)
	_t.check("interruption fixture loaded", not _rest(enemy) and enemy.state == enemy.State.WINDUP)
	return enemy


func _part_ids(enemy) -> Array[int]:
	var ids: Array[int] = []
	for part_name in PART_NAMES:
		ids.append(enemy._pose_parts[part_name].node.get_instance_id())
	return ids


func _gone(ids: Array[int]) -> bool:
	for id in ids:
		if is_instance_id_valid(id):
			return false
	return true


func _interruptions() -> void:
	var enemy = await _armed()
	enemy.knock(Vector3.RIGHT, 14.0)
	await _frames(2)
	_t.check("WC-4 stagger rest", enemy.state == enemy.State.RECOVER and _rest(enemy), "rest within two physics frames")
	enemy.free()
	enemy = await _armed()
	_game.combat._hit(enemy, "ram", 1.0, Vector3.RIGHT, EventKinds.IMPACT["ram"]["knock"])
	await _frames(3)
	var tipped: bool = enemy.reaction_pivot.transform != Transform3D.IDENTITY
	var before: Transform3D = enemy.reaction_pivot.transform
	enemy._pose()
	_t.check("WC-6 ram composes", tipped and enemy.reaction_pivot.transform == before and _rest(enemy), "ram tips pivot; direct pose call preserves its exact transform; attack resets")
	enemy.free()
	enemy = await _armed()
	_game.events.line_state_changed.emit("latched_body", enemy, enemy.global_position, "")
	await _frames(2)
	_game.events.line_state_changed.emit("smash_committed", enemy, Vector3.ZERO, "")
	_game.combat._hit(enemy, "ram", 1.0, Vector3.RIGHT, enemy.INTERRUPT + 5.0)
	await _frames(2)
	_t.check("WC-4 harpoon smash rest", enemy.state == enemy.State.RECOVER and _rest(enemy))
	enemy.free()
	enemy = await _armed()
	var freed_id: int = enemy.get_instance_id()
	var freed_parts := _part_ids(enemy)
	enemy.queue_free()
	await _frames(2)
	var fresh = _spawn()
	_t.check("WC-4 queue_free cleanup", not is_instance_id_valid(freed_id) and _gone(freed_parts) and _rest(fresh), "old posed nodes gone; new instance at rest in two frames")
	fresh.free()
	enemy = await _armed()
	enemy.pooled_archetype = false
	var dead_id: int = enemy.get_instance_id()
	var dead_parts := _part_ids(enemy)
	enemy.take_damage(enemy.hp + 1.0)
	await _frames(2)
	fresh = _spawn()
	_t.check("WC-4 death cleanup", not is_instance_id_valid(dead_id) and _gone(dead_parts) and _rest(fresh))
	fresh.free()
	_game.player.reset_to(_game.ctx.terrain.drop_point(-78.0, -90.0, 1.8))
	var crowd: Array[Node3D] = []
	for i in _game.combat.HORDE_NEAR_CAP:
		crowd.append(_game.combat.spawn_enemy("chaser", Vector3(-200.0 + 5.0 * i, 75.0, -255.0)))
	enemy = await _armed()
	_t.check("The live crowd crossed the reuse threshold", _game.ctx.root.get_meta("horde_active", false))
	var hull_id: int = enemy.get_instance_id()
	var parts := _part_ids(enemy)
	enemy.take_damage(enemy.hp + 1.0)
	await _frames(2)
	_t.check("A retired chaser is harmless while waiting for reuse", is_instance_valid(enemy) and enemy.is_dead() \
			and not enemy.visible and not enemy.is_physics_processing() and not enemy.is_in_group("enemy") \
			and enemy.collision_layer == 0 and enemy.collision_mask == 0 and _rest(enemy))
	fresh = _spawn()
	_t.check("A reused chaser has the same parts and no old windup", fresh.get_instance_id() == hull_id \
			and _part_ids(fresh) == parts and _rest(fresh) and not fresh.is_dead() and fresh.state == fresh.State.CHASE)
	fresh.free()
	for extra in crowd:
		extra.free()
	enemy = await _armed()
	var retry_id: int = enemy.get_instance_id()
	var retry_parts := _part_ids(enemy)
	_game.flow.retry_stage()
	await _frames(2)
	fresh = _spawn()
	_t.check("WC-4 stage retry cleanup", not is_instance_id_valid(retry_id) and _gone(retry_parts) and _rest(fresh) and _game.flow.state == _game.flow.STAGE,
		"real retry removes posed instance; replacement rests in two frames")
	fresh.free()


func _trace(enabled: bool) -> Array:
	await _boot()
	# Harpoon lean reads the real ball. Freeze its identical endpoint in both traces.
	var ball: RigidBody3D = _game.player.body()
	ball.freeze = true
	ball.global_position = Vector3(0.0, 30.0, 0.0)
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	var enemy = _spawn()
	enemy.windup_pose_enabled = enabled
	var shape: CollisionShape3D = enemy.find_children("*", "CollisionShape3D", true, false)[0]
	var trace := []
	var phases := []
	var tick := [-1]
	enemy.attack_phase.connect(func(facts: Dictionary):
		phases.append([tick[0], facts.row, facts.phase, facts.progress, facts.geometry.duplicate(true)]))
	var control_rest := true
	for frame in 240:
		tick[0] = frame
		if frame in [0, 180]:
			enemy._begin_windup(Vector3.FORWARD)
		if frame == 198:
			_game.combat._hit(enemy, "ram", 1.0, Vector3.RIGHT, 14.0)
		if frame == 200:
			_game.events.line_state_changed.emit("latched_body", enemy, enemy.global_position, "")
		if frame == 205:
			_game.events.line_state_changed.emit("smash_committed", enemy, Vector3.ZERO, "")
		if frame == 207:
			_game.events.line_state_changed.emit("broke", null, Vector3.ZERO, "")
		await physics_frame
		var lane = enemy.telegraph()
		trace.append([enemy.global_position, enemy.velocity, shape.transform, shape.global_transform,
			{} if lane == null else lane.descriptor(), -1.0 if lane == null else lane.progress,
			enemy.state, enemy._clock, enemy.lunges, enemy.collision_layer, enemy.collision_mask, phases.duplicate(true), enemy.reaction_pivot.transform])
		if not enabled:
			control_rest = control_rest and _rest(enemy)
	if not enabled:
		_t.check("WC-5 disabled pose rests", control_rest, "all parts rest through 240 control frames")
	_game.free()
	_game = null
	return trace


func _invariance() -> void:
	_game.free()
	_game = null
	var active := await _trace(true)
	var control := await _trace(false)
	var largest := 0.0
	var pivots_equal := true
	var physics_equal := true
	for frame in active.size():
		physics_equal = physics_equal and active[frame].slice(0, -1) == control[frame].slice(0, -1)
		if pivots_equal and active[frame][-1] != control[frame][-1]:
			print("pivot first difference frame %d: %s versus %s" % [frame, active[frame][-1], control[frame][-1]])
		pivots_equal = pivots_equal and active[frame][-1] == control[frame][-1]
		for i in 2:
			largest = maxf(largest, (active[frame][i] as Vector3).distance_to(control[frame][i]))
		for i in [2, 3]:
			var a: Transform3D = active[frame][i]
			var b: Transform3D = control[frame][i]
			largest = maxf(largest, a.origin.distance_to(b.origin))
			for axis in 3:
				largest = maxf(largest, a.basis[axis].distance_to(b.basis[axis]))
	_t.check("WC-6 reaction control", pivots_equal, "ram and harpoon pivot transforms equal pose-off control at every physics frame")
	_t.check("WC-5 exact physics", physics_equal and largest == 0.0,
		"seed 11; 240 physics frames; position, velocity, collider, telegraph, attack state/clock/facts; largest difference %.9f" % largest)


func _run() -> void:
	await _boot()
	_samples()
	for rate in [60, 90, 120]:
		_stride(rate)
	await _cycle()
	await _interruptions()
	await _invariance()
	quit(_t.verdict())
