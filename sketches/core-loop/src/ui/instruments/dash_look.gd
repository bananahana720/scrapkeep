extends Control

# The dash: the gauge at the lower left, and from its own pipe hangs one instrument for every tool the
# run has given. The next socket stays empty until something is found that fits it.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const GaugeFace := preload("res://src/ui/instruments/gauge_face.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")

const RIM := 63.0
const EDGE := Vector2(10.0, 10.0)
# The pipe over the lower edge, and one of its sockets.
const PIPE_UP := 150.0
const PIPE := 44.0
const SOCKET := Vector2(44.0, 40.5)
const MOUTH := 17.0
const TUBE := Vector2(54.0, 102.6)
const EYE := 71.0
const STEP := {"tube": 55.0, "eye": 62.0}
const SOCKETS := 6
const RISE := 70.0
const GROW := 0.55


# One instrument on its socket. It swings as a whole, so a ride redraws nothing.
class Hanger extends Node2D:
	var tool: Reading.Tool
	# How much of a rattle reaches it.
	var loose := 0.05
	var _back := ToolFace.Layer.new(_draw_body)
	var _eye := ToolFace.Layer.new(_draw_eye)
	var _fire := ToolFace.Layer.new(_draw_fire)
	var _glass := ToolFace.Layer.new(_draw_glass)
	var _print := ToolFace.Layer.new(_draw_print)
	var _sig := []
	var _aside: Reading.Tool

	func _init() -> void:
		_back.material = Kit.lit()
		_eye.material = Kit.eye()
		_fire.material = ToolFace.additive()
		_glass.material = Kit.sheen()
		for layer: Node in [_back, _eye, _fire, _glass, _print]:
			add_child(layer)

	func follow(of: Reading.Tool, answers: bool, key_elsewhere: bool) -> void:
		tool = of
		if not answers:
			if _aside == null:
				_aside = Reading.Tool.new()
			of.stood_back(_aside, key_elsewhere)
			tool = _aside
		var sig := ToolFace.mark(tool)
		if sig != _sig:
			_sig = sig
			for layer: CanvasItem in [_back, _eye, _fire, _glass, _print]:
				layer.queue_redraw()

	func is_eye() -> bool:
		return ToolFace.kind(tool) == "eye"

	# It hangs under the origin. The one the world asks for grows, and grows upward, over the pipe.
	func box() -> Rect2:
		var plain := Vector2.ONE * EYE if is_eye() else TUBE
		var side := plain * (1.0 + GROW * tool.called)
		side.x *= ToolFace.turned(tool)
		return Rect2(-side.x * 0.5, plain.y - side.y + ToolFace.rise(tool) * RISE, side.x, side.y)

	func there() -> float:
		return minf(1.0, tool.fit * 6.0)

	func _draw_body(on: CanvasItem) -> void:
		if tool.fit > 0.0:
			Kit.part(on, "eye_body" if is_eye() else "tube_body", box(), tool.glow * Reading.filament(tool.warm), ToolFace.standing(tool), there())

	func _draw_eye(on: CanvasItem) -> void:
		if tool.fit > 0.0 and is_eye():
			ToolFace.eye_light(on, tool, box().get_center(), box().size.y, there())

	func _draw_fire(on: CanvasItem) -> void:
		if tool.fit < Reading.SEATED:
			return
		if not is_eye():
			ToolFace.tube_light(on, tool, box(), there())
		if tool.called > 0.02:
			ToolFace.call_light(on, tool, box())

	func _draw_glass(on: CanvasItem) -> void:
		if tool.fit > 0.0:
			Kit.glass(on, "eye_glass" if is_eye() else "tube_glass", box(), ToolFace.standing(tool), there(), not is_eye())

	func _draw_print(on: CanvasItem) -> void:
		if tool.fit < Reading.SEATED:
			return
		var at := box()
		if is_eye():
			ToolFace.cap_sign(on, tool, at.get_center(), at.size.y, there())
		ToolFace.cradle(on, tool, at)
		ToolFace.number_print(on, tool, Vector2(0.0, at.end.y + 15.0))
		ToolFace.key_plate(on, tool, Vector2(0.0, at.end.y + 15.0))


var gauge := GaugeFace.new(RIM)
# Off where another instrument gives the answer when the world asks for a tool.
var answers := true
# On while a set piece has the stage: the pipe stays, what hangs from it is gone.
var put_away := false:
	set(value):
		put_away = value
		_hang(_pipe.visible)
var _board := Control.new()
var _pipe := ToolFace.Layer.new(_draw_pipe)
var _hangers := {}
var _long := Needle.new(2.4, 0.8)
var _want := 0.0
var _reading: Reading
var _sig := []
var _fresh := true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pipe.material = Kit.lit()
	add_child(_board)
	_board.add_child(_pipe)
	_board.add_child(gauge)


func rects() -> Array[Rect2]:
	var out: Array[Rect2] = [Rect2(gauge.position, gauge.size)]
	if _reading != null:
		out.append(tools_rect())
	return out


func tools_rect() -> Rect2:
	return Rect2(_first(), size.y - PIPE_UP - 12.0, _long.at, PIPE_UP + 12.0)


func show_reading(reading: Reading, _delta: float) -> void:
	_reading = reading
	_with_tools(true)
	gauge.position = Vector2(EDGE.x, size.y - EDGE.y - gauge.size.y)
	gauge.show_reading(reading)
	_board.pivot_offset = gauge.position + gauge.size * 0.5
	var seen := {}
	var x := _first()
	for tool in reading.tools:
		seen[tool.slot] = true
		var hanger: Hanger = _hangers.get(tool.slot)
		if hanger == null:
			hanger = Hanger.new()
			_hangers[tool.slot] = hanger
			hanger.visible = not put_away
			_board.add_child(hanger)
		var wide: float = STEP[ToolFace.kind(tool)]
		hanger.position = Vector2(x + wide * 0.5, size.y - PIPE_UP + MOUTH) + ToolFace.jolt(tool)
		hanger.loose = 0.05 + 0.012 * (int(x) % 5)
		hanger.z_index = 1 if answers and tool.called > 0.05 else 0
		hanger.follow(tool, answers, tool == reading.focus and reading.focus_there > 0.05)
		x += wide
	for slot: String in _hangers.keys():
		if not seen.has(slot):
			_hangers[slot].queue_free()
			_hangers.erase(slot)
	_want = x - _first() + (STEP["tube"] if reading.tools.size() < SOCKETS else 0.0)
	if _fresh or reading.reduced:
		_fresh = false
		_long.jump(_want)
	_draw_pipe_anew()


# What rides on springs, for every frame. After a blow the whole board rattles on its screws.
func swing(reading: Reading, delta: float) -> void:
	gauge.swing(reading)
	# A Control that is turned by a hair is drawn anew all the same.
	var knock := reading.rattle.at if absf(reading.rattle.at) > 0.01 else 0.0
	_board.position = Vector2(knock * 2.4, -absf(knock) * 1.6)
	_board.rotation = knock * 0.012
	for hanger: Hanger in _hangers.values():
		hanger.rotation = reading.sway.at + knock * hanger.loose
	if delta > 0.0 and not _long.still(_want):
		_long.step(_want, delta)
		_draw_pipe_anew()


# At Camp the gauge stands there without its tools; `up` is how far it has come up over the edge.
func alone(reading: Reading, up: float) -> void:
	gauge.position = Vector2(EDGE.x, size.y - EDGE.y - gauge.size.y)
	gauge.show_reading(reading)
	_board.position = Vector2(0.0, (1.0 - up) * (gauge.size.y + EDGE.y * 2.0))
	_board.rotation = 0.0
	_with_tools(false)


func _with_tools(on: bool) -> void:
	if _pipe.visible != on:
		_pipe.visible = on
		_hang(on)


func _hang(on: bool) -> void:
	for hanger: Hanger in _hangers.values():
		hanger.visible = on and not put_away


func _draw_pipe_anew() -> void:
	var sig := [size, snappedf(_long.at, 0.25), _hangers.keys(), snappedf(_reading.wake, 0.02)]
	if sig != _sig:
		_sig = sig
		_pipe.queue_redraw()


func _first() -> float:
	return EDGE.x + gauge.size.x + 2.0


func _draw_pipe(on: CanvasItem) -> void:
	if _reading == null:
		return
	var y := size.y - PIPE_UP
	var from := gauge.position.x + gauge.size.x * 0.5
	var to := _first() + _long.at
	var bright := _reading.wake
	Kit.part(on, "pipe_mid", Rect2(from, y - PIPE * 0.25, to - from, PIPE * 0.5), 0.0, bright)
	Kit.part(on, "pipe_end", Rect2(to - PIPE * 0.3, y - PIPE * 0.25, PIPE * 0.6, PIPE * 0.5), 0.0, bright)
	var x := _first()
	for tool in _reading.tools:
		var wide: float = STEP[ToolFace.kind(tool)]
		_draw_socket(on, x + wide * 0.5, y, to, bright)
		x += wide
	if _reading.tools.size() < SOCKETS:
		_draw_socket(on, x + STEP["tube"] * 0.5, y, to, bright)


func _draw_socket(on: CanvasItem, x: float, y: float, to: float, bright: float) -> void:
	if x + SOCKET.x * 0.4 <= to:
		Kit.part(on, "pipe_socket", Rect2(Vector2(x - SOCKET.x * 0.5, y - 8.8), SOCKET), 0.0, bright)
