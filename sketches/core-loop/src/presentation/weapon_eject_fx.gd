extends Node3D

const Density := preload("res://src/presentation/density.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const InstanceBuffer := preload("res://src/core/instance_buffer.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")

const DRAWS := 2
const POOL_HW := 24
const POOL_FLAT := 16
const POOL_TOTAL := POOL_HW + POOL_FLAT
const GROUND_OFFSET_M := 0.04
const SEED_INIT := 0xE7EC71

var _ctx: Variant = null
var _hw_mm: MultiMesh
var _flat_mm: MultiMesh
var _hw_items: Array = []
var _flat_items: Array = []
var _hw_cursor := 0
var _flat_cursor := 0
var _side_toggle := 1.0
var _rng := RandomNumberGenerator.new()


func setup(ctx_ref: Variant) -> void:
	_ctx = ctx_ref
	name = "WeaponEjectFx"
	_rng.seed = SEED_INIT
	_hw_mm = _make_pool("HardwareEject", _build_hw_mesh(), POOL_HW, 0.58, 0.36, "nb3_w2_quarry_iron")
	_flat_mm = _make_pool("CardShardEject", _build_flat_mesh(), POOL_FLAT, 0.25, 0.55, "nb3_w3_sailcloth_canopy")
	var _sized_hw := _hw_items.resize(POOL_HW)
	for i in POOL_HW:
		_hw_items[i] = _empty_item()
	var _sized_flat := _flat_items.resize(POOL_FLAT)
	for i in POOL_FLAT:
		_flat_items[i] = _empty_item()


func reset_for_tests() -> void:
	_rng.seed = SEED_INIT
	_hw_cursor = 0
	_flat_cursor = 0
	_side_toggle = 1.0
	for i in _hw_items.size():
		_hw_items[i] = _empty_item()
	for i in _flat_items.size():
		_flat_items[i] = _empty_item()
	if _hw_mm != null:
		_hw_mm.visible_instance_count = 0
	if _flat_mm != null:
		_flat_mm.visible_instance_count = 0


func live_count() -> int:
	var n := 0
	for it: Dictionary in _hw_items:
		if float(it["left"]) > 0.0:
			n += 1
	for it: Dictionary in _flat_items:
		if float(it["left"]) > 0.0:
			n += 1
	return n


func spawn_for_shot(profile: WeaponFeelProfile, from: Vector3, aim_dir: Vector3, is_power := false) -> void:
	if profile == null or not bool(profile.tactile_feedback_enabled):
		return
	var pool_kind := String(profile.eject_pool)
	if pool_kind == WeaponFeelProfile.EJECT_NONE:
		return
	var count: int = int(profile.eject_power_count) if is_power else int(profile.eject_count)
	if count <= 0:
		return
	if Density.live().sheds("bolt_tails"):
		count = maxi(1, count >> 1)
	if MotionPrefs.reduced_motion:
		count = mini(count, 1)
	var items: Array = _flat_items if pool_kind == WeaponFeelProfile.EJECT_FLAT_CARD else _hw_items
	if items.is_empty():
		return
	var fwd := aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var up_hint := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	var right := fwd.cross(up_hint).normalized()
	var up := right.cross(fwd).normalized()
	var frame := Basis(right, up, -fwd)
	var side := _side_toggle
	if bool(profile.cam_alternate_side):
		_side_toggle = -_side_toggle
	var local_off: Vector3 = profile.eject_fallback_local
	local_off.x *= side
	var spawn_origin := from + frame * local_off
	var base_vel: Vector3 = profile.eject_dir_local
	base_vel.x *= side
	var dir_world := (frame * base_vel).normalized() if base_vel.length_squared() > 0.0001 else (right * side + Vector3.UP * 0.6).normalized()
	var speed := float(profile.eject_speed_mps)
	var spin := float(profile.eject_spin_rad_s)
	var grav := float(profile.eject_gravity)
	var bounce := float(profile.eject_bounce)
	var life := float(profile.eject_life_s)
	var mesh_scale: Vector3 = profile.eject_mesh_scale
	var base_col: Color = profile.eject_color
	var emit_boost := FlashGuard.emit(float(profile.eject_hot_emit))
	var col := Color(
		clampf(base_col.r * (1.0 + emit_boost * 0.35), 0.0, 2.0),
		clampf(base_col.g * (1.0 + emit_boost * 0.35), 0.0, 2.0),
		clampf(base_col.b * (1.0 + emit_boost * 0.35), 0.0, 2.0),
		1.0
	)
	var floor_y := from.y - 0.6
	var terrain: Object = _ctx.terrain if _ctx != null else null
	if terrain != null and terrain.has_method("height"):
		var ground_y: float = terrain.call("height", spawn_origin.x, spawn_origin.z)
		floor_y = ground_y + GROUND_OFFSET_M
	for _i in count:
		var slot: int
		if pool_kind == WeaponFeelProfile.EJECT_FLAT_CARD:
			slot = _flat_cursor % POOL_FLAT
			_flat_cursor += 1
		else:
			slot = _hw_cursor % POOL_HW
			_hw_cursor += 1
		var jitter := right * _rng.randf_range(-0.35, 0.35) + up * _rng.randf_range(-0.15, 0.35) + fwd * _rng.randf_range(-0.25, 0.25)
		var vel := (dir_world + jitter * 0.45).normalized() * (speed * _rng.randf_range(0.82, 1.20))
		items[slot] = {
			"pos": spawn_origin + jitter * 0.08,
			"vel": vel,
			"rot": Vector3(_rng.randf_range(0.0, TAU), _rng.randf_range(0.0, TAU), _rng.randf_range(0.0, TAU)),
			"spin": Vector3(_rng.randf_range(-spin, spin), _rng.randf_range(-spin, spin), _rng.randf_range(-spin, spin)),
			"scale": mesh_scale * _rng.randf_range(0.88, 1.15),
			"color": col,
			"gravity": grav,
			"bounce": bounce,
			"bounced": false,
			"floor_y": floor_y,
			"left": life * _rng.randf_range(0.85, 1.15),
			"max_life": life,
		}


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	_step_pool(_hw_items, _hw_mm, dt)
	_step_pool(_flat_items, _flat_mm, dt)


func _step_pool(items: Array, mm: MultiMesh, dt: float) -> void:
	if mm == null:
		return
	var vis := 0
	for i in items.size():
		var it: Dictionary = items[i]
		var left := float(it["left"])
		if left <= 0.0:
			continue
		left -= dt
		it["left"] = left
		if left <= 0.0:
			continue
		var vel: Vector3 = it["vel"]
		vel.y -= float(it["gravity"]) * dt
		var pos: Vector3 = it["pos"]
		pos += vel * dt
		var floor_y := float(it["floor_y"])
		if pos.y < floor_y:
			pos.y = floor_y
			if not bool(it["bounced"]) and float(it["bounce"]) > 0.02:
				vel.y = absf(vel.y) * float(it["bounce"])
				vel.x *= 0.65
				vel.z *= 0.65
				it["bounced"] = true
			else:
				vel *= 0.4
				vel.y = 0.0
		var rot: Vector3 = it["rot"]
		var turn: Vector3 = it["spin"]
		rot += turn * dt
		it["pos"] = pos
		it["vel"] = vel
		it["rot"] = rot
		var max_life := maxf(float(it["max_life"]), 0.05)
		var fade := clampf(left / minf(max_life * 0.3, 0.14), 0.0, 1.0)
		var sc: Vector3 = it["scale"]
		sc *= lerpf(0.25, 1.0, fade)
		var b := Basis.from_euler(rot) * Basis.from_scale(sc)
		mm.set_instance_transform(vis, Transform3D(b, pos))
		var tone: Color = it["color"]
		mm.set_instance_color(vis, tone)
		vis += 1
	mm.visible_instance_count = vis


func _make_pool(pool_name: String, mesh: Mesh, cap: int, metallic: float, roughness: float, tex_prefix: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	InstanceBuffer.reserve(mm, cap)
	mm.mesh = mesh
	mm.visible_instance_count = 0
	var view := MultiMeshInstance3D.new()
	view.name = pool_name
	view.multimesh = mm
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = metallic
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var base := "res://assets/textures/pbr/" + tex_prefix
	var n_path := base + "_normal.png"
	if ResourceLoader.exists(n_path):
		mat.normal_enabled = true
		mat.normal_texture = load(n_path) as Texture2D
		mat.normal_scale = 0.65
	var r_path := base + "_roughness.png"
	if ResourceLoader.exists(r_path):
		mat.roughness_texture = load(r_path) as Texture2D
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	view.material_override = mat
	view.top_level = true
	add_child(view)
	return mm


static func _build_hw_mesh() -> Mesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 1
	return cyl


static func _build_flat_mesh() -> Mesh:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	return box


static func _empty_item() -> Dictionary:
	return {
		"pos": Vector3.ZERO, "vel": Vector3.ZERO, "rot": Vector3.ZERO, "spin": Vector3.ZERO,
		"scale": Vector3.ONE, "color": Color.WHITE, "gravity": 14.0, "bounce": 0.35,
		"bounced": false, "floor_y": 0.0, "left": 0.0, "max_life": 0.4,
	}
