extends Node3D

const Pressure := preload("res://src/combat/flume_pressure.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Flood := preload("res://src/presentation/flume_flood.gd")
const CLEAR := 10.0
const BossModel := preload("res://src/boss/boss_model.gd")
const PUMP := "res://assets/models/world_one/flume_pump_"
const COLUMN := [preload(PUMP + "column.glb"), preload(PUMP + "column_lod60.glb")]
const BELL := [preload(PUMP + "bell.glb"), preload(PUMP + "bell_lod60.glb")]
const CORE := [preload(PUMP + "core.glb"), preload(PUMP + "core_lod60.glb")]
const ARM := [preload(PUMP + "arm.glb"), preload(PUMP + "arm_lod60.glb")]
const HANDLE := [preload(PUMP + "handle.glb"), preload(PUMP + "handle_lod60.glb")]
const WHISTLE := [preload(PUMP + "whistle.glb"), preload(PUMP + "whistle_lod60.glb")]
const OUTLET := [preload(PUMP + "outlet.glb"), preload(PUMP + "outlet_lod60.glb")]
const LAMP := [preload(PUMP + "lamp.glb"), preload(PUMP + "lamp_lod60.glb")]

var _iron := _paint("34444a")
var _brass := _paint("bc7336")
var _grip := _paint("ffe375", 0.58)
var _cold := _paint("83f5ec", 0.55)
var _hot := _paint("ff591d", 0.85)
var _steel: BaseMaterial3D
var _lid := Node3D.new()
var _eye := Node3D.new()
var _shutters := Node3D.new()
var _aperture := 0.0
var _handle := Node3D.new()
var _arm := Node3D.new()
var _extension: Node3D
var _hanger: Node3D
var _heat_ring: MeshInstance3D
var _lamps: Array[Node3D] = []
var _lenses: Array[MeshInstance3D] = []
var _near: Dictionary[MeshInstance3D, Mesh] = {}
var _far: Dictionary[MeshInstance3D, Mesh] = {}
var _distant := false
var _low_meshes: Dictionary[PackedScene, Dictionary] = {}
var _glow: MeshInstance3D
var _cap: MeshInstance3D
var _pipe: Node3D
var _steam: Array[Node3D] = []
var _lift := 0.0
var _last := 0.0
var _heat := 0.0
var _danger: MeshInstance3D
var _warning := ShaderMaterial.new()
var _flood := Flood.new()
var _ring: MeshInstance3D
var _rigid: Array[MeshInstance3D] = []
var _note := 0
var _note_at := 0.0
var _ended := false
var _quiet: AudioEffectAmplify
var _trace := OS.has_environment("PUMP_TRACE")


static func _paint(hex: String, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = 0.86
	mat.metallic_specular = 0.12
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


# Both exports have the same named pivots. Retain one hierarchy so a
# distance change cannot reset the lamps, the broken pipe or the flying lid.
func _mount(parent: Node3D, pair: Array, at := Vector3.ZERO) -> Node3D:
	var item := (pair[0] as PackedScene).instantiate() as Node3D
	var lod: PackedScene = pair[1]
	if not _low_meshes.has(lod):
		var distant := lod.instantiate()
		var named := {}
		for low: MeshInstance3D in distant.find_children("*", "MeshInstance3D", true, false):
			BossModel.colour_view(low)
			named[low.name] = low.mesh
		_low_meshes[lod] = named
		distant.free()
	parent.add_child(item)
	item.position = at
	for piece: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		BossModel.colour_view(piece)
		# The bell, arm and forty lamp hoods share the same bright steel.
		# Override both LODs without changing the cached artist material.
		var plate := piece.mesh.surface_get_material(0) as BaseMaterial3D
		if plate != null and plate.resource_name == "hot_steel":
			if _steel == null:
				_steel = plate.duplicate() as BaseMaterial3D
				_steel.roughness = 0.86
				_steel.metallic_specular = 0.12
				_steel.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			piece.set_surface_override_material(0, _steel)
		_near[piece] = piece.mesh
		_far[piece] = _low_meshes[lod][piece.name]
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if parent != _eye:
			_rigid.append(piece)
	return item


func _detail(distance: float) -> void:
	var far := distance > (57.0 if _distant else 63.0)
	if far == _distant:
		return
	_distant = far
	var meshes := _far if far else _near
	for piece in meshes:
		piece.mesh = meshes[piece]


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
	if open or _eye.visible:
		_heat_ring.visible = not open
	_eye.visible = open
	_glow.visible = open
	_glow.scale = Vector3(1.0 + _aperture, 0.55, 1.0 + _aperture)


func _tower() -> void:
	var column := _mount(self, COLUMN)
	_heat_ring = column.find_child("HeatRing", true, false)
	_heat_ring.material_override = _hot
	_mount(_lid, BELL)
	var core := _mount(_eye, CORE)
	var glass := core.find_child("CoreGlass", true, false) as MeshInstance3D
	glass.material_override = _cold
	var arm := _mount(_arm, ARM)
	_extension = arm.find_child("ArmExt", true, false)
	_hanger = arm.find_child("Hanger", true, false)
	_hanger.add_child(_handle)
	_handle.position.y = -2.5
	_ring = _mount(_handle, HANDLE).find_child("Handle", true, false)
	var whistle := _mount(self, WHISTLE, Vector3.UP * 20.0)
	_cap = whistle.find_child("WhistleCap", true, false)
	var outlet := _mount(self, OUTLET, Vector3.UP * 5.0)
	outlet.rotation.y = -PI * 0.5
	_pipe = outlet.find_child("OutletLong", true, false)
	for i in 4:
		var angle := i * PI / 2.0
		for n in 10:
			var lamp := _mount(self, LAMP, Vector3(0, 6.8 + n * 1.35, 1.25).rotated(Vector3.UP, angle))
			lamp.rotation.y = angle
			_lamps.append(lamp)
			_lenses.append(lamp.find_child("Lens", true, false))
	var ring := TorusMesh.new()
	ring.inner_radius = 4.5
	ring.outer_radius = 5.1
	_glow = _part(self, ring, Vector3.UP * 0.14, _grip, false)
	# The pool expands with the rim and belongs to the same stage mesh.
	var spill := ShaderMaterial.new()
	spill.shader = Shader.new()
	spill.shader.code = """shader_type spatial;
render_mode unshaded, depth_draw_never;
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


func build(w) -> void:
	name = "FlumePump"
	top_level = true
	global_position = w.mount_driver.pressure.origin
	for node in [_lid, _eye, _shutters, _arm, _flood]:
		add_child(node)
	_tower()
	_low_meshes.clear()
	_gate()
	_warning.shader = preload("res://src/presentation/flume_danger.gdshader")
	_warning.render_priority = 1
	var footprint := PlaneMesh.new()
	footprint.size = Vector2.ONE
	footprint.subdivide_width = 47
	footprint.subdivide_depth = 47
	_danger = _part(self, footprint, Vector3.ZERO, _warning, false)
	_danger.name = "Danger"
	for lens in _lenses:
		HordeCover.also_wears(lens, [_hot, _grip])
	for piece in [_cap, _ring]:
		HordeCover.also_wears(piece, [_hot])
	_danger.custom_aabb = AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 3.5, 1))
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
	_arm.visible = not w.staggered()
	_arm.position.y = driver.grip_point().y - global_position.y + 2.5
	_arm.rotation.y = driver.arm_yaw
	_extension.position.x = driver.arm_extension()
	# Turn the yoke edge-on while there is no catch.
	_hanger.rotation.y = PI * 0.5 * (1.0 - smoothstep(0.0, 1.5, swing.answer_height()))
	_heat = move_toward(_heat, swing.heat, 4.0 * dt)
	for i in _lamps.size():
		var n := i % 10
		var lit := n < _heat * 10
		# The lamps telescope above the raised skirt so the hot end
		# stays visible even when looking straight down the rope.
		_lamps[i].position.y = lerpf(6.8 + n * 1.35, 15.95 + n * 0.39, _lift)
		_lamps[i].scale.y = 1.0 - 0.62 * _lift
		_lenses[i].material_override = (_hot if n >= 5 else _grip) if lit else _iron
	_cap.material_override = _hot if swing.ready() else null
	_ring.material_override = _hot if swing.ready() else null
	var note := floori(swing.heat * 10)
	if note > _note and driver.clock >= _note_at:
		_note_at = driver.clock + 0.07
		_play("ride_cable_clink", _lid.global_position, 0.72 + note * 0.105)
	_note = note
	_danger.visible = pressure.warning > 0.0 or pressure.spray > 0.0
	if _danger.visible:
		_danger.global_position = pressure.strike + Vector3.UP * 0.085
		_danger.rotation.y = atan2(pressure.heading.x, pressure.heading.z)
		var diameter := Pressure.STAMP_RADIUS * 2.0
		_danger.scale = Vector3(diameter, 1, diameter) if pressure.stamp else Vector3(Pressure.WIDTH, 1, Pressure.LENGTH)
		_warning.set_shader_parameter("round_stamp", pressure.stamp)
		_warning.set_shader_parameter("charge", 1.0 - pressure.warning / Pressure.WARN)
		_warning.set_shader_parameter("spray", pressure.spray / Pressure.SPRAY)
	_flood.pose(pressure, driver.clock)
	if camera != null:
		_clearance(camera, swing.phase)


func _clearance(camera: Camera3D, phase: int) -> void:
	_detail(camera.global_position.distance_to(global_position))
	var nearest := INF
	for part in _rigid:
		if not is_instance_valid(part):
			continue
		if part == _heat_ring and (_eye.visible or _ended):
			part.hide()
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
			pop.tween_property(_cap, "position:y", 2.25, 0.1)
			pop.tween_property(_cap, "position:y", 1.85, 0.24)
		"open":
			_play("warden_gate_release", _eye.global_position)
			_play("sluice_valve_open", _eye.global_position)
		"rise": _play("sluice_gush_roar", global_position + Vector3(-26, 1, -22), 0.8)
		"ride": _play("sluice_gush_roar", _eye.global_position)
		"chunk", "win": _play("destructible_timber", _lid.global_position)
		"ram", "offer": _play("warden_gate_clunk", _lid.global_position)


func break_span(phase: int, root: Node3D) -> void:
	if phase == 2:
		var snap := _pipe.create_tween()
		snap.tween_property(_pipe, "rotation:x", PI * 0.45, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		snap.tween_property(_pipe, "position:y", -8.0, 0.34)
	if phase != 3:
		return
	_ended = true
	# The wreck stands while the player rides out, and goes with the park whichever way they leave.
	var events = get_parent().fleet.events()
	events.stage_entered.connect(queue_free.unbind(2))
	events.stage_content_cleared.connect(queue_free.unbind(1))
	events.run_ended.connect(queue_free.unbind(1))
	events.flow_changed.connect(_on_flow_changed)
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
	_heat_ring.hide()
	_handle.hide()
	_arm.hide()
	_glow.hide()
	for lamp in _lenses:
		lamp.material_override = _iron
	for steam in _steam:
		steam.hide()
	_eye.hide()
	_shutters.hide()
	_flood.hide()
	_danger.hide()
	var blow := _lid.create_tween()
	blow.tween_property(_lid, "position", Vector3(0, 30, 0), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	blow.tween_property(_lid, "position", Vector3(-15, 5.2, 24), 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	blow.parallel().tween_property(_lid, "rotation", Vector3(0, 0, PI * 0.5), 0.78)


func _on_flow_changed(state: String) -> void:
	if state == "title":
		queue_free()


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
