extends Node3D

const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Roster := preload("res://src/combat/roster.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const JAW_COUNT := 4
const JAW_RADIUS := 3.1
const JAW_SIZE := Vector3(2.6, 5.2, 0.7)
const JAW_BOTTOM := 2.0
const JAW_TILT := 0.14
const COLLAR_RADIUS := 2.75
const COLLAR_HEIGHT := 2.2
const DECK_HEIGHT := 3.2
const CORE_HEIGHT := 4.7
const CORE_RADIUS := 1.5
const BADGE_HEIGHT := 12.0
const BADGE_RADIUS := 2.2
const BADGE_SEGMENTS := 24
const BADGE_NEAR := 50.0
const BADGE_MAX_SCALE := 3.2
const MARKER_SIZE := 1.9
const MARKER_FADE_FAR := 20.0
const MARKER_FADE_NEAR := 12.0
const BADGE_PRIORITY := 30
const TURN_RATE := 3.0
const SEAM_STROKES := [
	[[-0.5, 1.4, 0.7], [0.1, 0.9, -0.5], [0.55, 0.3, 0.6]],
	[[0.6, -0.4, -0.8], [0.0, -1.0, 0.4], [-0.55, -1.6, -0.6]],
	[[-0.7, 0.2, 0.2], [-0.2, -0.1, -1.0], [0.4, 1.9, 0.9]],
]
const SEAM_WIDTH := 0.1
const SEAM_LENGTH := 0.9
const SEAM_STEP := 25.0
const POSTURE_SEAM_GLOW_MIN := 1.0
const POSTURE_SEAM_GLOW_MAX := 2.6
const JAW_OPEN_DEGREES := 14.0
const JAW_OPEN_RATE := 9.0
const JAW_CLOSE_RATE := 4.0
const OPEN_CORE_GLOW := 2.6
const PHASE_JAW_FLARE_DEG := [0.0, 6.0, 13.0]
const PHASE_SHUTTER_DEG := [6.0, 24.0, 42.0]
const STAGGER_SHUTTER_DEG := 64.0
const PHASE_CADENCE := [1.0, 1.45, 1.95]

# Godot frees a shader when its last material is freed; hold a session reference.
static var _seam_shader: Material

var warden
var body_material: StandardMaterial3D
var plate_material: StandardMaterial3D
var _mesh_cache := {}

var _ground := 0.0
var _jaws: Node3D
var _core_root: Node3D
var _core_material: StandardMaterial3D
var _vent_material: StandardMaterial3D
var _core_shutters: Array[Node3D] = []
var _badge: Node3D
var _segments: Array = []
var _lit_material: StandardMaterial3D
var _dim_material: StandardMaterial3D
var _marker_material: StandardMaterial3D
var _seam_material: StandardMaterial3D
var _seams: Array = []
var _jaw_plates: Array = []
var _jaw_bottom := Vector3.ZERO
var _open := 0.0
var _outline: MeshInstance3D
var _phase := 1
var _shutter_deg := 6.0
var _clock := 0.0
var _last_lit := -1
var _last_fade := -1.0
var _last_seam_mask := -1
var _last_open := -1.0
var _last_open_phase := -1
var _body_glow_done := false


static func reset_for_tests() -> void:
	pass


func build(owner_warden, half_height: float) -> void:
	warden = owner_warden
	name = "WardenLook"
	_ground = -half_height
	body_material = _dress_painted(Palette.solid(Palette.CHARCOAL), 2.4)
	body_material.metallic = 0.5
	body_material.roughness = 0.5
	plate_material = _dress_painted(warden.make_plate_material(Enemy.rim_frame_mask()), 2.4)
	_vent_material = _glow(_rest_core_color() if posture_fight() else Palette.AMBER, 0.35)
	_build_collar()
	_build_jaws()
	_build_core()
	_build_badge()


func jaws_node() -> Node3D:
	return _jaws


func build_jaws() -> void:
	_build_jaws()


func seam_levels() -> Array:
	return _seams


func posture_fight() -> bool:
	return warden != null and warden.has_method("fight") and warden.fight() == "posture"


func jaw_open() -> float:
	return _open


func lit_levels() -> int:
	var count := 0
	for level in _seams.size():
		if not _seams[level].is_empty() and (_seams[level][0] as MeshInstance3D).visible:
			count += 1
	return count


func core_material() -> StandardMaterial3D:
	return _core_material


func owned_materials() -> Array:
	var out: Array = []
	for mat in [body_material, plate_material, _core_material, _vent_material, _seam_material, _lit_material, _dim_material, _marker_material]:
		if is_instance_valid(mat):
			out.append(mat)
	return out


func phase_visual_state() -> Dictionary:
	return {
		"phase": _phase,
		"staggered": warden != null and warden.has_method("staggered") and bool(warden.staggered()),
		"jaw_open": _open,
		"shutter_deg": _shutter_deg,
		"core_energy": _core_material.emission_energy_multiplier if _core_material != null else 0.0,
		"vent_energy": _vent_material.emission_energy_multiplier if _vent_material != null else 0.0,
		"shutter_count": _core_shutters.size(),
	}


func _mesh(mesh: Mesh, material: Material, at: Vector3, parent: Node3D = self, label := "") -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	if label != "":
		instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance


static func _dress_painted(mat: StandardMaterial3D, tile := 2.4) -> StandardMaterial3D:
	mat.albedo_texture = Palette.painted_texture()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / maxf(tile, 0.25)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	return _dress_painted(Palette.solid(color, energy), 2.0)


static func _flat(color: Color, alpha: float) -> StandardMaterial3D:
	var mat := _dress_painted(Palette.unshaded(Color(color, alpha)), 2.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _build_collar() -> void:
	var collar := _mesh(_collar_mesh(), body_material, Vector3.UP * (_ground + COLLAR_HEIGHT * 0.5), self, "WardenCollar")
	collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	collar.set_meta("no_shadow", true)
	collar.set_meta("no_ink", true)
	var deck := _mesh(_deck_mesh(), body_material, Vector3.UP * (_ground + (COLLAR_HEIGHT + DECK_HEIGHT) * 0.5), self, "WardenDeck")
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck.set_meta("no_shadow", true)
	deck.set_meta("no_ink", true)
	var vent := _mesh(_band_mesh(), _vent_material, Vector3.UP * (_ground + JAW_BOTTOM + 0.3), self, "WardenVentRing")
	vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vent.set_meta("no_shadow", true)
	vent.set_meta("no_ink", true)


func _build_jaws() -> void:
	_jaws = Node3D.new()
	_jaws.name = "Jaws"
	add_child(_jaws)
	var jaw_mesh := _jaw_shield_mesh()
	var lip_mesh := _jaw_lip_mesh()
	for i in JAW_COUNT:
		var angle := TAU * (i + 0.5) / JAW_COUNT
		var pivot := Node3D.new()
		pivot.name = "JawPivot%d" % i
		pivot.rotation.y = -angle
		_jaws.add_child(pivot)
		var jaw := _mesh(jaw_mesh, plate_material, Vector3(JAW_RADIUS, _ground + JAW_BOTTOM + JAW_SIZE.y * 0.5, 0.0), pivot, "JawPlate%d" % i)
		jaw.rotation = Vector3(JAW_TILT, PI * 0.5, 0.0)
		_jaw_plates.append(jaw)
		_jaw_bottom = jaw.position - jaw.basis * Vector3(0.0, JAW_SIZE.y * 0.5, 0.0)
		_build_seams(jaw)
		var lip := _mesh(lip_mesh, body_material, Vector3(JAW_RADIUS - 0.2, _ground + JAW_BOTTOM + JAW_SIZE.y + 0.1, 0.0), pivot, "JawLip%d" % i)
		lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lip.set_meta("no_shadow", true)
		lip.set_meta("no_ink", true)


func _build_seams(jaw: Node3D) -> void:
	if _seam_material == null:
		_seam_material = _glow(EventKinds.role_color("neutral"), POSTURE_SEAM_GLOW_MIN)
		if _seam_shader == null:
			_seam_shader = _seam_material.duplicate()
			_seam_shader.get_rid()
		for i in SEAM_STROKES.size():
			_seams.append([])
	var stroke_mesh := _bevel_mesh("seam_stroke", Vector3(SEAM_WIDTH, SEAM_LENGTH, 0.05), 0.015)
	for level in SEAM_STROKES.size():
		for stroke in SEAM_STROKES[level]:
			var seam := _mesh(stroke_mesh, _seam_material, Vector3(stroke[0], stroke[1], JAW_SIZE.z * 0.5 + 0.03), jaw)
			seam.rotation.z = stroke[2]
			seam.visible = false
			seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			seam.set_meta("no_shadow", true)
			seam.set_meta("no_ink", true)
			_seams[level].append(seam)


func _rest_core_color() -> Color:
	return EventKinds.role_color("neutral") if posture_fight() else EventKinds.color("beacon_charge_changed")


func _build_core() -> void:
	_core_root = Node3D.new()
	_core_root.name = "ReactorVentCore"
	_core_root.position = Vector3.UP * (_ground + CORE_HEIGHT)
	add_child(_core_root)
	_core_material = _glow(_rest_core_color(), 1.2)
	var emitter := _mesh(_core_emitter_mesh(), _core_material, Vector3.ZERO, _core_root, "CoreEmitter")
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.set_meta("no_shadow", true)
	emitter.set_meta("no_ink", true)
	var manifold := _mesh(_core_cage_mesh(), body_material, Vector3.ZERO, _core_root, "CoreManifold")
	manifold.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	manifold.set_meta("no_shadow", true)
	manifold.set_meta("no_ink", true)
	_core_shutters.clear()
	var leaf_mesh := _shutter_fin_mesh()
	for i in 4:
		var angle := TAU * float(i) / 4.0
		var hinge := Node3D.new()
		hinge.name = "CoreShutter%d" % i
		hinge.rotation.y = angle
		hinge.position = Vector3(cos(angle) * (CORE_RADIUS * 0.94), 0.0, sin(angle) * (CORE_RADIUS * 0.94))
		_core_root.add_child(hinge)
		var blade := _mesh(leaf_mesh, plate_material, Vector3(0.14, 0.0, 0.0), hinge, "ShutterLeaf%d" % i)
		blade.rotation.z = deg_to_rad(PHASE_SHUTTER_DEG[0])
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		blade.set_meta("no_shadow", true)
		blade.set_meta("no_ink", true)
		_core_shutters.append(blade)


func _build_badge() -> void:
	_badge = Node3D.new()
	_badge.name = "Badge"
	_badge.position = Vector3.UP * (_ground + BADGE_HEIGHT)
	add_child(_badge)
	var tint := _rest_core_color()
	_lit_material = _badge_material(tint, 1.0)
	_dim_material = _badge_material(Palette.CHARCOAL, 0.7)
	var seg_mesh := _bevel_mesh("badge_seg", Vector3(0.36, TAU * BADGE_RADIUS / BADGE_SEGMENTS * 0.78, 0.12), 0.02)
	for i in BADGE_SEGMENTS:
		var angle := PI * 0.5 - TAU * (i + 0.5) / BADGE_SEGMENTS
		var segment := _mesh(seg_mesh, _dim_material, Vector3(cos(angle), sin(angle), 0.0) * BADGE_RADIUS, _badge)
		segment.rotation.z = angle
		segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		segment.set_meta("no_shadow", true)
		segment.set_meta("no_ink", true)
		_segments.append(segment)
	var ring := _mesh(_badge_outline_mesh(), _badge_material(tint, 0.85), Vector3.ZERO, _badge)
	ring.rotation.x = PI * 0.5
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.set_meta("no_shadow", true)
	ring.set_meta("no_ink", true)
	_outline = ring
	_marker_material = _badge_material(tint, 0.95)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * MARKER_SIZE
	var marker := _mesh(quad, _marker_material, Vector3.ZERO, _badge)
	marker.rotation.z = PI * 0.25
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.set_meta("no_shadow", true)
	marker.set_meta("no_ink", true)
	if posture_fight():
		for segment in _segments:
			(segment as MeshInstance3D).visible = false
		_outline.visible = false


func _badge_material(color: Color, alpha: float) -> StandardMaterial3D:
	var mat := _flat(color, alpha)
	mat.no_depth_test = true
	mat.render_priority = BADGE_PRIORITY
	return mat


func _current_phase() -> int:
	if warden == null or not warden.has_method("chunks_left"):
		return 1
	return clampi(1 + BossPosture.CHUNKS - int(warden.chunks_left()), 1, 3)


func update(delta: float) -> void:
	if warden == null:
		return
	var calm := MotionPrefs.reduced_motion
	_phase = _current_phase()
	var cadence: float = PHASE_CADENCE[_phase - 1]
	if warden.staggered():
		cadence = 0.45
	if not calm:
		_clock += delta * cadence
	_turn_jaws(delta)
	_update_open(delta)
	_update_core(calm)
	_update_badge()
	_update_seams()
	_update_body_glow()


func _turn_jaws(delta: float) -> void:
	var facing: Vector3 = warden.flat_to_ball()
	if facing.length() < 0.5:
		return
	var want := -atan2(facing.z, facing.x)
	var rate: float = TURN_RATE * (0.45 if warden.staggered() else float(PHASE_CADENCE[_phase - 1]))
	_jaws.rotation.y = lerp_angle(_jaws.rotation.y, want, 1.0 - exp(-rate * delta))


func _update_core(calm: bool) -> void:
	var pulse := 0.0 if calm else sin(_clock * TAU * 1.4)
	var pulse_amp := 0.10 if FlashGuard.on else 0.28
	var phase_boost := 0.0 if _phase == 1 else (0.55 if _phase == 2 else 1.15)
	var energy: float = FlashGuard.spike(1.2, 1.2 + 2.0 * warden.charge_fraction()) + FlashGuard.spike(0.0, phase_boost)
	if posture_fight():
		var live := EventKinds.state_color("open")
		var shown := live if warden.staggered() else _rest_core_color()
		_core_material.albedo_color = shown
		_core_material.emission = shown
		if warden.staggered():
			energy = FlashGuard.spike(1.2, OPEN_CORE_GLOW)
		else:
			energy = FlashGuard.spike(1.2, (1.2 + phase_boost) * (1.0 + pulse_amp * 0.6 * pulse))
	_core_material.emission_energy_multiplier = energy
	if _vent_material != null:
		var rest_vent := _rest_core_color() if posture_fight() else Palette.AMBER.lerp(Palette.HAZARD, 0.35 * float(_phase - 1))
		var vent_col := EventKinds.state_color("open") if warden.staggered() else rest_vent
		_vent_material.albedo_color = vent_col
		_vent_material.emission = vent_col
		_vent_material.emission_energy_multiplier = FlashGuard.spike(0.45, 0.35 + 0.75 * float(_phase - 1) + (1.2 if warden.staggered() else 0.0))
	var charge := clampf(float(warden.charge_fraction()), 0.0, 1.0) if warden.has_method("charge_fraction") else 0.0
	var want_shutter: float = STAGGER_SHUTTER_DEG if warden.staggered() else lerpf(float(PHASE_SHUTTER_DEG[_phase - 1]), STAGGER_SHUTTER_DEG, charge)
	_shutter_deg = want_shutter
	var rad := deg_to_rad(_shutter_deg + (0.0 if calm else 3.5 * pulse))
	for blade in _core_shutters:
		blade.rotation.z = rad
	if _core_root != null:
		var slump := -0.24 * _open
		var tremor := 0.0 if (calm or _phase < 3 or warden.staggered()) else sin(_clock * 28.0) * 0.04
		_core_root.position = Vector3(tremor, _ground + CORE_HEIGHT + slump, 0.0)


func _update_open(delta: float) -> void:
	if not posture_fight():
		return
	var want := 1.0 if warden.staggered() else 0.0
	_open = move_toward(_open, want, (JAW_OPEN_RATE if want > _open else JAW_CLOSE_RATE) * delta)
	if _open == _last_open and _phase == _last_open_phase:
		return
	_last_open = _open
	_last_open_phase = _phase
	var phase_flare := deg_to_rad(float(PHASE_JAW_FLARE_DEG[_phase - 1]))
	var tilt := JAW_TILT + phase_flare + deg_to_rad(JAW_OPEN_DEGREES) * _open
	for jaw in _jaw_plates:
		(jaw as Node3D).rotation = Vector3(tilt, PI * 0.5, 0.0)
		(jaw as Node3D).position = _jaw_bottom + (jaw as Node3D).basis * Vector3(0.0, JAW_SIZE.y * 0.5, 0.0)


func _update_body_glow() -> void:
	if posture_fight() and not _body_glow_done:
		_body_glow_done = true
		body_material.emission = EventKinds.role_color("neutral")


func _update_badge() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var at := _badge.global_position
	var distance := eye.distance_to(at)
	if distance > 0.01:
		_badge.global_basis = Basis.looking_at(at - eye, Vector3.UP)
	var grow := clampf(distance / BADGE_NEAR, 1.0, BADGE_MAX_SCALE)
	_badge.scale = Vector3.ONE * grow
	var broken: float = 1.0 - warden.integrity()
	var lit := int(round(broken * BADGE_SEGMENTS))
	if lit != _last_lit:
		_last_lit = lit
		for i in _segments.size():
			(_segments[i] as MeshInstance3D).material_override = _lit_material if i < lit else _dim_material
	var fade := clampf((distance - MARKER_FADE_NEAR) / (MARKER_FADE_FAR - MARKER_FADE_NEAR), 0.0, 1.0)
	if absf(fade - _last_fade) > 0.002:
		_last_fade = fade
		_marker_material.albedo_color.a = 0.95 * fade


func _update_seams() -> void:
	_update_guard_seams()


func _update_guard_seams() -> void:
	var guard: float = warden.posture()
	var mask := 0
	for level in _seams.size():
		if guard >= SEAM_STEP * (level + 1):
			mask |= 1 << level
	if mask != _last_seam_mask:
		_last_seam_mask = mask
		for level in _seams.size():
			var lit := (mask & (1 << level)) != 0
			for seam in _seams[level]:
				(seam as MeshInstance3D).visible = lit
	var phase_boost := 0.25 * float(_phase - 1)
	_seam_material.emission_energy_multiplier = FlashGuard.emit(lerpf(POSTURE_SEAM_GLOW_MIN, POSTURE_SEAM_GLOW_MAX, clampf(guard / BossPosture.FULL, 0.0, 1.0)) + phase_boost)


func _cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


func _bevel_mesh(key: String, size: Vector3, _bevel: float) -> ArrayMesh:
	return _cached_mesh(key, func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, size))


func _collar_mesh() -> ArrayMesh:
	return _cached_mesh("warden_collar", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, COLLAR_RADIUS, COLLAR_RADIUS - 0.25, COLLAR_HEIGHT, 14))


func _deck_mesh() -> ArrayMesh:
	return _cached_mesh("warden_deck", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, COLLAR_RADIUS - 0.18, COLLAR_RADIUS - 0.24, DECK_HEIGHT - COLLAR_HEIGHT, 14))


func _band_mesh() -> ArrayMesh:
	return _cached_mesh("warden_band", func(st: SurfaceTool):
		_append_ring(st, Vector3.ZERO, JAW_RADIUS - 0.35, JAW_RADIUS + 0.35, 0.42, 16))


func _jaw_shield_mesh() -> ArrayMesh:
	return _cached_mesh("warden_jaw_shield", func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, JAW_SIZE)
		_append_box(st, Vector3(0.0, JAW_SIZE.y * 0.30, JAW_SIZE.z * 0.44), Vector3(JAW_SIZE.x * 0.84, 0.34, 0.22))
		_append_box(st, Vector3(0.0, -JAW_SIZE.y * 0.28, JAW_SIZE.z * 0.44), Vector3(JAW_SIZE.x * 0.84, 0.34, 0.22)))


func _jaw_lip_mesh() -> ArrayMesh:
	return _cached_mesh("warden_jaw_lip", func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, Vector3(1.4, 0.6, JAW_SIZE.x + 0.3)))


func _core_emitter_mesh() -> ArrayMesh:
	return _cached_mesh("warden_core_emitter", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, CORE_RADIUS * 0.82, CORE_RADIUS * 0.82, CORE_RADIUS * 1.35, 10)
		_append_ring(st, Vector3(0.0, 0.38, 0.0), CORE_RADIUS * 0.68, CORE_RADIUS * 0.96, 0.24, 10)
		_append_ring(st, Vector3(0.0, -0.38, 0.0), CORE_RADIUS * 0.68, CORE_RADIUS * 0.96, 0.24, 10))


func _core_cage_mesh() -> ArrayMesh:
	return _cached_mesh("warden_core_cage", func(st: SurfaceTool):
		_append_ring(st, Vector3(0.0, CORE_RADIUS * 0.72, 0.0), CORE_RADIUS * 0.56, CORE_RADIUS * 1.06, 0.28, 12)
		_append_ring(st, Vector3(0.0, -CORE_RADIUS * 0.72, 0.0), CORE_RADIUS * 0.56, CORE_RADIUS * 1.06, 0.28, 12))


func _shutter_fin_mesh() -> ArrayMesh:
	return _cached_mesh("warden_shutter_fin", func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, Vector3(0.22, CORE_RADIUS * 1.48, 0.84)))


func _badge_outline_mesh() -> ArrayMesh:
	return _cached_mesh("warden_badge_outline", func(st: SurfaceTool):
		_append_ring(st, Vector3.ZERO, BADGE_RADIUS + 0.25, BADGE_RADIUS + 0.40, 0.12, 24))


static func _append_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	_q(st, center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z))
	_q(st, center + Vector3(h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, h.y, -h.z), center + Vector3(h.x, h.y, -h.z))
	_q(st, center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(h.x, h.y, h.z))
	_q(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, h.z), center + Vector3(-h.x, h.y, h.z), center + Vector3(-h.x, h.y, -h.z))
	_q(st, center + Vector3(-h.x, h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z))
	_q(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(-h.x, -h.y, h.z))


static func _append_cyl(st: SurfaceTool, center: Vector3, r_bot: float, r_top: float, height: float, segs: int) -> void:
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := center + Vector3(cos(a0) * r_bot, -hh, sin(a0) * r_bot)
		var b1 := center + Vector3(cos(a1) * r_bot, -hh, sin(a1) * r_bot)
		var t1 := center + Vector3(cos(a1) * r_top, hh, sin(a1) * r_top)
		var t0 := center + Vector3(cos(a0) * r_top, hh, sin(a0) * r_top)
		_q(st, b0, b1, t1, t0)
		_t(st, center + Vector3(0.0, hh, 0.0), t0, t1)
		_t(st, center + Vector3(0.0, -hh, 0.0), b1, b0)


static func _append_ring(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, height: float, segs: int) -> void:
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var ti0 := center + Vector3(c0 * r_in, hh, s0 * r_in)
		var to0 := center + Vector3(c0 * r_out, hh, s0 * r_out)
		var ti1 := center + Vector3(c1 * r_in, hh, s1 * r_in)
		var to1 := center + Vector3(c1 * r_out, hh, s1 * r_out)
		var bi0 := center + Vector3(c0 * r_in, -hh, s0 * r_in)
		var bo0 := center + Vector3(c0 * r_out, -hh, s0 * r_out)
		var bi1 := center + Vector3(c1 * r_in, -hh, s1 * r_in)
		var bo1 := center + Vector3(c1 * r_out, -hh, s1 * r_out)
		_q(st, ti0, to0, to1, ti1)
		_q(st, bo0, bi0, bi1, bo1)
		_q(st, to0, bo0, bo1, to1)
		_q(st, bi0, ti0, ti1, bi1)


static func _q(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_t(st, a, b, c)
	_t(st, a, c, d)


static func _t(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for v in [a, b, c]:
		st.set_uv(Vector2(v.x, v.y))
		st.add_vertex(v)
