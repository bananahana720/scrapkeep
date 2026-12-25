extends Control

# Look B, on the ball: five lamps in a rail clamped to the left side of the ring for the hull, and on the right the
# one tool of the moment, large. The rest is off. The gauge swings in at the corner while the ball is hurt or out of sight.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const GaugeFace := preload("res://src/ui/instruments/gauge_face.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const LAMP_SHADER := preload("res://assets/shaders/instrument_lamps_3d.gdshader")
const TOOL_SHADER := preload("res://assets/shaders/instrument_tool_3d.gdshader")

const Threat := preload("res://src/combat/threat_grammar.gd")

# The red ground of a blow never paints over the lamps or the tool: that is when they are looked at.
const OVER_DANGER := Threat.LINE_PRIORITY + 1
const RIM := 62.0
const EDGE := 12.0
const STAY_S := 2.6
# Metres from the middle of the ball: the tool stands beside the shell, never before the pilot.
const TUBE_M := Vector2(0.60, 1.14)
const TUBE_AT := Vector3(1.60, -0.74, 0.35)
# The rail with the lamps, one for every fifth of the hull. Its places are written in the shader and in the bake.
const LAMPS := 5
const RAIL_M := Vector2(1.0, 1.9)
const RAIL_AT := Vector3(-1.02, -0.29, 0.40)

# With a dash in the corner no gauge has to swing in.
var corner := true
var gauge := GaugeFace.new(RIM)
# The ring that turns with the aim, and the ball as it is drawn.
var _ring := Callable()
var _ball_box := Callable()
var _mount := Node3D.new()
var _tube := MeshInstance3D.new()
var _tube_mat := ShaderMaterial.new()
var _rail := MeshInstance3D.new()
var _rail_mat := ShaderMaterial.new()
var _swing := Needle.new(1.9, 0.62)
var _keys := ToolFace.Layer.new(_draw_key)
var _reading: Reading
var _fresh := true
var _gauge_out := 0.0
var _lamps_as := -1
var _key_drawn := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gauge)
	add_child(_keys)
	_mount.name = "BallInstruments"
	_hang(_rail, _rail_mat, RAIL_M, LAMP_SHADER)
	_hang(_tube, _tube_mat, TUBE_M, TOOL_SHADER)
	_rail.position = RAIL_AT
	_rail_mat.set_shader_parameter("body", Kit.texture("lamp_rail"))
	_tube_mat.set_shader_parameter("body", Kit.texture("tube_body"))
	_tube_mat.set_shader_parameter("glass", Kit.texture("tube_glass"))


# A flat card in the ring's plane, lit by the light of the place.
func _hang(on: MeshInstance3D, mat: ShaderMaterial, metres: Vector2, shader: Shader) -> void:
	var card := QuadMesh.new()
	card.size = metres
	on.mesh = card
	on.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.shader = shader
	mat.render_priority = OVER_DANGER
	on.material_override = mat
	_mount.add_child(on)
	Kit.follow_light(mat)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for mat: ShaderMaterial in [_tube_mat, _rail_mat]:
			Kit.forget(mat)
		if is_instance_valid(_mount) and not _mount.is_inside_tree():
			_mount.free()


# `ring` gives the ring that turns with the aim, `ball_box` the ball on the screen.
func seat(ring: Callable, ball_box: Callable) -> void:
	_ring = ring
	_ball_box = ball_box


# Off the ball again while another look is on.
func take_off() -> void:
	if _mount.get_parent() != null:
		_mount.get_parent().remove_child(_mount)


func rects() -> Array[Rect2]:
	return [Rect2(gauge.position, gauge.size)] if gauge.visible else []


func show_reading(reading: Reading, _delta: float) -> void:
	_reading = reading
	var place: Node3D = _ring.call()
	if _mount.get_parent() != place:
		take_off()
		if place != null:
			place.add_child(_mount)
	_step_tube(reading)
	_call_gauge(reading)


# What rides on springs, for every frame, and the key plate, which follows the ball over the screen.
func swing(reading: Reading, delta: float) -> void:
	_step_lamps(reading)
	if delta > 0.0 and not _swing.still(_gauge_out):
		_swing.step(_gauge_out, delta)
	gauge.visible = _swing.at > 0.01
	if gauge.visible:
		gauge.swing(reading)
		gauge.rotation = -1.7 * (1.0 - _swing.at) + reading.rattle.at * 0.02
	var key := _tube.visible and reading.focus.key >= 0.02
	if key or _key_drawn:
		_key_drawn = key
		_keys.queue_redraw()


func _call_gauge(reading: Reading) -> void:
	if not corner:
		return
	var box: Rect2 = _ball_box.call()
	var hidden := not box.has_area() or not Rect2(Vector2.ZERO, size).intersects(box)
	_gauge_out = 1.0 if hidden or reading.low or reading.unhurt < STAY_S else 0.0
	if reading.reduced or _fresh:
		_fresh = false
		_swing.jump(_gauge_out)
	if _gauge_out > 0.0 or gauge.visible:
		gauge.show_reading(reading)
		gauge.pivot_offset = Vector2(gauge.size.x * 0.5, gauge.size.y * 1.9)
		gauge.position = Vector2(EDGE, size.y - EDGE - gauge.size.y)


# The last lamp is larger, burns red and gives out with the gauge's own.
func _step_lamps(reading: Reading) -> void:
	var lit := maxi(1, ceili(clampf(reading.shutter.at, 0.0, 1.0) * LAMPS - 0.05))
	var dip := reading.low and GaugeFace.lamp_of(reading) < 0.45
	var now := lit * 4 + int(reading.low) * 2 + int(dip)
	if now == _lamps_as:
		return
	_lamps_as = now
	_rail_mat.set_shader_parameter("lit_lamps", float(lit))
	_rail_mat.set_shader_parameter("low", 1.0 if reading.low else 0.0)
	_rail_mat.set_shader_parameter("steady", 0.0 if dip else 1.0)


func _step_tube(reading: Reading) -> void:
	var tool := reading.focus
	_tube.visible = tool != null and reading.focus_there > 0.02
	if not _tube.visible:
		return
	var there := reading.focus_there
	_tube.position = TUBE_AT + Vector3(-0.35 * (1.0 - there), -0.25 * (1.0 - there), 0.0)
	_tube.scale = Vector3.ONE * (lerpf(0.55, 1.0, there) + 0.18 * tool.called)
	tell_tube(_tube_mat, tool)
	_tube_mat.set_shader_parameter("there", there)


# Everything the glass shows of a tool: its sign, its levels and its light, by the same answers as on the pipe.
static func tell_tube(mat: ShaderMaterial, tool: Reading.Tool) -> void:
	_show_sign(mat, ToolFace.sign_of(tool))
	var parts := mini(ToolFace.parts(tool), 4)
	var levels := Vector4.ZERO
	var whole := Vector4.ZERO
	for i in parts:
		levels[i] = ToolFace.level(tool, i)
		whole[i] = 1.0 if ToolFace.whole(tool, i) else 0.0
	mat.set_shader_parameter("parts", float(parts))
	mat.set_shader_parameter("levels", levels)
	mat.set_shader_parameter("whole", whole)
	mat.set_shader_parameter("burns", ToolFace.burn(tool))
	mat.set_shader_parameter("pulse", maxf(tool.pulse, tool.called * 0.5))
	mat.set_shader_parameter("called", tool.called)


# A material samples the whole sheet a sign is cut from, so it is told which part.
static func _show_sign(mat: ShaderMaterial, sign: Texture2D) -> void:
	var cut := sign as AtlasTexture
	mat.set_shader_parameter("sign", cut.atlas if cut != null else sign)
	mat.set_shader_parameter("sign_part", part_of(sign))


static func part_of(sign: Texture2D) -> Vector4:
	var cut := sign as AtlasTexture
	if cut == null or cut.atlas == null:
		return Vector4(0.0, 0.0, 1.0, 1.0)
	var all := cut.atlas.get_size()
	return Vector4(cut.region.position.x / all.x, cut.region.position.y / all.y, cut.region.size.x / all.x, cut.region.size.y / all.y)


# The key stands under the tool while the world asks for it, or as long as it has to be told.
func _draw_key(on: CanvasItem) -> void:
	var cam := get_viewport().get_camera_3d()
	if _reading == null or not _tube.visible or cam == null or not _mount.is_inside_tree() or _reading.focus.key < 0.02:
		return
	var foot := _tube.global_position - cam.global_basis.y * TUBE_M.y * 0.66 * _tube.scale.y
	if not cam.is_position_behind(foot):
		ToolFace.key_plate(on, _reading.focus, cam.unproject_position(foot))
