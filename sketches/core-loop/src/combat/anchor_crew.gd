extends "res://src/combat/cable_crew.gd"

# A deck winch with its crew. A rolling ball takes the whole winch along, over the rim too.

const LANE_LENGTH := 18.0
const LANE_WIDTH := 2.4
const POST_HEIGHT := 1.2
const HP := 60.0
# The anchor on the line, small beside the ball it has caught, and how far behind the ball its middle hangs.
const CAUGHT_SIZE := 0.55
const CAUGHT_SHORT := 1.5

var _windup_rig: Skeleton3D
var _reel: MeshInstance3D
var _pose_clock := 0.0
var _fluke_mount: Node3D
var _releasing := false
var _brace: int
var _brace_rest: Transform3D
var _hook: int
var _hook_rest: Vector3
var _tabs := PackedInt32Array()
var _tab_rest := PackedVector3Array()
var _tab_axes := PackedVector3Array()
var _tab_lift := INF
var _hook_offset := INF
var _mount_active := false
var _anchor_out := false
var _dragged := false


func _configure(threat: float) -> void:
	_releasing = false
	_mount_active = false
	_tab_lift = INF
	_hook_offset = INF
	_pose_clock = 0.0
	if _fluke_mount != null:
		_fluke_mount.transform = Transform3D.IDENTITY
	_set_health(HP * threat)
	scrap_value = 5
	weight = 2.0
	walk_speed = 2.6
	keep_near = 6.0
	warn_seconds = 1.0
	live_seconds = BITE_S
	lane_length = LANE_LENGTH
	lane_width = LANE_WIDTH
	anchor_at = Vector3.UP * POST_HEIGHT
	rest_seconds = 3.5
	attack_range = 20.0


func _build_tool() -> void:
	if EnemyClips.has_machine(kind):
		_crew.free()
		_crew = null
		machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
		return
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
		_brace = _windup_rig.find_bone("CrewBrace")
		_brace_rest = _windup_rig.get_bone_rest(_brace)
		_hook = _windup_rig.find_bone("HostileHook")
		_hook_rest = _windup_rig.get_bone_rest(_hook).origin
		for index in 3:
			var tab := _windup_rig.find_bone("ClutchTab" + str(index))
			var angle := TAU * index / 3.0
			_tabs.append(tab)
			_tab_rest.append(_windup_rig.get_bone_rest(tab).origin)
			_tab_axes.append(Vector3(0.0, cos(angle), sin(angle)))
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


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	super(target_ref, terrain_ref, root_ref, live_ref, threat, spec_ref)
	_anchor_out = false
	_dragged = false
	if machine != null and not _line.has_hook():
		var caught: MeshInstance3D = machine.shot()
		caught.scale = Vector3.ONE * CAUGHT_SIZE
		_line.carry(caught, CAUGHT_SHORT)


# The one anchor it has is on the stock or on the line.
func _show_anchor() -> void:
	if _line.visible != _anchor_out:
		_anchor_out = _line.visible
		machine.show_load(0.0 if _anchor_out else 1.0)
	if torn_off() != _dragged:
		_dragged = torn_off()
		machine.answer("dragged" if _dragged else "")


func _fit_deck() -> void:
	_fluke_mount = Node3D.new()
	_fluke_mount.name = "FlukeMount"
	_visual_parent().add_child(_fluke_mount)
	var cleats := Forge.cluster(_visual_parent(), "Treads", 2, Palette.SODIUM)
	for index in 2:
		var side := 1 - 2 * index
		var foot := Basis(Vector3.UP, side * 0.22).scaled_local(Vector3(1.42, 1.16, 1.38))
		cleats.place(index, Transform3D(foot, Vector3(side * 0.62, -half_height, side * 0.17)))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = EnemyModelKit.cached_mesh("anchor_deck_contact", _contact_mesh)
	batch.instance_count = 1
	var contact := Forge.Assembly.new(batch)
	contact.name = "DeckContact"
	contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact.set_meta("no_shadow", true)
	add_child(contact)
	contact.place(0, Transform3D(Basis.from_scale(Vector3(1.48, 1.0, 1.48)), Vector3.DOWN * half_height))
	contact.set_instance_shader_parameter(&"opacity", 0.78)


static func _contact_mesh() -> ArrayMesh:
	var patch := BoxMesh.new()
	patch.size = Vector3(2.0, 0.6, 2.0)
	var shade := ShaderMaterial.new()
	shade.shader = preload("res://assets/shaders/roll_shadow.gdshader")
	shade.render_priority = -8
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, patch.get_mesh_arrays())
	mesh.surface_set_material(0, shade)
	return mesh


func _fitting_parent() -> Node3D:
	return _fluke_mount


func _on_end() -> void:
	super()
	_releasing = phase == Phase.LIVE


static func _parts() -> Dictionary:
	return EnemyModelKit.rigged_parts("res://assets/models/world_three/enemy_anchor_crew.glb", "anchor_crew", {
		"require_mesh": "DeckReel",
		"missing_mesh_warn": "anchor_crew: DeckReel missing; keeping greybox crew",
	})


func _pose() -> void:
	if machine != null:
		_show_anchor()
	if _windup_rig == null:
		return
	var holding := towing()
	var progress := clampf(_t / warn_seconds, 0.0, 1.0) if phase == Phase.WARN else (1.0 if holding else 0.0)
	var motion := _creature_motion()
	if motion > 0.0:
		_pose_clock += get_physics_process_delta_time()
	var brace_deg := 8.0 * progress
	var brace_y := -0.08 * progress
	var heave := smoothstep(0.42, 0.94, progress) if phase == Phase.WARN else 0.0
	var drop := 1.0 - smoothstep(0.0, 0.36, _t) if phase == Phase.LIVE else 0.0
	var release := 1.0 - smoothstep(0.0, 0.48, _t) if phase == Phase.ROAM and _releasing else 0.0
	var active := motion > 0.0 and (heave + drop + release) > 0.0
	if active or _mount_active:
		var offset := Vector3(0.0, 0.48 * heave - 0.54 * drop - 0.28 * release, 0.32 * drop) * motion
		var pitch := (-0.21 * heave + 0.24 * drop - 0.15 * release) * motion
		_fluke_mount.transform = Transform3D(Basis(Vector3.RIGHT, pitch), offset)
		_mount_active = active
	brace_deg += (11.0 * progress - 29.0 * heave + 13.0 * drop - 12.0 * release) * motion
	brace_y += (-0.19 * progress + 0.33 * heave - 0.15 * drop - 0.13 * release) * motion
	if motion > 0.0:
		if phase == Phase.ROAM:
			var sway := sin(_pose_clock * 2.5) * motion
			brace_deg += 2.2 * sway
			brace_y += 0.02 * sway
		elif phase == Phase.WARN and progress > 0.65:
			brace_deg += 2.0 * progress * sin(_pose_clock * 28.0) * motion
	_windup_rig.set_bone_pose_rotation(_brace, (Basis(Vector3.RIGHT, deg_to_rad(brace_deg)) * _brace_rest.basis).get_rotation_quaternion())
	_windup_rig.set_bone_pose_position(_brace, _brace_rest.origin + Vector3(0.0, brace_y, 0.0))
	var tab_jitter := 0.014 * progress * sin(_pose_clock * 32.0) * motion if motion > 0.0 and phase == Phase.WARN and progress > 0.6 else 0.0
	var lift := 0.09 * progress + tab_jitter
	if lift != _tab_lift:
		_tab_lift = lift
		for index in 3:
			_windup_rig.set_bone_pose_position(_tabs[index], _tab_rest[index] + _tab_axes[index] * lift)
	var hook_z := -0.20 * progress
	if motion > 0.0 and phase == Phase.LIVE and not holding:
		hook_z = 0.24 * (1.0 - clampf(_t / 0.22, 0.0, 1.0)) * motion
	if hook_z != _hook_offset:
		_hook_offset = hook_z
		_windup_rig.set_bone_pose_position(_hook, _hook_rest + Vector3(0.0, 0.0, hook_z))
	if holding:
		_reel.rotation.x = _tow_clock * TAU * (1.35 if motion > 0.0 else 1.0)
	elif motion > 0.0 and phase == Phase.WARN:
		_reel.rotation.x = -0.35 * progress * motion
	elif motion > 0.0 and phase == Phase.ROAM:
		_reel.rotation.x = 0.06 * sin(_pose_clock * 3.0) * motion
	else:
		_reel.rotation.x = 0.0


func on_struck(_kind_hit: String, _part: String, _result: Dictionary) -> void:
	if _gait != null:
		_gait.flinch(_react_direction, 0.9)


func _on_torn_off() -> void:
	fleet.discover("deck_winch", _real_ball())
