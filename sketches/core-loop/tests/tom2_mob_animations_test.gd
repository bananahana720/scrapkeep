extends SceneTree
# guards: src/combat/kite_drone.gd _build_tool
# guards: src/combat/pit_jaw.gd _build_tool

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const WindupPoses := preload("res://src/presentation/windup_poses.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyGait := preload("res://src/presentation/enemy_gait.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

const SETTLED_TICKS := 180

const W23_KINDS := [
	"burrower", "drill_crew", "prop_crew", "pit_jaw",
	"line_cutter", "anchor_crew", "kite_drone", "ballast_heavy", "gap_net",
]

var _game
var _t := T.new("tom2_mob_animations_test")


class RenderErrors extends Logger:
	var errors: Array[String] = []

	func _log_error(function: String, _file: String, _line: int, code: String,
			rationale: String, _editor_notify: bool, error_type: int,
			_traces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			errors.append("%s %s %s" % [function, code, rationale])


func _check_surfaces(node: Node, tag: String) -> void:
	var missing: Array[String] = []
	var surfaces := 0
	for view: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or not view.is_visible_in_tree():
			continue
		for i in view.mesh.get_surface_count():
			surfaces += 1
			if view.get_active_material(i) == null:
				missing.append("%s surface %d" % [node.get_path_to(view), i])
	for batch: MultiMeshInstance3D in node.find_children("*", "MultiMeshInstance3D", true, false):
		if not batch.is_visible_in_tree() or batch.multimesh == null or batch.multimesh.mesh == null:
			continue
		var mesh := batch.multimesh.mesh
		for i in mesh.get_surface_count():
			surfaces += 1
			if batch.material_override == null and mesh.surface_get_material(i) == null:
				missing.append("%s surface %d" % [node.get_path_to(batch), i])
	_t.check("%s visible surfaces have materials" % tag, surfaces > 0 and missing.is_empty(),
		"%d surfaces, missing %s" % [surfaces, missing])


func _initialize() -> void:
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
	_game.ctx.rng.seed = 17
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _spawn(kind: String, x := -100.0):
	var enemy = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(x, -90.0, 2.0))
	enemy.hp = 100000.0
	if "_rest" in enemy:
		enemy._rest = 999.0
	return enemy


func _transform_delta(a: Transform3D, b: Transform3D) -> float:
	var pos_d := a.origin.distance_to(b.origin)
	var rot_d := a.basis.orthonormalized().get_rotation_quaternion().angle_to(b.basis.orthonormalized().get_rotation_quaternion())
	var scale_d := a.basis.get_scale().distance_to(b.basis.get_scale())
	return pos_d + rot_d + scale_d


func _is_animated_motion(samples: Array[Transform3D]) -> bool:
	if samples.size() < 2:
		return false
	var peak := 0.0
	for i in range(1, samples.size()):
		peak = maxf(peak, _transform_delta(samples[0], samples[i]))
	return peak > 0.01


func _is_reduced_still(samples: Array[Transform3D]) -> bool:
	for xf in samples:
		if not xf.is_equal_approx(Transform3D.IDENTITY):
			return false
	return true


func _check_coverage() -> void:
	var missing_clips: Array[String] = []
	for kind in WindupRows.ROWS:
		if not EnemyClips.supports_kind(String(kind)):
			missing_clips.append(String(kind))
	_t.check("every roster and rogue kind has clip support", missing_clips.is_empty(),
		"missing: %s" % [missing_clips])

	var missing_poses: Array[String] = []
	for id in EventKinds.ATTACK_ROWS:
		var row: Dictionary = EventKinds.ATTACK_ROWS[id]
		if row["group"] != "enemy":
			continue
		var pose := String(row["pose"])
		if not WindupPoses.has_pose(pose):
			missing_poses.append(pose)
			continue
		var w := WindupPoses.windup(pose, 0.85, 0.4, 1.0)
		var r := WindupPoses.release(pose, 0.05, 1.0)
		if w.is_equal_approx(Basis.IDENTITY) or r.is_equal_approx(Basis.IDENTITY):
			missing_poses.append(pose + "(identity)")
	_t.check("every enemy attack has non-identity windup and release poses", missing_poses.is_empty(),
		"missing: %s" % [missing_poses])


func _check_gait_flinch() -> void:
	EnemyMotion.headless_idle = true
	EnemyMotion.motion_scale = 1.0
	var body := Node3D.new()
	root.add_child(body)
	var gait := EnemyGait.new()
	var dt := 1.0 / float(Engine.physics_ticks_per_second)

	gait.flinch(Vector3.RIGHT, 1.0)
	var peak_angle := 0.0
	var peak_x := 0.0
	var any_y := false
	for i in 10:
		gait.step(dt, body, Vector3.ZERO, 0.8, false)
		peak_angle = maxf(peak_angle, gait.tilt.basis.get_rotation_quaternion().get_angle())
		peak_x = maxf(peak_x, gait.turn.origin.x)
		any_y = any_y or absf(gait.turn.origin.y) > 0.0001
	_t.check("gait flinch produces directional recoil without vertical lift",
		peak_angle > 0.12 and peak_x > 0.05 and not any_y,
		"angle %.3f rad, kick_x %.3f m" % [peak_angle, peak_x])

	gait.flinch(Vector3.LEFT, 1.0)
	gait.step(dt, body, Vector3.ZERO, 0.8, false)
	gait.step(dt, body, Vector3.ZERO, 0.8, false)
	_t.check("gait flinch opposes hit direction", gait.turn.origin.x < -0.02,
		"kick_x %.3f m" % gait.turn.origin.x)

	for i in 30:
		gait.step(dt, body, Vector3.ZERO, 0.8, false)
	_t.check("gait flinch settles back to identity",
		not gait.flinching() and gait.tilt.is_equal_approx(Transform3D.IDENTITY) and gait.turn.origin.is_equal_approx(Vector3.ZERO))

	EnemyMotion.motion_scale = 0.0
	gait.flinch(Vector3.RIGHT, 1.0)
	var reduced_ok := true
	for i in 10:
		gait.step(dt, body, Vector3.ZERO, 0.8, false)
		reduced_ok = reduced_ok and gait.tilt.is_equal_approx(Transform3D.IDENTITY) and gait.turn.origin.is_equal_approx(Vector3.ZERO)
	_t.check("reduced motion silences gait flinch impulse", reduced_ok)
	EnemyMotion.motion_scale = 1.0
	body.free()


func _driver_joint(driver) -> Node3D:
	if driver == null:
		return null
	if driver._procedural:
		return driver._proc_joint as Node3D
	if not driver._joints.is_empty():
		return driver._joints[0]["joint"] as Node3D
	return null


# A crew machine plays its own poses: every one of its bones is looked at.
func _bones_of(machine) -> Array[Transform3D]:
	var out: Array[Transform3D] = [machine.transform]
	for bone in machine.skeleton.get_bone_count():
		out.append(machine.skeleton.get_bone_global_pose(bone))
	return out


func _farthest(a: Array[Transform3D], b: Array[Transform3D]) -> float:
	var far := 0.0
	for i in a.size():
		far = maxf(far, _transform_delta(a[i], b[i]))
	return far


func _check_crew_machine(enemy, kind: String, dt: float) -> void:
	var machine = enemy.machine
	_t.check("%s plays itself" % kind, enemy.seated_clips() == machine and machine.enemy == enemy)
	enemy.set_physics_process(false)
	var rest := _bones_of(machine)
	var tool_at := {}
	for part in machine.parts():
		tool_at[part.name] = part.at
	var moved := 0.0
	for f in 90:
		machine._physics_process(dt)
		moved = maxf(moved, _farthest(rest, _bones_of(machine)))
	_t.check("%s idle animates (not static mannequin)" % kind, moved > 0.01, "%.3f" % moved)
	enemy._atk = {"phase": "windup", "progress": 0.85, "tele": null}
	for f in ceili(0.2 / dt):
		machine._physics_process(dt)
	var wound := _bones_of(machine)
	_t.check("%s windup clip engages with distinct pose" % kind, machine.clip == "windup" and _farthest(rest, wound) > 0.05)
	var tools: Array = machine.parts().filter(func(part): return part.tool)
	_t.check("%s raises its tool in WARN" % kind, not tools.is_empty() and tools.all(func(part): return _transform_delta(tool_at[part.name], part.at) > 0.05),
		str(tools.map(func(part): return part.name)))
	enemy._atk = {"phase": "strike", "progress": 1.0, "tele": null}
	enemy.attack_phase.emit({"phase": "strike"})
	for f in ceili(0.1 / dt):
		machine._physics_process(dt)
	_t.check("%s attack clip snaps into follow-through" % kind, machine.clip == "strike" and _farthest(wound, _bones_of(machine)) > 0.05)
	enemy._atk = {}


func _death_driver(holder: Node) -> Node:
	if holder == null:
		return null
	var own := holder.find_child("EnemyClips", true, false)
	return own if own != null else holder.find_child("LastSecond", true, false)


func _check_w23_clips_and_death() -> void:
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	EnemyMotion.motion_scale = 1.0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)

	for i in W23_KINDS.size():
		var kind: String = W23_KINDS[i]
		var enemy = _spawn(kind, -100.0 + float(i) * 6.0)
		await _frames(2)
		_check_surfaces(enemy, kind)
		if enemy.machine != null:
			_check_crew_machine(enemy, kind, dt)
			enemy.free()
			continue
		var driver = enemy._clips
		var joint := _driver_joint(driver)
		_t.check("%s seats EnemyClips" % kind, driver != null and is_instance_valid(joint))
		if driver == null or joint == null:
			enemy.free()
			continue
		enemy.set_physics_process(false)
		var idle_samples: Array[Transform3D] = []
		for f in 90:
			driver._physics_process(dt)
			idle_samples.append(joint.transform)
		_t.check("%s idle animates (not static mannequin)" % kind, _is_animated_motion(idle_samples))

		enemy._atk = {"phase": "windup", "progress": 0.85, "tele": null}
		driver._physics_process(dt)
		var wind_xf: Transform3D = joint.transform
		_t.check("%s windup clip engages with distinct pose" % kind,
			driver.clip == "windup" and not wind_xf.is_equal_approx(Transform3D.IDENTITY))

		enemy._atk = {"phase": "strike", "progress": 1.0, "tele": null}
		driver._on_attack_phase({"phase": "strike"})
		driver._physics_process(dt)
		driver._physics_process(dt)
		driver._physics_process(dt)
		var atk_xf: Transform3D = joint.transform
		_t.check("%s attack clip snaps into follow-through" % kind,
			driver.clip == "attack" and _transform_delta(wind_xf, atk_xf) > 0.05)

		enemy._atk = {}
		var atk_len: float = EnemyClips.PROCEDURAL_ATTACK_LENGTH if driver._procedural else float(driver.lib.anims.attack.length)
		for f in int(ceil(atk_len / dt)) + 10:
			driver._physics_process(dt)
		enemy.react("flinch", Vector3.RIGHT)
		driver._physics_process(dt)
		driver._physics_process(dt)
		_t.check("%s hit clip plays on strike" % kind, driver.clip == "hit")
		enemy.free()

	var death_kinds := ["drill_crew", "kite_drone", "line_cutter", "pit_jaw"]
	for kind in death_kinds:
		var enemy = _spawn(kind, -80.0)
		await _frames(2)
		var parent: Node = enemy.get_parent()
		var existing := parent.get_children().filter(func(c): return c is EnemyMotion)
		enemy.take_damage(enemy.hp + 1.0)
		var holder: Node = parent.get_node_or_null("DeathClip")
		var d_driver = _death_driver(holder)
		_t.check("%s death plays mechanical collapse clip before scatter" % kind,
			holder != null and d_driver != null and d_driver.clip == "death")
		if holder != null:
			_check_surfaces(holder, kind + " collapse")
		var death_len: float = EnemyClips.PROCEDURAL_DEATH_LENGTH if (d_driver == null or d_driver._procedural or d_driver.lib.is_empty()) else float(d_driver.lib.anims.death.length)
		await _frames(int(ceil(death_len * Engine.physics_ticks_per_second)) + 6)
		# An earlier wreck may still be bouncing and own the unsuffixed name.
		var scattered := parent.get_children().filter(func(c): return c is EnemyMotion and not existing.has(c))
		await _frames(2)
		var stays := OffShift.manner_of(kind) != ""
		_t.check("%s death collapse hands off to one scatter" % kind, scattered.size() == 1, "%d new wrecks" % scattered.size())
		_t.check("%s collapse %s" % [kind, "keeps the body" if stays else "frees the body"], is_instance_valid(holder) == stays)
		for wreck in scattered:
			_check_surfaces(wreck, kind + " scatter")
		if stays:
			await _check_stays(kind, holder)
		await _frames(4)


# A heavy one goes off shift where it fell: down on the ground, at rest, and
# nothing of it solid to the ball.
func _check_stays(kind: String, body: Node3D) -> void:
	var standing := OffShift.standing(self)
	_t.check("%s goes off shift, once" % kind, standing.size() == 1, "%d standing" % standing.size())
	if standing.is_empty() or not is_instance_valid(body):
		return
	var wreck: Node3D = standing[0]
	_t.check("%s is the body that was beaten" % kind, wreck.is_ancestor_of(body) and body.is_visible_in_tree())
	await _frames(SETTLED_TICKS)
	var solid: Array[Node] = [wreck]
	solid.append_array(wreck.find_children("*", "CollisionObject3D", true, false))
	solid = solid.filter(func(c: CollisionObject3D) -> bool:
		return c.collision_mask != 0 or c.collision_layer & ~Augments.GRAPPLE_HANDLE_MASK != 0)
	_t.check("%s has nothing in the ball's way" % kind, solid.is_empty(), str(solid))
	var at := wreck.global_position
	var low := _reach(wreck).x
	var ground: float = _game.ctx.terrain.height(at.x, at.z)
	_t.check("%s does not hover, and is there to be seen" % kind, low - ground < 0.3 and _reach(wreck).y - ground > 0.8,
		"%.2f to %.2f m over the ground" % [low - ground, _reach(wreck).y - ground])
	await _frames(SETTLED_TICKS)
	_t.check("%s stays there at rest" % kind, is_instance_valid(wreck) and body.is_visible_in_tree()
		and wreck.global_position.distance_to(at) < 0.02 and absf(_reach(wreck).x - low) < 0.05)
	OffShift.clear(self)


# How low and how high its drawn body goes.
func _reach(body: Node3D) -> Vector2:
	var reach := Vector2(INF, -INF)
	for view: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if view.mesh != null and view.is_visible_in_tree() and view.name != &"BreakLamp":
			for surface in view.mesh.get_surface_count():
				for point: Vector3 in view.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					var y := (view.global_transform * point).y
					reach = Vector2(minf(reach.x, y), maxf(reach.y, y))
	return reach


func _check_articulated_parts() -> void:
	EnemyClips.headless = false
	EnemyMotion.headless_idle = true
	EnemyMotion.motion_scale = 1.0

	# The next two are crew machines now (machine_bodies_test.gd). This is the crew behind the "machines off" switch.
	MachineBody.enabled = false
	var cutter = _spawn("line_cutter", -54.0)
	cutter.set_physics_process(false)
	cutter.phase = cutter.Phase.WARN
	cutter._t = cutter.warn_seconds * 0.75
	cutter._pose()
	var disc_spin: float = absf(cutter._disc.rotation.y)
	cutter.phase = cutter.Phase.LIVE
	cutter._t = 0.04
	cutter._pose()
	var follow_arm: float = cutter._throw_arm.rotation.x
	_t.check("line_cutter spins blade in WARN and follows through in LIVE",
		disc_spin > 1.0 and follow_arm > 0.3, "spin %.2f, arm %.2f" % [disc_spin, follow_arm])
	cutter.free()

	var kite = _spawn("kite_drone", -48.0)
	kite.set_physics_process(false)
	var rig: Skeleton3D = kite._windup_rig
	var wing_bone: int = kite._wing_bones[0]
	var wing_rest := rig.get_bone_rest(wing_bone).basis.get_rotation_quaternion()
	kite.phase = kite.Phase.WARN
	kite._t = kite.warn_seconds
	kite._pose()
	var fold_deg := rad_to_deg(wing_rest.angle_to(rig.get_bone_pose_rotation(wing_bone)))
	_t.check("kite_drone folds wings sharply in WARN", fold_deg > 18.0, "fold %.1f deg" % fold_deg)
	kite.free()
	MachineBody.enabled = true

	var ballast = _spawn("ballast_heavy", -42.0)
	ballast.set_physics_process(false)
	var body_rest: float = ballast._body_rest_y
	ballast.phase = ballast.Phase.WARN
	ballast._t = ballast.warn_seconds
	ballast._pose()
	var hoisted: float = ballast._body.position.y - body_rest if ballast._body != null else 0.0
	ballast.phase = ballast.Phase.LIVE
	ballast._t = 0.02
	ballast._pose()
	var slammed: float = ballast._body.position.y - body_rest if ballast._body != null else 0.0
	_t.check("ballast_heavy hoists slab in WARN and slams down in LIVE",
		hoisted > 0.25 and slammed < -0.05, "hoist %.3f, slam %.3f" % [hoisted, slammed])
	ballast.free()

	MachineBody.enabled = false
	var anchor = _spawn("anchor_crew", -36.0)
	anchor.set_physics_process(false)
	anchor.phase = anchor.Phase.WARN
	anchor._t = anchor.warn_seconds
	anchor._pose()
	var pre_reel: float = absf(anchor._reel.rotation.x)
	anchor.phase = anchor.Phase.LIVE
	anchor._t = 0.04
	anchor._pose()
	var hook_bone: int = anchor._windup_rig.find_bone("HostileHook")
	var hook_cast: float = anchor._windup_rig.get_bone_pose_position(hook_bone).z - anchor._windup_rig.get_bone_rest(hook_bone).origin.z
	_t.check("anchor_crew pre-tensions reel in WARN and lunges hook in LIVE",
		pre_reel > 0.2 and hook_cast > 0.1, "reel %.2f, hook %.2f" % [pre_reel, hook_cast])
	anchor.free()
	MachineBody.enabled = true

	var prop = _spawn("prop_crew", -30.0)
	prop.set_physics_process(false)
	var roof_rest_y: float = prop._roof_rest.y
	prop.phase = prop.Phase.WARN
	prop._t = prop.warn_seconds
	prop._pose()
	var roof_heave: float = prop._roof.position.y - roof_rest_y
	_t.check("prop_crew heaves overhead canopy in WARN", roof_heave > 0.15, "heave %.3f m" % roof_heave)
	prop.free()

	var jaw = _spawn("pit_jaw", -24.0)
	jaw.set_physics_process(false)
	jaw._jaw.top_level = true
	jaw._jaw_set = jaw.global_position
	jaw.phase = jaw.Phase.WARN
	jaw._t = jaw.warn_seconds * 0.9
	jaw._pose()
	var gape_y: float = jaw._jaw.scale.y
	_t.check("pit_jaw gapes mandibles in WARN", gape_y > 1.4, "scale.y %.2f" % gape_y)
	jaw.free()

	var burrow = _spawn("burrower", -18.0)
	burrow.set_physics_process(false)
	burrow.phase = burrow.Phase.WARN
	burrow._t = burrow.warn_seconds * 0.8
	burrow._pose()
	var marker_swell: float = burrow._marker.scale.y
	_t.check("burrower marker swells and churns in WARN", marker_swell > 1.1, "scale.y %.2f" % marker_swell)
	burrow.free()

	var net = _spawn("gap_net", -12.0)
	net.set_physics_process(false)
	net.phase = net.Phase.WARN
	net._t = net.warn_seconds * 0.8
	net._pose()
	var batten_lift: float = net._batten.position.y - net._batten_rest.y if net._batten != null else 0.0
	_t.check("gap_net lifts batten under charge in WARN", batten_lift > 0.08, "lift %.3f m" % batten_lift)
	net.free()


func _check_planted_traps() -> void:
	var frozen: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]
	_t.check("planted static-mannequin trap fails motion check", not _is_animated_motion(frozen))

	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	EnemyMotion.motion_scale = 0.0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var still = _spawn("pit_jaw", -70.0)
	await _frames(2)
	var driver = still._clips
	var joint := _driver_joint(driver)
	still.set_physics_process(false)
	var reduced_samples: Array[Transform3D] = []
	for f in 16:
		driver._physics_process(dt)
		reduced_samples.append(joint.transform)
	_t.check("reduced motion holds idle joint at identity", _is_reduced_still(reduced_samples))
	_t.check("reduced motion silences WindupPoses",
		WindupPoses.windup("e20_bit_lower", 0.8, 0.4, EnemyMotion.motion_scale).is_equal_approx(Basis.IDENTITY)
		and WindupPoses.release("e20_bit_lower", 0.05, EnemyMotion.motion_scale).is_equal_approx(Basis.IDENTITY))
	var planted_drift: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.0, 0.08, 0.0))]
	_t.check("planted reduced_motion drift trap fails stillness check", not _is_reduced_still(planted_drift))
	still.free()
	EnemyMotion.motion_scale = 1.0
	EnemyClips.reset_for_tests()
	EnemyMotion.headless_idle = false


func _capture_out_dir() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-out="):
			return arg.trim_prefix("--capture-out=")
	return ""


func _run_capture(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _boot()
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	EnemyMotion.motion_scale = 1.0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var sheets := {
		"w23_mob_anim_strip_a": ["drill_crew", "ballast_heavy", "line_cutter", "kite_drone"],
		"w23_mob_anim_strip_b": ["anchor_crew", "prop_crew", "pit_jaw", "burrower"],
	}
	var studio := Node3D.new()
	studio.name = "AnimCaptureStudio"
	root.add_child(studio)
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.21)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.80, 0.88)
	env.ambient_light_energy = 0.85
	world_env.environment = env
	studio.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	sun.light_energy = 1.6
	studio.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(24.0, 24.0)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.24, 0.26, 0.29)
	floor_mat.roughness = 0.9
	floor_mesh.material_override = floor_mat
	var origin := Vector3(0.0, 220.0, 0.0)
	floor_mesh.position = origin + Vector3(0.0, -1.1, 0.0)
	studio.add_child(floor_mesh)

	var vp := SubViewport.new()
	vp.size = Vector2i(480, 270)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = false
	studio.add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 38.0
	vp.add_child(cam)
	cam.current = true
	cam.look_at_from_position(origin + Vector3(3.4, 2.2, 5.2), origin + Vector3(0.0, 0.45, 0.0), Vector3.UP)

	for sheet_name in sheets:
		var kinds: Array = sheets[sheet_name]
		var img_1080 := Image.create_empty(1920, 1080, false, Image.FORMAT_RGB8)
		img_1080.fill(Color(0.08, 0.09, 0.11))
		for row_idx in kinds.size():
			var kind := String(kinds[row_idx])
			var enemy = _game.combat.spawn_enemy(kind, origin)
			enemy.hp = 100000.0
			if "_rest" in enemy:
				enemy._rest = 999.0
			await _frames(2)
			enemy.set_physics_process(false)
			enemy.global_position = origin
			enemy.rotation = Vector3.ZERO
			if kind == "burrower":
				enemy._set_hidden(false)
			var driver = enemy._clips
			var cam_pos := origin + Vector3(3.6, 2.4, 5.6)
			var cam_aim := origin + Vector3(0.0, 0.5, 0.0)
			if kind == "prop_crew":
				cam_pos = origin + Vector3(4.8, 3.1, 7.2)
				cam_aim = origin + Vector3(0.0, 1.3, 0.0)
			elif kind == "kite_drone":
				cam_pos = origin + Vector3(3.8, 2.3, 5.8)
				cam_aim = origin + Vector3(0.0, 0.7, 0.0)
			cam.look_at_from_position(cam_pos, cam_aim, Vector3.UP)

			for col_idx in 4:
				match col_idx:
					0:
						enemy.phase = enemy.Phase.ROAM
						enemy._t = 0.0
						enemy._atk = {}
						for s in 12:
							enemy._pose()
							if driver != null:
								driver._physics_process(dt)
							enemy._update_reaction(dt)
					1:
						enemy.phase = enemy.Phase.WARN
						enemy._t = enemy.warn_seconds * 0.88
						enemy._atk = {"instance": 100 + row_idx, "row": enemy._facts_row(false), "phase": "windup", "progress": 0.88, "tele": null}
						for s in 8:
							enemy._pose()
							if driver != null:
								driver._physics_process(dt)
							enemy._update_reaction(dt)
					2:
						enemy.phase = enemy.Phase.LIVE
						enemy._t = 0.03
						enemy._atk = {"instance": 100 + row_idx, "row": enemy._facts_row(false), "phase": "strike", "progress": 1.0, "tele": null}
						if driver != null:
							driver._on_attack_phase({"phase": "strike"})
						for s in 3:
							enemy._pose()
							if driver != null:
								driver._physics_process(dt)
							enemy._update_reaction(dt)
					3:
						enemy.phase = enemy.Phase.ROAM
						enemy._t = 0.0
						enemy._atk = {}
						for s in 25:
							if driver != null:
								driver._physics_process(dt)
						enemy.react("stagger", Vector3.RIGHT)
						if enemy._gait != null:
							enemy._gait.flinch(Vector3.RIGHT, 1.2)
						for s in 4:
							enemy._pose()
							if driver != null:
								driver._physics_process(dt)
							enemy._update_reaction(dt)
				await process_frame
				await process_frame
				var cell: Image = vp.get_texture().get_image()
				if cell.get_format() != Image.FORMAT_RGB8:
					cell.convert(Image.FORMAT_RGB8)
				img_1080.blit_rect(cell, Rect2i(0, 0, 480, 270), Vector2i(col_idx * 480, row_idx * 270))
			enemy.free()
		var p1080 := out_dir.path_join(sheet_name + "_1080p.png")
		img_1080.save_png(p1080)
		var img_720 := img_1080.duplicate()
		img_720.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		var p720 := out_dir.path_join(sheet_name + "_720p.png")
		img_720.save_png(p720)
		print("CAPTURED %s and %s" % [p1080, p720])
	studio.free()
	EnemyMotion.motion_scale = 1.0
	EnemyClips.reset_for_tests()
	EnemyMotion.headless_idle = false
	_game.free()
	quit(0)


func _run() -> void:
	var out_dir := _capture_out_dir()
	if out_dir != "":
		await _run_capture(out_dir)
		return
	_check_coverage()
	_check_gait_flinch()
	await _boot()
	var log := RenderErrors.new()
	OS.add_logger(log)
	await _check_w23_clips_and_death()
	_check_articulated_parts()
	await _check_planted_traps()
	_game.free()
	OS.remove_logger(log)
	_t.check("mob animation and breakup without engine errors", log.errors.is_empty(), str(log.errors))
	quit(_t.verdict())
