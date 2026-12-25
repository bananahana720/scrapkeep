extends MultiMeshInstance3D

const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Roster := preload("res://src/combat/roster.gd")

enum Beat { IDLE, WIND, PULSE, OPEN, BREAK }
const DURATION := {Beat.PULSE: 0.46, Beat.OPEN: 0.56, Beat.BREAK: 0.78}
const FILL := Color("8cb5c1")
# Deeper warm cream for open weak points so edges stay visibly cream (never blown-out white)
# while remaining distinct from the ball's orange, working amber lamps, and teal ARC.
const OPEN_COLOR := Color("edd096")
const MASK_GLOW := 5.4
# What zinc gives back while he is shut, and what share of the mask's light that is.
const ZINC_REST := Color("9fbfd8")
const ZINC_REST_SHARE := 0.35
# On cold zinc the cream of a page comes out grey. This is as warm as it can be and still far from the goal's amber.
const ZINC_CREAM := Color("ffe5b0")
# Bundles, curl, vertical spread. The vents, hive, lens and stamp draw different paths.
const STREAMS := {
	Roster.REACTOR: Vector3(6.0, 0.20, 1.0),
	Roster.SWARM: Vector3(3.0, 1.15, 1.45),
	Roster.MIND: Vector3(8.0, -0.62, 0.48),
	"miniboss": Vector3(4.0, 0.0, 0.85),
}

# The light of an opening, and what his armour gives back at rest. A Warden may bring his own.
var open_color := OPEN_COLOR
var rest_color := FILL
var _mat := ShaderMaterial.new()
var _armour: StandardMaterial3D
# Armour that brings a mask of its own lights only where the mask lets it. The rest of it stays dark.
var _masked := false
# The share of the mask's light that such armour gives back at rest.
var mask_rest := 0.0
var _beat := Beat.IDLE
var _age := 0.0


func _init(family: String) -> void:
	name = "CoreDischarge"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = PropMeshes.cached_mesh("core_discharge", _ribbon)
	multimesh.instance_count = 72
	multimesh.custom_aabb = AABB(Vector3(-12, -10, -12), Vector3(24, 20, 24))
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	_mat.shader = preload("res://src/combat/core_discharge.gdshader")
	_mat.set_shader_parameter("streams", STREAMS.get(family, STREAMS[Roster.REACTOR]))
	material_override = _mat


func burst(beat: Beat) -> void:
	_beat = beat
	_age = 0.0


func bind_armour(enamel: StandardMaterial3D) -> void:
	if _armour == enamel:
		return
	_armour = enamel
	_armour.emission_enabled = true
	_masked = _armour.emission_texture != null
	if not _masked:
		_armour.emission_texture = _armour.albedo_texture
	_armour.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_fill(rest_color, 0.0)


func _fill(color: Color, heat: float, beat := Beat.IDLE) -> void:
	if _masked:
		_armour.emission = rest_color.lerp(color, heat) if mask_rest > 0.0 else color
		_armour.emission_energy_multiplier = FlashGuard.spike(mask_rest, lerpf(mask_rest, MASK_GLOW, heat))
		return
	if beat == Beat.OPEN:
		# Leave unmasked armour at rest so paint and rust stay readable while streams mark the open spot.
		_armour.emission = rest_color
		_armour.emission_energy_multiplier = FlashGuard.spike(0.08, 0.08)
		return
	_armour.emission = rest_color.lerp(color, heat * 0.68)
	_armour.emission_energy_multiplier = FlashGuard.spike(0.08, lerpf(0.08, 0.84, heat))


# `left` is how much of a timed opening remains, 1 to 0, or below zero for one with no clock shown.
func step(delta: float, charge: float, exposed: bool, left := -1.0) -> void:
	_age += delta
	var duration: float = DURATION.get(_beat, 0.0)
	if _age + 0.000001 >= duration or (_beat == Beat.OPEN and not exposed):
		_beat = Beat.IDLE
	var beat := _beat
	var progress := 0.0
	if beat != Beat.IDLE:
		progress = _age / duration
	elif exposed:
		beat = Beat.OPEN
		# A timed opening draws back into the head as it closes.
		progress = 1.0 if left < 0.0 else 0.45 * left
	elif charge > 0.0:
		beat = Beat.WIND
		progress = charge
	var was_lit := visible
	visible = beat != Beat.IDLE
	if not visible:
		if was_lit and _armour != null:
			_fill(rest_color, 0.0)
		return
	var color := open_color if beat == Beat.OPEN else (Palette.SODIUM if beat == Beat.BREAK else Palette.HAZARD)
	var open_left := 1.0 if left < 0.0 else clampf(left, 0.0, 1.0)
	if _armour != null:
		var heat := open_left if beat == Beat.OPEN else (progress if beat == Beat.WIND else 1.0 - progress)
		_fill(color, heat, beat)
	_mat.set_shader_parameter("beat", beat)
	_mat.set_shader_parameter("progress", progress)
	_mat.set_shader_parameter("open_left", open_left)
	_mat.set_shader_parameter("light_color", color)
	_mat.set_shader_parameter("intensity", FlashGuard.info(1.0))
	_mat.set_shader_parameter("calm", MotionPrefs.reduced_motion)


static func _ribbon() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		for uv in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			var p := Vector2((i + uv.x) / 6.0, uv.y)
			st.set_uv(p)
			st.add_vertex(Vector3(p.x, p.y, 0.0))
	return st.commit()
