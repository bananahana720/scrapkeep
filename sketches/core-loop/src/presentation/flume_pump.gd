extends Node3D

const Pressure := preload("res://src/combat/flume_pressure.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SEGMENTS := 24
const CLEAR := 10.0

var _iron := _paint("34444a")
var _brass := _paint("bc7336")
var _grip := _paint("ffe375", 0.85)
var _cold := _paint("83f5ec", 0.55)
var _hot := _paint("ff591d", 1.3)
var _white := _paint("fffbd7", 1.0)
var _water := _paint("318b9f", 0.14)
var _lid := Node3D.new()
var _eye := Node3D.new()
var _handle := Node3D.new()
var _jet := Node3D.new()
var _wave := Node3D.new()
var _ring: MeshInstance3D
var _line: Array[MeshInstance3D] = []
var _teeth: Array[MeshInstance3D] = []
var _spans: Array[Node3D] = []
var _tracks: Array[Node3D] = []
var _rigid: Array[MeshInstance3D] = []
var _note := 0
var _ended := false
var _trace := OS.has_environment("PUMP_TRACE")


static func _paint(hex: String, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = 0.62
	mat.metallic = 0.27
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = FlashGuard.emit(glow)
	return mat


func _part(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material, solid := true) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	part.position = at
	if solid:
		_rigid.append(part)
	return part


func _block(parent: Node3D, size: Vector3, at: Vector3, mat: Material, solid := true) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _part(parent, box, at, mat, solid)


func _drum(parent: Node3D, radius: float, height: float, y: float, mat: Material, solid := true) -> MeshInstance3D:
	var drum := CylinderMesh.new()
	drum.height = height
	drum.top_radius = radius
	drum.bottom_radius = radius
	drum.radial_segments = 32
	return _part(parent, drum, Vector3.UP * y, mat, solid)


func build(w) -> void:
	name = "FlumePump"
	top_level = true
	global_position = w.mount_driver.pressure.origin
	for node in [_lid, _eye, _jet, _wave]:
		add_child(node)
	_lid.add_child(_handle)
	_drum(self, 4.5, 0.7, 0.35, _iron)
	_drum(self, 3.9, 0.32, 0.75, _brass)
	_drum(_lid, 4.4, 1.25, -3.25, _iron)
	_drum(_lid, 4.55, 0.34, -3.75, _grip)
	_drum(_lid, 3.65, 0.5, -2.55, _brass)
	var grip := TorusMesh.new()
	grip.inner_radius = 1.55
	grip.outer_radius = 2.36
	_ring = _part(_handle, grip, Vector3.ZERO, _grip)
	_ring.rotation.x = PI / 2.0
	_drum(_eye, 2.85, 3.4, 0, _cold, false)
	for y in [-1.25, 0, 1.25]:
		_drum(_eye, 3.05, 0.22, y, _white, false)
	for i in SEGMENTS:
		_line.append(_block(self, Vector3.ONE, Vector3.ZERO, _cold, false))
	for i in 12:
		var angle := TAU * i / 12.0
		var tooth := _block(_lid, Vector3(1.25, 0.86, 0.7), Vector3(0, -3.13, 4.24).rotated(Vector3.UP, angle), _brass)
		tooth.rotation.y = angle
		_teeth.append(tooth)
	for radius in [11.0, 19.0, 28.0]:
		var track := Node3D.new()
		add_child(track)
		_tracks.append(track)
		for i in 36:
			var angle := TAU * i / 36.0
			var at := Vector3(0, 0.065, radius).rotated(Vector3.UP, angle)
			var strip := _block(track, Vector3(radius * 0.14, 0.09, 0.56), at, _cold, false)
			strip.rotation.y = angle
	for side in [-1, 1]:
		_block(_jet, Vector3(0.4, 0.18, Pressure.LENGTH), Vector3(side * Pressure.WIDTH * 0.5, 0.12, 0), _hot)
		for i in 5:
			var arrow := _block(_jet, Vector3(6.4, 0.15, 0.55), Vector3(side * 2.9, 0.1, 3.5 * (i - 2)), _grip)
			arrow.rotation.y = side * 0.48
	for i in 8:
		var height := 1.8 + i * 0.3
		_block(_wave, Vector3(2.6, height, 3.6), Vector3(2.5 * i - 8.75, height * 0.5, 0), _water)
		_block(_wave, Vector3(2.6, 0.5, 4.2), Vector3(2.5 * i - 8.75, height, 0), _white)
	for i in 3:
		var span := Node3D.new()
		span.name = "Trestle%d" % i
		add_child(span)
		span.position = Vector3(-31.0 - i * 10.0, 21.0 + i * 1.3, -34.0 - i * 4.0)
		span.rotation.y = -0.38
		_spans.append(span)
		_block(span, Vector3(10.3, 1.6, 5.6), Vector3.ZERO, _brass)
		for side in [-1, 1]:
			_block(span, Vector3(10.5, 0.55, 0.6), Vector3(0, 1.8, side * 2.6), _iron)
			_block(span, Vector3(0.6, 2.0, 0.6), Vector3(0, 1.0, side * 2.6), _iron)
	pose(w, w.mount_driver)


func pose(w, driver) -> void:
	if _ended:
		return
	var swing = driver.swing
	var pressure = driver.pressure
	var camera := get_viewport().get_camera_3d()
	var ball: Vector3 = w.fleet.ctx.player.shown_position()
	_lid.global_position = driver.grip_point()
	_eye.global_position = driver.core_point()
	_eye.scale.y = 1.0 if w.staggered() else maxf(0.03, swing.lift * 0.75)
	_eye.visible = w.staggered() or swing.lift > 0.0
	if camera != null:
		var look := camera.global_position - _handle.global_position
		_handle.rotation.y = atan2(look.x, look.z)
	_ring.material_override = _hot if swing.ready() else _grip
	for i in _teeth.size():
		_teeth[i].material_override = _grip if i < swing.lift * _teeth.size() else _brass
	var note := floori(swing.heat * 10)
	if note > _note:
		_play("ride_cable_clink", _lid.global_position, 0.72 + note * 0.105)
	_note = note
	_draw_line(driver, ball)
	for i in _tracks.size():
		_tracks[i].visible = i >= swing.phase - 1
	_jet.visible = pressure.warning > 0.0 or pressure.spray > 0.0
	if _jet.visible:
		_jet.global_position = pressure.jet
		_jet.rotation.y = atan2(pressure.heading.x, pressure.heading.z)
		_jet.scale.y = 15.0 if pressure.spray > 0.0 else 1.0 + (1.0 - pressure.warning / Pressure.WARN) * 1.8
	_wave.visible = pressure.surge != null
	if _wave.visible:
		var point: Vector2 = pressure.surge.front_point()
		var heading: Vector2 = pressure.surge.front_tangent()
		_wave.global_position = Vector3(point.x, global_position.y, point.y)
		_wave.rotation.y = atan2(heading.x, heading.y)
	if camera != null:
		_clearance(camera, swing.phase)


func _draw_line(driver, ball: Vector3) -> void:
	var swing = driver.swing
	var at := _lid.global_position
	var side := (ball - at).cross(Vector3.UP).normalized()
	for i in SEGMENTS:
		var link := _line[i]
		link.visible = swing.hooked
		if not link.visible:
			continue
		var t := float(i + 1) / SEGMENTS
		var point := _lid.global_position.lerp(ball, t)
		if swing.ready():
			var pulse: float = 0.0 if MotionPrefs.reduced_motion else driver.clock * 26.0
			point += side * (0.38 * sin(TAU * t * 5.0 - pulse) * sin(PI * t))
		elif not swing.taut:
			point.y -= 2.0 * sin(PI * t)
		var hot: bool = t <= swing.heat
		var thick: float = 0.38 if hot else (0.2 if swing.taut else 0.12)
		link.material_override = _white if hot and swing.heat - t < 0.05 else (_hot if hot else _cold)
		var dir := point - at
		if dir.length() > 0.001:
			var up := Vector3.RIGHT if absf(dir.normalized().y) > 0.99 else Vector3.UP
			link.global_transform = Transform3D(Basis.looking_at(dir, up).scaled_local(Vector3(thick, thick, dir.length() + 0.04)), (at + point) * 0.5)
		at = point


func _clearance(camera: Camera3D, phase: int) -> void:
	var nearest := INF
	for part in _rigid:
		if not is_instance_valid(part):
			continue
		var bounds := part.global_transform * part.get_aabb()
		var gap := camera.global_position.distance_to(camera.global_position.clamp(bounds.position, bounds.end))
		part.visible = gap >= (CLEAR if part.visible else CLEAR + 1.0)
		if _trace and part.is_visible_in_tree():
			nearest = minf(nearest, gap)
	if _trace:
		print("CLEARANCE %d %d %.2f" % [Engine.get_process_frames(), phase, nearest])


func _play(sound_id: String, at: Vector3, pitch := 1.0) -> void:
	var sound = preload("res://src/presentation/world_fx/world_fx_anchor.gd").WorldSound.audio
	if is_instance_valid(sound):
		sound.play_at("ride_sheet", at, 3.0, pitch, "SFX", sound_id)


func cue(event: String, driver) -> void:
	match event:
		"jet": _play("sluice_valve_warning", driver.pressure.jet)
		"vent": _play("boiler_burst", _lid.global_position)
		"open": _play("sluice_valve_open", _eye.global_position)
		"ride": _play("sluice_gush_roar", _eye.global_position)
		"chunk", "win": _play("destructible_timber", _lid.global_position)
		"ram", "offer": _play("warden_gate_clunk", _lid.global_position)


func break_span(phase: int, dropped: bool, root: Node3D) -> void:
	var span := _spans[phase - 1]
	if dropped:
		span.hide()
	else:
		# Stand-in outside the rim, falling away from the usable deck.
		var fall := span.create_tween()
		fall.tween_property(span, "position", span.position + Vector3(-5, -26, -12), 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.parallel().tween_property(span, "rotation:z", 1.4, 1.0)
		fall.tween_callback(span.hide)
	if phase != 3:
		return
	_ended = true
	var events = get_parent().fleet.events()
	events.stage_entered.connect(queue_free.unbind(2), CONNECT_ONE_SHOT)
	reparent(root, true)
	_eye.hide()
	_wave.hide()
	_jet.hide()
	for track in _tracks:
		track.hide()
	var blow := _lid.create_tween()
	blow.tween_property(_lid, "position", Vector3(0, 30, 0), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	blow.tween_property(_lid, "position", Vector3(-15, 5, 24), 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	blow.parallel().tween_property(_lid, "rotation:z", PI * 0.5, 0.78)


func _process(_delta: float) -> void:
	if _ended and get_viewport().get_camera_3d() != null:
		_clearance(get_viewport().get_camera_3d(), 3)
