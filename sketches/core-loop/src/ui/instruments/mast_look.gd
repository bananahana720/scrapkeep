extends Control

# Look C, the signal mast: no dial and no tube. Health is the miners' cage that hangs on its rope beside a
# painted scale. Every tool is an arm on the mast: straight out, it is ready; hanging, it is spent; and it
# climbs back as the tool comes back.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")

const EDGE := Vector2(20.0, 8.0)
const HIGH := 372.0
const POST := 46.0
const WHEEL := 74.0
const CAGE := Vector2(60.0, 75.0)
const SHAFT_X := 34.0
const POST_X := 88.0
const SCALE_W := 15.0
const ARM := Vector2(140.0, 38.77)
# Where in its picture the arm turns.
const BEARING := Vector2(0.1154, 0.5)
const FIRST := 40.0
const PITCH := 47.0
const HANG := 1.02
const GROW := 0.32

var _behind := ToolFace.Layer.new(_draw_behind)
var _paint := ToolFace.Layer.new(_draw_scale)
var _front := ToolFace.Layer.new(_draw_front)
var _signs := ToolFace.Layer.new(_draw_signs)
var _light := ToolFace.Layer.new(_draw_light)
var _swing := {}
var _reading: Reading
var _sig := []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_behind.material = Kit.lit()
	_front.material = Kit.lit()
	_light.material = ToolFace.additive()
	for layer: Node in [_behind, _paint, _front, _signs, _light]:
		add_child(layer)


func rects() -> Array[Rect2]:
	return [Rect2(EDGE.x, size.y - EDGE.y - HIGH - WHEEL, POST_X + ARM.x, HIGH + WHEEL)]


func show_reading(reading: Reading, delta: float) -> void:
	_reading = reading
	var sig := ToolFace.signature(reading, size)
	sig.append_array([snappedf(reading.needle.at, 0.001), reading.cap, reading.low, reading.lost, reading.plates, reading.beds,
		snappedf(reading.gift, 0.05), snappedf(reading.shake, 0.05), snappedf(reading.crack, 0.02)])
	for tool in reading.tools:
		if not _swing.has(tool.slot):
			_swing[tool.slot] = Needle.new(2.4, 0.34)
			_swing[tool.slot].jump(HANG if tool.fit < 1.0 else INF)
		var want := 0.0 if tool.state >= Reading.READY else HANG * (1.0 - tool.fill * 0.72)
		if tool.fit < 0.55:
			want = HANG
		if reading.reduced or not is_finite(_swing[tool.slot].at):
			_swing[tool.slot].jump(want)
		else:
			_swing[tool.slot].step(want, delta)
		sig.append(snappedf(_swing[tool.slot].at, 0.002))
	if sig != _sig:
		_sig = sig
		for layer in [_behind, _paint, _front, _signs, _light]:
			layer.queue_redraw()


func _top() -> Vector2:
	return Vector2(EDGE.x, size.y - EDGE.y - HIGH)


func _cage_y() -> float:
	return lerpf(HIGH - CAGE.y * 0.5 - 6.0, WHEEL * 0.5 + CAGE.y * 0.5 + 6.0, clampf(_reading.needle.at, -0.02, 1.02))


func _draw_behind(on: CanvasItem) -> void:
	if _reading == null:
		return
	var top := _top()
	var bay := POST / 0.7
	var y := HIGH
	while y > -bay * 0.5:
		y -= bay
		Kit.part(on, "mast_mid", Rect2(top + Vector2(POST_X - POST * 0.5, y), Vector2(POST, bay + 0.5)))
	on.draw_set_transform(top + Vector2(SHAFT_X, 0.0), _reading.needle.at * 5.0)
	Kit.part(on, "mast_head", Rect2(Vector2.ONE * -WHEEL * 0.5, Vector2.ONE * WHEEL))
	on.draw_set_transform(Vector2.ZERO)


# The painted board beside the shaft: cream up to where the cage hangs, brick at the bottom.
func _draw_scale(on: CanvasItem) -> void:
	if _reading == null:
		return
	var tint := Kit.tint()
	var at := _top() + Vector2(SHAFT_X - SCALE_W * 0.5, WHEEL * 0.5)
	var long := HIGH - WHEEL * 0.5
	var cage := _cage_y() - WHEEL * 0.5
	on.draw_rect(Rect2(at - Vector2.ONE * 3.0, Vector2(SCALE_W + 6.0, long + 6.0)), Kit.PRINT_DARK)
	var full := Color(Kit.OXIDE.lightened(0.12) if _reading.low else Kit.PRINT_CREAM) * tint
	on.draw_rect(Rect2(at + Vector2(0.0, cage), Vector2(SCALE_W, long - cage)), Color(full, 1.0))
	for i in range(1, 8):
		var y := long * i / 8.0
		on.draw_rect(Rect2(at + Vector2(0.0, y), Vector2(SCALE_W * (1.0 if i % 2 == 0 else 0.55), 2.5)), Kit.PRINT_DARK if y > cage else Kit.STEEL * tint)
	on.draw_line(_top() + Vector2(SHAFT_X, 0.0), _top() + Vector2(SHAFT_X, _cage_y() - CAGE.y * 0.45), Color(Kit.STEEL * tint * 0.55, 1.0), 4.0, true)


func _arm_at(i: int) -> Vector2:
	return _top() + Vector2(POST_X, FIRST + PITCH * i)


func _draw_front(on: CanvasItem) -> void:
	if _reading == null:
		return
	var lamp := 0.9
	on.draw_set_transform(_top() + Vector2(SHAFT_X + sin(_reading.clock * 40.0) * 4.0 * _reading.shake, _cage_y()), sin(_reading.clock * 33.0) * 0.10 * _reading.shake)
	Kit.part(on, "cage", Rect2(-CAGE * 0.5, CAGE), lamp)
	on.draw_set_transform(Vector2.ZERO)
	for i in _reading.tools.size():
		var tool := _reading.tools[i]
		if tool.fit <= 0.0:
			continue
		var there := minf(1.0, tool.fit * 5.0)
		var at := _arm_at(i) + Vector2(ToolFace.drop(tool) * 60.0, 0.0) + ToolFace.jolt(tool)
		on.draw_set_transform(at, _swing[tool.slot].at)
		var arm := ARM * (1.0 + GROW * tool.called)
		Kit.part(on, "arm", Rect2(-arm * BEARING, arm), 0.0, (1.0 if tool.state >= Reading.READY else 0.72) * ToolFace.standing(tool), there)
		on.draw_set_transform(Vector2.ZERO)
		Kit.part(on, "spectacle", Rect2(at - Vector2.ONE * 15.0, Vector2.ONE * 30.0), tool.glow * 2.0 * ToolFace.standing(tool), 1.0, there)


func _draw_signs(on: CanvasItem) -> void:
	if _reading == null:
		return
	for i in _reading.tools.size():
		var tool := _reading.tools[i]
		if tool.fit <= 0.0:
			continue
		var at := _arm_at(i) + Vector2(ToolFace.drop(tool) * 60.0, 0.0) + ToolFace.jolt(tool)
		var turn: float = _swing[tool.slot].at
		var k := 1.0 + GROW * tool.called
		on.draw_set_transform(at + Vector2(58.0 * k, 0.0).rotated(turn), turn, Vector2.ONE * k)
		on.draw_texture_rect(ToolFace.sign_of(tool), Rect2(-15.0, -15.0, 30.0, 30.0), false, Kit.PRINT_DARK)
		on.draw_set_transform(Vector2.ZERO)
		ToolFace.key_plate(on, tool, at + Vector2(ARM.x * k + 6.0, 0.0))
		if tool.picked and tool.back < 0.5:
			on.draw_circle(at + Vector2(-2.0, 0.0), 17.0, Kit.PRINT_CREAM, false, 2.5, true)


func _draw_light(on: CanvasItem) -> void:
	if _reading == null:
		return
	for i in _reading.tools.size():
		var tool := _reading.tools[i]
		if tool.glow > 0.02:
			var wide := 62.0 + 30.0 * tool.pulse + 50.0 * tool.called
			on.draw_texture_rect(Kit.halo(), Rect2(_arm_at(i) - Vector2.ONE * wide * 0.5, Vector2.ONE * wide), false, Color(Kit.PHOSPHOR, 0.5 * tool.glow * tool.fit * ToolFace.standing(tool)))
