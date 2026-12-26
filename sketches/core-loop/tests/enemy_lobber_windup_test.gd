extends SceneTree

const MachineBody := preload("res://src/presentation/machine_body.gd")
const OwlSling := preload("res://src/combat/owl_sling.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const T := preload("res://tests/support/t.gd")
const TRACE_FRAMES := 360
const REST_FRAMES := 27

var _game
var _t := T.new("enemy_lobber_windup_test")
var _frame := 0
var _release_frames := []
var _release_angles := []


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
	# Hold one real target at the same terrain coordinate in both seeded traces.
	# Count physics ticks only; a process frame can contain more than one tick.
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(1)
	_game.player.reset_to(_game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	_game.player.body().freeze = true
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _spawn():
	var at: Vector3 = _game.player.ball_position() + Vector3(15.0, 0.0, 0.0)
	var enemy = _game.combat.spawn_enemy("lobber", _game.ctx.terrain.drop_point(at.x, at.z, 2.1))
	for i in 90:
		if enemy.is_on_floor():
			break
		await _frames(1)
	_t.check("fixture grounded", enemy.is_on_floor())
	enemy.hp = 100000.0
	enemy._clock = 0.0
	enemy._show_charge(0.0)
	return enemy


func _angle(enemy) -> float:
	var rest: Basis = enemy._barrel_rest.basis
	var posed: Basis = enemy._cart.basis * enemy._barrel.basis
	return rad_to_deg(rest.get_rotation_quaternion().angle_to(posed.get_rotation_quaternion()))


func _rest(enemy) -> bool:
	return enemy._cart.transform == enemy._cart_rest and enemy._barrel.transform == enemy._barrel_rest


func _reflectors(part: MeshInstance3D, brow: bool) -> bool:
	var arrays := part.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if arrays[Mesh.ARRAY_TEX_UV2] == null:
		return false
	var mask: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var lit := false
	var sides := {}
	for index in points.size():
		var local := points[index].y > 0.88 if brow else absf(points[index].x) - OwlSling.HINGE.x < 0.2
		if not local and mask[index].x > 0.02:
			return false
		lit = lit or mask[index].x > 0.7
		if not brow and mask[index].x > 0.7:
			sides[signf(points[index].x)] = true
	return lit and (brow or sides.size() == 2)


func _charged_shot(enemy, bulb: MeshInstance3D) -> bool:
	for projectile in get_nodes_in_group("enemy_shot"):
		if projectile.get("lobber") != enemy:
			continue
		var shell := projectile.find_child("MortarShell", true, false) as MeshInstance3D
		var trail := projectile.find_child("VelocityTrail", true, false) as MeshInstance3D
		var glow := shell.get_active_material(0) as StandardMaterial3D
		var source := bulb.get_active_material(0) as StandardMaterial3D
		var wake := trail.material_override as StandardMaterial3D
		return glow.emission_enabled and glow.emission == source.emission and glow.emission_energy_multiplier > 5.0 \
			and wake.emission_enabled and wake.emission == glow.emission and wake.emission_energy_multiplier > 2.0
	return false


func _sling(rate: int) -> void:
	var enemy = await _spawn()
	enemy.set_physics_process(false)
	var band := enemy.find_child("SlingBand", true, false) as MeshInstance3D
	_t.check("a visible sling joins the two wings", band != null)
	if band == null:
		enemy.free()
		return
	var rest := band.transform
	var closed := rest.basis.x.length()
	var cart := enemy.find_child("Carriage", true, false) as MeshInstance3D
	var expressive := cart != null and cart.get_blend_shape_count() == 5 and cart.find_blend_shape_by_name("Track") == 3
	var bulb := enemy.find_child("LobberBulb", true, false) as MeshInstance3D
	var wing := enemy.find_child("Wings", true, false) as MeshInstance3D
	var paint := cart.get_active_material(0) as StandardMaterial3D
	var cup := enemy.find_child("SteelCradle", true, false) as MeshInstance3D
	var search := 0.0
	var search_blink := 0.0
	var cupped := false
	var mid_glow := 0.0
	var peak_glow := 0.0
	var delta := 1.0 / rate
	var opening := 0.0
	var sight := 0.0
	for tick in rate * 4:
		enemy._physics_process(delta)
		if tick * delta < 1.8 and expressive:
			search = maxf(search, cart.get_blend_shape_value(0))
			search_blink = maxf(search_blink, cart.get_blend_shape_value(1))
		if enemy.charge >= 0.5 and opening == 0.0:
			opening = band.basis.x.length()
			mid_glow = paint.emission_energy_multiplier
			if expressive:
				sight = cart.get_blend_shape_value(0)
		if enemy.charge > 0.9 and paint.emission_enabled and paint.emission_texture != null:
			cupped = cup.get_blend_shape_value(0) == 0.0 and cup.scale.x > 1.8 and bulb.visible
			peak_glow = maxf(peak_glow, paint.emission_energy_multiplier)
		if enemy.shots > 0:
			break
	_t.check("%d Hz charge brightens only the brow and inner fork before release" % rate,
		paint == wing.get_active_material(0) and paint.emission_on_uv2 and _reflectors(cart, true) and _reflectors(wing, false)
		and mid_glow > 0.5 and peak_glow > mid_glow * 1.5 and paint.emission_texture == null and not paint.emission_enabled)
	_t.check("%d Hz glow transfers to the shell and its wake" % rate, not bulb.visible and _charged_shot(enemy, bulb))
	var contacts = enemy.get_node("TreadContacts")
	_t.check("%d Hz wheel shadows bracket each tread" % rate, contacts.visible and contacts.multimesh.instance_count == 4
		and contacts.patch_pose(0).origin.distance_to(contacts.patch_pose(2).origin) > 1.3)
	_t.check("%d Hz searches and blinks before draw" % rate, search > 0.85 and search_blink > 0.9)
	_t.check("%d Hz head cocks while sighting" % rate, sight > 0.9)
	if expressive:
		var neutral: PackedVector3Array = cart.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var turned: PackedVector3Array = cart.mesh.surface_get_blend_shape_arrays(0)[0][Mesh.ARRAY_VERTEX]
		var squat: PackedVector3Array = cart.mesh.surface_get_blend_shape_arrays(0)[4][Mesh.ARRAY_VERTEX]
		var beak := false
		var chest_down := false
		var wheels_fixed := true
		for index in neutral.size():
			var travel := (squat[index] - neutral[index]) * cart.get_blend_shape_value(4)
			if neutral[index].z > 1.17:
				beak = beak or ((turned[index].x - neutral[index].x) * sight > 0.72 and travel.y < -0.88)
			elif neutral[index].y < -1.75:
				wheels_fixed = wheels_fixed and travel.length() < 0.005
			elif neutral[index].y < -0.35:
				chest_down = chest_down or travel.y < -0.64
		_t.check("%d Hz beak sweeps aside and chest squats over fixed wheels" % rate, beak and chest_down and wheels_fixed)
	var hinges := enemy.find_child("WingHinges", true, false) as Skeleton3D
	var right := hinges.get_bone_pose(0) * OwlSling.EYELET
	var left := hinges.get_bone_pose(1) * (Basis.FLIP_X * OwlSling.EYELET)
	_t.check("%d Hz both eyes follow the sling ends" % rate,
		right.is_equal_approx(band.transform * Vector3(1, 1, 0)) and left.is_equal_approx(band.transform * Vector3(-1, 1, 0)))
	var taut := band.basis.x.length()
	_t.check("%d Hz wing tips spread before release" % rate, enemy.shots == 1 and closed < opening and opening < taut and taut > 2.92)
	var pouch := band.global_position
	_t.check("the stretched pouch holds the charge", pouch.distance_to(enemy.muzzle_point()) < 0.01)
	_t.check("%d Hz steel jaws snap open around the empty pouch" % rate,
		cupped and cup.get_blend_shape_value(0) > 0.95 and cup.global_position.distance_to(pouch) < 0.01 and not bulb.visible)
	var snap := INF
	var bounce := 0.0
	var blink := 0.0
	var chest := cart.transform * Vector3(0.0, -0.38, 0.96)
	var recoil := false
	var nod := false
	var loose := false
	for tick in range(1, int(0.55 * rate) + 1):
		enemy._physics_process(delta)
		var age := tick * delta
		var back := chest.z - (cart.transform * Vector3(0.0, -0.38, 0.96)).z
		if expressive and age < 0.115:
			recoil = recoil or (back > 1.0 and cart.position.z < -0.74 and cart.get_blend_shape_value(2) < -0.45
				and cart.get_blend_shape_value(0) < -0.18 and band.basis.x.length() > closed + 0.75)
		if expressive and age > 0.15 and age < 0.23:
			nod = nod or (back < 0.2 and cart.get_blend_shape_value(2) > 0.8)
		if age < 0.2:
			snap = minf(snap, band.basis.x.length())
			if expressive:
				blink = maxf(blink, cart.get_blend_shape_value(1))
		elif age > 0.3 and age < 0.36:
			bounce = maxf(bounce, band.basis.x.length())
			loose = loose or (_rest(enemy) and band.basis.x.length() > closed + 0.5)
	_t.check("%d Hz wheels roll back, chest kicks behind them and springs forward" % rate, recoil and nod)
	_t.check("%d Hz sling snaps, rebounds and settles" % rate,
		snap < closed and bounce > closed + 0.5 and loose and band.transform.is_equal_approx(rest))
	_t.check("%d Hz flinches on release then reopens both eyes" % rate,
		blink > 0.9 and cart.get_blend_shape_value(1) == 0.0 and cart.get_blend_shape_value(0) == 0.0 and cart.get_blend_shape_value(2) == 0.0)
	var raised := expressive and cart.get_blend_shape_value(3) > 0.7
	var lowered := false
	var empty := true
	var filling := false
	for tick in range(int(0.55 * rate) + 1, int(2.25 * rate) + 1):
		enemy._physics_process(delta)
		if tick * delta < enemy.FLIGHT:
			empty = empty and not bulb.visible
			lowered = lowered or (expressive and cart.get_blend_shape_value(3) < -0.06)
		elif bulb.visible and bulb.scale.x > 0.2 and bulb.scale.x < 0.8:
			filling = true
	_t.check("%d Hz gaze follows the arc and the empty sling refills only after landing" % rate,
		raised and lowered and empty and filling and cup.get_blend_shape_value(0) == 0.0 and bulb.visible and bulb.scale == Vector3.ONE and enemy.shots == 1,
		"up %s down %s empty %s filling %s" % [raised, lowered, empty, filling])
	enemy.free()


func _samples() -> void:
	var enemy = await _spawn()
	enemy.set_physics_process(false)
	var band := enemy.find_child("SlingBand", true, false) as MeshInstance3D
	var folded := band.transform if band != null else Transform3D.IDENTITY
	var angles := []
	var bulb_ok := true
	var pivot_untouched := true
	for progress in [0.0, 0.5, 1.0]:
		var pivot_before: Transform3D = enemy.reaction_pivot.transform
		enemy._show_charge(progress)
		pivot_untouched = pivot_untouched and enemy.reaction_pivot.transform == pivot_before
		angles.append(_angle(enemy))
		bulb_ok = bulb_ok and enemy._muzzle.scale.is_equal_approx(Vector3.ONE * (1.0 + progress * 0.9))
		bulb_ok = bulb_ok and is_equal_approx(enemy._muzzle_material.emission_energy_multiplier, 0.8 + progress * 5.0)
	var monotonic := true
	var previous := -1.0
	for i in 101:
		enemy._show_charge(float(i) / 100.0)
		var angle := _angle(enemy)
		monotonic = monotonic and angle >= previous - 0.0001
		previous = angle
	enemy._show_charge(0.0)
	_t.check("cancel folds both wings", band != null and band.transform.is_equal_approx(folded))
	_t.check("WL-1 e02_tube_raise", _rest(enemy) and angles[0] < 0.001 and absf(angles[1] - 15.0) < 0.01 and absf(angles[2] - 30.0) < 0.01 and monotonic,
		"progress 0 / 0.5 / 1: %.3f / %.3f / %.3f deg; 101 monotonic samples" % angles)
	_t.check("WL-2 barrel in enemy space", angles[2] >= 25.0, "%.3f deg at full pose" % angles[2])
	_t.check("existing bulb swell and light", bulb_ok)
	_t.check("WL-6 pose preserves pivot immediately", pivot_untouched and enemy.reaction_pivot.transform == Transform3D.IDENTITY,
		"unhit identity before and after the sampled pose calls")
	enemy.free()


func _release(_origin: Vector3, _landing: Vector3, _flight: float, enemy) -> void:
	_release_frames.append(_frame)
	_release_angles.append(_angle(enemy))


func _trace(enabled: bool) -> Array:
	await _boot()
	var enemy = await _spawn()
	enemy.windup_pose_enabled = enabled
	enemy.fired.connect(_release.bind(enemy))
	_release_frames.clear()
	_release_angles.clear()
	var trace := []
	var identity := true
	var full_frames := []
	var kick_peak := 0.0
	var kick_aligned := true
	var rocked_positive := false
	var rested := false
	var control_rest := true
	var shape: CollisionShape3D = enemy.find_children("*", "CollisionShape3D", true, false)[0]
	for frame in TRACE_FRAMES:
		_frame = frame
		await _frames(1)
		identity = identity and enemy.reaction_pivot.transform == Transform3D.IDENTITY
		control_rest = control_rest and _rest(enemy)
		if enabled and absf(_angle(enemy) - 30.0) < 0.001:
			full_frames.append(frame)
		if enemy.shots > 0:
			kick_peak = maxf(kick_peak, enemy._barrel.position.distance_to(enemy._barrel_rest.origin))
			var retreat: Vector3 = enemy._barrel.position - enemy._barrel_rest.origin
			if retreat.length() > 0.001:
				var tube_axis: Vector3 = enemy._barrel.basis * Vector3(0.0, cos(0.35), sin(0.35))
				kick_aligned = kick_aligned and retreat.normalized().dot(-tube_axis) > 0.99999
			rocked_positive = rocked_positive or enemy._cart.rotation.x > 0.001
			if enemy._clock >= 0.3 and enemy._clock < 0.5:
				rested = rested or _rest(enemy)
		var rings := []
		for shot in get_nodes_in_group("enemy_shot"):
			if shot.get("lobber") == enemy and is_instance_valid(shot.ring):
				rings.append(shot.ring.descriptor())
		var tele = enemy.telegraph()
		trace.append([enemy.global_position, enemy.velocity, shape.transform, shape.global_transform,
			{} if tele == null else tele.descriptor(), rings, enemy.shots, enemy.charge, enemy._clock])
	if enabled:
		var gap: int = absi(int(full_frames[0]) - int(_release_frames[0])) if not full_frames.is_empty() and not _release_frames.is_empty() else 999
		_t.check("WL-3 full pose on release", _release_frames.size() == 1 and gap <= 1 and absf(float(_release_angles[0]) - 30.0) < 0.001,
			"first full frames %s; fired frames %s; fired angles %s; gap %d physics frames" % [full_frames, _release_frames, _release_angles, gap])
		_t.check("WL-4 cycle recovery", rested, "rest by 0.3 s after release")
		_t.check("release kick and one cart rock", kick_peak > 0.2 and kick_aligned and rocked_positive,
			"barrel kick peak %.3f m along posed tube: %s; cart recoils across rest" % [kick_peak, kick_aligned])
		_t.check("WL-6 unhit pivot identity", identity, "%d physics frames" % TRACE_FRAMES)
	else:
		_t.check("pose-disabled control stays at rest", control_rest, "%d physics frames" % TRACE_FRAMES)
	_game.free()
	_game = null
	return trace


func _invariance() -> void:
	var active := await _trace(true)
	var control := await _trace(false)
	var largest := 0.0
	var exact := active == control
	for frame in active.size():
		for index in [0, 1]:
			largest = maxf(largest, active[frame][index].distance_to(control[frame][index]))
		for index in [2, 3]:
			var a: Transform3D = active[frame][index]
			var b: Transform3D = control[frame][index]
			largest = maxf(largest, a.origin.distance_to(b.origin))
			for axis in 3:
				largest = maxf(largest, a.basis[axis].distance_to(b.basis[axis]))
		for index in [6, 7, 8]:
			largest = maxf(largest, absf(float(active[frame][index]) - float(control[frame][index])))
	_t.check("WL-5 exact physics control", exact and largest == 0.0,
		"seed 11; %d physics frames; position, velocity, collider, telegraph, shell rings, shots, charge and clock; largest difference %.9f" % [TRACE_FRAMES, largest])
	await _boot()


func _windup(enemy) -> void:
	enemy._clock = enemy.CYCLE - enemy.TELEGRAPH * 0.5
	enemy._show_charge(0.5)
	_t.check("fixture mid wind-up", _angle(enemy) > 10.0)


func _interruptions() -> void:
	var enemy = await _spawn()
	_windup(enemy)
	enemy.knock(Vector3.UP, 36.0)
	await _frames(1)
	_t.check("WL-4 stagger clears body", _rest(enemy), "one physics frame after an airborne stagger; attack clock still pauses as before")
	enemy.free()
	enemy = await _spawn()
	var control = await _spawn()
	# The second came down later. Both lie along the ground before they are compared.
	await _frames(60)
	control.windup_pose_enabled = false
	_windup(enemy)
	control._clock = enemy._clock
	control._show_charge(0.5)
	_game.combat._hit(enemy, "ram", 1.0, Vector3.RIGHT, EventKinds.impact("ram")["knock"])
	_game.combat._hit(control, "ram", 1.0, Vector3.RIGHT, EventKinds.impact("ram")["knock"])
	var peak := 0.0
	var pivot_exact := true
	for i in 10:
		await _frames(1)
		peak = maxf(peak, rad_to_deg(acos(clampf(enemy.reaction_pivot.basis.y.dot(Vector3.UP), -1.0, 1.0))))
		pivot_exact = pivot_exact and enemy.reaction_pivot.transform == control.reaction_pivot.transform
	_t.check("WL-6 ram composes", peak > 1.0 and pivot_exact, "ReactionPivot peak %.3f deg during wind-up; all 10 transforms equal pose-disabled control" % peak)
	enemy.free()
	control.free()
	enemy = await _spawn()
	_windup(enemy)
	_game.events.line_state_changed.emit("latched_body", enemy, enemy.global_position, "")
	_game.events.line_state_changed.emit("smash_committed", enemy, enemy.global_position, "")
	await _frames(1)
	_t.check("WL-4 harpoon smash clears body", _rest(enemy))
	enemy.free()
	_game.events.line_state_changed.emit("let_go", null, Vector3.ZERO, "")
	for action in ["queue_free", "death", "retry"]:
		enemy = await _spawn()
		_windup(enemy)
		var reset := [false]
		var meshes := [enemy._cart, enemy._barrel]
		var rest := [enemy._cart_rest, enemy._barrel_rest]
		enemy.tree_exiting.connect(func(): reset[0] = meshes[0].transform == rest[0] and meshes[1].transform == rest[1])
		match action:
			"queue_free": enemy.queue_free()
			"death": enemy.take_damage(enemy.hp + 1.0)
			"retry": _game.flow.retry_stage()
		await _frames(REST_FRAMES)
		_t.check("WL-4 " + action, reset[0] and not is_instance_valid(enemy) and not is_instance_valid(meshes[0]) and not is_instance_valid(meshes[1]),
			"both transforms restored at tree_exiting; both nodes gone within 0.3 s")
	var fresh = await _spawn()
	_t.check("WL-4 retry fresh rest", _rest(fresh))
	fresh.free()


func _run() -> void:
	_t.eq("physics frame rate", Engine.physics_ticks_per_second, 90)
	await _boot()
	await _samples()
	for rate in [60, 90, 120]:
		await _sling(rate)
	_game.free()
	_game = null
	await _invariance()
	await _interruptions()
	_game.free()
	quit(_t.verdict())
