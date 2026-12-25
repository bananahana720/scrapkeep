extends MeshInstance3D

const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const AttackRupture := preload("res://src/boss/attack_rupture.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")

# Change in tooth spacing, split between halves and extension at full wind.
const PROFILES := {
	"lane": Vector3(-0.15, 0.0, 1.85),
	"split_lane": Vector3(-0.13, 0.51, 1.3),
	"rush": Vector3(0.095, 0.0, -0.92),
	"plate": Vector3(-0.09, 0.28, 0.76),
}
const INK := Color("162934")
const LAPIS := Color("306374")
const GOLD := Color("dca653")
const IVORY := Color("ffdfab")
# How far the face tips when the machine looks at the floor.
const LOOKS_DOWN := deg_to_rad(52.0)
const DOWN_RATE := 7.0
const LAMP := Color(0.9, 0.7, 0.2, 0.0)
# At rest it turns after the ball like something heavy, and takes this long to lift its face from the floor.
const REST_RATE := 1.5
const LIFT_SECONDS := 1.4
const REST_PITCH := deg_to_rad(40.0)
# The one lamp left at rest: how bright it burns by itself and while it speaks, and how long it takes between them.
const EYE := Color(1.0, 0.72, 0.34)
const EYE_AT := Vector3(0.0, 0.0, 4.05)
const EYE_LOW := 0.9
const EYE_SPEAKS := 3.2
const EYE_EASE := 0.35

var _face := ShaderMaterial.new()
var _open := 0.0
var _down := 0.0
var _pitch := 0.0
var _eye: MeshInstance3D
var _eye_paint: StandardMaterial3D
var _spoken := 0.0
var _speaks_for := 0.0


func _init() -> void:
	name = "ForemanDial"
	add_to_group(ScreenCards.SPEAKER)
	mesh = PropMeshes.cached_mesh("foreman_dial", _clockwork)
	custom_aabb = AABB(Vector3(-11, -6, -2), Vector3(22, 17, 8))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_face.shader = preload("res://src/boss/mind_dial.gdshader")
	_face.set_shader_parameter("wear", Palette.look_texture("rusted-salvaged-plate-worn", true))
	material_override = _face
	var glass := CylinderMesh.new()
	glass.top_radius = 0.42
	glass.bottom_radius = 0.52
	glass.height = 0.22
	_eye_paint = StandardMaterial3D.new()
	_eye_paint.albedo_color = EYE.darkened(0.6)
	_eye_paint.normal_enabled = true
	_eye_paint.normal_texture = Palette.look_normal("rusted-salvaged-plate-worn")
	_eye_paint.roughness_texture = Palette.look_roughness("rusted-salvaged-plate-worn")
	_eye_paint.emission_enabled = true
	_eye_paint.emission = EYE
	glass.material = _eye_paint
	_eye = MeshInstance3D.new()
	_eye.name = "RestLamp"
	_eye.mesh = glass
	_eye.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), EYE_AT)
	_eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_eye.visible = false
	add_child(_eye)


func pose(delta: float, axle: Vector3, ball: Vector3, motion: AttackRupture.Motion, exposed: bool, phase: int = 1, race := 0.0, listens := false) -> void:
	var target := motion.target if motion.family in ["lane", "split_lane", "plate"] else ball
	var to := target - axle
	if Vector2(to.x, to.z).length_squared() > 1.0:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 1.0 - exp(-delta * 4.8))
	_open = move_toward(_open, float(exposed), 4.0 * delta)
	_down = lerpf(_down, float(listens), 1.0 - exp(-DOWN_RATE * delta))
	rotation.x = LOOKS_DOWN * _down
	var calm := MotionPrefs.reduced_motion
	global_position = axle + Vector3.UP * (3.8 * _open)
	_face.set_shader_parameter("pattern", PROFILES.get(motion.family, Vector3.ZERO))
	_face.set_shader_parameter("stroke", Vector4(motion.wind, 0.0 if calm else motion.recoil, _open, 0.28 if calm else 1.0))
	_face.set_shader_parameter("energy", FlashGuard.info(1.0))
	_face.set_shader_parameter("overload", FlashGuard.emit(2.2 if calm else 3.4) if phase == 4 else 0.0)
	_face.set_shader_parameter("race", race)


# The clock has stopped. With `red` its light goes out and its nine arms fall, the outer ones first. The face goes on
# following the ball, but for the while it looks `down`, and one lamp is left on it.
func rest(delta: float, axle: Vector3, ball: Vector3, red: float, race: float, down := 0.0) -> void:
	global_position = axle
	var to := ball - axle
	var flat := Vector2(to.x, to.z).length()
	var ease := 1.0 - exp(-REST_RATE * delta)
	if flat > 1.0:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), ease)
	_pitch = lerpf(_pitch, clampf(atan2(-to.y, maxf(flat, 1.0)), -REST_PITCH, REST_PITCH), ease)
	_down = maxf(down, move_toward(_down, 0.0, delta / LIFT_SECONDS))
	rotation.x = lerpf(_pitch, LOOKS_DOWN, smoothstep(0.0, 1.0, _down) if down < _down else _down)
	_speaks_for -= delta
	_spoken = move_toward(_spoken, float(_speaks_for > 0.0), delta / EYE_EASE)
	_eye.visible = red < 1.0
	_eye_paint.emission_energy_multiplier = FlashGuard.emit(lamp_power() * (1.0 - red))
	_face.set_shader_parameter("stroke", Vector4(0.0, 0.0, 0.0, 1.0))
	_face.set_shader_parameter("race", race)
	_face.set_shader_parameter("fallen", 1.0 - red)
	_face.set_shader_parameter("overload", FlashGuard.emit(2.2 if MotionPrefs.reduced_motion else 3.4) * red)


# It says something for this long, and its lamp with it.
func speak(seconds: float) -> void:
	_speaks_for = seconds


func lamp_power() -> float:
	return lerpf(EYE_LOW, EYE_SPEAKS, _spoken)


static func _clockwork() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := Basis(Vector3.RIGHT, PI * 0.5)
	st.set_uv2(Vector2.ZERO)
	st.set_color(GOLD.srgb_to_linear())
	PropMeshes.bevel_cyl(st, Vector3.ZERO, 0.85, 0.85, 2.5, 16, 0.08, 0.38, Transform3D(face, Vector3.FORWARD * 0.40))
	for layer in [[INK, 2.30, 1.06, 1.08], [GOLD, 2.16, 1.64, 0.28], [LAPIS, 1.94, 1.87, 0.28], [INK, 1.64, 2.02, 0.28]]:
		st.set_color(layer[0].srgb_to_linear())
		var xf := Transform3D(face, Vector3.BACK * layer[2])
		PropMeshes.bevel_cyl(st, Vector3.ZERO, layer[1], layer[1], layer[3], 24, 0.06, 0.38, xf)
	for i in 12:
		var xf := Transform3D(Basis(Vector3.BACK, i * TAU / 12.0), Vector3.ZERO)
		st.set_color(IVORY.srgb_to_linear())
		PropMeshes.bevel_box(st, Vector3(0, 1.48, 2.22), Vector3(0.14, 0.36, 0.10), 0.02, 0.5, xf)
	st.set_uv2(Vector2(1, 0))
	st.set_color(LAMP)
	PropMeshes.bevel_box(st, Vector3(0, 0.48, 2.36), Vector3(0.18, 1.94, 0.14), 0.035)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, 0.32, 0.32, 0.36, 12, 0.04, 0.5, Transform3D(face, Vector3.BACK * 2.4))
	# Each escapement carries a brass rail and one independently lit ceramic weight.
	for i in range(-4, 5):
		st.set_uv2(Vector2(2, i))
		st.set_color(GOLD.srgb_to_linear())
		PropMeshes.bevel_box(st, Vector3(0, 3.05, 0.86), Vector3(0.34, 3.70, 0.43), 0.08)
		st.set_uv2(Vector2(3, i))
		var y := 5.4 + 0.7 * (1 - absi(i) % 2)
		st.set_color(INK.srgb_to_linear())
		PropMeshes.bevel_box(st, Vector3(0, y, 0.86), Vector3(1.36, 3.38, 0.72), 0.23)
		st.set_color(IVORY.srgb_to_linear())
		PropMeshes.bevel_box(st, Vector3(0, y + 0.34, 0.86), Vector3(1.78, 1.96, 0.94), 0.28)
		st.set_color(LAPIS.srgb_to_linear())
		PropMeshes.bevel_box(st, Vector3(0, y + 0.42, 1.35), Vector3(1.37, 1.36, 0.24), 0.09)
		st.set_color(LAMP)
		PropMeshes.bevel_box(st, Vector3(0, y + 0.42, 1.50), Vector3(0.28, 0.96, 0.12), 0.04)
		PropMeshes.bevel_box(st, Vector3(0, y - 1.12, 0.86), Vector3(1.46, 0.18, 0.79), 0.04)
	st.index()
	var dial := SurfaceTool.new()
	dial.append_from(st.commit(), 0, Transform3D(Basis.IDENTITY, Vector3.BACK * 1.45))
	return dial.commit()
