extends Node3D

const BossModel := preload("res://src/boss/boss_model.gd")
const Count := preload("res://src/combat/dam_count.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Water := preload("res://src/world/park/dam_water.gd")
const Ground := preload("res://src/presentation/dam_ground.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Fx := preload("res://src/presentation/fx_library.gd")

const MODELS := "res://assets/models/world_one/"
const Eye := preload(MODELS + "dw_eye_drum.glb")
const Rail := preload(MODELS + "dw_rail.glb")
const Carriage := preload(MODELS + "dw_carriage.glb")
const CableDrum := preload(MODELS + "dw_cable_drum.glb")
const Hook := preload(MODELS + "dw_hook_arm.glb")
const Gate := preload(MODELS + "dw_gate_leaf.glb")
const Jamb := preload(MODELS + "dw_gate_jamb.glb")
const SignalBox := preload(MODELS + "dw_count_box.glb")
const Timber := preload(MODELS + "dw_timber.glb")
const Broken := preload(MODELS + "dw_timber_broken.glb")

const GLOW := {"_warm": 0.14, "_lamp": 1.05, "_lens": 0.86}

var _iron := _paint("283943")
var _warm := _paint("bc6c27", GLOW._warm)
var _lamp := _paint("ffbd38", GLOW._lamp)
var _lens := _paint("d7ff68", GLOW._lens)
var _eyes: Array[MeshInstance3D] = []
var _reserve: Array[Node3D] = []
var _hung := 1
var _wood: Node3D
var _broken: Node3D
var _frame := Node3D.new()
var _core := Node3D.new()
var _hoist := Node3D.new()
var _rack := Node3D.new()
var _bar := Node3D.new()
var _ground := Ground.new()
var _drums: Array[Node3D] = []
var _cables: Array[MeshInstance3D] = []
var _slats: Array[Node3D] = []
var _split := 0.0
var _split_angle := 0.0
var _runaway := false
var _yaw := 0.0
var _settings := []
var _ratchet := 0.0
var _last_turn := 0
var _trace := OS.has_environment("DAM_TRACE")
var _claws: Array[Node3D] = []
var _gates: Array[Node3D] = []
var _stripes: Array[MeshInstance3D] = []
var _ticks: Array[MeshInstance3D] = []
var _beat := 0
var _bulbs: Array[MeshInstance3D] = []
var _chutes: Array[MeshInstance3D] = []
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
	if parent != _core and not mat is ShaderMaterial:
		_rigid.append(view)
	view.position = at
	return view


func _mount(parent: Node3D, scene: PackedScene, at := Vector3.ZERO) -> Node3D:
	var item := scene.instantiate() as Node3D
	parent.add_child(item)
	item.position = at
	for mesh: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		BossModel.colour_view(mesh)
		if _trace and parent != _core:
			_rigid.append(mesh)
	return item


func build(w) -> void:
	name = "GateWinch"
	top_level = true
	global_position = Vector3(w.home.x, 0, w.home.z)
	for node in [_core, _frame, _rack, _ground]:
		add_child(node)
	# Draw lit glass after transparent steam, still depth-tested against iron.
	for glass in [_lamp, _lens]:
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.render_priority = 10
	_ground.build(w)
	_frame.add_child(_hoist)
	_frame.add_child(_bar)
	_mount(_frame, Rail, Vector3(0, 24, 19))
	for lane in [-1, 0, 1]:
		var x: float = lane * Count.PITCH
		var leaf := _mount(_frame, Gate, Vector3(x, 0, 19))
		var stripe := BoxMesh.new()
		stripe.size = Vector3(15.0, 2.0, 0.18)
		for k in 3:
			var tick := _part(leaf, stripe, Vector3(0, 4.0 + k * 6.0, -1.12), _lamp)
			tick.rotation.z = 0.19
			_ticks.append(tick)
		_gates.append(leaf)
		_stripes.append(leaf.find_child("GateStripe", true, false))
		for side in [-1, 1]:
			_mount(_frame, Jamb, Vector3(x + side * 9.5, 0, 19))
	_mount(_hoist, Carriage, Vector3(0, 23, 0))
	var wire := BoxMesh.new()
	wire.size = Vector3(0.26, 0.26, 1.0)
	for side in [-1.0, 1.0]:
		_drums.append(_mount(_hoist, CableDrum, Vector3(side * 5.0, 24, -2.8)))
		_cables.append(_part(self, wire, Vector3.ZERO, _iron))
		var pin := Node3D.new()
		_hoist.add_child(pin)
		pin.position = Vector3(side * 5.0, 22, 0)
		_claws.append(pin)
		_mount(pin, Hook).scale.x = side
	var clock := _mount(_core, Eye)
	for face in ["Lens_Front", "Lens_Back"]:
		_eyes.append(clock.find_child(face, true, false))
	# Two dim eyes hang in the outer sockets. A broken eye leaves a
	# socket empty as the next drum runs out along the rail.
	for side in [-1, 1]:
		var spare := _mount(_frame, Eye, Vector3(side * Count.PITCH, 30, 16))
		for face in ["Lens_Front", "Lens_Back"]:
			spare.find_child(face, true, false).material_override = _warm
		_reserve.append(spare)
	var signals := _mount(_bar, SignalBox)
	for i in 3:
		_bulbs.append(signals.find_child("Lens_%d" % (i + 1), true, false))
	_wood = _mount(_rack, Timber)
	_broken = _mount(_rack, Broken)
	for i in 3:
		_slats.append(_broken.find_child("Third_%d" % (i + 1), true, false))
	for chip: MeshInstance3D in _broken.find_children("*", "MeshInstance3D", true, false):
		for surface in chip.mesh.get_surface_count():
			var face := chip.get_active_material(surface) as BaseMaterial3D
			if face != null:
				var skin := face.duplicate() as BaseMaterial3D
				skin.cull_mode = BaseMaterial3D.CULL_DISABLED
				chip.set_surface_override_material(surface, skin)
	for width in [Count.SPAN * 2, 84.0]:
		_chutes.append(_flume(width))
	pose(w, w.mount_driver)


func _flume(width: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 19:
		var u := i / 18.0
		for side in [0, 1]:
			st.set_uv(Vector2(side, u * Count.RUN))
			st.add_vertex(Vector3((side - 0.5) * width, u * u * (Count.RISE - 1.0), u * Count.RUN))
		if i > 0:
			for j in [0, 1, 2, 2, 1, 3]:
				st.add_index(2 * i - 2 + j)
	st.generate_normals()
	var water := Water.river_material(Count.RUN, width)
	# Seen from below, the sheet is a thin film: it must not wall in a ball that rolls under it.
	water.set_shader_parameter("underside", 0.12)
	return _part(self, st.commit(), Vector3.ZERO, water)


# Only the length of the visible cable follows the sight line. The
# physical target is independent of aim and the two coincide before a hit.
# Intersect the vertical cable with a plane through the desired screen row.
static func framed_eye(camera: Camera3D, ball: Vector3, drum: Vector3, ahead := Vector3.BACK) -> Vector3:
	var gap := (drum - ball).dot(ahead)
	if gap <= 5.7 or gap > 62.0 or camera.is_position_behind(drum) or camera.is_position_behind(ball):
		return drum
	var blend := smoothstep(5.7, 12.0, gap) * (1.0 - smoothstep(45.0, 62.0, gap))
	var top := camera.unproject_position(ball + Vector3.UP)
	var bottom := camera.unproject_position(ball - Vector3.UP)
	var row := top.y - (bottom.y - top.y) * 0.86
	var ray := camera.project_ray_normal(Vector2(top.x, row))
	var normal := ray.cross(camera.get_camera_transform().basis.x)
	if absf(normal.y) < 0.25:
		return drum
	var rise := (camera.global_position - drum).dot(normal) / normal.y + 4.6
	drum.y = lerpf(drum.y, clampf(drum.y + rise, 9.0, 28.0), blend)
	return drum


# The settings menu opens in the middle of a fight too.
func _follow_settings() -> void:
	var now := [MotionPrefs.reduced_motion, FlashGuard.on]
	if now == _settings:
		return
	_settings = now
	for sheet in _chutes:
		Water.follow_settings(sheet.material_override)
	for glass in GLOW:
		(get(glass) as StandardMaterial3D).emission_energy_multiplier = FlashGuard.emit(GLOW[glass])
	_ground.follow_settings()


func pose(w, driver) -> void:
	_follow_settings()
	var c: Count = driver.count
	var open: bool = driver.sheet_live()
	var base: Vector3 = to_local(driver.foot(w))
	var point: Vector3 = to_local(w.family_point_at())
	var dt := get_physics_process_delta_time()
	var ahead: Vector3 = c.way()
	var across := Vector3(ahead.z, 0.0, -ahead.x)
	var facing := atan2(ahead.x, ahead.z)
	if c.phase > _hung:
		var spare := _reserve[c.phase - 2]
		_hung = c.phase
		spare.hide()
		_core.scale = Vector3.ONE
	_core.position = point
	var camera := get_viewport().get_camera_3d()
	if camera != null and w.fleet != null:
		var ball: Vector3 = w.fleet.ctx.player.shown_position()
		if c.phase < 3 or not open:
			_core.global_position = framed_eye(camera, ball, _core.global_position, c.way())
		if _hung > 1 and not MotionPrefs.reduced_motion and driver.changeover > 0.0:
			var origin := _reserve[_hung - 2].global_position
			_core.global_position = origin.lerp(_core.global_position, 1.0 - smoothstep(0.0, 0.85, driver.changeover))
	_hoist.position = Vector3(point.x, 0, 11)
	_bar.position = Vector3(c.lane * Count.PITCH if c.phase == 2 else c.drum().x, 27, -13)
	_ground.pose(driver)
	var spin := 15.0 if c.jammed else (6.0 if open else 0.7)
	for drum in _drums:
		if not MotionPrefs.reduced_motion:
			drum.rotate_object_local(Vector3.BACK, spin * get_physics_process_delta_time())
	if c.jammed and not _runaway:
		_play("boiler_burst", point + global_position, 0.87)
	if c.jammed:
		_ratchet -= get_physics_process_delta_time()
		if _ratchet <= 0.0:
			_play("ride_cable_clink", _hoist.global_position + Vector3.UP * 22.0, 0.9 + 0.23 * sin(c.time * 2.1))
			_ratchet = 0.44 + 0.19 * sin(c.time * 4.1)
	if c.turns != _last_turn and c.phase == 2:
		_play("foley_w1_contraption", point + global_position, 0.8)
	_last_turn = c.turns
	_runaway = c.jammed
	# Hoist the entire bank clear before the chase camera crosses the rail.
	# It comes back down behind the rider as they roll out for another pass.
	if w.fleet != null:
		var runner: Vector3 = w.fleet.ctx.player.shown_position()
		_frame.position.y = 34.0 * smoothstep(-26.0, -2.0, runner.z - w.home.z)
	var counting := c.time > 0.0 and not c.live()
	var beat := 4 - c.lamps() if counting else 0
	# The eye looks where the ball has to come from. While the first piece hangs over a shut gate it
	# looks after whoever rolls about below.
	var look := facing
	if c.phase == 1 and not open and w.fleet != null:
		var seen: Vector3 = _core.global_position - w.fleet.ctx.player.shown_position()
		look = atan2(seen.x, seen.z)
	_yaw = lerp_angle(_yaw, look, 1.0 - exp(-7.0 * dt))
	_core.rotation.y = _yaw
	_core.rotation.x = -0.25 * smoothstep(0.0, 2.8, c.time) if counting else 0.0
	if beat > 0 and beat != _beat:
		var source: Vector3 = driver.gate_at(w) + Vector3.UP * 11.0
		# In the fight, keep the bearing of the door at full level. Before it, the clock is only heard near by.
		if camera != null and not c.alone:
			source = camera.global_position + (source - camera.global_position).limit_length(18.0)
		if camera == null or camera.global_position.distance_to(source) < 140.0:
			_play("quick_sync_horn" if beat == 1 else "sluice_gush_roar", source, 0.68 + 0.12 * beat)
	_beat = beat
	for eye in _eyes:
		eye.material_override = _lens if open else _lamp
	for i in 3:
		var active: bool = c.jammed or i == c.lane + 1
		_stripes[i].material_override = _lamp if active and counting else null
		for k in 3:
			_ticks[3 * i + k].visible = active and k < beat
		_gates[i].position.y = -22.0 * smoothstep(3.0, 3.38, c.time) if open and active else 0.0
		_bulbs[i].material_override = (_lamp if counting else _warm) if i < c.lamps() else _iron
	for i in 2:
		var cable := _cables[i]
		var spool := _drums[i].global_position
		# Anchor on the rear rim so the near cable clears oblique approaches.
		var swivel := _core.global_position + Vector3((i * 2 - 1) * 2.7, 3.1, 2.7)
		var wire := swivel - spool
		cable.global_transform = Transform3D(Basis.looking_at(wire).scaled_local(Vector3(1, 1, wire.length())), spool + wire * 0.5)
		_claws[i].visible = c.phase < 3
		_claws[i].rotation.z = (i * 2 - 1) * (0.27 + 1.0 * smoothstep(2.5, 3.1, c.time))
		_chutes[i].visible = open and i == int(c.jammed)
		var wide := 1.0
		var shift := 0.0
		if i == 0:
			wide = 12.0 / Count.SPAN if c.phase == 1 else 1.0
			shift = clampf((point - base).dot(across), -Count.PITCH, Count.PITCH) if driver.riding else 0.0
		var tall: float = (driver.crest(w).y - base.y - 1.2) / (Count.RISE - 1.0)
		_chutes[i].transform = Transform3D(Basis(Vector3.UP, facing).scaled_local(Vector3(wide, tall, 1.0)), base + across * shift + Vector3.UP * 0.3)
	_rack.visible = driver.timber and c.time > 1.0 and c.time < Count.COUNT + driver.TIMBER_TIME
	_wood.visible = _split <= 0.0
	_broken.visible = _split > 0.0
	if _split > 0.0:
		_split = maxf(0.0, _split - dt)
		_rack.visible = _split > 0.0
		var u := 1.0 - _split / 0.38
		for i in 3:
			var side := i - 1
			_slats[i].position = Vector3(side * (5.0 + 10.0 * u), 3.0 * sin(PI * u) - 4.0 * u, 12.0 * u)
			_slats[i].visible = Fx.debris_clear(camera, _slats[i].global_position, 3.0)
			_slats[i].rotation = Vector3(_split_angle + 2.4 * u, 0.9 * side * u, 1.2 * side * u)
	elif _rack.visible:
		_rack.global_position = driver.log_position(w)
		_rack.rotation.y = facing
		_wood.rotation.x = (c.time - Count.COUNT) * 3.2
	# An oblique ride can put the chase lens beside the end of the beam.
	# The bow wave holds the rack uphill and the splinters fly on from it.
	if driver.riding and _rack.visible and camera != null:
		_rack.global_position += ahead * maxf(0.0, 12.0 - (_rack.global_position - camera.global_position).dot(ahead))
	if _trace and w.fleet != null and w.fleet.ctx.flow.engaged():
		_clearance(driver, w)
	if open and not _live:
		for side in [-1, 1]:
			var edge := 40.0 if c.jammed else Count.SPAN
			_splash(driver.foot(w) + across * side * edge + ahead * 2.0 + Vector3.UP * 0.5, across * side)
	_live = open
	if c.phase > 1 and w.fleet != null:
		var p = w.fleet.ctx.player
		var ball: Vector3 = p.shown_position()
		var velocity: Vector3 = p.planar_velocity()
		if velocity.length() > 8.0 and ball.y < 1.25 and absf(ball.x - w.home.x) < 42.0 and ball.z > w.home.z - 78.0:
			_spray += velocity.length() * dt
			if _spray > 4.0:
				_spray = 0.0
				var trail := ball - velocity.normalized() * 2.1 + Vector3.DOWN * 0.7
				for side in [-1, 1]:
					_splash(trail + velocity.normalized().cross(Vector3.UP) * side * 1.4, Vector3.RIGHT * side)


func water_height(at: Vector3) -> float:
	return _ground.water_height(to_local(at))


func _play(sound_id: String, at: Vector3, pitch := 1.0) -> void:
	var sound = preload("res://src/presentation/world_fx/world_fx_anchor.gd").WorldSound.audio
	if is_instance_valid(sound):
		sound.play_at("ride_sheet", at, 3.0, pitch, "SFX", sound_id)


func _splash(at: Vector3, out: Vector3) -> void:
	Fx.burst(self, "spark_core", at, 4, Color("9ce9ea"), out + Vector3.UP * 0.5, true)


func break_timber(at: Vector3) -> void:
	_split = 0.38
	_split_angle = _wood.rotation.x
	_play("destructible_timber", at)
	Fx.burst(self, "brass_spark", at, 12, Color("ffc078"), Vector3.UP, true)


func whistle(at: Vector3) -> void:
	_play("sluice_valve_warning", at)


func burst(w, at: Vector3) -> void:
	_ground.erupt(w, at)
	_play("sluice_valve_open", at)
	for side in [-1, 1]:
		_splash(at + Vector3.RIGHT * 4.0 * side, Vector3.RIGHT * side)


# A blow that does not take the piece still shows: the drum stays dented, sparks fly and a hook arm is torn off.
func dent(at: Vector3) -> void:
	_play("destructible_timber", at, 0.72)
	Fx.burst(self, "brass_spark", at, 16, Color("ffc078"), Vector3.UP, true)
	_core.scale = Vector3(1.05, 0.93, 0.86)
	for claw in _claws:
		if claw.get_child_count() == 0:
			continue
		var arm := claw.get_child(0) as Node3D
		arm.reparent(self, true)
		var fall := arm.create_tween()
		fall.tween_property(arm, "global_position:y", -6.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.parallel().tween_property(arm, "rotation:x", 2.4, 0.7)
		fall.tween_callback(arm.queue_free)
		break


func release(root: Node3D) -> void:
	# The drum drops under the rider. Keep it alive past the enemy's removal.
	_core.reparent(root, true)
	var fall := _core.create_tween()
	fall.tween_property(_core, "global_position:y", -6.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.parallel().tween_property(_core, "rotation:x", 1.25, 0.3)
	fall.tween_callback(_core.queue_free)


func clunk(driver, w) -> void:
	var sound = preload("res://src/presentation/world_fx/world_fx_anchor.gd").WorldSound.audio
	if is_instance_valid(sound):
		sound.play_at("warden_gate_refused", driver.crest(w), 5.0, 0.78 + 0.14 * driver.count.lamps(), "SFX", "warden_gate_clunk")
		if driver.count.live():
			sound.play_at("ride_sheet", driver.foot(w), 4.0, 1.0, "SFX", "sluice_gush_roar")


func _clearance(driver, w) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var ball: Vector3 = w.fleet.ctx.player.shown_position()
	var target := _core.global_position
	var gap := target.z - ball.z
	if gap >= 12.0 and gap <= 45.0 and absf(ball.x - target.x) < 4.0 and not camera.is_position_behind(target):
		var top := camera.unproject_position(ball + Vector3.UP).y
		var bottom := camera.unproject_position(ball - Vector3.UP).y
		var rim := camera.unproject_position(target - Vector3.UP * 4.6).y
		print("SIGHT %d %d %.2f %.3f %.2f %.2f" % [Engine.get_process_frames(), driver.count.lane, gap, (top - rim) / maxf(1.0, bottom - top), rim, top])
	var nearest := INF
	var loose := INF
	for part in _rigid:
		if not part.is_visible_in_tree():
			continue
		var bounds: AABB = part.get_aabb()
		var local: Vector3 = part.to_local(eye)
		var distance := eye.distance_to(part.to_global(local.clamp(bounds.position, bounds.end)))
		if _rack.is_ancestor_of(part):
			loose = minf(loose, distance)
		else:
			nearest = minf(nearest, distance)
	print("CLEARANCE %d %d %.2f %.2f %d" % [Engine.get_process_frames(), driver.count.phase, nearest, loose, int(driver.riding)])
