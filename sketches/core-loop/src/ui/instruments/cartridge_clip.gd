extends Control

# The single-use slot: a spring clip with a tin in it, and on the tin the picture of what it does. The key stands under
# it while there is something to use. A belt for two has a second clip beside it. What was used and is still at work is
# no longer in a clip: it stands beside them as a dial that runs down.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const NixieRail := preload("res://src/ui/nixie_rail.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

# One unit of the baked parts, and the clips and the dial made of them.
const UNIT := 62.0
const CLIP := Vector2(1.6, 1.3) * UNIT
const TIN := Vector2(1.2, 1.2)
const NEXT := 0.74
const GAP := 4.0
const CAP_H := 18.0
const SLOT_SIZE := Vector2(100.0, 110.0)
const DIAL := 62.0
# On the tin, in units: the dark field with the picture, and the picture's side.
const FIELD := Vector2(0.94, 0.88)
const PICTURE := 0.88
# The atlas leaves a rim round every picture.
const RIM := 0.06
const ARC_AT := 0.375
# A new tin is pushed in from above.
const PUSHED_FROM := 16.0
const DIAL_STEPS := 60.0

var set_piece := false:
	set(value):
		if set_piece != value:
			set_piece = value
			modulate.a = NixieRail.SET_PIECE_ALPHA if value else 1.0

var _held: Array[String] = []
var _capacity := 1
var _pictures: Array[Texture2D] = []
var _armed_picture: Texture2D
var _duplicator_left := 0.0
var _dial_step := -1
var _overload_armed := false
var _push := Needle.new(4.0, 0.55)
var _metal := ToolFace.Layer.new(_draw_metal)


func _init() -> void:
	custom_minimum_size = SLOT_SIZE
	size = SLOT_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visible = false
	_metal.material = Kit.lit()
	_metal.show_behind_parent = true
	add_child(_metal)
	set_process(false)


func set_belt(held: Array, capacity: int) -> void:
	var next_cap := clampi(capacity, 1, 2)
	if held.is_empty() and _held.is_empty() and next_cap == _capacity:
		return
	var next_held: Array[String] = []
	for item in held:
		if Consumables.is_valid(String(item)):
			next_held.append(String(item))
	if next_held == _held and next_cap == _capacity:
		return
	if not next_held.is_empty() and (_held.is_empty() or next_held[0] != _held[0] or next_held.size() < _held.size()) and not UiTokens.reduced_motion:
		_push.jump(1.0)
		set_process(true)
	_held = next_held
	_capacity = next_cap
	_pictures.clear()
	for id in _held:
		_pictures.append(EquipmentMarks.for_id("consumable:" + id))
	_fit()


func set_armed(duplicator_left: float, overload_armed: bool) -> void:
	_duplicator_left = maxf(0.0, duplicator_left)
	var at := roundi(clampf(_duplicator_left / Consumables.DUPLICATOR_WINDOW_S, 0.0, 1.0) * DIAL_STEPS) if _duplicator_left > 0.0 else -1
	if at == _dial_step and overload_armed == _overload_armed:
		return
	if (at >= 0) != (_dial_step >= 0) or overload_armed != _overload_armed:
		_armed_picture = EquipmentMarks.for_id("consumable:duplicator_spool" if at >= 0 else "consumable:overload_fuse")
	_dial_step = at
	_overload_armed = overload_armed
	_fit()


func clear() -> void:
	set_belt([], 1)
	set_armed(0.0, false)


func showing() -> bool:
	return not _held.is_empty() or _armed()


func held_ids() -> Array[String]:
	return _held.duplicate()


func slot_capacity() -> int:
	return _capacity


func armed_state() -> Dictionary:
	return {"duplicator_left": _duplicator_left, "overload_armed": _overload_armed}


func piece_rect() -> Rect2:
	return Rect2(position, size) if showing() else Rect2()


func drawn_words() -> PackedStringArray:
	return Keycap.words(Glyphs.consumable()) if not _held.is_empty() else PackedStringArray()


func word_colors() -> Array[Color]:
	return [NixieRail.BONE] if not drawn_words().is_empty() else []


func drawn_marks() -> bool:
	return showing() and drawn_words().is_empty()


func place(right_bottom: Vector2) -> void:
	position = right_bottom - size


func _armed() -> bool:
	return _duplicator_left > 0.0 or _overload_armed


# No clip where nothing is held: an empty one with a key under it would promise something.
func _clips() -> int:
	return maxi(_capacity, _held.size()) if not _held.is_empty() else 0


func _fit() -> void:
	var clips := _clips()
	var wide := 0.0 if clips == 0 else _clip_box(clips - 1).end.x
	if _armed():
		wide += DIAL + (GAP if clips > 0 else 0.0)
	var want := Vector2(maxf(wide, DIAL), SLOT_SIZE.y)
	if size != want:
		custom_minimum_size = want
		size = want
	visible = showing()
	_metal.queue_redraw()
	queue_redraw()


func _process(delta: float) -> void:
	_push.step(0.0, delta)
	if _push.still(0.0):
		_push.jump(0.0)
		set_process(false)
	_metal.queue_redraw()
	queue_redraw()


# The clips stand left, the dial right of them.
func _clip_box(i: int) -> Rect2:
	return Rect2(Vector2.ZERO, CLIP) if i == 0 else Rect2(Vector2(CLIP.x + GAP, CLIP.y * (1.0 - NEXT)), CLIP * NEXT)


func _dial_box() -> Rect2:
	return Rect2(size.x - DIAL, CLIP.y - DIAL, DIAL, DIAL)


func _unit(i: int) -> float:
	return UNIT if i == 0 else UNIT * NEXT


func _tin_middle(i: int) -> Vector2:
	return _clip_box(i).get_center() + Vector2(0.0, -PUSHED_FROM * _push.at if i == 0 else 0.0)


func _draw_metal(on: CanvasItem) -> void:
	for i in _clips():
		Kit.part(on, "clip", _clip_box(i))
		if i < _held.size():
			var tin := TIN * _unit(i)
			Kit.part(on, "cartridge", Rect2(_tin_middle(i) - tin * 0.5, tin))
	if _armed():
		Kit.part(on, "eye_body", _dial_box())


func _draw() -> void:
	if not showing():
		return
	for i in _held.size():
		var field := FIELD * _unit(i)
		var middle := _tin_middle(i)
		# The pictures are drawn for a dark ground.
		draw_rect(Rect2(middle - field * 0.5, field), Kit.ENAMEL_BLACK)
		_picture(_pictures[i], middle, PICTURE * _unit(i))
	if _armed():
		_draw_dial(_dial_box())
	if not _held.is_empty():
		Keycap.draw(self, Vector2(_clip_box(0).get_center().x, CLIP.y + 5.0 + Keycap.cap_height(CAP_H) * 0.5), Glyphs.consumable(), NixieRail.BONE, CAP_H)


func _picture(of: Texture2D, middle: Vector2, side: float) -> void:
	var whole := of.get_size()
	draw_texture_rect_region(of, Rect2(middle - Vector2.ONE * side * 0.5, Vector2.ONE * side), Rect2(whole * RIM, whole * (1.0 - 2.0 * RIM)))


# A ring of light that goes out clockwise as the time runs down. What waits for its moment has no time: its ring is whole.
func _draw_dial(box: Rect2) -> void:
	var middle := box.get_center()
	var share := clampf(_duplicator_left / Consumables.DUPLICATOR_WINDOW_S, 0.0, 1.0) if _duplicator_left > 0.0 else 1.0
	var reach := box.size.x * ARC_AT
	draw_circle(middle, reach + 3.5, Kit.PRINT_DARK, true, -1.0, true)
	draw_arc(middle, reach, 0.0, TAU, 48, Color(Kit.PHOSPHOR_COLD, 0.7), 5.0, true)
	draw_arc(middle, reach, -PI * 0.5 + TAU * (1.0 - share), PI * 1.5, 48, Kit.PHOSPHOR, 5.0, true)
	_picture(_armed_picture, middle, reach * 1.35)
