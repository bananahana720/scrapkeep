extends Node3D

const BossModel := preload("res://src/boss/boss_model.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const GateWater := preload("res://src/presentation/gate_water.gd")
const Ground := preload("res://src/presentation/dam_ground.gd")
const Glance := preload("res://src/presentation/dam_glance.gd")
const Shutter := preload("res://src/presentation/dam_shutter.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Fx := preload("res://src/presentation/fx_library.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")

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

# The Warden is the one bright thing against the grey face. Everything else in its yard stays iron.
const COAT := "f2b52c"
const FACE := "ffe6a6"
# The open part is its eye: behind steel while a blow would only bounce off, wide and lit while one counts.
const EYE_WIDE := 2.7
const EYE_OUT := 2.2
# From a blow that does not count the drum swings away from whoever struck it and back, wider than anything a robot
# does when it breaks.
const SHRUG := 1.5
const SWING := 8.0
const SWING_UP := 2.6
# How long a blow that does not count snaps the slats over the open dial. It is only drawn: the water goes on.
const SNAP_S := 0.16
# So much faster than by themselves, so that they are really shut within that time.
const SNAP_FAST := 2.5
# A blow that counts knocks it up the yard before the ball, turning over, its eye shut and its lamps out. So whoever
# struck it sees what they did. It is only drawn: the machine itself is out of reach meanwhile.
const KNOCK_S := 1.7
const KNOCK_FAR := 19.0
const KNOCK_HIGH := 8.5
# Dead iron over a whole fight.
const CLANK_DB := 10.0
# A ball that only just misses it sets it swinging this much of the way, and it rings, clearly weaker than from a blow.
const BRUSHED := 0.4
const HOSE_FLIES := 0.28
const HOSE_STAYS := 0.2
const HOSE_THICK := 3.2
# Beside a ball that went by it swings to the ball, a little less than from a blow.
const POINTS := 0.8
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
# While a gate counts, that gate is the light to look at: the headlamps keep this share. Players find
# their way back by the drum, so it stays a light one sees from the far end of the yard.
const DIMMED := 0.33
# A column of lamps on both posts of each gate, at these heights: from the run-up the ball hides the gate and its lower
# half, and what stands above and beside it has to say which one. The posts of two gates stand three metres apart.
const POST_LAMP_WIDE := 1.15
const POST_X := 9.5
const POST_LAMPS_Y: Array[float] = [4.0, 9.0, 14.0, 19.0]
# So much brighter than the headlamps they burn.
const POST_BRIGHTER := 1.5
const EYE_GLOW := 1.5
# So far an open gate goes up. It stays between its posts, and the drum has room to stand under it.
const GATE_UP := 14.0
# Iron bolts slide out of the posts under it and hold it there.
const BOLT_X := 7.3
const BOLT_BACK := 2.4
const LEAF_TOP := Vector3(5.0, 21.5, -0.4)
# A lamp lies open towards -Z. Its shape from the axis outward and along it, for a glass one metre wide to each side:
# the housing from its back to the rim, the tube from the front of the rim in to the glass, and the glass itself, a shallow dome.
const HOUSING: Array[Vector2] = [Vector2(0.0, 0.75), Vector2(0.55, 0.7), Vector2(0.86, 0.4), Vector2(1.12, -0.35), Vector2(1.12, -1.0),
	Vector2(1.24, -1.0), Vector2(1.24, -1.16)]
const TUBE: Array[Vector2] = [Vector2(1.24, -1.16), Vector2(1.07, -1.16), Vector2(1.0, -0.4)]
const GLASS: Array[Vector2] = [Vector2(1.0, -0.4), Vector2(0.78, -0.52), Vector2(0.45, -0.61), Vector2(0.0, -0.64)]
# So much further out does the upper edge of the rim stand, like the peak of a cap.
const PEAK := 0.32
const LAMP_SIDES := 36
# Glass over a reflector: what lies behind it shifts with the view, a bulb is bright in the middle and the edge is dark.
# Without light it is dark glass that shows the sky. Broken, it is a jagged hole with some panes left round it.
const LAMP_SHADER := """
shader_type spatial;
render_mode depth_draw_always;
uniform vec3 glow : source_color;
uniform float energy = 0.0;
uniform bool tube = false;
uniform bool broken = false;
varying vec3 at;
varying vec3 into;
void vertex() {
	at = VERTEX;
	into = VERTEX - (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	ALPHA = 1.0;
	if (tube) {
		float near = smoothstep(-1.65, -0.4, at.z);
		ALBEDO = vec3(0.03, 0.04, 0.045);
		ROUGHNESS = 0.7;
		EMISSION = glow * energy * 0.42 * near * near;
	} else {
		vec2 d = at.xy;
		float out_to = length(d);
		vec3 sight = normalize(into);
		vec2 slant = sight.xy / max(sight.z, 0.35);
		float q = length(d + slant * 0.5);
		float cycles = q * 7.0;
		float ribs = mix(0.5 + 0.5 * cos(cycles * TAU), 0.5, smoothstep(0.2, 0.6, fwidth(cycles)));
		float bowl = (1.0 - smoothstep(0.2, 1.1, q)) * mix(0.72, 1.0, ribs);
		float bulb = 1.0 - smoothstep(0.14, 0.34, length(d + slant * 0.3));
		float edge = 1.0 - 0.8 * smoothstep(0.7, 1.0, out_to);
		vec3 bent = normalize(vec3(d * 0.8, -1.0));
		ALBEDO = vec3(0.02, 0.03, 0.036) + vec3(0.07, 0.08, 0.08) * bowl * edge;
		ROUGHNESS = 0.12;
		SPECULAR = 0.7;
		vec2 sky = (d - vec2(0.3, 0.52)) * mat2(vec2(0.87, -0.5), vec2(0.5, 0.87));
		ALBEDO += vec3(0.5, 0.56, 0.6) * (1.0 - smoothstep(0.6, 1.0, length(sky / vec2(0.34, 0.13))));
		EMISSION = glow * energy * edge * (0.05 + 0.38 * bowl + 0.5 * bulb);
		if (broken) {
			vec2 from = d - vec2(-0.12, 0.1);
			float turn = (atan(from.y, from.x) / TAU + 0.5) * 9.0;
			float pane = floor(turn);
			float tooth = abs(fract(turn) - 0.5) * 2.0;
			float hole = 0.34 + 0.5 * fract(sin(pane * 12.9 + 4.0) * 43.7) * (1.0 - tooth) + 0.14 * tooth;
			float rest = step(hole, length(from));
			float crack = 1.0 - smoothstep(0.0, 0.05, min(fract(turn), 1.0 - fract(turn)) * length(from));
			bent = normalize(bent + vec3(fract(pane * 0.37) - 0.5, fract(pane * 0.71) - 0.5, 0.0) * 0.5);
			ALBEDO = mix(vec3(0.006), vec3(0.05, 0.065, 0.07) + 0.3 * crack, rest);
			ROUGHNESS = mix(1.0, 0.15, rest);
			SPECULAR = 0.7 * rest;
			EMISSION = vec3(0.0);
		}
		NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * bent, 0.0)).xyz);
	}
}
"""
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

var _lamp_shader := Shader.new()
var _coat := _paint(COAT)
var _face := _paint(FACE)
var _glass := _lamp_paint("ffbd68")
var _glass_tube := _lamp_paint("ffbd68", "tube")
var _heads := Node3D.new()
var _shells: Array[MeshInstance3D] = []
var _awake := 0.0
var _clock := 0.0
var _iron := _paint("283943")
var _warm := _paint("bc6c27", 0.14)
var _lamp := _paint("ffbd38", LAMP_GLOW)
# Lime is the part to strike: it shows only while a blow counts.
var _lens := _lamp_paint("b9ef3c")
var _lens_tube := _lamp_paint("b9ef3c", "tube")
var _shattered := _lamp_paint("000000", "broken")
var _eyes: Array[MeshInstance3D] = []
var _eye := Node3D.new()
var _wood: Node3D
var _broken: Node3D
var _frame := Node3D.new()
var _core := Node3D.new()
var _hoist := Node3D.new()
var _rack := Node3D.new()
var _drift := Node3D.new()
var _bar := Node3D.new()
var _ground := Ground.new()
var _glance := Glance.new()
var _shutter := Shutter.new()
var _swings := Vector3.BACK
var _shove := 1.0
var _snap := 0.0
var _blinked := false
var _hose: MeshInstance3D
var _hose_to := Vector3.ZERO
var _hose_age := 0.0
var _hose_left := 0.0
var _quick := false
var _knocked := KNOCK_S
var _knock_way := Vector3.BACK
# From the ball to the drum at the blow.
var _knock_from := Vector3.ZERO
var _ball_at := Vector3.ZERO
var _drums: Array[Node3D] = []
var _cables: Array[MeshInstance3D] = []
var _slats: Array[Node3D] = []
# From the spools to the leaves, two for each: what lets the drum down pulls the gate up.
var _gate_wires: Array[MeshInstance3D] = []
var _bolts: Array[MeshInstance3D] = []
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
var _post_lamps: Array[ArrayMesh] = []
var _post_glass := _lamp_paint("ffbd38")
var _post_tube := _lamp_paint("ffbd38", "tube")
var _post_dark := _lamp_paint("ffbd38")
var _post_dark_tube := _lamp_paint("ffbd38", "tube")
var _leaks: Array[MeshInstance3D] = []
var _sprays: Array[MeshInstance3D] = []
var _dimmed := 0.0
# The lamps of the slope behind the middle gate. They call for a ride that leads nowhere while the Warden lives.
const RAMP_LAMPS := "sluice_mouth_lamps"
var _ramp_lit := 1.0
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


func _lamp_paint(hex: String, kind := "") -> ShaderMaterial:
	if _lamp_shader.code == "":
		_lamp_shader.code = LAMP_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _lamp_shader
	mat.render_priority = 10
	mat.set_shader_parameter("glow", Color(hex))
	if kind != "":
		mat.set_shader_parameter(kind, true)
	return mat


# A shape turned round Z. Outward is to the left of its line, with the axis below and -Z ahead.
static func _turned(line: Array[Vector2], onto: ArrayMesh = null) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size() - 1:
		var from := line[i]
		var to := line[i + 1]
		var out := Vector2(from.y - to.y, to.x - from.x).normalized()
		for k in LAMP_SIDES:
			for corner: Array in [[from, k], [from, k + 1], [to, k], [from, k + 1], [to, k + 1], [to, k]]:
				var round_it := Vector2.from_angle(TAU * corner[1] / LAMP_SIDES)
				var point: Vector2 = corner[0]
				st.set_normal(Vector3(round_it.x * out.x, round_it.y * out.x, out.y))
				st.add_vertex(Vector3(round_it.x * point.x, round_it.y * point.x, point.y - PEAK * maxf(0.0, round_it.y) * smoothstep(-0.4, -1.0, point.y)))
	return st.commit(onto)


# The lamps on the two posts of the gate at `x`, drawn together. Gives back the mesh, which holds their glass.
func _light_posts(x: float) -> ArrayMesh:
	var lamp := _turned(TUBE, _turned(GLASS, _turned(HOUSING)))
	lamp.surface_set_material(0, _iron)
	var row := MultiMesh.new()
	row.transform_format = MultiMesh.TRANSFORM_3D
	row.mesh = lamp
	row.instance_count = 2 * POST_LAMPS_Y.size()
	for i in row.instance_count:
		var at := Vector3(POST_X * (i % 2 * 2 - 1), POST_LAMPS_Y[i / 2], -0.5 - HOUSING[0].y * POST_LAMP_WIDE)
		row.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * POST_LAMP_WIDE), at))
	var view := MultiMeshInstance3D.new()
	view.multimesh = row
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_frame.add_child(view)
	view.position = Vector3(x, 0, Dam.GATE_BEHIND)
	view.name = "PostLamps_%d" % (_post_lamps.size() + 1)
	return lamp


# One lamp: a housing, a tube that its glass lights from within, and the glass, which it gives back.
func _lamp_in(parent: Node3D, wide: float, shell: Material, glass: Material, tube: Material) -> MeshInstance3D:
	var body := _part(parent, _turned(HOUSING), Vector3.ZERO, shell)
	body.scale = Vector3.ONE * wide
	var pane := _part(body, _turned(GLASS), Vector3.ZERO, glass)
	_part(pane, _turned(TUBE), Vector3.ZERO, tube)
	return pane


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
	for node in [_core, _frame, _rack, _drift, _ground]:
		add_child(node)
	# Draw lit glass after transparent steam, still depth-tested against iron.
	_lamp.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lamp.render_priority = 10
	_ground.name = "YardGround"
	_ground.build(w, _lamp, _warm)
	add_child(_glance)
	_glance.build(w, _core, _play)
	_glance.ticked.connect(func(_at: Vector3) -> void:
		_shutter.rattle()
		if is_instance_valid(w) and w.mount_driver != null and w.mount_driver.has_method("shot_off"):
			w.mount_driver.shot_off(w))
	add_child(_heads)
	_frame.add_child(_hoist)
	_frame.add_child(_bar)
	_mount(_frame, Rail, Vector3(0, 24, 19))
	for lane in [-1, 0, 1]:
		var x: float = lane * Count.PITCH
		var leaf := _mount(_frame, Gate, Vector3(x, 0, Dam.GATE_BEHIND))
		var stripe := BoxMesh.new()
		stripe.size = Vector3(15.0, 2.0, 0.18)
		for k in 3:
			var tick := _part(leaf, stripe, Vector3(0, 4.0 + k * 6.0, -1.12), _lamp)
			tick.rotation.z = 0.19
			_ticks.append(tick)
		_gates.append(leaf)
		_stripes.append(leaf.find_child("GateStripe", true, false))
		_post_lamps.append(_light_posts(x))
		var leak := GateWater.leaks(-0.95)
		leak.name = "Leaks_%d" % (lane + 2)
		_frame.add_child(leak)
		leak.position = leaf.position
		_leaks.append(leak)
		var spray := GateWater.spray(-1.2)
		spray.name = "Spray_%d" % (lane + 2)
		_frame.add_child(spray)
		spray.position = leaf.position
		_sprays.append(spray)
		var bolt := BoxMesh.new()
		bolt.size = Vector3(3.2, 1.1, 1.1)
		for side in [-1, 1]:
			_bolts.append(_part(_frame, bolt, Vector3(x + side * (BOLT_X + BOLT_BACK), GATE_UP - 0.55, Dam.GATE_BEHIND - 0.6), _warm))
			_mount(_frame, Jamb, Vector3(x + side * POST_X, 0, Dam.GATE_BEHIND))
	_mount(_hoist, Carriage, Vector3(0, 23, 0))
	var wire := BoxMesh.new()
	wire.size = Vector3(0.26, 0.26, 1.0)
	_hose = _part(self, wire, Vector3.ZERO, _iron)
	_hose.name = "SteamHose"
	_hose.visible = false
	for side in [-1.0, 1.0]:
		var spool := _mount(_hoist, CableDrum, Vector3(side * 5.0, 24, -2.8))
		# The spools have the Warden's shape. Bare iron keeps anybody from aiming at them.
		for piece: MeshInstance3D in spool.find_children("*", "MeshInstance3D", true, false):
			piece.material_override = _iron
		_drums.append(spool)
		_cables.append(_part(self, wire, Vector3.ZERO, _iron))
		for lane in 3:
			_gate_wires.append(_part(self, wire, Vector3.ZERO, _iron))
		var pin := Node3D.new()
		_hoist.add_child(pin)
		pin.position = Vector3(side * 5.0, 22, 0)
		_claws.append(pin)
		_mount(pin, Hook).scale.x = side
	var clock := _mount(_core, Eye)
	for piece: MeshInstance3D in clock.find_children("*", "MeshInstance3D", true, false):
		if piece.name.begins_with("Drum"):
			piece.material_override = _coat
		elif piece.name.begins_with("Dial"):
			piece.material_override = _face
		elif piece.name.begins_with("Hand"):
			piece.material_override = _iron
	(clock.find_child("Lens_Back", true, false) as Node3D).visible = false
	clock.find_child("Lens_Front", true, false).free()
	# It comes out between the slats as they fold away.
	_core.add_child(_eye)
	_eye.position.z = -EYE_OUT
	_eyes.append(_lamp_in(_eye, EYE_WIDE, _iron, _lens, _lens_tube))
	_eyes[0].name = "Lens_Front"
	_core.add_child(_shutter)
	_headlamps()
	var signals := _mount(_bar, SignalBox)
	for i in 3:
		_bulbs.append(signals.find_child("Lens_%d" % (i + 1), true, false))
	_wood = _mount(_rack, Timber)
	_drift.name = "Drift"
	_mount(_drift, Timber)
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
	# The drum goes when it is at the lens. The river, the gates and the rail are the place, and stay.
	for piece: Node in find_children("*", "GeometryInstance3D", true, false):
		if not (_core.is_ancestor_of(piece) or _heads.is_ancestor_of(piece)):
			piece.set_meta(NearLens.OWN_RULE, true)
	pose(w, w.mount_driver, get_physics_process_delta_time())


# The Warden itself, without its gates, cables and water.
func figure() -> Array:
	return [_core, _heads]


func _headlamps() -> void:
	for side in [-1.0, 1.0]:
		var stand := Node3D.new()
		_heads.add_child(stand)
		stand.position = Vector3(SHOULDER.x * side, SHOULDER.y, 0.0)
		_shells.append(_lamp_in(stand, LAMP_WIDE, _coat, _glass, _glass_tube))
		_shells[-1].name = "Headlamp_%d" % _shells.size()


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
	for paint: ShaderMaterial in [_glass, _glass_tube]:
		paint.set_shader_parameter("energy", FlashGuard.emit(BEAM) * _awake * lerpf(1.0, DIMMED, _dimmed) * (1.0 - _knock_left()))
	for paint: ShaderMaterial in [_post_glass, _post_tube]:
		paint.set_shader_parameter("energy", FlashGuard.emit(BEAM * POST_BRIGHTER))
	for paint: ShaderMaterial in [_lens, _lens_tube]:
		paint.set_shader_parameter("energy", FlashGuard.emit(EYE_GLOW))
	_lamp.emission_energy_multiplier = FlashGuard.emit(LAMP_GLOW)


func _light_ramp(lit: float) -> void:
	if lit != _ramp_lit:
		_ramp_lit = lit
		get_tree().call_group(RAMP_LAMPS, "set_instance_shader_parameter", "lit", lit)


# The fight is over, won or left: the slope has its lamps back.
func _exit_tree() -> void:
	_light_ramp(1.0)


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
		_ball_at = ball
		_core.global_position = framed_eye(camera, ball, _core.global_position).lerp(_core.global_position, driver.lowered())
	_shrugged = minf(SHRUG, _shrugged + dt)
	# A rider meets the drum where it really is. One it swings from as they pass has missed it.
	var sway := 0.0 if driver.riding and _shove == 1.0 else _shove * _swing(_shrugged / SHRUG)
	if _aim == Dam.NO_GATE:
		_core.position += (_swings * SWING + Vector3.UP * SWING_UP) * sway
	elif not driver.riding:
		sway = _flight(_shrugged)
		_core.position = _core.position.lerp(Vector3(_aim * Count.PITCH, 9.0, 15.5), sway)
	if _knocked < KNOCK_S and w.fleet != null:
		var flew := _knock_left() == 1.0
		_knocked += dt
		if flew and _knock_left() < 1.0:
			_drawn_at_lens(false)
		_core.global_position = _core.global_position.lerp(_flies(w.fleet.ctx.player.shown_position()), _knock_left())
	_shake(c, dt)
	_look_for(w, dt)
	_light_ramp(move_toward(_ramp_lit, 0.0 if _awake > 0.0 and w.hp > 0.0 else 1.0, dt * 2.0))
	_hoist.position = Vector3(point.x, 0, 11)
	_bar.position = Vector3(c.travel(), 27, -13)
	_ground.pose(w, driver, base, dt)
	_glance.pose(dt)
	_pose_hose(w, dt)
	var bursts: bool = c.jammed and not c.given
	var spin := 15.0 if bursts else (6.0 if open else 0.7)
	for drum in _drums:
		if not MotionPrefs.reduced_motion:
			drum.rotate_object_local(Vector3.BACK, spin * dt)
	if bursts and not _runaway:
		_play("boiler_burst", point + global_position, 0.87)
	if bursts:
		_ratchet -= dt
		if _ratchet <= 0.0:
			_play("ride_cable_clink", _hoist.global_position + Vector3.UP * 22.0, 0.9 + 0.23 * sin(c.time * 2.1))
			_ratchet = 0.44 + 0.19 * sin(c.time * 4.1)
	if c.turns != _last_turn and c.phase == 2:
		_play("foley_w1_contraption", point + global_position, 0.8)
	_last_turn = c.turns
	_runaway = bursts
	# Hoist the entire bank clear before the chase camera crosses the rail.
	# It comes back down behind the rider as they roll out for another pass.
	if w.fleet != null:
		var runner: Vector3 = w.fleet.ctx.player.shown_position()
		# With the lens at the gates and a view over the yard it would hang between the two as a black slab.
		var last := maxf(runner.z, camera.global_position.z if camera != null else runner.z)
		_frame.position.y = 34.0 * smoothstep(-26.0, -2.0, last - w.home.z)
	var counting := c.counting()
	_dimmed = move_toward(_dimmed, float(counting), dt * 4.0)
	var beat := 4 - c.lamps() if counting else 0
	# Turn before the carriage finishes travelling, then face the approach.
	var lead := clampf((base.x - point.x) / Count.PITCH, -1.0, 1.0)
	_core.rotation.y = -0.72 * lead + driver.looks
	_core.rotation.x = (-0.25 * smoothstep(0.0, 2.8, c.time) if counting else 0.0) - NOSE_UP * sway
	if _knocked < KNOCK_S and not MotionPrefs.reduced_motion:
		_core.rotation.x -= TAU * (1.0 - _knock_left() * exp(-2.6 * _knocked))
	if beat > 0 and beat != _beat:
		var source := global_position + Vector3(base.x, 11, 20)
		# Keep the bearing of the door, even past the mixer's 140 m cutoff.
		if camera != null:
			source = camera.global_position + (source - camera.global_position).limit_length(18.0)
		_play("quick_sync_horn" if beat == 1 else "sluice_gush_roar", source, 0.68 + 0.12 * beat, beat_db(beat))
	_beat = beat
	_clock += dt
	var breath := 0.0 if MotionPrefs.reduced_motion else 0.07 * sin(_clock * 9.0)
	# Never before a ball that is on its way in.
	_snap = 0.0 if driver.riding else maxf(0.0, _snap - dt)
	# Before a slow ball it shuts in time, and is free again at once for one that finds the speed.
	var blinks: bool = driver.blinks()
	if blinks and not _blinked:
		_play("clank", _core.global_position, 1.5, CLANK_DB)
	_blinked = blinks
	_quick = blinks or (_quick and _shutter.shut() > 0.0)
	_shutter.pose(open and _snap == 0.0 and not blinks, dt * (SNAP_FAST if _snap > 0.0 or driver.riding or _quick else 1.0))
	_eye.scale = Vector3.ONE * maxf(0.01, (1.0 + breath) * (1.0 - _shutter.shut()))
	_eye.visible = _shutter.shut() < 1.0
	for i in 3:
		var active: bool = c.jammed or i == c.lane + 1
		_stripes[i].material_override = _lamp if active and counting else null
		var lit := active and (counting or open)
		_post_lamps[i].surface_set_material(1, _post_glass if lit else _post_dark)
		_post_lamps[i].surface_set_material(2, _post_tube if lit else _post_dark_tube)
		_leaks[i].visible = active and counting
		_leaks[i].material_override.set_shader_parameter("flow", GateWater.press(c) if counting else 1.0)
		var high := GateWater.spray_high(c) if active else 0.0
		_sprays[i].visible = high > 0.0
		_sprays[i].scale.y = maxf(high, 0.01)
		for k in 3:
			_ticks[3 * i + k].visible = active and k < beat
		_gates[i].position.y = GATE_UP * GateWater.gate_open(c.time) if active and (open or counting) else 0.0
		var up := GateWater.gate_open(c.time) if active and (open or counting) else 0.0
		for side in 2:
			var bolt := _bolts[2 * i + side]
			bolt.visible = up > 0.0
			bolt.position.x = (i - 1) * Count.PITCH + (side * 2 - 1) * (BOLT_X + BOLT_BACK * (1.0 - smoothstep(0.93, 1.0, up)))
		_bulbs[i].material_override = (_lamp if counting else _warm) if i < c.lamps() else _iron
	for i in 2:
		var cable := _cables[i]
		var spool := _drums[i].global_position
		# Anchor on the rear rim so the near cable clears oblique approaches.
		var swivel := _core.global_position + Vector3((i * 2 - 1) * 2.7, 3.1, 2.7)
		_stretch(cable, spool, swivel)
		for lane in 3:
			var pull := _gate_wires[3 * i + lane]
			pull.visible = _frame.visible and (c.jammed or lane == c.lane + 1) and (counting or open)
			# It trembles while it lifts the gate.
			var strain := 0.0 if MotionPrefs.reduced_motion else 0.35 * sin(c.time * 60.0 + i) * (1.0 - smoothstep(Count.COUNT, Count.COUNT + 0.7, c.time)) * smoothstep(1.6, 2.6, c.time)
			_stretch(pull, spool, _gates[lane].to_global(LEAF_TOP * Vector3(i * 2 - 1, 1, 1)) + Vector3.RIGHT * strain, 2.2)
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
		_chutes[i].scale.y = (Count.RISE - base.y - 1.2) / (Count.RISE - 1.0)
		_chutes[i].material_override.set_shader_parameter("way_in", Vector2((point.x - _chutes[i].position.x) / _chutes[i].scale.x, GateWater.WAY_IN_M))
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
	_drift.visible = driver.drift.lies
	if _drift.visible:
		_drift.global_position = Vector3(w.home.x + driver.drift.across, 0.0, w.home.z + driver.drift.along)
		_drift.global_position.y = w.terrain.height(_drift.global_position.x, _drift.global_position.z) + 1.0
		_drift.rotation.x = (driver.drift.FROM - driver.drift.along) * -0.5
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
		if velocity.length() > 8.0 and ball.y < 1.25 and ball.z > 512.0 and wets(ball):
			_spray += velocity.length() * dt
			if _spray > 4.0:
				_spray = 0.0
				var trail := ball - velocity.normalized() * 2.1 + Vector3.DOWN * 0.7
				for side in [-1, 1]:
					_splash(trail + velocity.normalized().cross(Vector3.UP) * side * 1.4, side)


static func _stretch(cable: MeshInstance3D, from: Vector3, to: Vector3, thick := 1.0) -> void:
	var wire := to - from
	cable.global_transform = Transform3D(Basis.looking_at(wire).scaled_local(Vector3(thick, thick, wire.length())), from + wire * 0.5)


func _play(sound_id: String, at: Vector3, pitch := 1.0, db := 3.0) -> void:
	var sound = Anchor.WorldSound.audio
	if is_instance_valid(sound):
		sound.play_at("ride_sheet", at, db, pitch, "SFX", sound_id)


# Whether the yard's water covers this place while it stands there.
func wets(at: Vector3) -> bool:
	return _ground != null and _ground.wets(_ground.to_local(at))


func _splash(at: Vector3, side: int) -> void:
	Fx.burst(self, "spark_core", at, 4, Color("9ce9ea"), Vector3(side, 0.5, 0), true)


func break_drift(at: Vector3) -> void:
	_play("destructible_timber", at)
	Fx.burst(self, "brass_spark", at, 12, Color("ffc078"), Vector3.UP, true)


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


# 1 while the slats lie shut over the eye, 0 while it is free.
func lid() -> float:
	return _shutter.shut()


func knock(velocity: Vector3) -> void:
	_knocked = 0.0
	_snap = KNOCK_S
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	_knock_way = flat.normalized() if flat.length() > 0.1 else Vector3.BACK
	_knock_from = _core.global_position - _ball_at
	_drawn_at_lens(true)


# While it flies it is seen, even if the blow brought it right up to the lens.
func _drawn_at_lens(on: bool) -> void:
	for part: Node in _core.find_children("*", "GeometryInstance3D", true, false) + _heads.find_children("*", "GeometryInstance3D", true, false):
		NearLens.leave_to_itself(part, on)


# 1 while it flies, 0 once it hangs in its place again.
func _knock_left() -> float:
	return 1.0 - smoothstep(KNOCK_S * 0.65, KNOCK_S, _knocked)


# Always farther before the ball and higher, and never through the gates.
func _flies(ball: Vector3) -> Vector3:
	var off := _knock_from.lerp(_knock_way * KNOCK_FAR + Vector3.UP * KNOCK_HIGH, 1.0 - exp(-3.2 * _knocked))
	var at := to_local(ball + off)
	return to_global(Vector3(clampf(at.x, -33.0, 33.0), at.y, minf(at.z, 15.5)))


# Whether it still swings from what did not count.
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


# The ball went by beside it: it swings to that side, where the eye is after it already.
func points(ball: Vector3) -> void:
	if _aim != Dam.NO_GATE and _shrugged < FROM_GATE:
		return
	var at := _core.global_position
	_play("clank", at, 0.6, CLANK_DB)
	_shrugged = 0.0
	_shove = POINTS
	_aim = Dam.NO_GATE
	_swings = -_away(Vector3(ball.x - at.x, 0.0, 0.0))


# The steam is seen to come from the Warden: a hose flies out of the drum to the place, pulses, and is drawn in again
# once it has blown.
func _pose_hose(w, dt: float) -> void:
	_hose_left = maxf(0.0, _hose_left - dt)
	_hose_age += dt
	_hose.visible = _hose_left > 0.0 and w.hp > 0.0
	if not _hose.visible:
		return
	var from := _core.global_position
	var out := smoothstep(0.0, HOSE_FLIES, _hose_age) * smoothstep(0.0, HOSE_STAYS, _hose_left)
	var beat := 0.0 if MotionPrefs.reduced_motion else 0.35 * sin(_hose_age * 26.0)
	_stretch(_hose, from, from.lerp(_hose_to, maxf(0.02, out)), HOSE_THICK + beat)


# A hook on its way to the drum: the rope shows how far it gets.
func throw_hook(at: Vector3, seconds: float) -> void:
	_glance.hook(at, seconds)


# The vent under `at` blows in `seconds`.
func whistle(at: Vector3, seconds: float) -> void:
	_hose_to = at
	_hose_age = 0.0
	_hose_left = seconds + HOSE_STAYS
	_play("anchor_clunk", _core.global_position, 0.7, CLANK_DB)
	if is_instance_valid(Anchor.WorldSound.audio):
		Anchor.WorldSound.audio.attack_warning("sluice_valve_warning", at, seconds, null, 1.0, -3.0)


func burst(at: Vector3) -> void:
	_play("sluice_valve_open", at)
	for side in [-1, 1]:
		_splash(at + Vector3.RIGHT * 4.0 * side, side)


# The last blow tears the drum off the face. It comes down beside the ball wherever the ball rolls meanwhile,
# and its lamps go out one after the other. What is left of the machine goes when the river breaks through,
# or with the park if the player leaves before.
func release(root: Node3D, player, events) -> void:
	events.stage_entered.connect(queue_free.unbind(2))
	events.stage_content_cleared.connect(queue_free.unbind(1))
	events.run_ended.connect(queue_free.unbind(1))
	events.flow_changed.connect(_on_flow_changed)
	reparent(root, true)
	for gone: Node3D in _cables + _gate_wires + [_rack, _drift, _hose]:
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
	var ball := to_local(player.shown_position())
	var side := signf(from.x - ball.x) if absf(ball.x) < FALL_SIDE else -signf(ball.x)
	if side == 0.0:
		side = 1.0
	var fall := create_tween()
	fall.tween_method(func(u: float):
		if is_instance_valid(player):
			ball = to_local(player.shown_position())
		var rest := Vector3(ball.x + side * FALL_SIDE, 0.0, minf(ball.z + FALL_AHEAD, FALL_LAST))
		rest.y = _floor_under(to_global(rest)) + 3.2
		_core.position = Vector3(lerpf(from.x, rest.x, sqrt(u)), lerpf(from.y, rest.y, u * u) + 5.0 * u * (1.0 - u), lerpf(from.z, rest.z, u))
		_core.rotation = Vector3(-0.9 * u, _core.rotation.y, -side * 1.9 * u), 0.0, 1.0, FALL_SECONDS)
	fall.tween_callback(func():
		_play("destructible_timber", _core.global_position, 0.6)
		_play("warden_gate_refused", _core.global_position, 0.55)
		Fx.burst(self, "brass_spark", _core.global_position + Vector3.DOWN * 2.0, 18, Color("ffc078"), Vector3.UP, true))
	var dark := create_tween()
	dark.tween_interval(FALL_SECONDS + 0.25)
	for i in 2:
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
		pane.material_override = _shattered
		for tube: MeshInstance3D in pane.get_children():
			tube.material_override = _iron
	_play("ride_cable_clink", _core.global_position, 0.7)


func _floor_under(at: Vector3) -> float:
	return to_local(Vector3(at.x, _terrain.height(at.x, at.z), at.z)).y


# A gate that opens is heard across the whole yard, because the ball often looks the other way. This gives back what
# the way to the lens takes, all but a little, and nothing beyond the yard.
const ROAR_NEAR_M := 12.0
const ROAR_FAR_M := 70.0
const ROAR_GONE_M := 100.0
const ROAR_LOSS_DB := 2.0


# The stream is heard to grow: each lamp is this much louder, the last one as loud as the gate that opens.
static func beat_db(beat: int) -> float:
	return 4.0 - 2.5 * (3 - beat)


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
		if _rack.is_ancestor_of(part) or _drift.is_ancestor_of(part):
			loose = minf(loose, distance)
		else:
			nearest = minf(nearest, distance)
	print("CLEARANCE %d %d %.2f %.2f %d" % [Engine.get_process_frames(), driver.count.phase, nearest, loose, int(driver.riding)])
