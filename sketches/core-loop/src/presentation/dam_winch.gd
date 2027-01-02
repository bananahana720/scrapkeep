extends Node3D

const PaintAhead := preload("res://src/core/paint_ahead.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const GateWater := preload("res://src/presentation/gate_water.gd")
const Ground := preload("res://src/presentation/dam_ground.gd")
const Glance := preload("res://src/presentation/dam_glance.gd")
const Lesson := preload("res://src/presentation/dam_barrel.gd")
const Shutter := preload("res://src/presentation/dam_shutter.gd")
const Torn := preload("res://src/presentation/dam_torn.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Fx := preload("res://src/presentation/fx_library.gd")
const ReliefValve := preload("res://src/combat/relief_valve.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")

const MODELS := "res://assets/models/world_one/"
const Eye := preload(MODELS + "dw_eye_drum.glb")
const EyeRelief := preload(MODELS + "dw_eye_drum_n.png")
const EyeSkin := preload(MODELS + "dw_eye_drum_wear.png")
const BakedEnamel := preload("res://assets/shaders/baked_enamel.gdshader")
const Rail := preload(MODELS + "dw_rail.glb")
const Carriage := preload(MODELS + "dw_carriage.glb")
const CableDrum := preload(MODELS + "dw_cable_drum.glb")
const Hook := preload(MODELS + "dw_hook_arm.glb")
const Gate := preload(MODELS + "dw_gate_leaf.glb")
const Jamb := preload(MODELS + "dw_gate_jamb.glb")
const SignalBox := preload(MODELS + "dw_count_box.glb")
const Timber := preload(MODELS + "dw_timber.glb")
const Broken := preload(MODELS + "dw_timber_broken.glb")

# The Warden is the one bright thing against the grey face. Everything else in its yard stays iron.
const COAT := "f2b52c"
const FACE := "ffe6a6"
# The open part is its eye: behind steel while a blow would only bounce off, wide and lit while one counts.
const EYE_WIDE := 1.75
# Its relief valve sits beside it, on the right hand of whoever looks up at it, on a pipe out of the shell.
const VALVE_BESIDE := 10.0
# Its pipe leans down this far, so it hangs clear of the bar with his name at the top of the screen.
const VALVE_LEANS := deg_to_rad(35.0)
# He hangs far behind the yard, so his valve is larger than a pipe's.
const VALVE_GROWN := 1.8
const VALVE_PIPE := 0.42
# From a blow that does not count the drum swings away from whoever struck it and back, wider than anything a robot
# does when it breaks.
const SHRUG := 1.5
const SWING := 8.0
const SWING_UP := 2.6
# How long a blow that does not count snaps the slats over the open dial. It is only drawn: the water goes on.
const SNAP_S := 0.16
# So much faster than by themselves, so that they are really shut within that time.
const SNAP_FAST := 2.5
# Dead iron over a whole fight.
const CLANK_DB := 10.0
# A ball that only just misses it sets it swinging this much of the way, and it rings, clearly weaker than from a blow.
const BRUSHED := 0.4
const RING_DB := 0.0
const NOSE_UP := 0.9
# Against a gate it flies in this time, and is home again before the lamps are out.
const TO_GATE := 0.38
const FROM_GATE := 1.4
const GATE_SHAKES := 1.2
const GREY := Color("9a9d9e")
# Two headlamps on its shoulders, dark until the fight begins.
const SHOULDER := Vector3(3.9, 4.6, 0.0)
const LAMP_WIDE := 1.25
const BEAM := 2.2
const LAMP_GLOW := 1.05
# The wreck comes down this far to the side of the ball, a little ahead of it, and lies there until the river takes it.
const FALL_SIDE := 15.0
const FALL_AHEAD := 9.0
# The gates stand nineteen metres behind its home. The drum lies clear of them.
const FALL_LAST := 6.0
# Nearer than this it would fill a third of the picture.
const WRECK_NEAR := 9.0
const FALL_SECONDS := 0.9
# From this far off a turn of its spools within this time is less than one point of the picture.
const FAR_M := 200.0
const FAR_POSE_S := 0.05
const LIES := preload("res://src/world/park/dam_ride.gd").STILL

var valve := ReliefValve.new()
# The warning that sounds for the steam to come.
var _whistle := {}
var _coat := _paint(COAT)
# The drum's own skin: the same paint, with relief and wear baked onto it.
var _skin_coat := _skin(COAT)
var _skin_face := _skin(FACE)
var _glass := _paint("fff1cf", BEAM)
var _heads := Node3D.new()
var _shells: Array[MeshInstance3D] = []
var _awake := 0.0
var _clock := 0.0
var _iron := _paint("283943")
var _warm := _paint("bc6c27", 0.14)
var _lamp := _paint("ffbd38", LAMP_GLOW)
var _lens := _paint("d7ff68", 0.86)
var _eyes: Array[MeshInstance3D] = []
var _wood: Node3D
var _broken: Node3D
var _frame := Node3D.new()
var _core := Node3D.new()
var _hoist := Node3D.new()
var _rack := Node3D.new()
var _bar := Node3D.new()
var _ground := Ground.new()
var _glance := Glance.new()
var _lesson := Lesson.new()
var _shutter := Shutter.new()
var _torn := Torn.new()
# His headlamps by side, each a shell and its glass.
var _lamps: Array[Array] = []
var _swings := Vector3.BACK
var _shove := 1.0
var _snap := 0.0
var _drums: Array[Node3D] = []
var _cables: Array[MeshInstance3D] = []
var _slats: Array[Node3D] = []
var _split := 0.0
var _shrugged := SHRUG
# The gate the drum flies against and the one that shook last, by lane.
var _aim := Dam.NO_GATE
var _shaken := Dam.NO_GATE
var _shaking := GATE_SHAKES
var _trickle := 0.0
var _split_angle := 0.0
var _runaway := false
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
var _poured := 0
var _spray := 0.0
var _live := false
var _rigid: Array[MeshInstance3D] = []
var _terrain
var _waited := 0.0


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


static func _skin(hex: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BakedEnamel
	mat.set_shader_parameter("coat", Color(hex))
	mat.set_shader_parameter("relief", EyeRelief)
	mat.set_shader_parameter("skin", EyeSkin)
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
	_terrain = w.terrain
	top_level = true
	global_position = Vector3(w.home.x, 0, w.home.z)
	for node in [_core, _frame, _rack, _ground, _lesson]:
		add_child(node)
	# Draw lit glass after transparent steam, still depth-tested against iron.
	for glass in [_lamp, _lens]:
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.render_priority = 10
	_ground.build(w, _lamp, _warm)
	add_child(_glance)
	_glance.build(w, _core, _play)
	_lesson.wear(_coat)
	_lesson.struck.connect(func(at: Vector3):
		_play("bay_bell_ring", at, 0.62)
		_play("destructible_timber", at, 0.8))
	add_child(_heads)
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
		PaintAhead.on(_stripes[-1], _lamp)
		for side in [-1, 1]:
			_mount(_frame, Jamb, Vector3(x + side * 9.5, 0, 19))
	_mount(_hoist, Carriage, Vector3(0, 23, 0))
	var wire := BoxMesh.new()
	wire.size = Vector3(0.26, 0.26, 1.0)
	for side in [-1.0, 1.0]:
		var spool := _mount(_hoist, CableDrum, Vector3(side * 5.0, 24, -2.8))
		# The spools have the Warden's shape. Bare iron keeps anybody from aiming at them.
		for piece: MeshInstance3D in spool.find_children("*", "MeshInstance3D", true, false):
			piece.material_override = _iron
		_drums.append(spool)
		_cables.append(_part(self, wire, Vector3.ZERO, _iron))
		var pin := Node3D.new()
		_hoist.add_child(pin)
		pin.position = Vector3(side * 5.0, 22, 0)
		_claws.append(pin)
		_mount(pin, Hook).scale.x = side
	var clock := _mount(_core, Eye)
	for piece: MeshInstance3D in clock.find_children("*", "MeshInstance3D", true, false):
		if piece.name.begins_with("Drum"):
			piece.material_override = _skin_coat
		elif piece.name.begins_with("Dial"):
			piece.material_override = _skin_face
		elif piece.name.begins_with("Hand"):
			piece.material_override = _iron
	_eyes.append(clock.find_child("Lens_Front", true, false))
	(clock.find_child("Lens_Back", true, false) as Node3D).visible = false
	_core.add_child(_shutter)
	_headlamps()
	add_child(_torn)
	var shell: Array[Node3D] = []
	for kind: String in ["Drum*", "Dial*", "Hand*"]:
		shell.append_array(clock.find_children(kind, "MeshInstance3D", true, false))
	_torn.build(_core, shell, _skin_coat, _skin_face, _play)
	_hang_valve()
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
	pose(w, w.mount_driver, get_physics_process_delta_time())


# The Warden itself, without its gates, cables and water.
func figure() -> Array:
	return [_core, _heads]


func _hang_valve() -> void:
	add_child(valve)
	var pipe := CylinderMesh.new()
	pipe.top_radius = VALVE_PIPE
	pipe.bottom_radius = VALVE_PIPE
	var reach := VALVE_BESIDE / VALVE_GROWN
	pipe.height = reach - ReliefValve.SIZE
	var _stub := _part(valve, pipe, Vector3(0.0, (reach + ReliefValve.SIZE) * 0.5, -ReliefValve.SIZE * 0.55), _iron)
	valve.visible = false


# Beside the drum as the ball sees it, its foot in the shell and its wheel towards the ball.
func _pose_valve(w: Object, driver: Object, dt: float) -> void:
	var clock: Count = driver.get("count")
	var turns: bool = driver.call("valve_turns")
	# Nothing new grows out of him while the blow still carries him, but a valve that can be shot is always seen.
	valve.visible = clock.phase > 1 and (turns or not _torn.swings())
	valve.turn(dt, turns)
	var crew: Object = w.get("fleet")
	if crew == null:
		return
	var context: Object = crew.get("ctx")
	var player: Object = context.get("player")
	var ball: Vector3 = player.call("shown_position")
	var way := (ball - _core.global_position).slide(Vector3.UP)
	var out := way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	var aside := Vector3.UP.cross(out).rotated(out, -VALVE_LEANS)
	var turn := Basis(out.cross(aside), -aside, out).orthonormalized().scaled(Vector3.ONE * VALVE_GROWN)
	valve.global_transform = Transform3D(turn, _core.global_position + aside * VALVE_BESIDE)


# A shot has let the steam out: a white breath at the wheel, and the mark on the ground goes.
func shut_valve() -> void:
	valve.shut()
	_ground.call_off()
	if not _whistle.is_empty() and is_instance_valid(Anchor.WorldSound.audio):
		var audio: Object = Anchor.WorldSound.audio
		audio.call("end_attack_warning", _whistle, true)
	_whistle = {}
	var _breath := Fx.burst(self, "slam_dust", valve.at(), 24, Color.WHITE, Vector3.UP, true)


func _headlamps() -> void:
	var shell := CylinderMesh.new()
	shell.top_radius = LAMP_WIDE * 0.75
	shell.bottom_radius = LAMP_WIDE * 1.15
	shell.height = 1.9
	var glass := SphereMesh.new()
	glass.radius = LAMP_WIDE
	glass.height = LAMP_WIDE
	for side in [-1.0, 1.0]:
		var at := Vector3(SHOULDER.x * side, SHOULDER.y, 0.0)
		var casing := _part(_heads, shell, at, _coat)
		casing.rotation.x = PI * 0.5
		var pane := _part(_heads, glass, at + Vector3.FORWARD * 0.95, _iron)
		pane.rotation.x = PI * 0.5
		_lamps.append([casing, pane])
		_shells.append(pane)
		PaintAhead.on(pane, _glass)


# The lamps go on with the fight and swing onto the ball.
func _look_for(w, dt: float) -> void:
	var fighting: bool = w.fleet != null and w.fleet.ctx.flow.engaged()
	if fighting and _awake == 0.0:
		_play("quick_sync_horn", _core.global_position, 0.6)
	_awake = move_toward(_awake, 1.0 if fighting else 0.0, dt * 4.0)
	_heads.global_position = _core.global_position
	var ball: Vector3 = w.fleet.ctx.player.shown_position() if w.fleet != null else _core.global_position + Vector3.FORWARD * 60.0
	var sight := ball - _heads.global_position
	if sight.length() > 6.0 and absf(sight.normalized().y) < 0.98:
		_heads.global_basis = _heads.global_basis.orthonormalized().slerp(Basis.looking_at(sight), 1.0 - exp(-6.0 * dt))
	_glass.emission_energy_multiplier = FlashGuard.emit(BEAM) * _awake
	_lamp.emission_energy_multiplier = FlashGuard.emit(LAMP_GLOW)
	for i in 2:
		_shells[i].material_override = _glass if _awake > 0.0 else _iron


func _flume(width: float) -> MeshInstance3D:
	return _part(self, GateWater.sheet(Count.RISE - 1.0, width), Vector3.ZERO, GateWater.sheet_material())


# Only the length of the visible cable follows the sight line. The
# physical target is independent of aim and the two coincide before a hit.
# Intersect the vertical cable with a plane through the desired screen row.
static func framed_eye(camera: Camera3D, ball: Vector3, drum: Vector3) -> Vector3:
	var gap := drum.z - ball.z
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


# Poses it for this step. While nobody fights it and the ball is far off, only every few steps and then for all of them.
func follow(w, driver, resting: bool, dt: float) -> void:
	_waited += dt
	if resting and _waited + dt <= FAR_POSE_S + 0.0001 and w.fleet != null \
			and w.fleet.ctx.player.shown_position().distance_to(w.family_point_at()) > FAR_M:
		return
	pose(w, driver, _waited)
	_waited = 0.0


func pose(w, driver, dt: float) -> void:
	var c: Count = driver.count
	var open: bool = driver.sheet_live()
	var base: Vector3 = to_local(driver.foot(w))
	var point: Vector3 = to_local(w.family_point_at())
	_core.position = point
	var camera := get_viewport().get_camera_3d()
	if camera != null and w.fleet != null:
		var ball: Vector3 = w.fleet.ctx.player.shown_position()
		_core.global_position = framed_eye(camera, ball, _core.global_position)
		_core.global_position = _lesson.meets(_core.global_position, driver.crest(w), ball)
	_shrugged = minf(SHRUG, _shrugged + dt)
	# A rider meets the drum where it really is. One it swings from as they pass has missed it.
	var sway := 0.0 if driver.riding and _shove == 1.0 else _shove * _swing(_shrugged / SHRUG)
	if _aim == Dam.NO_GATE:
		_core.position += (_swings * SWING + Vector3.UP * SWING_UP) * sway
	elif not driver.riding:
		sway = _flight(_shrugged)
		_core.position = _core.position.lerp(Vector3(_aim * Count.PITCH, 9.0, 15.5), sway)
	_torn.pose(dt)
	_core.global_position = _torn.carried(_core.global_position)
	_shake(c, dt)
	_look_for(w, dt)
	_pose_valve(w, driver, dt)
	_hoist.position = Vector3(point.x, 0, 11)
	_bar.position = Vector3(c.travel(), 27, -13)
	_ground.pose(w, driver, base, dt)
	_glance.pose(dt)
	_lesson.pose(w, driver, dt)
	var spin := 15.0 if c.jammed else (6.0 if open else 0.7)
	for drum in _drums:
		if not MotionPrefs.reduced_motion:
			drum.rotate_object_local(Vector3.BACK, spin * dt)
	if c.jammed and not _runaway:
		_play("boiler_burst", point + global_position, 0.87)
	if c.jammed:
		_ratchet -= dt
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
	var counting := c.time > 0.0 and not open
	var beat := 4 - c.lamps() if counting else 0
	# Turn before the carriage finishes travelling, then face the approach.
	var lead := clampf((base.x - point.x) / Count.PITCH, -1.0, 1.0)
	_core.rotation.y = -0.72 * lead * _torn.settled()
	_core.rotation.x = (-0.25 * smoothstep(0.0, 2.8, c.time) if counting else 0.0) - 0.45 * _lesson.swing() - NOSE_UP * sway - _torn.tipped()
	_core.rotation.z = _torn.lean()
	if beat > 0 and beat != _beat:
		var source := global_position + Vector3(base.x, 11, 20)
		# Keep the bearing of the door, even past the mixer's 140 m cutoff.
		if camera != null:
			source = camera.global_position + (source - camera.global_position).limit_length(18.0)
		_play("quick_sync_horn" if beat == 1 else "sluice_gush_roar", source, 0.68 + 0.12 * beat)
	_beat = beat
	_clock += dt
	var breath := 0.0 if MotionPrefs.reduced_motion else 0.07 * sin(_clock * 9.0)
	# Never before a ball that is on its way in.
	_snap = 0.0 if driver.riding else maxf(0.0, _snap - dt)
	_shutter.pose(open and not _lesson.blinks() and _snap == 0.0, dt * (SNAP_FAST if _snap > 0.0 else 1.0))
	for eye in _eyes:
		eye.material_override = _lens
		eye.scale = Vector3.ONE * EYE_WIDE * (1.0 + breath) * (1.0 - _shutter.shut())
		eye.visible = _shutter.shut() < 1.0
	for i in 3:
		var active: bool = c.jammed or i == c.lane + 1
		_stripes[i].material_override = _lamp if active and counting else null
		for k in 3:
			_ticks[3 * i + k].visible = active and k < beat
		_gates[i].position.y = -22.0 * GateWater.gate_open(c.time) if active and (open or counting) else 0.0
		_bulbs[i].material_override = (_lamp if counting else _warm) if i < c.lamps() else _iron
	for i in 2:
		var cable := _cables[i]
		var spool := _drums[i].global_position
		# Anchor on the rear rim so the near cable clears oblique approaches.
		var swivel := _core.global_position + Vector3((i * 2 - 1) * 2.7, 3.1, 2.7).rotated(Vector3.BACK, _core.rotation.z)
		var wire := swivel - spool
		cable.global_transform = Transform3D(Basis.looking_at(wire).scaled_local(Vector3(1, 1, wire.length())), spool + wire * 0.5)
		_claws[i].visible = c.phase < 3
		_claws[i].rotation.z = (i * 2 - 1) * (0.27 + 1.0 * smoothstep(2.5, 3.1, c.time))
		_chutes[i].visible = GateWater.pour(_chutes[i].material_override, c, _ground.pour) and i == _poured
		if not GateWater.runs(c):
			continue
		_poured = int(c.jammed)
		_chutes[i].position = base + Vector3.UP * 0.3
		if i == 0 and c.phase == 1:
			_chutes[i].position.x = point.x
			_chutes[i].scale.x = 12.0 / Count.SPAN
		else:
			_chutes[i].scale.x = 1.0
		_chutes[i].scale.y = (driver.crest(w).y - base.y - 1.2) / (Count.RISE - 1.0)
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
		_wood.rotation.x = (c.time - Count.COUNT) * 3.2
	# An oblique ride can put the chase lens beside the end of the beam.
	# The bow wave holds the rack uphill and the splinters fly on from it.
	if driver.riding and _rack.visible and camera != null:
		_rack.global_position.z = maxf(_rack.global_position.z, camera.global_position.z + 12.0)
	if _trace and w.fleet != null and w.fleet.ctx.flow.engaged():
		_clearance(driver, w)
	if open and not _live:
		for side in [-1, 1]:
			var edge := 40.0 if c.jammed else Count.SPAN
			_splash(driver.foot(w) + Vector3(side * edge, 0.5, 2.0), side)
	_live = open
	if c.phase > 1 and w.fleet != null:
		var p = w.fleet.ctx.player
		var ball: Vector3 = p.shown_position()
		var velocity: Vector3 = p.planar_velocity()
		if velocity.length() > 8.0 and ball.y < 1.25 and absf(ball.x) < 42.0 and ball.z > 512.0:
			_spray += velocity.length() * dt
			if _spray > 4.0:
				_spray = 0.0
				var trail := ball - velocity.normalized() * 2.1 + Vector3.DOWN * 0.7
				for side in [-1, 1]:
					_splash(trail + velocity.normalized().cross(Vector3.UP) * side * 1.4, side)


func _play(sound_id: String, at: Vector3, pitch := 1.0, db := 3.0) -> void:
	var sound = Anchor.WorldSound.audio
	if is_instance_valid(sound):
		sound.play_at("ride_sheet", at, db, pitch, "SFX", sound_id)


func _splash(at: Vector3, side: int) -> void:
	Fx.burst(self, "spark_core", at, 4, Color("9ce9ea"), Vector3(side, 0.5, 0), true)


func break_timber(at: Vector3) -> void:
	_split = 0.38
	_split_angle = _wood.rotation.x
	_play("destructible_timber", at)
	Fx.burst(self, "brass_spark", at, 12, Color("ffc078"), Vector3.UP, true)


# Away at once, back past its place, and to rest.
static func _swing(u: float) -> float:
	return exp(-2.4 * u) * sin(TAU * u) * 1.7 if u < 1.0 else 0.0


# How far it is on its way to the gate and back.
static func _flight(seconds: float) -> float:
	return pow(seconds / TO_GATE, 2.0) if seconds < TO_GATE else 1.0 - smoothstep(TO_GATE + 0.06, FROM_GATE, seconds)


# It bumps the gate, the gate shakes, and water trickles out below until it opens.
func _shake(c: Count, dt: float) -> void:
	if _aim != Dam.NO_GATE and _shrugged >= TO_GATE and _shaken == Dam.NO_GATE:
		_shaken = _aim
		_shaking = 0.0
		var at := _gates[_aim + 1].global_position + Vector3(0.0, 9.0, -2.0)
		_play("clank", at, 0.45)
		Fx.burst(self, "slam_dust", at, 24, GREY, Vector3.FORWARD, true)
	if _shaken == Dam.NO_GATE:
		return
	_shaking += dt
	var gate := _gates[_shaken + 1]
	var rattle := 0.0 if MotionPrefs.reduced_motion else exp(-3.0 * _shaking) * sin(TAU * 9.0 * _shaking)
	gate.position.x = _shaken * Count.PITCH + 0.5 * rattle
	gate.rotation.z = 0.03 * rattle
	_trickle -= dt
	if not c.live() and _trickle <= 0.0:
		_trickle = 0.12
		_splash(gate.global_position + Vector3(6.0 * sin(_shaking * 31.0), 0.6, -1.5), int(signf(sin(_shaking * 31.0))))
	if c.live() or _shaking > 3.0:
		gate.position.x = _shaken * Count.PITCH
		gate.rotation.z = 0.0
		_shaken = Dam.NO_GATE
		_aim = Dam.NO_GATE


# What does not count: dull iron and dust from a blow, a jerk away from a miss, no light and no sparks.
# With a gate it flies back against that one.
func recoil(ball: Vector3, struck: bool, gate: int) -> void:
	_shrugged = 0.0
	_shove = 1.0
	_aim = gate
	_shaken = Dam.NO_GATE
	var at := _core.global_position
	if not struck:
		_play("ride_cable_clink", at, 0.6)
		return
	_play("clank", at, 0.42, CLANK_DB)
	_play("land_thud", at, 0.7, CLANK_DB)
	var out := at.direction_to(ball)
	_swings = _away(out)
	_snap = SNAP_S
	Fx.burst(self, "slam_dust", at + out * 4.6, 24, GREY, out, true)


# Whether it still swings from a blow that did not count, or from a miss.
func shrugs() -> bool:
	return _shrugged < SHRUG


static func _away(out: Vector3) -> Vector3:
	var flat := Vector3(out.x, 0.0, out.z)
	return Vector3.BACK if flat.length() < 0.1 else -flat.normalized()


# The ball has only just missed it. On its way to a gate it flies on, because that shows where to go next.
func brush(ball: Vector3) -> void:
	var at := _core.global_position
	_play("clank", at, 0.75, RING_DB)
	if _aim != Dam.NO_GATE and _shrugged < FROM_GATE:
		return
	_shrugged = 0.0
	_shove = BRUSHED
	_aim = Dam.NO_GATE
	_swings = _away(at.direction_to(ball))


# A hook on its way to the drum: the rope shows how far it gets.
func throw_hook(at: Vector3, seconds: float) -> void:
	_glance.hook(at, seconds)


# The vent under `at` blows in `seconds`.
func whistle(at: Vector3, seconds: float, pitch := 1.0) -> void:
	if is_instance_valid(Anchor.WorldSound.audio):
		_whistle = Anchor.WorldSound.audio.attack_warning("sluice_valve_warning", at, seconds, null, pitch, -3.0, false, "warden")


func burst(at: Vector3) -> void:
	_play("sluice_valve_open", at)
	for side in [-1, 1]:
		_splash(at + Vector3.RIGHT * 4.0 * side, side)


# A blow that counts and leaves him hanging: the `n`th piece goes, and the headlamp on that shoulder with it.
# `line` is the share of a fine line the blow comes from.
func tear(n: int, velocity: Vector3, line := 0.0) -> void:
	_torn.tear(n, velocity, line)
	_shutter.scale = Vector3(Torn.SLATS_LEFT, Torn.SLATS_LEFT, 1.0)
	var shoulder := 1 if _torn.SIDE[n] < 90.0 else 0
	for part: Node3D in _lamps[shoulder]:
		part.visible = false


# The last blow tears the drum off the face. It comes down beside the ball wherever the ball rolls meanwhile,
# and its lamps go out one after the other. What is left of the machine goes when the river breaks through,
# or with the park if the player leaves before.
func release(root: Node3D, player, events) -> void:
	events.stage_entered.connect(queue_free.unbind(2))
	events.stage_content_cleared.connect(queue_free.unbind(1))
	events.run_ended.connect(queue_free.unbind(1))
	events.flow_changed.connect(_on_flow_changed)
	reparent(root, true)
	for gone: Node3D in _cables + [_rack, _lesson, valve]:
		gone.visible = false
	create_tween().tween_method(_run_off, 0.0, GateWater.YARD_DRIES_S, GateWater.YARD_DRIES_S)
	# Whoever rolls up to the wreck looks through it.
	for piece: MeshInstance3D in _core.find_children("*", "MeshInstance3D", true, false):
		piece.visibility_range_begin = WRECK_NEAR
		piece.visibility_range_begin_margin = 1.0
		piece.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_play("boiler_burst", _core.global_position, 0.6)
	Fx.burst(self, "brass_spark", _core.global_position, 24, Color("ffc078"), Vector3.UP, true)
	_heads.reparent(_core, true)
	var from := _core.position
	var askew := _core.rotation.z
	var ball := [to_local(player.shown_position())]
	var side := signf(from.x - ball[0].x) if absf(ball[0].x) < FALL_SIDE else -signf(ball[0].x)
	if side == 0.0:
		side = 1.0
	var fall := create_tween()
	fall.tween_method(func(u: float):
		if is_instance_valid(player):
			ball[0] = to_local(player.shown_position())
		var target: Vector3 = ball[0]
		var rest := Vector3(target.x + side * FALL_SIDE, 0.0, minf(target.z + FALL_AHEAD, FALL_LAST))
		rest.y = _floor_under(to_global(rest)) + 3.2
		_core.position = Vector3(lerpf(from.x, rest.x, sqrt(u)), lerpf(from.y, rest.y, u * u) + 5.0 * u * (1.0 - u), lerpf(from.z, rest.z, u))
		_core.rotation = Vector3(-0.9 * u, _core.rotation.y, lerpf(askew, -side * 1.9, u)), 0.0, 1.0, FALL_SECONDS)
	fall.tween_callback(func():
		_play("destructible_timber", _core.global_position, 0.6)
		_play("warden_gate_refused", _core.global_position, 0.55)
		Fx.burst(self, "brass_spark", _core.global_position + Vector3.DOWN * 2.0, 18, Color("ffc078"), Vector3.UP, true))
	var dark := create_tween()
	dark.tween_interval(FALL_SECONDS + 0.25)
	for i in 2:
		if not _shells[i].visible:
			continue
		dark.tween_callback(_put_out.bind([_shells[i]]))
		dark.tween_interval(0.35)
	dark.tween_callback(_put_out.bind(_eyes))
	var swept := create_tween()
	swept.tween_interval(LIES)
	swept.tween_property(self, "position:y", position.y - 40.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	swept.tween_callback(queue_free)


# The last wave is only a picture now: it sinks under the ball and holds nothing.
func _run_off(since: float) -> void:
	var wave := _chutes[_poured]
	GateWater.sink(wave.material_override, since / GateWater.SINKS_S)
	wave.visible = wave.visible and since < GateWater.SINKS_S
	_ground.run_off(since / GateWater.YARD_DRIES_S)


# How high the drawn wave stands over its bed.
func wave_high() -> float:
	var wave := _chutes[_poured]
	return maxf(0.0, wave.material_override.get_shader_parameter("upright")) * wave.scale.y * (Count.RISE - 1.0) if wave.visible else 0.0


func wreck_at() -> Vector3:
	return _core.global_position


func _on_flow_changed(state: String) -> void:
	if state == "title":
		queue_free()


func _put_out(panes: Array) -> void:
	for pane: MeshInstance3D in panes:
		pane.material_override = _iron
	_play("ride_cable_clink", _core.global_position, 0.7)


func _floor_under(at: Vector3) -> float:
	return to_local(Vector3(at.x, _terrain.height(at.x, at.z), at.z)).y


# A gate that opens is heard across the whole yard, because the ball often looks the other way. This gives back what
# the way to the lens takes, all but a little, and nothing beyond the yard.
const ROAR_NEAR_M := 12.0
const ROAR_FAR_M := 70.0
const ROAR_GONE_M := 100.0
const ROAR_LOSS_DB := 2.0


static func roar_carry_db(far: float) -> float:
	if far <= ROAR_NEAR_M or far >= ROAR_GONE_M:
		return 0.0
	var lost := _faded_db(ROAR_NEAR_M) - _faded_db(far)
	return maxf(0.0, lost - ROAR_LOSS_DB * inverse_lerp(ROAR_NEAR_M, ROAR_FAR_M, far)) * (1.0 - smoothstep(ROAR_FAR_M, ROAR_GONE_M, far))


static func _faded_db(far: float) -> float:
	return linear_to_db(Audio.SPATIAL_UNIT_M / far * (1.0 - far / Audio.SPATIAL_MAX_M))


func clunk(driver, w) -> void:
	var sound = preload("res://src/presentation/world_fx/world_fx_anchor.gd").WorldSound.audio
	if is_instance_valid(sound):
		sound.play_at("warden_gate_refused", driver.crest(w), 5.0, 0.78 + 0.14 * driver.count.lamps(), "SFX", "warden_gate_clunk")
		if driver.count.live():
			var foot: Vector3 = driver.foot(w)
			var camera := get_viewport().get_camera_3d()
			var carry := roar_carry_db(camera.global_position.distance_to(foot)) if camera != null else 0.0
			sound.play_at("ride_sheet", foot, 4.0 + carry, 1.0, "SFX", "sluice_gush_roar")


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
