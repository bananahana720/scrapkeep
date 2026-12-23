extends Node

# The light in the crack of the Crown's spire. With each tick of the park's works it starts at the foot and climbs
# once, fading towards the tip. When a tick is late it waits at the foot. It keeps no clock: where it stands comes
# from ctx.work_tick alone. Whoever wants the crack for something else calls take() and drives the shader's `light`.
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Glass := preload("res://assets/park/crown_crack.gdshader")

const CRACK := "landmark_spire_crack"
# The share of a turn it needs to the tip. Then the crack is dark until the next tick.
const CLIMB := 0.9
const DARK := Vector2.ZERO

var material := ShaderMaterial.new()
var _ctx
var _shown := DARK


static func enter_stage(ctx, stage: int) -> void:
	if ctx.get("terrain") == null or not ctx.terrain.has_method("park_rows"):
		return
	var rows: Node = ctx.terrain.park_rows(stage)
	if rows == null or not is_instance_valid(rows.get("landmark")):
		return
	var view: MeshInstance3D = rows.landmark.find_child(CRACK, true, false)
	if view == null:
		return
	var light = view.get_node_or_null("CrackLight")
	if light == null:
		light = new()
		light.name = "CrackLight"
		light.material.shader = Glass
		view.set_surface_override_material(0, light.material)
		view.add_child(light)
	light.start(ctx)


# How high the light stands and how bright it is after so much work.
static func at(work: float) -> Vector2:
	var climb := minf(fposmod(work, 1.0) / CLIMB, 1.0)
	return Vector2(climb, 1.0 - climb * climb)


func start(ctx) -> void:
	_ctx = ctx
	_put(DARK)
	set_process(true)


# The crack is dark and nobody here lights it again before the park begins anew.
func take() -> ShaderMaterial:
	set_process(false)
	_put(DARK)
	return material


func advance() -> void:
	var tick = _ctx.work_tick
	if not tick.going() or MotionPrefs.reduced_motion:
		_put(DARK)
		return
	var now := at(tick.drawn_work())
	_put(Vector2(now.x, FlashGuard.alpha(now.y)))


func _process(_delta: float) -> void:
	advance()


func _put(value: Vector2) -> void:
	if value != _shown:
		_shown = value
		material.set_shader_parameter("light", value)
