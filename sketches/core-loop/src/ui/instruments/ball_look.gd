extends Control

# Look B, on the ball: five lamps up the left side of the ring for the hull, and on the right the one tool of
# the moment, large. The rest is off. The gauge swings in at the corner while the ball is hurt or out of sight.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const GaugeFace := preload("res://src/ui/instruments/gauge_face.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const LAMP_SHADER := preload("res://assets/shaders/instrument_lamp_3d.gdshader")
const TOOL_SHADER := preload("res://assets/shaders/instrument_tool_3d.gdshader")

const RIM := 62.0
const EDGE := 12.0
const STAY_S := 2.6
# Metres from the middle of the ball: the tool stands beside the shell, never before the pilot.
const TUBE_M := Vector2(0.60, 1.14)
const TUBE_AT := Vector3(1.60, -0.74, 0.35)
# The lamps climb the ring's left side, one for every fifth of the hull.
const LAMPS := 5
const LAMP_OUT := 1.24
const LAMP_FROM := 226.0
const LAMP_STEP := 15.5
const LAMP_Z := 0.40
const LAMP_M := 0.13
const LAMP_LAST := 1.55
const LAMP_ON := Color("fff0c8")
const LAMP_LOW := Color("ff2a12")

# With a dash in the corner no gauge has to swing in.
var corner := true
var gauge := GaugeFace.new(RIM)
# The ring that turns with the aim, and the ball as it is drawn.
var _ring := Callable()
var _ball_box := Callable()
var _mount := Node3D.new()
var _tube := MeshInstance3D.new()
var _tube_mat := ShaderMaterial.new()
var _lamps: Array[MeshInstance3D] = []
var _burning := _bulb(LAMP_ON, 1.0)
var _alarm := _bulb(LAMP_LOW, 1.5)
var _out := _bulb(LAMP_ON, 0.0)
var _swing := Needle.new(1.9, 0.62)
var _keys := ToolFace.Layer.new(_draw_key)
var _reading: Reading
var _fresh := true
var _gauge_out := 0.0
var _lamps_as := []
var _key_drawn := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gauge)
	add_child(_keys)
	_mount.name = "BallInstruments"
	var card := QuadMesh.new()
	card.size = TUBE_M
	_tube.mesh = card
	_tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tube_mat.shader = TOOL_SHADER
	_tube_mat.render_priority = 20
	_tube_mat.set_shader_parameter("body", Kit.texture("tube_body"))
	_tube_mat.set_shader_parameter("glass", Kit.texture("tube_glass"))
	_tube.material_override = _tube_mat
	_mount.add_child(_tube)
	Kit.follow_light(_tube_mat)
	var ball := SphereMesh.new()
	ball.radius = LAMP_M
	ball.height = LAMP_M * 2.0
	ball.radial_segments = 16
	ball.rings = 8
	for i in LAMPS:
		var lamp := MeshInstance3D.new()
		var turn := deg_to_rad(LAMP_FROM - i * LAMP_STEP)
		lamp.mesh = ball
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.position = Vector3(cos(turn) * LAMP_OUT, sin(turn) * LAMP_OUT, LAMP_Z)
		_mount.add_child(lamp)
		_lamps.append(lamp)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for mat: ShaderMaterial in [_tube_mat, _burning, _alarm, _out]:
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
	_step_lamps(reading)
	_step_tube(reading)
	_call_gauge(reading)


# What rides on springs, for every frame, and the key plate, which follows the ball over the screen.
func swing(reading: Reading, delta: float) -> void:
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
	var dip := GaugeFace.lamp_of(reading) < 0.45
	var now := [lit, reading.low, reading.low and dip]
	if now == _lamps_as:
		return
	_lamps_as = now
	for i in LAMPS:
		var on := i < lit and not (reading.low and dip)
		_lamps[i].material_override = _out if not on else _alarm if reading.low else _burning
		_lamps[i].scale = Vector3.ONE * (LAMP_LAST if reading.low and i < lit else 1.0)


func _step_tube(reading: Reading) -> void:
	var tool := reading.focus
	_tube.visible = tool != null and reading.focus_there > 0.02
	if not _tube.visible:
		return
	var there := reading.focus_there
	_tube.position = TUBE_AT + Vector3(-0.35 * (1.0 - there), -0.25 * (1.0 - there), 0.0)
	_tube.scale = Vector3.ONE * (lerpf(0.55, 1.0, there) + 0.18 * tool.called)
	_show_sign(ToolFace.sign_of(tool))
	_tube_mat.set_shader_parameter("fill", tool.fill)
	_tube_mat.set_shader_parameter("glow", tool.glow)
	_tube_mat.set_shader_parameter("pulse", maxf(tool.pulse, tool.called * 0.5))
	_tube_mat.set_shader_parameter("there", there)
	_tube_mat.set_shader_parameter("called", tool.called)


# A material samples the whole sheet a sign is cut from, so it is told which part.
func _show_sign(sign: Texture2D) -> void:
	var cut := sign as AtlasTexture
	_tube_mat.set_shader_parameter("sign", cut.atlas if cut != null else sign)
	_tube_mat.set_shader_parameter("sign_part", part_of(sign))


static func part_of(sign: Texture2D) -> Vector4:
	var cut := sign as AtlasTexture
	if cut == null or cut.atlas == null:
		return Vector4(0.0, 0.0, 1.0, 1.0)
	var all := cut.atlas.get_size()
	return Vector4(cut.region.position.x / all.x, cut.region.position.y / all.y, cut.region.size.x / all.x, cut.region.size.y / all.y)


static func _bulb(ink: Color, burn: float) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = LAMP_SHADER
	out.render_priority = 20
	out.set_shader_parameter("ink", ink.srgb_to_linear())
	out.set_shader_parameter("burn", burn)
	Kit.follow_light(out)
	return out


# The key stands under the tool while the world asks for it, or as long as it has to be told.
func _draw_key(on: CanvasItem) -> void:
	var cam := get_viewport().get_camera_3d()
	if _reading == null or not _tube.visible or cam == null or not _mount.is_inside_tree() or _reading.focus.key < 0.02:
		return
	var foot := _tube.global_position - cam.global_basis.y * TUBE_M.y * 0.66 * _tube.scale.y
	if not cam.is_position_behind(foot):
		ToolFace.key_plate(on, _reading.focus, cam.unproject_position(foot))
