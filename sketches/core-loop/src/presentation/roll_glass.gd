extends MeshInstance3D

const RollResponse := preload("res://src/presentation/roll_response.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GLASS := preload("res://assets/shaders/roll_glass.gdshader")

const WORN_META := "roll_glass_worn"
const STAMPS := ["ring", "chevron", "burst", "cross", "square", "lane", "wave"]
const DEFAULT_SHOWS_BETWEEN := Vector2(3.0, 10.0)

var coat := ShaderMaterial.new()
# The coat starts to show at the first speed and is all there at the second, in m/s.
var shows_between := DEFAULT_SHOWS_BETWEEN
var _strength := 0.0
var _pilot: Resource
var _coat := Color.TRANSPARENT
var _airflow := Vector4.ZERO
var _axis := Vector3.UP
var _trim := Vector4.ZERO
var _worn := []


func _init() -> void:
	name = "RollGlass"
	mesh = preload("res://src/movement/rolling_shell.gd").mesh(Tuning.RADIUS)
	coat.shader = GLASS
	mesh.surface_set_material(0, coat)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


static func warm_view() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = preload("res://src/movement/rolling_shell.gd").mesh(Tuning.RADIUS, 0)
	view.material_override = ShaderMaterial.new()
	(view.material_override as ShaderMaterial).shader = GLASS
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


# What the ball under this mount wears: its earned paint, or clear for none, and whether a shell stands proud of it.
# The coat may come before or after the ball is dressed, so the mount keeps it.
static func wear(mount: Node, paint: Color, proud: bool) -> void:
	mount.set_meta(WORN_META, [paint, proud])


func reset_coat(concealed := false) -> void:
	shows_between = DEFAULT_SHOWS_BETWEEN
	coat.set_shader_parameter("far_paint", 1.0)
	coat.set_shader_parameter("marked", 0.0)
	coat.set_shader_parameter("stripe", Color(0.0, 0.0, 0.0, 0.0))
	_worn = []
	if concealed:
		_strength = 0.0
		visible = false
		set_instance_shader_parameter("strength", 0.0)


# The parent is the actual rolling mount. The coating reads motion and kit without steering it.
func show_speed(speed: float, reduced: bool, roll: RollResponse = null, pilot: Resource = null) -> void:
	var motion := smoothstep(shows_between.x, shows_between.y, speed)
	if roll != null:
		# A vertical slam can lose all horizontal speed on the frame the suspension loads.
		motion = maxf(motion, maxf(roll.wind, roll.compression))
	var strength := 0.0 if reduced else FlashGuard.info(motion)
	if strength != _strength:
		_strength = strength
		visible = strength > 0.0
		set_instance_shader_parameter("strength", strength)
	if not visible:
		return
	var mount := get_parent()
	var worn: Array = mount.get_meta(WORN_META, []) if mount != null else []
	if _worn != worn:
		_worn = worn
		coat.set_shader_parameter("worn_paint", worn[0])
		coat.set_shader_parameter("under_fittings", worn[1])
	if roll == null:
		return
	if _pilot != pilot:
		_pilot = pilot
		coat.set_shader_parameter("stamp", STAMPS.find(pilot.shape) if pilot != null else -1)
		coat.set_shader_parameter("pilot_ink", pilot.color if pilot != null else Color.WHITE)
	var enamel := roll.enamel()
	if _coat != enamel:
		_coat = enamel
		coat.set_shader_parameter("enamel", _coat)
	var airflow := Vector4(FlashGuard.info(roll.wind), roll.wind_phase, FlashGuard.info(roll.compression), roll.drift)
	if _airflow != airflow:
		_airflow = airflow
		set_instance_shader_parameter("airflow", airflow)
	if (roll.compression > 0.0 or roll.drift > 0.0) and _axis != roll.normal:
		_axis = roll.normal
		set_instance_shader_parameter("pressure_axis", _axis)
	var flare := maxf(roll.boost, roll.vault)
	var down := 1.0 if roll.diving else roll.slam
	var trim := Vector4(roll.weight, float(roll.gear), FlashGuard.info(flare), FlashGuard.info(down))
	if _trim != trim:
		_trim = trim
		set_instance_shader_parameter("fittings", trim)
