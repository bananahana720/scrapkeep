extends Node3D

const Count := preload("res://src/combat/dam_count.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Reactor := preload("res://src/combat/warden_reactor.gd")
const Fx := preload("res://src/presentation/fx_library.gd")

var _iron := _paint("283943")
var _enamel := _paint("14706e")
var _brass := _paint("cc763f")
var _lamp := _paint("ffb740", 1.6)
var _lens := _paint("d7ff68", 1.8)
var _frame := Node3D.new()
var _core := Node3D.new()
var _hoist := Node3D.new()
var _rack := Node3D.new()
var _bar := Node3D.new()
var _ring := Node3D.new()
var _claws: Array[Node3D] = []
var _gates: Array[Node3D] = []
var _signals: Array[Node3D] = []
var _bulbs: Array[MeshInstance3D] = []
var _chutes: Array[MeshInstance3D] = []
var _flood: MeshInstance3D
var _spray := 0.0
var _live := false
var _rigid: Array[MeshInstance3D] = []


static func _paint(hex: String, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = 0.58
	mat.metallic = 0.28
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = FlashGuard.emit(glow)
	return mat


func _part(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	if parent != _core and parent != _ring and not mat is ShaderMaterial:
		_rigid.append(view)
	view.position = at
	return view


func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _part(parent, box, at, mat)


func _wheel(parent: Node3D, at: Vector3, radius: float, depth: float, mat: Material) -> MeshInstance3D:
	var wheel := CylinderMesh.new()
	wheel.radial_segments = 24
	wheel.top_radius = radius
	wheel.bottom_radius = radius
	wheel.height = depth
	var face := _part(parent, wheel, at, mat)
	face.rotation.x = PI * 0.5
	return face


func build(w) -> void:
	name = "GateWinch"
	top_level = true
	global_position = Vector3(w.home.x, 0, w.home.z)
	for node in [_core, _frame, _rack, _ring]:
		add_child(node)
	_frame.add_child(_hoist)
	_frame.add_child(_bar)
	# The rail, drums and closed gates stay behind the impact plane.
	_box(_frame, Vector3(0, 24, 19), Vector3(80, 2, 3), _iron)
	_box(_frame, Vector3(0, 24, 17.4), Vector3(80, 0.65, 0.4), _brass)
	for lane in [-1, 0, 1]:
		_gate(lane * Count.PITCH)
	_box(_hoist, Vector3(0, 23, 0), Vector3(15, 5, 4), _enamel)
	for side in [-1.0, 1.0]:
		_wheel(_hoist, Vector3(side * 5.0, 24, -2), 2.3, 1.6, _iron)
		_wheel(_hoist, Vector3(side * 5.0, 24, -3), 1.2, 0.6, _brass)
		var jaw := Node3D.new()
		_hoist.add_child(jaw)
		jaw.position = Vector3(side * 5.0, 22, 0)
		_claws.append(jaw)
		_box(jaw, Vector3(0, -6, 0), Vector3(1.5, 13, 1.5), _iron)
		_box(jaw, Vector3(-side, -12, 0), Vector3(4.2, 2, 2.1), _brass)
	# Concentric pressure gauge. The only rigid-looking part in the flight path.
	_wheel(_core, Vector3.ZERO, 4.6, 2.7, _iron)
	_wheel(_core, Vector3.FORWARD * 1.4, 4.3, 0.65, _brass)
	_wheel(_core, Vector3.FORWARD * 1.8, 3.6, 0.5, _iron)
	_wheel(_core, Vector3.FORWARD * 2.2, 2.9, 0.8, _lens)
	_wheel(_core, Vector3.FORWARD * 2.7, 1.55, 0.4, _iron)
	_wheel(_core, Vector3.FORWARD * 3.0, 0.77, 0.4, _lens)
	# A missed ride turns the camera back to the same target.
	_wheel(_core, Vector3.BACK * 1.4, 4.3, 0.65, _brass)
	_wheel(_core, Vector3.BACK * 1.8, 3.6, 0.5, _iron)
	_wheel(_core, Vector3.BACK * 2.2, 2.9, 0.8, _lens)
	_wheel(_core, Vector3.BACK * 2.7, 1.55, 0.4, _iron)
	_wheel(_core, Vector3.BACK * 3.0, 0.77, 0.4, _lens)
	for i in 8:
		var a := i * TAU / 8.0
		_box(_core, Vector3(3.88 * cos(a), 3.88 * sin(a), -1.8), Vector3(1.0, 0.55, 0.5), _lamp).rotation.z = a
	for i in 3:
		var bulb := _wheel(_bar, Vector3(4.2 * (i - 1), 0, 0), 1.7, 0.75, _lamp)
		_bulbs.append(bulb)
	_box(_bar, Vector3(0, 0, 0.8), Vector3(14, 4.0, 1), _iron)
	_box(_rack, Vector3.ZERO, Vector3(15, 1.6, 1.6), _paint("9b522a"))
	for side in [-1, 1]:
		_box(_rack, Vector3(side * 5.4, 0, 0), Vector3(0.8, 1.8, 1.8), _iron)
	for i in 32:
		var a := TAU * i / 32
		_box(_ring, Vector3(8.25 * cos(a), 0, 4.5 * sin(a)), Vector3(0.21, 0.12, 0.70), _lamp).rotation.y = -a
	for width in [Count.SPAN * 2, 84.0]:
		_chutes.append(_flume(width))
	_flood = _box(self, Vector3(0, -0.7, -48), Vector3(84, 0.12, 75), Reactor.sheet_material(0.15))
	pose(w, w.mount_driver)


func _gate(x: float) -> void:
	var gate := Node3D.new()
	_frame.add_child(gate)
	gate.position = Vector3(x, 0, 19)
	_gates.append(gate)
	_box(_frame, Vector3(x, 10, 21), Vector3(20, 21, 1), _iron)
	_box(gate, Vector3(0, 10, 0), Vector3(18, 21, 1), _enamel)
	for i in 5:
		_box(gate, Vector3(0, 2 + i * 4, -0.8), Vector3(18, 0.65, 0.8), _iron)
	var signal_frame := Node3D.new()
	_frame.add_child(signal_frame)
	signal_frame.position = Vector3(x, 0, 17)
	_signals.append(signal_frame)
	for side in [-1, 1]:
		_box(signal_frame, Vector3(side * 9, 10, 0), Vector3(0.85, 20, 1), _lamp)
		_box(signal_frame, Vector3(side * 6, 16, 0), Vector3(6, 1.25, 1), _lamp).rotation.z = side * 0.52


func _flume(width: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 19:
		var u := i / 18.0
		for side in [0, 1]:
			st.set_color(Color(0.15, 0.1, 0.75 if i % 4 == 0 else 0.1))
			st.set_uv(Vector2(side, u))
			st.add_vertex(Vector3((side - 0.5) * width, u * u * (Count.RISE - 1.0), u * Count.RUN))
		if i > 0:
			for j in [0, 1, 2, 2, 1, 3]:
				st.add_index(2 * i - 2 + j)
	st.generate_normals()
	return _part(self, st.commit(), Vector3.ZERO, Reactor.sheet_material())


func pose(w, driver) -> void:
	var c: Count = driver.count
	var open: bool = driver.sheet_live()
	var base: Vector3 = to_local(driver.foot(w))
	var point: Vector3 = to_local(w.family_point_at())
	_core.position = point
	_hoist.position = Vector3(point.x, 0, 11)
	_bar.position = Vector3(c.lane * Count.PITCH, 18, -13)
	# Hoist the entire bank clear before the chase camera crosses the rail.
	# It comes back down behind the rider as they roll out for another pass.
	if w.fleet != null:
		var runner: Vector3 = w.fleet.ctx.player.shown_position()
		_frame.position.y = 34.0 * smoothstep(-26.0, -2.0, runner.z - w.home.z)
	for i in 3:
		var active: bool = c.jammed or i == c.lane + 1
		_signals[i].visible = active
		_gates[i].position.y = -22.0 * smoothstep(3.0, 3.38, c.time) if open and active else 0.0
		_bulbs[i].visible = i < c.lamps()
	for i in 2:
		_claws[i].visible = c.phase < 3
		_claws[i].rotation.z = (i * 2 - 1) * (0.27 + 1.0 * smoothstep(2.5, 3.1, c.time))
		_chutes[i].visible = open and i == int(c.jammed)
		_chutes[i].position = base + Vector3.UP * 0.3
		_chutes[i].scale.y = (driver.crest(w).y - base.y - 1.2) / (Count.RISE - 1.0)
	_ring.position = base + Vector3(0, 0.35, 5)
	_ring.visible = c.time >= 0.0 and not open
	_rack.visible = driver.timber and c.time > 1.0 and c.time < Count.COUNT + driver.TIMBER_TIME
	_rack.global_position = driver.log_position(w)
	_flood.visible = c.phase > 1
	if OS.has_environment("DAM_TRACE") and w.fleet != null and w.fleet.ctx.flow.engaged():
		_clearance(driver)
	if open and not _live:
		Fx.burst(self, "steam_puff", driver.foot(w), 16, Color("c5ffff"), Vector3.UP, true)
	_live = open
	if c.phase > 1 and w.fleet != null:
		var p = w.fleet.ctx.player
		var ball: Vector3 = p.shown_position()
		var speed: float = p.planar_velocity().length()
		if speed > 8.0 and ball.y < 1.25 and absf(ball.x) < 42.0 and ball.z > 512.0:
			_spray += speed * w.get_physics_process_delta_time()
			if _spray > 3.0:
				_spray = 0.0
				Fx.burst(self, "steam_puff", ball + Vector3.DOWN, 3, Color("ace2df"), Vector3.UP, true)


func release(root: Node3D) -> void:
	# The drum drops under the rider. Keep it alive past the enemy's removal.
	_core.reparent(root, true)
	var fall := _core.create_tween()
	fall.tween_property(_core, "global_position:y", -6.0, 0.49).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.parallel().tween_property(_core, "rotation:x", 1.25, 0.49)
	fall.tween_callback(_core.queue_free)


func clunk(driver, w) -> void:
	var sound = preload("res://src/presentation/world_fx/world_fx_anchor.gd").WorldSound.audio
	if is_instance_valid(sound):
		sound.play_at("warden_gate_refused", driver.crest(w), 5.0, 0.78 + 0.14 * driver.count.lamps(), "SFX", "warden_gate_clunk")
		if driver.count.live():
			sound.play_at("ride_sheet", driver.foot(w), 4.0, 1.0, "SFX", "sluice_gush_roar")


func _clearance(driver) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var nearest := INF
	var loose := INF
	for part in _rigid:
		if not part.is_visible_in_tree():
			continue
		var bounds: AABB = part.get_aabb()
		var local: Vector3 = part.to_local(eye)
		var distance: float = local.distance_to(local.clamp(bounds.position, bounds.end))
		if part.get_parent() == _rack:
			loose = minf(loose, distance)
		else:
			nearest = minf(nearest, distance)
	print("CLEARANCE %d %d %.2f %.2f %d" % [Engine.get_process_frames(), driver.count.phase, nearest, loose, int(driver.riding)])
