extends Node3D

const Floors := preload("res://src/boss/waking_floors.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const Motion := preload("res://src/core/motion_prefs.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const CueWarm := preload("res://src/combat/boss_cue_warm.gd")

# A cracked plate asks for its second blow: it hangs through, the lit room below it shines up
# through the cracks, dust comes with the light and its bolts jump now and then.
# The light is pale. Amber is the goal's, red is danger's, the colour of open is for a plate that can go now.

const GRAIN := preload("res://assets/textures/pbr/nb3_w2_basalt_strata_roughness.png")
const PALE := Color("dceaf2")
const SAG := 0.45
const SETTLES := 0.35
# The shader of the deck draws the cracks. These two say the same as it does there.
const REACH := 9.0
const SPLITS := 6
const STEPS := 28
const TALL := 1.7
const FLECKS := 12
const HOP_EVERY := 2.3

var _beams: Array[MeshInstance3D] = []
var _dust: Array[CPUParticles3D] = []
var _down: Array[float] = []


func _init() -> void:
	name = "CrackLight"
	var fan := _fan()
	var fleck := BoxMesh.new()
	fleck.size = Vector3(0.13, 0.13, 0.13)
	fleck.material = _pale(0.8)
	for i in Floors.LEAVES:
		var beam := MeshInstance3D.new()
		beam.mesh = fan
		beam.material_override = _shine()
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.hide()
		add_child(beam)
		_beams.append(beam)
		var dust := CPUParticles3D.new()
		dust.mesh = fleck
		dust.emitting = false
		dust.amount = FLECKS
		dust.lifetime = 1.5
		dust.randomness = 0.6
		dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		dust.emission_points = _along()
		dust.direction = Vector3.UP
		dust.spread = 12.0
		dust.initial_velocity_min = 1.6
		dust.initial_velocity_max = 3.4
		dust.gravity = Vector3.DOWN * 1.9
		dust.scale_amount_min = 0.5
		dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.add_child(dust)
		_dust.append(dust)
		_down.append(0.0)


func _ready() -> void:
	var sample := MeshInstance3D.new()
	sample.mesh = _beams[0].mesh
	sample.material_override = _beams[0].material_override
	CueWarm.submit(self, sample)


# How far the plate hangs through by now, in metres.
func sag(i: int) -> float:
	return SAG * _down[i]


# How strongly the room below shines through, 0 to 1.
func lit(i: int) -> float:
	return _down[i]


# One plate, each tick. `ready` is 0 to 1: this plate goes at the next blow.
func step(i: int, cracked: bool, at: Vector3, ready: float, dt: float) -> void:
	_down[i] = move_toward(_down[i], 1.0, dt / SETTLES) if cracked else 0.0
	var beam := _beams[i]
	beam.visible = cracked
	if beam.visible:
		beam.position = at + Vector3.UP * (0.03 - sag(i))
		beam.rotation.y = i * Floors.ARC
		beam.scale.y = _down[i]
		(beam.material_override as StandardMaterial3D).albedo_color = PALE.lerp(EventKinds.state_color("open"), ready) * Guard.info(1.0)
	_dust[i].emitting = cracked and not Motion.reduced_motion


# Every few seconds the loose bolts jump twice, never all plates at once.
func hop(i: int, age: float) -> float:
	if _down[i] <= 0.0 or Motion.reduced_motion:
		return 0.0
	var t := fposmod(age + i * 0.83, HOP_EVERY)
	if t < 0.34:
		return 0.75 * sin(PI * t / 0.34)
	return 0.35 * sin(PI * (t - 0.34) / 0.24) if t < 0.58 else 0.0


static func _zig(x: float) -> float:
	return absf(fposmod(x, 1.0) - 0.5) * 4.0 - 1.0


# Where a crack runs at this distance from the blow, in the frame of its plate.
static func _split(n: int, r: float) -> Vector3:
	var a := (n * PI - 0.7) / 3.0 - 0.15 * _zig(r * 0.19 + 0.1) - 0.03 * _zig(r * 0.57 + 0.3)
	return Vector3(cos(a), 0.0, sin(a)) * r


static func _along() -> PackedVector3Array:
	var out := PackedVector3Array()
	for n in SPLITS:
		for r: float in [1.0, 2.2, 3.6, 5.2]:
			out.append(_split(n, r))
	return out


# Low curtains of light that stand on the cracks and thin out upwards and outwards.
static func _fan() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in SPLITS:
		for j in STEPS:
			var row := []
			for r: float in [0.3 + (REACH - 0.3) * j / STEPS, 0.3 + (REACH - 0.3) * (j + 1) / STEPS]:
				var left := 1.0 - r / REACH
				var across := r * 0.02 + n * 0.17
				row.append([_split(n, r), Color(1, 1, 1, 0.3 * left * smoothstep(0.0, 0.25, r / REACH)), Vector2(across, 0.0)])
				row.append([_split(n, r) + Vector3.UP * TALL * (0.35 + 0.65 * left), Color(1, 1, 1, 0.0), Vector2(across, 0.06)])
			for k in [0, 1, 2, 2, 1, 3]:
				st.set_color(row[k][1])
				st.set_uv(row[k][2])
				st.add_vertex(row[k][0])
	return st.commit()


static func _pale(strength: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = PALE * strength
	# Never one flat sheet: the grain of the stone below breaks it up.
	mat.albedo_texture = GRAIN
	return mat


static func _shine() -> StandardMaterial3D:
	var mat := _pale(1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	return mat
