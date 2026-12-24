extends SceneTree

const MachineBody := preload("res://src/presentation/machine_body.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const BruteStride := preload("res://src/combat/brute_stride.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const PADS := [&"SlamPadLeft", &"SlamPadRight"]
const T := preload("res://tests/support/t.gd")

var _game
var _t := T.new("enemy_plated_brute_windup_test")


func _initialize() -> void:
	# The boar still stands behind the "machines off" switch. This is its test.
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


func _spawn(enabled := true):
	var enemy = _game.combat.spawn_enemy("plated_brute", Vector3(-20, 38, -20))
	enemy.hp = 100000.0
	enemy._strafe = 1.0
	enemy.windup_pose_enabled = enabled
	return enemy


# Pose translations in enemy space, independent of the reaction pivot's tilt.
func _pad(enemy, index: int) -> Vector3:
	var rig: Skeleton3D = enemy.get_node("ReactionPivot/Skeleton3D")
	var bone := rig.find_bone(PADS[index])
	return rig.get_bone_pose_position(bone) - rig.get_bone_rest(bone).origin


func _rear(enemy) -> float:
	var rig: Skeleton3D = enemy.get_node("ReactionPivot/Skeleton3D")
	var bone := rig.find_bone("BruteRear")
	var rotation := rig.get_bone_pose_rotation(bone) * rig.get_bone_rest(bone).basis.get_rotation_quaternion().inverse()
	return rad_to_deg(rotation.get_angle())


# The pose maths run in float32; a pose read back is this close to the value written.
const TOLERANCE := 0.0001


func _near_all(got: Array, want: Array) -> bool:
	for i in want.size():
		if absf(got[i] - want[i]) > TOLERANCE:
			return false
	return true


func _rest(enemy) -> bool:
	var rig: Skeleton3D = enemy.get_node("ReactionPivot/Skeleton3D")
	for label in [&"Mandible", &"Muzzle", &"CheekLeft", &"CheekRight", &"Ears"]:
		var bone := rig.find_bone(label)
		if bone < 0 or not rig.get_bone_pose(bone).is_equal_approx(rig.get_bone_rest(bone)):
			return false
	for vent in enemy.get_node("ReactionPivot/BrutePlates").get_children():
		if vent is GPUParticles3D and (vent.visible or vent.emitting):
			return false
	return _pad(enemy, 0) == Vector3.ZERO and _pad(enemy, 1) == Vector3.ZERO and _rear(enemy) == 0.0


func _warn(enemy, direction := Vector3.RIGHT) -> void:
	enemy._warn(direction * 4.0)
	enemy._pose()


func _samples() -> void:
	var enemy = _spawn()
	enemy.set_physics_process(false)
	_warn(enemy)
	var values := []
	var rears := []
	var right := []
	var plate: MeshInstance3D = enemy.get_node("ReactionPivot/BrutePlates")
	var rig: Skeleton3D = enemy.get_node("ReactionPivot/Skeleton3D")
	var plate_rest := plate.transform
	for progress in [0.0, 0.4, 0.8]:
		enemy._t = enemy.warn_seconds * progress
		enemy._pose()
		values.append(_pad(enemy, 0).y)
		right.append(_pad(enemy, 1).y)
		rears.append(_rear(enemy))
	_t.check("WB-1 e09_pads_raise", _near_all(values, [0.0, 1.25, 2.5]) and _near_all(right, values)
		and is_zero_approx(rears[0]) and absf(rears[1] - 15.0) < 0.001 and absf(rears[2] - 30.0) < 0.001,
		"progress 0/0.4/0.8; pad metres %s; rear degrees %s" % [values, rears])
	var monotonic := true
	var previous := -1.0
	for tick in 81:
		enemy._t = enemy.warn_seconds * float(tick) / 100.0
		enemy._pose()
		var height := _pad(enemy, 0).y
		monotonic = monotonic and height >= previous and (tick == 80 or height < 2.5 - TOLERANCE)
		previous = height
	_t.check("WB-1 monotonic", monotonic, "81 samples to the apex before the downswing")
	_t.check("WB-2 range", _pad(enemy, 0).length() >= 0.35 and _pad(enemy, 1).length() >= 0.35,
		"both complete arm/fist pads travel %.3f m in enemy space; torso rears %.3f degrees" % [_pad(enemy, 0).length(), _rear(enemy)])
	_skinned_pads(enemy)
	_arms(enemy)
	_mask_pose(plate, rig, true)
	_t.check("plate untouched", plate.transform == plate_rest, "plate layers and PlateCrack stay at rest")
	enemy.phase = enemy.Phase.LIVE
	enemy._t = 0.0
	enemy._pose()
	_mask_pose(plate, rig, false)
	_t.check("pads plant", _planted(enemy) and _rear(enemy) > 6.0,
		"on release; pad offset %.3f m, fist bottom at -1.1 m" % _pad(enemy, 0).y)
	enemy._t = 0.14
	enemy._pose()
	_t.check("pads stay planted", absf(_pad(enemy, 0).y + 0.47) < 0.00001)
	enemy._end()
	enemy._pose()
	_t.check("WB-4 hold into roam", _planted(enemy) and _rear(enemy) > 6.0)
	enemy._physics_process(0.7)
	_t.check("WB-4 cycle rest", _rest(enemy))
	enemy.free()


func _planted(enemy) -> bool:
	var left := _pad(enemy, 0)
	var right := _pad(enemy, 1)
	return _near_all([left.y, right.y], [-0.47, -0.47]) and left.x < -0.35 and right.x > 0.35 and minf(left.z, right.z) > 0.6


func _impact(enemy, rate: int) -> void:
	var ring = enemy.telegraph()
	var center: Vector3 = ring.center
	var edge := center + Vector3.RIGHT * 5.99
	edge.y = ring.terrain.height_at(edge)
	_t.check("%d Hz full slam area" % rate, ring.contains(center) and ring.contains(edge)
		and not ring.contains(edge + Vector3.RIGHT * 0.02) and is_equal_approx(ring.reach_up, 2.2))
	var plates: MeshInstance3D = enemy.get_node("ReactionPivot/BrutePlates")
	var fans := {}
	var rim := INF
	var flash_light_ok := false
	for node in enemy.world_root.get_children():
		if node is GPUParticles3D and node.emitting:
			var point := plates.to_local(node.global_position)
			var side := signf(point.x)
			if point.distance_to(Vector3(side * 2.0, -0.78, 1.36)) < 0.25 and node.global_basis.y.dot(plates.global_basis.x) * side > 0.5:
				fans[side] = true
		elif node is Threat.Flash and node.has_layer("fill"):
			var fill: Dictionary = node.drawn_layers().get("fill", {})
			rim = INF
			for point in fill.get("vertices", PackedVector3Array()):
				var offset: Vector3 = point - center
				rim = minf(rim, Vector2(offset.x, offset.z).length())
		elif node.has_method("lit_box") and node.is_processing():
			var extent = node.get_instance_shader_parameter(&"extent")
			var origin = node.get_instance_shader_parameter(&"origin")
			if extent is Vector4 and origin is Vector4:
				var off_c := Vector2(origin.x - center.x, origin.z - center.z).length()
				flash_light_ok = is_equal_approx(extent.y, ring.radius) and off_c < 0.05
				rim = extent.y
	_t.check("%d Hz outward spray at both fists" % rate, fans.size() == 2, str(fans))
	var flash_ok: bool = (not ring.painter().visible and rim > 5.0 and rim < 5.3) if not flash_light_ok else (not ring.painter().visible and flash_light_ok)
	_t.check("%d Hz stripes clear the fists at contact, outer flash remains" % rate, flash_ok, str(rim))


func _exhaust(plate: MeshInstance3D, rig: Skeleton3D, exhale: bool) -> bool:
	var arrays := plate.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for side in [-1.0, 1.0]:
		var steam := plate.get_node_or_null("VentLeft" if side < 0.0 else "VentRight") as GPUParticles3D
		if steam == null or not steam.visible or not steam.emitting:
			return false
		var total := Vector3.ZERO
		var count := 0
		for vertex in points.size():
			if points[vertex].z > 1.58 and points[vertex].x * side > 0.0:
				total += _skinned_vertex(plate, rig, arrays, vertex)
				count += 1
		if count == 0 or steam.position.distance_to(total / count) > 0.01:
			return false
		var flow := steam.basis.y
		if flow.x * side < 0.5 or flow.z < 0.5 or (flow.y < 0.2 if exhale else flow.y > -0.05):
			return false
	return true


func _contact(rate: int) -> void:
	var enemy = _spawn()
	enemy.set_physics_process(false)
	var mask: MeshInstance3D = enemy.get_node("ReactionPivot/BrutePlates")
	var rig: Skeleton3D = enemy.get_node("ReactionPivot/Skeleton3D")
	var jaw := rig.find_bone(&"Mandible")
	var cheek := rig.find_bone(&"CheekLeft")
	var loaded := false
	var clamped := false
	var delayed := false
	var exhaled := false
	var flared := false
	var alert := false
	var strain := false
	var blink := true
	var rebound := false
	_warn(enemy)
	var flash := []
	var paint = enemy.telegraph().painter()
	var draped: bool = paint.visible and paint.lift < 0.06
	var sampled := false
	for mark in Threat.static_marks(enemy.telegraph().descriptor()):
		if mark.role == "area":
			var tris: PackedVector3Array = mark.tris
			sampled = sampled or not tris.is_empty()
			for vertex in range(0, tris.size(), 3):
				for corner in 3:
					draped = draped and tris[vertex + corner].distance_to(tris[vertex + (corner + 1) % 3]) < 1.7
	_t.check("%d Hz ground stripes sample across the slope" % rate, sampled and draped)
	enemy.telegraph().went_live.connect(func(): flash.append(true))
	var delta := 1.0 / rate
	var contact := -1
	var synced := true
	var held := true
	var head_leads := false
	var rear := rig.find_bone(&"BruteRear")
	var nose := rig.find_bone(&"Muzzle")
	var ears := rig.find_bone(&"Ears")
	var peaks := Vector3.ZERO
	var times := Vector3.ZERO
	var split := false
	for tick in range(1, rate * 2):
		enemy._physics_process(delta)
		synced = synced and flash.size() == enemy.slams
		if enemy.slams == 0:
			alert = alert or mask.get_blend_shape_value(0) > 0.95
			strain = strain or (alert and mask.get_blend_shape_value(1) > 0.42)
			loaded = loaded or (rig.get_bone_pose_rotation(jaw).get_angle() > 0.26 and rig.get_bone_pose_rotation(cheek).z > 0.15)
			continue
		if contact < 0:
			contact = tick
			_impact(enemy, rate)
			clamped = rig.get_bone_pose_rotation(jaw).is_equal_approx(Quaternion.IDENTITY) and rig.get_bone_pose_rotation(cheek).z > 0.09
			_t.check("%d Hz pressure jets from both moving nostrils at contact" % rate, _exhaust(mask, rig, false))
		var elapsed := (tick - contact) * delta
		if elapsed > 0.21 and elapsed < 0.55:
			var offsets := Vector3(-rig.get_bone_pose_rotation(rear).x,
				rig.get_bone_pose_position(nose).z - rig.get_bone_rest(nose).origin.z,
				rig.get_bone_pose_rotation(ears).x)
			for part in 3:
				if offsets[part] > peaks[part]:
					peaks[part] = offsets[part]
					times[part] = elapsed
		if elapsed > 0.045 and elapsed < 0.09:
			delayed = delayed or rig.get_bone_pose_rotation(cheek).z < -0.065
		elif elapsed >= 0.32 and elapsed < 0.32 + delta:
			exhaled = rig.get_bone_pose_rotation(jaw).get_angle() > 0.12 and _exhaust(mask, rig, true)
		elif elapsed > 0.36 and elapsed < 0.43:
			flared = flared or rig.get_bone_pose_rotation(cheek).z > 0.08
		if elapsed <= 0.2:
			blink = blink and mask.get_blend_shape_value(1) > 0.94
			held = held and _planted(enemy) and _rear(enemy) > 6.0
		elif elapsed <= 0.42:
			held = held and _planted(enemy)
			rebound = rebound or mask.get_blend_shape_value(0) > 0.95
			head_leads = head_leads or (_planted(enemy) and _rear(enemy) < 3.0)
		elif elapsed < 0.62:
			split = split or absf(_pad(enemy, 0).y - _pad(enemy, 1).y) > 0.09
	_t.check("%d Hz flash, strike and plant" % rate, synced and held and flash.size() == 1
		and absf(contact * delta - 1.1) <= delta + 0.00001, "tick %d, flashes %d, held %s" % [contact, flash.size(), held])
	_t.check("%d Hz head, muzzle and ear rebound in sequence" % rate,
		peaks.x > 0.07 and peaks.y > 0.15 and peaks.z > 0.09
		and times.y - times.x > 0.035 and times.z - times.y > 0.035, str([peaks, times]))
	_t.check("%d Hz staggered release" % rate, head_leads and split and _rest(enemy))
	_t.check("%d Hz bite closes before cheek recoil; jaw reopens and tusks flare" % rate,
		loaded and clamped and delayed and exhaled and flared, str([loaded, clamped, delayed, exhaled, flared]))
	_t.check("%d Hz sight, strain, clench, reopen and rest" % rate, alert and strain and blink and rebound
		and is_zero_approx(mask.get_blend_shape_value(0)) and is_zero_approx(mask.get_blend_shape_value(1)))
	enemy.free()


func _stride(rate: int) -> void:
	var enemy = _spawn()
	enemy.set_physics_process(false)
	var rig: Skeleton3D = enemy.get_node("ReactionPivot/Skeleton3D")
	var boots := BruteStride.new(rig)
	var contacts = enemy.get_node("TreadContacts")
	var anchored := true
	var frame := Transform3D.IDENTITY
	var delta := 1.0 / rate
	var step := Vector3.RIGHT * delta * 2.1
	var support := -1
	var changes := 0
	var pin := Vector3.ZERO
	var drift := 0.0
	var transferred := true
	var stride_peak := Vector3.ZERO
	var bones := [rig.find_bone("HoofLeft"), rig.find_bone("HoofRight")]
	for tick in rate * 2:
		frame.origin += step
		boots.advance(delta, step, frame, 1.0)
		var left := frame * rig.get_bone_pose_position(bones[0])
		var right := frame * rig.get_bone_pose_position(bones[1])
		if tick * delta < 0.25 or absf(left.y - right.y) < 0.23:
			continue
		var planted := int(right.y < left.y)
		var foot := left if planted == 0 else right
		contacts.project(frame, Vector3.UP, boots.sole(0), boots.sole(1))
		var near: Transform3D = contacts.patch_pose(2 * planted)
		var far: Transform3D = contacts.patch_pose(2 * planted + 1)
		var lifted: Transform3D = contacts.patch_pose(2 * (1 - planted))
		anchored = anchored and (near.origin + far.origin).distance_to(2.0 * (foot + Vector3.BACK * 0.42)) < 0.005 \
			and lifted.origin.y > near.origin.y + 0.11 and lifted.basis.x.length() > near.basis.x.length()
		if support != planted:
			support = planted
			changes += 1
			pin = foot
		drift = maxf(drift, pin.distance_to(foot))
		var body_shift := boots.weight.x
		stride_peak = stride_peak.max(Vector3(absf(body_shift), boots.weight.y, absf(left.y - right.y)))
		transferred = transferred and (body_shift < -0.1 if planted == 0 else body_shift > 0.1)
	_t.check("%d Hz planted feet and weight transfer" % rate, changes >= 4 and drift < 0.005 and transferred,
		"supports %d, slip %.4f m" % [changes, drift])
	_t.check("%d Hz chest clears alternating cloven feet" % rate,
		stride_peak.x > 0.22 and stride_peak.y > 0.21 and stride_peak.z > 0.38)
	_t.check("%d Hz contact shadow follows the planted hoof and softens under the lifted one" % rate, anchored and contacts.visible)
	boots.advance(0.2, Vector3.ZERO, frame, 0.0)
	_t.check("settled feet", boots.weight == Vector3.ZERO and rig.get_bone_pose_position(bones[0]) == rig.get_bone_rest(bones[0]).origin
		and rig.get_bone_pose_position(bones[1]) == rig.get_bone_rest(bones[1]).origin)
	enemy.free()


func _heading(enemy) -> Vector3:
	var direction: Vector3 = enemy.reaction_pivot.global_basis.z
	return Vector3(direction.x, 0.0, direction.z).normalized()


func _turn(rate: int) -> void:
	var previous := EnemyMotion.headless_idle
	var previous_clips := EnemyClips.headless
	var previous_rate := Engine.physics_ticks_per_second
	EnemyMotion.headless_idle = true
	EnemyClips.headless = true
	Engine.physics_ticks_per_second = rate
	var enemy = _spawn()
	var at: Vector3 = _game.player.ball_position() - Vector3(sin(1.25), 0.0, cos(1.25)) * 12.0
	enemy.global_position = _game.ctx.terrain.drop_point(at.x, at.z, 15.0)
	await _frames(rate / 2)
	var facing := _heading(enemy)
	var aim := facing.rotated(Vector3.UP, 0.32)
	var original: Vector3 = enemy.global_basis.z
	_warn(enemy, aim)
	var largest := 0.0
	for tick in rate / 3:
		var current := _heading(enemy)
		largest = maxf(largest, facing.angle_to(current))
		facing = current
		await physics_frame
	_t.check("%d Hz continuous commit" % rate, original.angle_to(aim) > 0.4 and largest < 0.23 and facing.angle_to(aim) < 0.02,
		"root turn %.3f, largest turn %.3f, final %.3f rad, floor %s" % [original.angle_to(aim), largest, facing.angle_to(aim), enemy.is_on_floor()])
	enemy.free()
	Engine.physics_ticks_per_second = previous_rate
	EnemyClips.headless = previous_clips
	EnemyMotion.headless_idle = previous


func _mask_pose(plate: MeshInstance3D, rig: Skeleton3D, raised: bool) -> void:
	rig.force_update_all_bone_transforms()
	var arrays := plate.mesh.surface_get_arrays(0)
	var bound := plate.skin != null and plate.get_node(plate.skeleton) == rig and arrays[Mesh.ARRAY_BONES] != null
	_t.check("armor rides the slam rig", bound)
	if not bound:
		return
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var snout := false
	var chin := false
	var fangs := [false, false]
	var tusks := [false, false]
	var fists := [false, false]
	var follows := true
	var rear := rig.find_bone(&"BruteRear")
	var unrock := rig.get_bone_global_rest(rear) * rig.get_bone_global_pose(rear).affine_inverse()
	for vertex in points.size():
		var point := points[vertex]
		var travel := _skinned_vertex(plate, rig, arrays, vertex) - point
		if point.z > 1.5 and absf(point.x) < 0.44 and point.y > -0.31:
			snout = true
			follows = follows and (travel.y > 1.1 and travel.z < -0.48 if raised else travel.y < -0.3 and travel.z > 0.18)
		elif point.z > 1.34 and absf(point.x) < 0.4 and point.y < -0.57:
			chin = true
			var bite := unrock * (point + travel) - point
			follows = follows and (travel.y > 0.7 and bite.y < -0.19 if raised else travel.y < -0.3 and bite.length() < TOLERANCE)
		elif is_equal_approx(point.z, 1.37) and is_equal_approx(point.y, -0.55):
			fangs[int(point.x > 0.0)] = true
			follows = follows and (travel.y > 0.3 if raised else travel.y < -0.15)
		elif point.z > 1.38 and absf(point.x) > 0.78 and is_equal_approx(point.y, 0.29):
			tusks[int(point.x > 0.0)] = true
			var flared_local := unrock * (point + travel) - point
			follows = follows and flared_local.x * signf(point.x) > (0.20 if raised else 0.12)
		elif absf(point.x) > 1.3 and arrays[Mesh.ARRAY_WEIGHTS][vertex * 4] >= 0.999:
			var pad_index := int(point.x > 0.0)
			fists[pad_index] = true
			var pad_bone := rig.find_bone(PADS[pad_index])
			var expected := rig.get_bone_global_pose(pad_bone) * rig.get_bone_global_rest(pad_bone).affine_inverse() * point
			var pad_offset := rig.get_bone_pose_position(pad_bone) - rig.get_bone_rest(pad_bone).origin
			follows = follows and (_skinned_vertex(plate, rig, arrays, vertex).distance_to(expected) < TOLERANCE) \
				and absf(pad_offset.y - (2.5 if raised else -0.47)) < TOLERANCE \
				and not rig.get_bone_pose_rotation(pad_bone).is_equal_approx(rig.get_bone_rest(pad_bone).basis.get_rotation_quaternion())
	_t.check("snout and fangs oppose the jaw; tusks flare; gauntlets track both fists",
		snout and chin and not (fangs + tusks + fists).has(false) and follows, str([raised, snout, chin, fangs, tusks, fists, follows]))


func _cycle() -> void:
	var enemy = _spawn()
	_warn(enemy)
	var first_full := -1
	var first_attack := -1
	var pivot_identity := true
	for frame in 180:
		await physics_frame
		if first_full < 0 and _pad(enemy, 0).y >= 2.5 - TOLERANCE:
			first_full = frame
		if first_attack < 0 and enemy.slams > 0:
			first_attack = frame
		pivot_identity = pivot_identity and enemy.reaction_pivot.transform == Transform3D.IDENTITY
	_t.check("WB-3 release", first_full >= 0 and first_attack - first_full in [19, 20, 21],
		"first full frame %d; first attack frame %d; difference %d physics frames" % [first_full, first_attack, first_attack - first_full])
	_t.check("WB-6 unhit pivot", pivot_identity, "identity through contact and recovery")
	_t.check("WB-4 live cycle", _rest(enemy), "rest after the real warn/live/roam cycle")
	enemy.free()


func _cuts() -> void:
	var enemy = _spawn()
	_warn(enemy)
	await _frames(45)
	var before: Transform3D = enemy.reaction_pivot.transform
	_game.combat._hit(enemy, "ram", 1.0, Vector3.RIGHT, 12.0)
	await _frames(3)
	_t.check("WB-6 ram composition", enemy.reaction_pivot.transform != before and _pad(enemy, 0).y > 0.0,
		"real combat ram tips the reaction pivot while pads remain raised")
	_t.check("base uninterruptible", not enemy.interruptible and enemy.phase == enemy.Phase.WARN,
		"ram leaves this kind's warning intact; the base has no brute stagger cancellation")
	var tilted: Transform3D = enemy.reaction_pivot.transform
	enemy._pose()
	_t.check("WB-6 pose preserves pivot", enemy.reaction_pivot.transform == tilted)
	_game.events.line_state_changed.emit("latched_body", enemy, enemy.global_position, "")
	await _frames(10)
	_game.events.line_state_changed.emit("smash_committed", enemy, enemy.global_position, "")
	await _frames(10)
	_t.check("harpoon smash composition", enemy._line_lean < 0.0 and _pad(enemy, 0).y > 0.0,
		"existing smash brace and rising pad pose compose")
	_game.events.line_state_changed.emit("broke", null, Vector3.ZERO, "")
	# Exercise the common cancellation path without inventing a new stagger rule.
	enemy._end()
	await _frames(2)
	_t.check("WB-4 cancellation", _rest(enemy), "existing _end path resets in 2 frames, under 0.3 seconds")
	enemy.free()
	for removal in ["queue_free", "death", "retry"]:
		enemy = _spawn()
		_warn(enemy)
		await _frames(35)
		_t.check(removal + " starts posed", _pad(enemy, 0).y > 0.0)
		var rig: Skeleton3D = enemy.get_node("ReactionPivot/Skeleton3D")
		if removal == "queue_free":
			enemy.queue_free()
		elif removal == "death":
			enemy.take_damage(enemy.hp + 1.0)
		else:
			_game.flow.retry_stage()
		await _frames(3)
		_t.check("WB-4 " + removal, not is_instance_valid(enemy) and not is_instance_valid(rig),
			"posed body and rig removed in 3 frames; no surviving pose")
		if removal == "retry":
			var replacement = _spawn()
			_t.check("WB-4 retry rest", _rest(replacement), "new stage brute starts with every joint at rest")
			replacement.free()


func _trace(enabled: bool) -> Array:
	await _boot()
	var enemy = _spawn(enabled)
	_warn(enemy)
	var trace := []
	var peak := 0.0
	var control_rest := true
	for frame in 160:
		await physics_frame
		peak = maxf(peak, _pad(enemy, 0).y)
		control_rest = control_rest and _rest(enemy)
		var collider: CollisionShape3D = enemy.find_children("*", "CollisionShape3D", true, false)[0]
		var tele = enemy.telegraph()
		var geometry := {}
		if tele != null:
			geometry = {"transform": tele.global_transform, "shape": tele.shape, "radius": tele.radius,
				"progress": tele.progress, "center": tele.center, "type": tele.type,
				"reach_up": tele.reach_up, "dir": tele.dir, "half_angle": tele.half_angle,
				"length": tele.length, "width": tele.width}
		trace.append([enemy.global_position, enemy.velocity, collider.transform, collider.global_transform,
			geometry, enemy.slams, enemy.phase, enemy._t])
	_t.check("WB-5 control seam " + str(enabled), enemy.slams == 1 and (peak >= 2.5 - TOLERANCE if enabled else control_rest),
		"one real attack; maximum pad rise %.3f m" % peak)
	_game.free()
	_game = null
	return trace


func _invariance() -> void:
	_game.free()
	_game = null
	var posed := await _trace(true)
	var control := await _trace(false)
	var exact := true
	var largest := 0.0
	for frame in posed.size():
		exact = exact and posed[frame] == control[frame]
		for index in [0, 1]:
			largest = maxf(largest, posed[frame][index].distance_to(control[frame][index]))
		for index in [2, 3]:
			var a: Transform3D = posed[frame][index]
			var b: Transform3D = control[frame][index]
			largest = maxf(largest, a.origin.distance_to(b.origin))
			for axis in 3:
				largest = maxf(largest, a.basis[axis].distance_to(b.basis[axis]))
	_t.check("WB-5 visual-only", exact and largest == 0.0,
		"seed 11; 160 physics frames; position, velocity, collider, telegraph, attack frame/phase/clock exact; largest difference %.9f" % largest)


func _machine_pad_y(enemy, index: int) -> float:
	var rig: Skeleton3D = enemy.machine.skeleton
	var bone := rig.find_bone(PADS[index])
	rig.force_update_all_bone_transforms()
	return rig.get_bone_global_pose(bone).origin.y - rig.get_bone_global_rest(bone).origin.y


func _machine_windup(rate: int) -> void:
	var prev_clips := EnemyClips.headless
	var prev_rate := Engine.physics_ticks_per_second
	EnemyClips.headless = true
	Engine.physics_ticks_per_second = rate
	MachineBody.enabled = true
	var enemy = _spawn()
	var has_machine: bool = enemy.machine != null
	_t.check("%d Hz machine brute spawned" % rate, has_machine)
	if not has_machine:
		enemy.free()
		Engine.physics_ticks_per_second = prev_rate
		MachineBody.enabled = false
		EnemyClips.headless = prev_clips
		return
	await physics_frame
	_warn(enemy)
	if T.plant_active("--plant-brute-windup"):
		enemy.warn_seconds += 0.25
	var ring = enemy.telegraph()
	var center: Vector3 = ring.center
	var want_r: float = enemy.grown(enemy.SLAM_RADIUS)
	var inside_edge := center + Vector3.RIGHT * (want_r - 0.01)
	var outside_edge := center + Vector3.RIGHT * (want_r + 0.02)
	inside_edge.y = ring.terrain.height_at(inside_edge)
	outside_edge.y = ring.terrain.height_at(outside_edge)
	_t.check("%d Hz machine slam mark matches real radius" % rate,
		is_equal_approx(ring.radius, want_r) and ring.contains(center)
		and ring.contains(inside_edge) and not ring.contains(outside_edge),
		"radius %.3f vs %.3f" % [ring.radius, want_r])
	var flashes := []
	ring.went_live.connect(func(): flashes.append(true))
	var delta := 1.0 / float(rate)
	var peak := Vector2(-INF, -INF)
	var struck_pad := Vector2(INF, INF)
	var contact := -1
	var saw_strike := false
	for tick in range(1, ceili(rate * 3.5)):
		await physics_frame
		if enemy.slams == 0:
			peak.x = maxf(peak.x, _machine_pad_y(enemy, 0))
			peak.y = maxf(peak.y, _machine_pad_y(enemy, 1))
			continue
		if contact < 0:
			contact = tick
		var elapsed := (tick - contact) * delta
		if elapsed <= 0.16:
			saw_strike = saw_strike or enemy.machine.clip == "strike"
			struck_pad.x = minf(struck_pad.x, _machine_pad_y(enemy, 0))
			struck_pad.y = minf(struck_pad.y, _machine_pad_y(enemy, 1))
	var timing_ok := contact >= 0 and flashes.size() == 1 and absf(contact * delta - enemy.SLAM_WARN) <= delta + 0.0001
	var pads_ok := peak.x >= 1.0 and peak.y >= 1.0 and saw_strike and struck_pad.x <= -0.15 and struck_pad.y <= -0.15
	var rest_ok: bool = enemy.machine.clip == "rest" and absf(_machine_pad_y(enemy, 0)) < 0.05 and absf(_machine_pad_y(enemy, 1)) < 0.05
	_t.check("%d Hz machine slam timing matches real blow" % rate, timing_ok,
		"contact %.3fs vs %.3fs, flashes %d" % [contact * delta, enemy.SLAM_WARN, flashes.size()])
	_t.check("%d Hz machine fists raise, slam and settle" % rate, pads_ok and rest_ok,
		"peak=(%.3f, %.3f) strike=(%.3f, %.3f) saw_strike=%s end_clip=%s end_y=(%.3f, %.3f)" % [
			peak.x, peak.y, struck_pad.x, struck_pad.y, saw_strike, enemy.machine.clip,
			_machine_pad_y(enemy, 0), _machine_pad_y(enemy, 1)])
	enemy.free()
	Engine.physics_ticks_per_second = prev_rate
	MachineBody.enabled = false
	EnemyClips.headless = prev_clips


func _run() -> void:
	_t.eq("E09 pose name", EventKinds.ATTACK_ROWS["E09"]["pose"], "e09_pads_raise")
	await _boot()
	_samples()
	for rate in [60, 90, 120]:
		_contact(rate)
		_stride(rate)
		await _turn(rate)
		await _machine_windup(rate)
	await _cycle()
	await _cuts()
	await _invariance()
	quit(_t.verdict())


# Apply the imported skin matrices to actual pad vertices; a moving joint with an
# unbound mesh cannot satisfy the range check. Skinning does not need a GPU.
func _skinned_pads(enemy) -> void:
	var body: MeshInstance3D = enemy.get_node("ReactionPivot/BruteBody")
	var rig: Skeleton3D = enemy.get_node("ReactionPivot/Skeleton3D")
	_t.check("live body skinned to the rig", not body.skeleton.is_empty() and body.get_node_or_null(body.skeleton) == rig,
		"BruteBody.skeleton %s resolves to %s" % [body.skeleton, body.get_node_or_null(body.skeleton)])
	rig.force_update_all_bone_transforms()
	var minimum_travel := INF
	var lowest := INF
	var seen := [0, 0]
	for surface in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for vertex in vertices.size():
			# Blended arm vertices bridge the shoulder; only the rigid pads travel the full rise.
			if weights[vertex * 4] < 1.0:
				continue
			var bind := joints[vertex * 4]
			var bone := body.skin.get_bind_bone(bind)
			if bone < 0:
				bone = rig.find_bone(body.skin.get_bind_name(bind))
			var pad := PADS.find(rig.get_bone_name(bone))
			if pad < 0:
				continue
			seen[pad] += 1
			var moved: Vector3 = rig.get_bone_global_pose(bone) * body.skin.get_bind_pose(bind) * vertices[vertex]
			minimum_travel = minf(minimum_travel, moved.distance_to(vertices[vertex]))
			lowest = minf(lowest, moved.y)
	_t.check("WB-2 skinned geometry", seen[0] > 0 and seen[1] > 0 and minimum_travel >= 2.499 and lowest > 1.55,
		"actual pad vertices %s; minimum travel %.3f m; full-pose bottom %.3f m above resting shoulders" % [seen, minimum_travel, lowest])


# Apply every influence, including BruteRear, to a vertex of the live body.
func _skinned_vertex(body: MeshInstance3D, rig: Skeleton3D, arrays: Array, vertex: int) -> Vector3:
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var moved := Vector3.ZERO
	for slot in 4:
		var weight := weights[vertex * 4 + slot]
		if weight <= 0.0:
			continue
		var bind := joints[vertex * 4 + slot]
		var bone := body.skin.get_bind_bone(bind)
		if bone < 0:
			bone = rig.find_bone(body.skin.get_bind_name(bind))
		moved += (rig.get_bone_global_pose(bone) * body.skin.get_bind_pose(bind) * vertices[vertex]) * weight
	return moved


# PC-1: the shared arm/pad ring and shoulder ring are selected by their rest geometry,
# never their weights. Wrong weights must fail, rather than remove vertices from the check.
# Compare all three axes with the pad and reared torso's transformed contact positions.
func _arms(enemy) -> void:
	var rig: Skeleton3D = enemy.get_node("ReactionPivot/Skeleton3D")
	var body: MeshInstance3D = enemy.get_node("ReactionPivot/BruteBody")
	var worst := 0.0
	var axes := Vector3.ZERO
	var seen := [0, 0]
	var samples := 0
	for side in 2:
		var sign_x := -1.0 if side == 0 else 1.0
		var top_center := Vector3(sign_x * 0.48, 0.6, 0.02)
		var axis := (Vector3(sign_x * 0.5, -0.4, 0.12) - top_center).normalized()
		for progress in [0.0, 0.4, 0.8]:
			enemy._t = enemy.warn_seconds * progress
			enemy._pose()
			rig.force_update_all_bone_transforms()
			var rings := [[], []]
			for surface in body.mesh.get_surface_count():
				if body.get_surface_override_material(surface) != enemy._material:
					continue
				var arrays := body.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for vertex in vertices.size():
					for ring in 2:
						var center := top_center - Vector3.UP * (0.15 if ring == 1 else 0.0)
						var offset := vertices[vertex] - center
						if absf(offset.dot(axis)) > 0.0001 or absf(offset.length() - 0.14) > 0.0001:
							continue
						if not rings[ring].has(vertices[vertex]):
							rings[ring].append(vertices[vertex])
						var bone := rig.find_bone(PADS[side] if ring == 0 else &"BruteRear")
						var expected := rig.get_bone_global_pose(bone) * rig.get_bone_global_rest(bone).affine_inverse() * vertices[vertex]
						var gap := (_skinned_vertex(body, rig, arrays, vertex) - expected).abs()
						axes = axes.max(gap)
						worst = maxf(worst, gap.length())
			seen[side] = rings[0].size()
			# At least six distinct ring positions, despite normal/material seam duplicates.
			if rings[0].size() < 6 or rings[1].size() < 6:
				worst = INF
			samples += 1
	_t.check("PC-1 arm joined", samples == 6 and worst < 0.02,
		"6 samples at progress 0/0.4/0.8, torso rear 0/15/30 degrees; arm top vertices %s; x/y/z gaps %.4f/%.4f/%.4f m; widest gap %.4f m" % [seen, axes.x, axes.y, axes.z, worst])
