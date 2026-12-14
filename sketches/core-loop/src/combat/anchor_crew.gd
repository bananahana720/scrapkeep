extends "res://src/combat/creature_counter.gd"

const LANE_LENGTH := 18.0
const LANE_WIDTH := 2.4
const PULL := 6.0
const DOWN := 14.0
const WINCH := 2.0
const NEAR := 1.5
const POST_HEIGHT := 1.2
const HP := 60.0

var winched := 0
var _windup_rig: Skeleton3D
var _reel: MeshInstance3D
var _pose_clock := 0.0
var _fluke_mount: Node3D
var _releasing := false


func _configure(threat: float) -> void:
	_releasing = false
	_pose_clock = 0.0
	if _fluke_mount != null:
		_fluke_mount.transform = Transform3D.IDENTITY
	_set_health(HP * threat)
	scrap_value = 5
	weight = 2.0
	walk_speed = 2.6
	keep_near = 6.0
	warn_seconds = 1.0
	live_seconds = WINCH + 0.1
	rest_seconds = 3.5
	attack_range = 20.0


func _build_tool() -> void:
	_fit_deck()
	var parts := _parts()
	if not parts.is_empty():
		_crew.free()
		_crew = null
		_base_color = Color.WHITE
		_material.albedo_color = Color.WHITE
		_material.vertex_color_use_as_albedo = true
		Palette.surface_grain(_material)
		_windup_rig = parts.rig.instantiate() as Skeleton3D
		_visual_parent().add_child(_windup_rig)
		for part in parts.meshes:
			if part.mesh != null and part.mesh.has_meta("bake_safe"):
				part.mesh.remove_meta("bake_safe")
			var mi := MeshInstance3D.new()
			mi.name = part.name
			mi.mesh = part.mesh
			mi.transform = part.xform
			if part.flash >= 0:
				mi.set_surface_override_material(part.flash, _material)
			_visual_parent().add_child(mi)
			if part.skin != null:
				mi.skin = part.skin
				mi.skeleton = mi.get_path_to(_windup_rig)
			if part.name == "DeckReel":
				_reel = mi
		return
	_cylinder(0.55, 0.9, Palette.CHARCOAL, Vector3(0.0, 0.9, -CREW_RADIUS - 0.5))
	_box(Vector3(0.3, POST_HEIGHT * 2.0, 0.3), Palette.CHARCOAL, Vector3(0.0, POST_HEIGHT, -CREW_RADIUS - 0.5))


func _fit_deck() -> void:
	_fluke_mount = Node3D.new()
	_fluke_mount.name = "FlukeMount"
	_visual_parent().add_child(_fluke_mount)
	var cleats := Forge.cluster(_visual_parent(), "Treads", 2, Palette.SODIUM)
	for index in 2:
		var side := 1 - 2 * index
		var foot := Basis(Vector3.UP, side * 0.22).scaled_local(Vector3(1.42, 1.16, 1.38))
		cleats.place(index, Transform3D(foot, Vector3(side * 0.62, -half_height, side * 0.17)))
	var patch := BoxMesh.new()
	patch.size = Vector3(2.0, 0.6, 2.0)
	var shade := ShaderMaterial.new()
	shade.shader = preload("res://assets/shaders/roll_shadow.gdshader")
	shade.render_priority = -8
	patch.material = shade
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = patch
	batch.instance_count = 1
	var contact := Forge.Assembly.new(batch)
	contact.name = "DeckContact"
	contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact.set_meta("no_shadow", true)
	add_child(contact)
	contact.place(0, Transform3D(Basis.from_scale(Vector3(1.48, 1.0, 1.48)), Vector3.DOWN * half_height))
	contact.set_instance_shader_parameter(&"opacity", 0.78)


func _fitting_parent() -> Node3D:
	return _fluke_mount


func _on_end() -> void:
	_releasing = phase == Phase.LIVE


static func _parts() -> Dictionary:
	return EnemyModelKit.rigged_parts("res://assets/models/world_three/enemy_anchor_crew.glb", "anchor_crew", {
		"require_mesh": "DeckReel",
		"missing_mesh_warn": "anchor_crew: DeckReel missing; keeping greybox crew",
	})


func _pose() -> void:
	if _windup_rig == null:
		return
	var holding := _holding()
	var progress := clampf(_t / warn_seconds, 0.0, 1.0) if phase == Phase.WARN else (1.0 if holding else 0.0)
	var motion := _creature_motion()
	var dt := get_physics_process_delta_time()
	if motion > 0.0:
		_pose_clock += dt
	var brace := _windup_rig.find_bone("CrewBrace")
	var rest := _windup_rig.get_bone_rest(brace)
	var brace_deg := 8.0 * progress
	var brace_y := -0.08 * progress
	var heave := smoothstep(0.42, 0.94, progress) if phase == Phase.WARN else 0.0
	var drop := 1.0 - smoothstep(0.0, 0.36, _t) if phase == Phase.LIVE else 0.0
	var release := 1.0 - smoothstep(0.0, 0.48, _t) if phase == Phase.ROAM and _releasing else 0.0
	_fluke_mount.position = Vector3(0.0, 0.48 * heave - 0.54 * drop - 0.28 * release, 0.32 * drop) * motion
	_fluke_mount.rotation.x = (-0.21 * heave + 0.24 * drop - 0.15 * release) * motion
	brace_deg += (11.0 * progress - 29.0 * heave + 13.0 * drop - 12.0 * release) * motion
	brace_y += (-0.19 * progress + 0.33 * heave - 0.15 * drop - 0.13 * release) * motion
	if motion > 0.0:
		if phase == Phase.ROAM:
			brace_deg += 2.2 * sin(_pose_clock * 2.5) * motion
			brace_y += 0.02 * sin(_pose_clock * 2.5) * motion
		elif phase == Phase.WARN and progress > 0.65:
			brace_deg += 2.0 * progress * sin(_pose_clock * 28.0) * motion
	_windup_rig.set_bone_pose_rotation(brace, (Basis(Vector3.RIGHT, deg_to_rad(brace_deg)) * rest.basis).get_rotation_quaternion())
	_windup_rig.set_bone_pose_position(brace, rest.origin + Vector3(0.0, brace_y, 0.0))
	var tab_jitter := 0.014 * progress * sin(_pose_clock * 32.0) * motion if motion > 0.0 and phase == Phase.WARN and progress > 0.6 else 0.0
	for i in 3:
		var tab := _windup_rig.find_bone("ClutchTab" + str(i))
		var angle := TAU * i / 3.0
		_windup_rig.set_bone_pose_position(tab, _windup_rig.get_bone_rest(tab).origin + Vector3(0.0, cos(angle), sin(angle)) * (0.09 * progress + tab_jitter))
	var hook := _windup_rig.find_bone("HostileHook")
	var hook_z := -0.20 * progress
	if motion > 0.0 and phase == Phase.LIVE and not holding:
		hook_z = 0.24 * (1.0 - clampf(_t / 0.22, 0.0, 1.0)) * motion
	_windup_rig.set_bone_pose_position(hook, _windup_rig.get_bone_rest(hook).origin + Vector3(0.0, 0.0, hook_z))
	if holding:
		_reel.rotation.x = _t * TAU * (1.35 if motion > 0.0 else 1.0)
	elif motion > 0.0 and phase == Phase.WARN:
		_reel.rotation.x = -0.35 * progress * motion
	elif motion > 0.0 and phase == Phase.ROAM:
		_reel.rotation.x = 0.06 * sin(_pose_clock * 3.0) * motion
	else:
		_reel.rotation.x = 0.0


func on_struck(_kind_hit: String, _part: String, _result: Dictionary) -> void:
	if _gait != null:
		_gait.flinch(_react_direction, 0.9)


func anchor() -> Vector3:
	return global_position + Vector3.UP * POST_HEIGHT


func _commit(to_ball: Vector3) -> Node3D:
	_facing(to_ball)
	return _commit_lane(Threat.Type.LANE, global_position, to_ball, LANE_LENGTH, LANE_WIDTH)


func _go_live() -> void:
	var lane := telegraph()
	if lane == null or not lane.contains(_real_ball()) or not _catch(WINCH, Vector3.ZERO, anchor()):
		broken_by = "missed"
		return
	winched += 1


func _live(_delta: float) -> bool:
	if not _holding():
		return false
	var to := anchor() - _real_ball()
	to.y = 0.0
	var accel := to.normalized() * PULL if to.length() > NEAR else Vector3.ZERO
	if not _player().state.on_floor():
		accel.y = -DOWN
	_pull(accel)
	return true


func _on_broken(_method: String) -> void:
	if fleet != null:
		fleet.discover("deck_winch", _real_ball())
