extends Control

# The single-use slot: a spring clip with a tin in it, and on the tin's label the picture of what it does. An empty
# clip holds nothing. A belt for two has a second, smaller clip beside it.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const NixieRail := preload("res://src/ui/nixie_rail.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const SLOT_SIZE := Vector2(78.0, 104.0)
const DUAL_SIZE := Vector2(132.0, 104.0)
const CLIP := 76.0
const NEXT_CLIP := 52.0
const CAP_H := 18.0
# The parts as shares of the clip: the tin, its label, and on the label the band in the item's colour over a dark field with the picture.
const TIN := Vector2(0.77, 0.923)
const LABEL := Vector2(0.56, 0.47)
const BAND := 0.06
const PICTURE := 0.42
# A new tin is pushed in from above.
const PUSHED_FROM := 16.0
const TRACK_STEPS := 30.0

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
var _track_step := -1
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
	var at := roundi(clampf(_duplicator_left / Consumables.DUPLICATOR_WINDOW_S, 0.0, 1.0) * TRACK_STEPS) if _duplicator_left > 0.0 else -1
	if at == _track_step and overload_armed == _overload_armed:
		return
	if (at >= 0) != (_track_step >= 0) or overload_armed != _overload_armed:
		_armed_picture = EquipmentMarks.for_id("consumable:duplicator_spool" if at >= 0 else "consumable:overload_fuse")
	_track_step = at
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
	return Keycap.words(Glyphs.consumable()) if showing() else PackedStringArray()


func word_colors() -> Array[Color]:
	return [NixieRail.BONE] if not drawn_words().is_empty() else []


func drawn_marks() -> bool:
	return showing() and drawn_words().is_empty()


func place(right_bottom: Vector2) -> void:
	position = right_bottom - size


func _armed() -> bool:
	return _duplicator_left > 0.0 or _overload_armed


func _clips() -> int:
	return maxi(_capacity, _held.size())


func _fit() -> void:
	var want := DUAL_SIZE if _clips() > 1 else SLOT_SIZE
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


func _clip_box(i: int) -> Rect2:
	if i == 0:
		return Rect2((SLOT_SIZE.x - CLIP) * 0.5, 0.0, CLIP, CLIP)
	return Rect2(SLOT_SIZE.x + 2.0, CLIP - NEXT_CLIP, NEXT_CLIP, NEXT_CLIP)


func _tin_middle(i: int) -> Vector2:
	return _clip_box(i).get_center() + Vector2(0.0, -PUSHED_FROM * _push.at if i == 0 else 0.0)


func _draw_metal(on: CanvasItem) -> void:
	for i in _clips():
		var box := _clip_box(i)
		Kit.part(on, "clip", box)
		if i < _held.size():
			var tin := TIN * box.size.x
			Kit.part(on, "cartridge", Rect2(_tin_middle(i) - tin * 0.5, tin))


func _draw() -> void:
	if not showing():
		return
	var day := Kit.tint().lerp(Color.WHITE, 0.45)
	for i in _held.size():
		var wide := _clip_box(i).size.x
		var label := LABEL * wide
		var from := _tin_middle(i) - label * 0.5
		var tall := BAND * wide
		draw_rect(Rect2(from, Vector2(label.x, tall)), Consumables.color_of(_held[i]) * day)
		# The pictures are drawn for a dark ground.
		draw_rect(Rect2(from + Vector2(0.0, tall), label - Vector2(0.0, tall)), Kit.ENAMEL_BLACK * day)
		var side := PICTURE * wide
		var mid := from + Vector2(label.x * 0.5, tall + (label.y - tall) * 0.5)
		draw_texture_rect(_pictures[i], Rect2(mid - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, day)
	var box := _clip_box(0)
	if _armed():
		# Used and still at work: its picture burns in the empty clip.
		if _held.is_empty():
			var side := box.size.x * 0.5
			draw_texture_rect(_armed_picture, Rect2(box.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Kit.PHOSPHOR)
		Kit.track(self, Rect2(box.position.x + 8.0, box.end.y - 5.0, box.size.x - 16.0, 4.0),
			1.0 if _duplicator_left <= 0.0 else _duplicator_left / Consumables.DUPLICATOR_WINDOW_S)
	Keycap.draw(self, Vector2(box.get_center().x, box.end.y + 5.0 + Keycap.cap_height(CAP_H) * 0.5), Glyphs.consumable(), NixieRail.BONE, CAP_H)
