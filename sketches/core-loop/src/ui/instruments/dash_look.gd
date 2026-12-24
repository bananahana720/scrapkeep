extends Control

# Look A, the bolted dash: the gauge at the lower left, a riveted rail beside it, and on the rail one
# instrument for every tool the run has given.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const GaugeFace := preload("res://src/ui/instruments/gauge_face.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")

const RIM := 78.0
const EDGE := Vector2(14.0, 12.0)
const RAIL_H := 40.0
const TUBE := Vector2(62.0, 117.8)
const EYE := 74.0
const STEP := {"tube": 66.0, "eye": 78.0}
const DROP := 46.0
const GROW := 0.42

var gauge := GaugeFace.new(RIM)
var _rail := ToolFace.Layer.new(_draw_rail)
var _back := ToolFace.Layer.new(_draw_parts)
var _fire := ToolFace.Layer.new(_draw_light)
var _eyes := ToolFace.Layer.new(_draw_eyes)
var _glass := ToolFace.Layer.new(_draw_glass)
var _print := ToolFace.Layer.new(_draw_print)
var _reading: Reading
var _sig := []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_rail.material = Kit.lit()
	_back.material = Kit.lit()
	_fire.material = ToolFace.additive()
	_eyes.material = Kit.eye()
	_glass.material = Kit.sheen()
	for layer: Node in [_rail, gauge, _back, _eyes, _fire, _glass, _print]:
		add_child(layer)


func rects() -> Array[Rect2]:
	var out: Array[Rect2] = [Rect2(gauge.position, gauge.size)]
	if _reading != null and not _reading.tools.is_empty():
		out.append(Rect2(_foot().x, _foot().y - TUBE.y, _rail_length(), TUBE.y + RAIL_H))
	return out


func show_reading(reading: Reading, _delta: float) -> void:
	_reading = reading
	gauge.position = Vector2(EDGE.x - RIM * (GaugeFace.REACH - 1.0) * 0.4, size.y - EDGE.y - gauge.size.y + RIM * (GaugeFace.REACH - 1.0) * 0.4)
	gauge.rotation = 0.0 if reading.reduced else sin(reading.clock * 61.0) * 0.035 * reading.shake
	gauge.show_reading(reading)
	var sig := ToolFace.signature(reading, size)
	if sig != _sig:
		_sig = sig
		for layer in [_rail, _back, _fire, _eyes, _glass, _print]:
			layer.queue_redraw()


# Where the first tool stands on the rail.
func _foot() -> Vector2:
	return Vector2(gauge.position.x + gauge.size.x * 0.5 + RIM * 0.92, size.y - EDGE.y - RAIL_H - 22.0)


func _rail_length() -> float:
	var out := 26.0
	for tool in _reading.tools:
		out += _wide(tool)
	return out


func _wide(tool: Reading.Tool) -> float:
	return STEP[ToolFace.kind(tool)] * smoothstep(0.0, 0.35, tool.fit) * (1.0 + GROW * tool.called)


func _each(call: Callable) -> void:
	if _reading == null:
		return
	var x := _foot().x + 22.0
	for tool in _reading.tools:
		var wide := _wide(tool)
		if tool.fit > 0.0:
			call.call(tool, Vector2(x + wide * 0.5, _foot().y - ToolFace.drop(tool) * DROP) + ToolFace.jolt(tool), minf(1.0, tool.fit * 5.0))
		x += wide


func _draw_rail(on: CanvasItem) -> void:
	if _reading == null or _reading.bolted() <= 0.0:
		return
	var at := Vector2(gauge.position.x + gauge.size.x * 0.5, _foot().y - 6.0)
	var bay := RAIL_H / 0.6
	var length := _foot().x + _rail_length() - at.x
	# The rail runs out from behind the gauge: the last length is cut where it ends.
	var x := length
	Kit.part(on, "rail_end", Rect2(at + Vector2(x - bay * 0.4, 0.0), Vector2(bay * 0.8, RAIL_H)))
	x -= bay * 0.4
	while x > 0.0:
		x -= bay
		Kit.part(on, "rail_mid", Rect2(at + Vector2(x, 0.0), Vector2(bay + 0.5, RAIL_H)))


# The tool the world asks for steps forward: larger, and off the rail a little.
func _box_of(tool: Reading.Tool, foot: Vector2) -> Rect2:
	var side := (TUBE if ToolFace.kind(tool) == "tube" else Vector2.ONE * EYE) * (1.0 + GROW * tool.called)
	return Rect2(foot - Vector2(side.x * 0.5, side.y), side)


func _draw_parts(on: CanvasItem) -> void:
	_each(func(tool: Reading.Tool, foot: Vector2, there: float) -> void:
		Kit.part(on, ToolFace.kind(tool) + "_body", _box_of(tool, foot), tool.glow, ToolFace.standing(tool), there))


func _draw_light(on: CanvasItem) -> void:
	_each(func(tool: Reading.Tool, foot: Vector2, there: float) -> void:
		if ToolFace.kind(tool) == "tube":
			ToolFace.tube_light(on, tool, _box_of(tool, foot), there)
		elif tool.called > 0.02:
			ToolFace.call_light(on, tool, _box_of(tool, foot)))


func _draw_eyes(on: CanvasItem) -> void:
	_each(func(tool: Reading.Tool, foot: Vector2, there: float) -> void:
		if ToolFace.kind(tool) == "eye":
			var box := _box_of(tool, foot)
			ToolFace.eye_light(on, tool, box.get_center(), box.size.x, there))


func _draw_glass(on: CanvasItem) -> void:
	_each(func(tool: Reading.Tool, foot: Vector2, there: float) -> void:
		Kit.part(on, ToolFace.kind(tool) + "_glass", _box_of(tool, foot), 0.0, ToolFace.standing(tool), there))


func _draw_print(on: CanvasItem) -> void:
	_each(func(tool: Reading.Tool, foot: Vector2, there: float) -> void:
		if ToolFace.kind(tool) == "eye":
			var box := _box_of(tool, foot)
			ToolFace.cap_sign(on, tool, box.get_center(), box.size.x, there)
		ToolFace.key_plate(on, tool, foot + Vector2(0.0, RAIL_H * 0.5 - 5.0))
		ToolFace.pointer(on, tool, foot + Vector2(0.0, RAIL_H - 8.0)))
