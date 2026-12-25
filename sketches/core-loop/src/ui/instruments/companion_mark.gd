extends Control

# The companion's rescue: a small tin that stands on the pipe with a life ring round it. While the rescue is there the
# ring hangs on it and the lamp on its head burns. When it is spent the ring has been thrown and the lamp is out.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const SIZE := Vector2(56.0, 66.0)
const UNIT := 38.0
const TIN := Vector2(1.3, 1.7) * UNIT
# The post stands on the lower edge of the box.
const MIDDLE := Vector2(SIZE.x * 0.5, SIZE.y - TIN.y * 0.5)
const RING_SIZE := Vector2.ONE * 1.5 * UNIT
# Where the lamp stands and where the ring hangs, in units from the middle, down is more.
const LAMP := Vector2(0.0, -0.24)
const RING := Vector2(0.0, 0.03)
# The ring is lighter than any wall behind it, also in the shade: it glows a little by itself.
const RING_GLOW := 1.0
const RING_BRIGHT := 1.15
const THROW_S := 0.45
const THROW := Vector2(70.0, -150.0)
const FALL := 620.0
# How far above its place a new ring lets go.
const HUNG_FROM := 26.0
const SPENT_BRIGHT := 0.62

var _ready_now := true
var _known := false
var _thrown := INF
var _hang := Needle.new(3.4, 0.5)
var _tin := ToolFace.Layer.new(_draw_tin)
var _ring := ToolFace.Layer.new(_draw_ring)
var _glow := ToolFace.Layer.new(_draw_glow)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = SIZE
	size = SIZE
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_tin.material = Kit.lit()
	_ring.material = Kit.lit()
	_glow.material = ToolFace.additive()
	for layer: Node2D in [_tin, _ring, _glow]:
		layer.position = MIDDLE
		add_child(layer)
	set_process(false)


# `there` is whether the rescue can still be used. What the mark is first told is simply how it stands.
func show_rescue(there: bool) -> void:
	if _known and there == _ready_now:
		return
	var moves := _known and visible and not UiTokens.reduced_motion
	_known = true
	_ready_now = there
	_thrown = 0.0 if moves and not there else INF
	_hang.jump(1.0 if moves and there else 0.0)
	set_process(moves)
	_place_ring()
	_tin.queue_redraw()
	_glow.queue_redraw()


# Gone with the companion: the next one is told anew.
func forget() -> void:
	_known = false
	visible = false


func ringed() -> bool:
	return _known and _ready_now


func lamp_lit() -> bool:
	return _known and _ready_now


func _process(delta: float) -> void:
	if _ready_now:
		_hang.step(0.0, delta)
	else:
		_thrown += delta
	if _hang.still(0.0) and (_ready_now or _thrown >= THROW_S):
		_hang.jump(0.0)
		set_process(false)
	_place_ring()


func _place_ring() -> void:
	var home := MIDDLE + RING * UNIT
	_ring.visible = _ready_now or _thrown < THROW_S
	_ring.position = home + Vector2(0.0, -HUNG_FROM * _hang.at)
	_ring.rotation = 0.0
	_ring.modulate.a = 1.0
	if not _ready_now and _ring.visible:
		_ring.position = home + THROW * _thrown + Vector2(0.0, 0.5 * FALL * _thrown * _thrown)
		_ring.rotation = _thrown * 7.0
		_ring.modulate.a = 1.0 - smoothstep(0.6, 1.0, _thrown / THROW_S)


func _draw_tin(on: CanvasItem) -> void:
	Kit.part(on, "buddy", Rect2(-TIN * 0.5, TIN), 0.0, 1.0 if _ready_now else SPENT_BRIGHT)


func _draw_ring(on: CanvasItem) -> void:
	Kit.part(on, "buoy", Rect2(-RING_SIZE * 0.5, RING_SIZE), RING_GLOW, RING_BRIGHT)


func _draw_glow(on: CanvasItem) -> void:
	if not _ready_now:
		return
	var at := LAMP * UNIT
	for share: float in [1.0, 0.4]:
		var wide := UNIT * 1.1 * share
		on.draw_texture_rect(Kit.halo(), Rect2(at - Vector2.ONE * wide * 0.5, Vector2.ONE * wide), false, Color(Kit.PHOSPHOR, 0.9))
