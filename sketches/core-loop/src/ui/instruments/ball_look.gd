extends Control

# Look B, on the ball: the gauge hangs on the back of the weapon ring and every tool stands beside it as a
# tube. The screen stays empty; one gauge swings in at the corner while the ball is hurt or out of sight.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const GaugeFace := preload("res://src/ui/instruments/gauge_face.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const GAUGE_SHADER := preload("res://assets/shaders/instrument_gauge_3d.gdshader")
const LAMP_SHADER := preload("res://assets/shaders/instrument_lamp_3d.gdshader")
const TOOL_SHADER := preload("res://assets/shaders/instrument_tool_3d.gdshader")

const RIM := 62.0
const EDGE := 14.0
const STAY_S := 2.6
# Metres: half the gauge with its armour, the size of a tube, how far from the middle of the ball they sit.
const GAUGE_M := 1.02
const TUBE_M := Vector2(0.36, 0.684)
const OUT_M := 1.16
const LEAN := -0.34
const TUBE_AT := [-54.0, 54.0, -74.0, 74.0, -80.0, 80.0, -84.0, 84.0]
# Every further pair stands further out, so that no tube hides behind the shell.
const PAIR_OUT := 0.36
# Where the called tube stands, clear of the gauge.
const CALLED_AT := 52.0
# Five lamps over the gauge, one for every fifth of the hull: to be counted from far off.
const LAMPS := 5
const LAMP_STEP := 13.0
const LAMP_Y := 0.40
const LAMP_M := 0.075
const LAMP_ON := Color("fff0c8")
const LAMP_LOW := Color("ff3a1e")

var gauge := GaugeFace.new(RIM)
# The ring that turns with the aim, and the ball as it is drawn.
var ring := Callable()
var ball_box := Callable()
var _mount := Node3D.new()
var _dial := MeshInstance3D.new()
var _tubes := {}
var _lamps: Array[MeshInstance3D] = []
var _burning: ShaderMaterial = _lamp_glass(LAMP_ON, 1.0)
var _alarm: ShaderMaterial = _lamp_glass(LAMP_LOW, 1.3)
var _out: ShaderMaterial = _lamp_glass(LAMP_ON, 0.0)
var _swing := Needle.new(1.9, 0.62)
var _keys := ToolFace.Layer.new(_draw_keys)
var _reading: Reading
var _fresh := true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gauge)
	add_child(_keys)
	_mount.name = "BallInstruments"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * GAUGE_M
	_dial.mesh = quad
	_dial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = GAUGE_SHADER
	GaugeFace.fit_textures(mat)
	_dial.material_override = mat
	_dial.position = Vector3(0.0, -0.22, OUT_M)
	_dial.rotation.x = LEAN
	_mount.add_child(_dial)
	Kit.follow_light(mat)
	var bulb := SphereMesh.new()
	bulb.radius = LAMP_M
	bulb.height = LAMP_M * 2.0
	bulb.radial_segments = 12
	bulb.rings = 6
	for i in LAMPS:
		var lamp := MeshInstance3D.new()
		var turn := deg_to_rad((i - (LAMPS - 1) * 0.5) * LAMP_STEP)
		lamp.mesh = bulb
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.position = Vector3(sin(turn) * OUT_M, LAMP_Y, cos(turn) * OUT_M)
		_mount.add_child(lamp)
		_lamps.append(lamp)


static func _lamp_glass(ink: Color, burn: float) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = LAMP_SHADER
	out.set_shader_parameter("ink", ink.srgb_to_linear())
	out.set_shader_parameter("burn", burn)
	Kit.follow_light(out)
	return out


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for mat: ShaderMaterial in [_dial.material_override, _burning, _alarm, _out]:
			Kit.forget(mat)
		for slot: String in _tubes:
			Kit.forget(_tubes[slot].material_override)
		if is_instance_valid(_mount) and not _mount.is_inside_tree():
			_mount.free()


# Off the ball again while another look is on.
func take_off() -> void:
	if _mount.get_parent() != null:
		_mount.get_parent().remove_child(_mount)


func rects() -> Array[Rect2]:
	return [Rect2(gauge.position, gauge.size)] if _swing.at > 0.1 else []


func show_reading(reading: Reading, delta: float) -> void:
	_reading = reading
	var seat: Node3D = ring.call()
	if _mount.get_parent() != seat:
		take_off()
		if seat != null:
			seat.add_child(_mount)
	GaugeFace.tell(_dial.material_override, reading)
	_step_tubes(reading)
	_step_lamps(reading)
	var box: Rect2 = ball_box.call()
	var hidden := not box.has_area() or not Rect2(Vector2.ZERO, size).intersects(box)
	var out := 1.0 if hidden or reading.low or reading.unhurt < STAY_S else 0.0
	if reading.reduced or _fresh:
		_fresh = false
		_swing.jump(out)
	else:
		_swing.step(out, delta)
	gauge.visible = _swing.at > 0.01
	if gauge.visible:
		gauge.show_reading(reading)
		gauge.pivot_offset = Vector2(gauge.size.x * 0.5, gauge.size.y * 1.9)
		gauge.position = Vector2(EDGE, size.y - EDGE - gauge.size.y)
		gauge.rotation = -1.7 * (1.0 - _swing.at)
	_keys.queue_redraw()


# The last lamp burns red and gives out with the gauge's own.
func _step_lamps(reading: Reading) -> void:
	var lit := ceili(clampf(reading.shutter.at, 0.0, 1.0) * LAMPS - 0.05)
	var dip := GaugeFace.lamp_of(reading) < 0.45
	for i in LAMPS:
		var on := i < lit and not (reading.low and dip)
		_lamps[i].material_override = _out if not on else _alarm if reading.low else _burning


func _step_tubes(reading: Reading) -> void:
	var seen := {}
	for i in mini(reading.tools.size(), TUBE_AT.size()):
		var tool := reading.tools[i]
		seen[tool.slot] = true
		if not _tubes.has(tool.slot):
			_tubes[tool.slot] = _tube()
		var tube: MeshInstance3D = _tubes[tool.slot]
		var mat: ShaderMaterial = tube.material_override
		var turn := deg_to_rad(lerpf(TUBE_AT[i], signf(TUBE_AT[i]) * CALLED_AT, tool.called))
		var far := OUT_M + PAIR_OUT * (i / 2) * (1.0 - tool.called) + ToolFace.drop(tool) * 0.5
		tube.position = Vector3(sin(turn) * far, 0.18 + ToolFace.drop(tool) * 0.4, cos(turn) * far)
		tube.rotation = Vector3(LEAN, 0.0, 0.0)
		tube.scale = Vector3.ONE * (1.0 + 0.7 * tool.called)
		tube.visible = tool.fit > 0.0
		mat.set_shader_parameter("standing", ToolFace.standing(tool))
		mat.set_shader_parameter("sign", ToolFace.sign_of(tool))
		mat.set_shader_parameter("fill", tool.fill)
		mat.set_shader_parameter("glow", tool.glow * ToolFace.standing(tool))
		mat.set_shader_parameter("pulse", tool.pulse)
	for slot: String in _tubes.keys():
		if not seen.has(slot):
			Kit.forget(_tubes[slot].material_override)
			_tubes[slot].queue_free()
			_tubes.erase(slot)


func _tube() -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = TUBE_M
	out.mesh = quad
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = TOOL_SHADER
	mat.set_shader_parameter("body", Kit.texture("tube_body"))
	mat.set_shader_parameter("glass", Kit.texture("tube_glass"))
	out.material_override = mat
	Kit.follow_light(mat)
	_mount.add_child(out)
	return out


# The key of a tool stands under its tube, for as long as it has to be told.
func _draw_keys(on: CanvasItem) -> void:
	var cam := get_viewport().get_camera_3d()
	if _reading == null or cam == null or not _mount.is_inside_tree():
		return
	for tool in _reading.tools:
		var tube: MeshInstance3D = _tubes.get(tool.slot)
		if tube == null or tool.key < 0.02:
			continue
		var foot := tube.global_position - cam.global_basis.y * TUBE_M.y * 0.62 * tube.scale.y
		if not cam.is_position_behind(foot):
			ToolFace.key_plate(on, tool, cam.unproject_position(foot))
