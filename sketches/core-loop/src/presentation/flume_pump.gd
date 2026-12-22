extends Node3D

const Pressure := preload("res://src/combat/flume_pressure.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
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
var _shutters := Node3D.new()
var _aperture := 0.0
var _handle := Node3D.new()
var _arm := Node3D.new()
var _lamps: Array[MeshInstance3D] = []
var _glow: MeshInstance3D
var _cap: MeshInstance3D
var _pipe := Node3D.new()
var _steam: Array[Node3D] = []
var _lift := 0.0
var _last := 0.0
var _heat := 0.0
var _yaw := 0.0
var _jet := Node3D.new()
var _arrows := Node3D.new()
var _stamp := Node3D.new()
var _piston := Node3D.new()
var _wave := Node3D.new()
var _flood := Node3D.new()
var _lip := Node3D.new()
var _surface: ShaderMaterial
var _ring: MeshInstance3D
var _teeth: Array[MeshInstance3D] = []
var _spans: Array[Node3D] = []
var _tracks: Array[Node3D] = []
var _rigid: Array[MeshInstance3D] = []
var _note := 0
var _note_at := 0.0
var _ended := false
var _quiet: AudioEffectAmplify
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


# Revolve the skirt, shoulder and inner wall. Keep a clear bore for the rack.
func _bell() -> void:
	var profile := PackedVector2Array([Vector2(1.5, 0), Vector2(5.2, 0), Vector2(5.2, 0.6),
			Vector2(4.55, 1.3), Vector2(4.0, 3.7), Vector2(2.7, 5.2), Vector2(1.5, 5.2), Vector2(1.5, 0)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		for j in range(1, profile.size()):
			for k in [0, 1, 2, 2, 3, 0]:
				var point := profile[j - 1 if k < 2 else j]
				var angle := (i + (1 if k in [1, 2] else 0)) * TAU / 48.0
				st.add_vertex(Vector3(0, point.y, point.x).rotated(Vector3.UP, angle))
	st.generate_normals()
	_iron.cull_mode = BaseMaterial3D.CULL_DISABLED
	_part(_lid, st.commit(), Vector3.ZERO, _iron)
	for row in [[4.93, 0.59, _grip], [4.37, 2.6, _brass], [2.75, 5.1, _brass]]:
		var rim := TorusMesh.new()
		rim.inner_radius = row[0] - 0.3
		rim.outer_radius = row[0] + 0.3
		_part(_lid, rim, Vector3.UP * row[1], row[2])
	for i in 12:
		var angle := TAU * i / 12.0
		var tooth := _block(_lid, Vector3(1.3, 0.75, 0.75), Vector3(0, 0.25, 4.85).rotated(Vector3.UP, angle), _brass)
		tooth.rotation.y = angle
		_teeth.append(tooth)


# The outer bell can stay partway up after a miss. The inner gate alone
# tells the rider whether a pass or shot will count.
func _gate() -> void:
	_eye.name = "Glass"
	_shutters.name = "Shutters"
	_glow.name = "Pool"
	var plate := _paint("19272a")
	for i in 12:
		var angle := i * TAU / 12.0
		var leaf := _block(_shutters, Vector3(1.89, 4.6, 0.38), Vector3(0, 2.3, 3.45).rotated(Vector3.UP, angle), plate)
		leaf.rotation.y = angle
		for y in [-1.8, 1.8]:
			_block(leaf, Vector3(1.68, 0.27, 0.15), Vector3(0, y, 0.2), _iron)
		_block(leaf, Vector3(0.17, 4.3, 0.16), Vector3(-0.82, 0, 0.2), _brass)


func _pose_gate(open: bool, dt: float) -> void:
	_aperture = move_toward(_aperture, 1.0 if open else 0.0, dt / 0.13)
	_shutters.visible = _aperture < 1.0
	_shutters.scale.y = maxf(0.01, 1.0 - _aperture)
	_eye.visible = open
	_glow.visible = open
	_glow.scale = Vector3(1.0 + _aperture, 0.55, 1.0 + _aperture)


func _tower() -> void:
	_drum(self, 1.2, 15.5, 12.25, _iron)
	for i in 4:
		var angle := i * PI / 2.0
		var rail := _block(self, Vector3(1.55, 15.4, 0.24), Vector3(0, 12.25, 1.05).rotated(Vector3.UP, angle), _brass)
		rail.rotation.y = angle
		for n in 10:
			var lamp := _block(self, Vector3(1.35, 0.72, 0.32), Vector3(0, 6.8 + n * 1.35, 1.25).rotated(Vector3.UP, angle), _iron)
			lamp.rotation.y = angle
			_lamps.append(lamp)
	_drum(self, 1.65, 0.55, 19.8, _brass)
	_drum(self, 0.8, 1.9, 20.95, _iron)
	_cap = _drum(self, 1.1, 0.42, 21.8, _grip)
	_drum(_arm, 1.75, 0.9, 0, _brass)
	_block(_arm, Vector3(4.8, 0.65, 0.8), Vector3(2.4, 0, 0), _brass)
	_block(_handle, Vector3(0.44, 2.5, 0.44), Vector3.UP * 1.25, _brass)
	var grip := TorusMesh.new()
	grip.inner_radius = 1.55
	grip.outer_radius = 2.36
	_ring = _part(_handle, grip, Vector3.ZERO, _grip)
	_ring.rotation.x = PI / 2.0
	_pipe.position = Vector3(-3, 5, 0)
	_drum(self, 1.05, 3.0, 0, _iron).transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-1.5, 5, 0))
	_drum(_pipe, 1.05, 4.0, 0, _brass).transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-2, 0, 0))
	_drum(_pipe, 1.36, 0.45, 0, _iron).rotation.z = PI / 2
	var ring := TorusMesh.new()
	ring.inner_radius = 4.5
	ring.outer_radius = 5.1
	_glow = _part(self, ring, Vector3.UP * 0.14, _grip, false)
	# The pool expands with the rim and belongs to the same stage mesh.
	var spill := ShaderMaterial.new()
	spill.shader = Shader.new()
	spill.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform vec4 gold : source_color;
void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	ALBEDO = gold.rgb;
	ALPHA = 0.5 * (1.0 - smoothstep(0.25, 1.0, radius));
}"""
	spill.set_shader_parameter("gold", _grip.albedo_color)
	var pool := PlaneMesh.new()
	pool.size = Vector2(11.2, 11.2)
	_part(_glow, pool, Vector3.ZERO, spill, false)
	for i in 4:
		var steam: Node3D = preload("res://src/presentation/world_fx/world_fx_anchor.gd").make("dig_vent")
		add_child(steam)
		steam.position = Vector3(0, 1, 4.3).rotated(Vector3.UP, i * PI / 2.0)
		_steam.append(steam)


func _boiling_water() -> void:
	add_child(_flood)
	add_child(_lip)
	_surface = ShaderMaterial.new()
	_surface.shader = Shader.new()
	_surface.shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://assets/shaders/chase_clearance.gdshaderinc"
uniform float roll;
varying vec2 local;
void vertex() {
	local = VERTEX.xz;
}
void fragment() {
	float d = length(local);
	float crest = sin(d * 3.2 + roll + 0.6 * sin(local.y * 1.8 + roll * 0.5));
	float foam = smoothstep(0.75, 1.0, crest);
	ALBEDO = mix(vec3(0.08, 0.34, 0.42), vec3(1.0, 0.52, 0.14), foam);
	ALPHA = (0.56 + foam * 0.28) * chase_coverage(VERTEX, VIEW_MATRIX);
}"""
	_drum(_flood, Pressure.WALL, 0.12, 0, _surface, false)
	for i in 40:
		var angle := TAU * i / 40.0
		for j in 2:
			var at := Vector3(0, j * 0.44, Pressure.WALL).rotated(Vector3.UP, angle)
			var edge := _block(_lip, Vector3(4.4, 0.26, 0.36), at, _white if j else _water)
			edge.rotation.y = angle


func _bank_arrows() -> void:
	add_child(_arrows)
	for i in 12:
		var angle := i * TAU / 12.0
		for side in [-1, 1]:
			var here := Vector3(0, 0.21, 19.0 + side * 1.0).rotated(Vector3.UP, angle)
			var bar := _block(_arrows, Vector3(3, 0.15, 0.65), here, _grip, false)
			bar.rotation.y = angle - side * 0.75


func _stamp_mark() -> void:
	add_child(_stamp)
	_stamp.add_child(_piston)
	var rim := TorusMesh.new()
	rim.outer_radius = Pressure.STAMP_RADIUS
	rim.inner_radius = rim.outer_radius - 0.7
	_part(_stamp, rim, Vector3.UP * 0.2, _hot, false)
	for i in 8:
		var angle := i * TAU / 8.0
		var tooth := _block(_stamp, Vector3(0.8, 0.2, 2.4), Vector3(0, 0.22, 5.5).rotated(Vector3.UP, angle), _grip, false)
		tooth.rotation.y = angle
	_drum(_piston, Pressure.STAMP_RADIUS - 0.6, 2.5, 1.25, _water)
	_drum(_piston, Pressure.STAMP_RADIUS - 0.6, 0.25, 2.5, _white)


func build(w) -> void:
	name = "FlumePump"
	top_level = true
	global_position = w.mount_driver.pressure.origin
	for node in [_lid, _eye, _shutters, _arm, _handle, _pipe, _jet, _wave]:
		add_child(node)
	_drum(self, 4.5, 0.7, 0.35, _iron)
	_drum(self, 3.9, 0.32, 0.75, _brass)
	_bell()
	_tower()
	_gate()
	_boiling_water()
	_bank_arrows()
	_stamp_mark()
	_drum(_eye, 2.85, 3.4, 0, _cold, false)
	for y in [-1.25, 0, 1.25]:
		_drum(_eye, 3.05, 0.22, y, _white, false)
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
	var dt: float = maxf(driver.clock - _last, 0.0)
	_last = driver.clock
	_lift = move_toward(_lift, 1.0 if w.staggered() else swing.lift, 2.6 * dt)
	_lid.position.y = 0.65 + _lift * 9.85
	_lid.rotation.y = _lift * PI / 2.0
	_eye.global_position = driver.core_point()
	_pose_gate(w.staggered(), dt)
	for steam in _steam:
		steam.visible = _lift > 0.15
	_handle.global_position = driver.grip_point()
	_handle.visible = not w.staggered()
	_ring.scale.z = 1.0 - 0.91 * smoothstep(0.0, 1.5, swing.answer_height())
	_arm.position.y = _handle.position.y + 2.5
	if camera != null:
		var look := camera.global_position - _handle.global_position
		if _handle.position.length_squared() > _handle.position.y * _handle.position.y + 0.01:
			look = _handle.position
		_yaw = rotate_toward(_yaw, atan2(look.x, look.z), 3.0 * dt)
	_handle.rotation.y = _yaw
	_arm.rotation.y = _yaw - PI / 2.0
	_arm.scale.x = maxf(1.0, Vector2(_handle.position.x, _handle.position.z).length() / 4.8)
	_heat = move_toward(_heat, swing.heat, 4.0 * dt)
	for i in _lamps.size():
		var n := i % 10
		var lit := n < _heat * 10
		# The lamps telescope above the raised skirt so the hot end
		# stays visible even when looking straight down the rope.
		_lamps[i].position.y = lerpf(6.8 + n * 1.35, 15.95 + n * 0.39, _lift)
		_lamps[i].scale.y = 1.0 - 0.62 * _lift
		_lamps[i].material_override = (_hot if n >= 5 else _grip) if lit else _iron
		_lamps[i].scale.x = 1.4 if lit else 0.75
	_cap.material_override = _hot if swing.ready() else _grip
	_ring.material_override = _hot if swing.ready() else _grip
	for i in _teeth.size():
		_teeth[i].material_override = _grip if i < swing.lift * _teeth.size() else _brass
	var note := floori(swing.heat * 10)
	if note > _note and driver.clock >= _note_at:
		_note_at = driver.clock + 0.07
		_play("ride_cable_clink", _lid.global_position, 0.72 + note * 0.105)
	_note = note
	for i in _tracks.size():
		_tracks[i].visible = i >= swing.phase - 1
	_arrows.visible = swing.turn != 0.0 and not w.staggered()
	if _arrows.visible:
		_arrows.scale.x = swing.turn
		_arrows.rotate_y(-swing.turn * dt * 0.8)
	var marked: bool = pressure.warning > 0.0 or pressure.spray > 0.0
	_stamp.visible = marked and pressure.stamp
	if _stamp.visible:
		_stamp.global_position = pressure.strike
		_piston.scale.y = 1.0 if pressure.spray > 0.0 else 0.04
		var radius: float = 1.0 - pressure.warning / Pressure.WARN
		var extent := 1.0 if pressure.spray > 0.0 else maxf(0.02, radius)
		_piston.scale.x = extent
		_piston.scale.z = extent
	_jet.visible = marked and not pressure.stamp
	if _jet.visible:
		_jet.global_position = pressure.strike
		_jet.rotation.y = atan2(pressure.heading.x, pressure.heading.z)
		_jet.scale.y = 15.0 if pressure.spray > 0.0 else 1.0 + (1.0 - pressure.warning / Pressure.WARN) * 1.8
	_lip.visible = pressure.surge != null
	_flood.visible = pressure.flooded()
	if _lip.visible:
		_lip.position.y = 0.2 + 2.8 * pressure.flood_level()
		_flood.position.y = 1.05
		_surface.set_shader_parameter("roll", 0.0 if MotionPrefs.reduced_motion else driver.clock * 5.0)
	_wave.visible = pressure.surge != null
	if _wave.visible:
		var point: Vector2 = pressure.surge.front_point()
		var heading: Vector2 = pressure.surge.front_tangent()
		_wave.global_position = Vector3(point.x, global_position.y, point.y)
		_wave.rotation.y = atan2(heading.x, heading.y)
	if camera != null:
		_clearance(camera, swing.phase)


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
	if _trace and nearest < 90.0:
		print("CLEARANCE %d %d %.2f" % [Engine.get_process_frames(), phase, nearest])


func _play(sound_id: String, at: Vector3, pitch := 1.0) -> void:
	var sound = preload("res://src/presentation/world_fx/world_fx_anchor.gd").WorldSound.audio
	if is_instance_valid(sound):
		sound.play_at("ride_sheet", at, 3.0, pitch, "SFX", sound_id)


func cue(event: String, driver) -> void:
	match event:
		"stamp": _play("sluice_valve_warning", driver.pressure.strike, 0.7)
		"burst": _play("boiler_burst", driver.pressure.strike)
		"jet": _play("sluice_valve_warning", driver.pressure.strike)
		"vent":
			_play("boiler_burst", _cap.global_position)
			var pop := _cap.create_tween()
			pop.tween_property(_cap, "position:y", 22.2, 0.1)
			pop.tween_property(_cap, "position:y", 21.8, 0.24)
		"open":
			_play("warden_gate_release", _eye.global_position)
			_play("sluice_valve_open", _eye.global_position)
		"rise": _play("sluice_gush_roar", global_position + Vector3(-26, 1, -22), 0.8)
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
	if phase == 2:
		var snap := _pipe.create_tween()
		snap.tween_property(_pipe, "rotation:z", PI * 0.45, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		snap.tween_property(_pipe, "position:y", -3.0, 0.34)
	if phase != 3:
		return
	_ended = true
	var events = get_parent().fleet.events()
	events.stage_entered.connect(queue_free.unbind(2), CONNECT_ONE_SHOT)
	reparent(root, true)
	# Leave the snap audible, then clear the mix until the gates move.
	# The river rig holds the music down through the first rush of water.
	_quiet = AudioEffectAmplify.new()
	AudioServer.add_bus_effect(0, _quiet)
	var pause := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	pause.tween_interval(0.25)
	pause.tween_property(_quiet, "volume_db", -70.0, 0.025)
	pause.tween_interval(0.5)
	pause.tween_property(_quiet, "volume_db", 0.0, 0.025)
	pause.tween_callback(_restore_mix)
	_handle.hide()
	_arm.hide()
	_glow.hide()
	for lamp in _lamps:
		lamp.material_override = _iron
	for steam in _steam:
		steam.hide()
	_eye.hide()
	_shutters.hide()
	_wave.hide()
	_lip.hide()
	_flood.hide()
	_jet.hide()
	_stamp.hide()
	_arrows.hide()
	for track in _tracks:
		track.hide()
	var blow := _lid.create_tween()
	blow.tween_property(_lid, "position", Vector3(0, 30, 0), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	blow.tween_property(_lid, "position", Vector3(-15, 5.2, 24), 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	blow.parallel().tween_property(_lid, "rotation", Vector3(0, 0, PI * 0.5), 0.78)


func _exit_tree() -> void:
	_restore_mix()


func _restore_mix() -> void:
	if _quiet == null:
		return
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _quiet:
			AudioServer.remove_bus_effect(0, i)
			break
	_quiet = null


func _process(_delta: float) -> void:
	if _ended and get_viewport().get_camera_3d() != null:
		_clearance(get_viewport().get_camera_3d(), 3)
