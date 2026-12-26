extends Control

# The single-use slot: a spring clip with a tin in it, and on the tin the picture of what it does. The key stands under
# it while there is something to use. A belt for two has a second clip beside it. What was used and is still at work is
# no longer in a clip: its picture hangs beside them on a tag, with a fuse that burns towards it.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const NixieRail := preload("res://src/ui/nixie_rail.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

# One unit of the baked parts, and the clips made of them.
const UNIT := 62.0
const CLIP := Vector2(1.6, 1.3) * UNIT
const TIN := Vector2(1.2, 1.2)
const NEXT := 0.74
const GAP := 4.0
const CAP_H := 18.0
const SLOT_SIZE := Vector2(100.0, 110.0)
# The tag of what is at work: its picture on the left, the fuse from there to the right.
const TAG := Vector2(132.0, 38.0)
const TAG_GAP := 4.0
const TAG_PICTURE := 32.0
const CORD_FROM := 46.0
const CORD_TO := 118.0
const CORD := 5.0
const SPARK := 9.0
const LOOSE := 6.0
const LOOSE_STEPS := 32
# A small window shrinks the whole display. The tag grows against that until it is read again, as far as two fit.
const TAG_SCREEN := 1.15
const TAG_GROWS := 1.38
# On the tin, in units: the dark field with the picture, and the picture's side.
const FIELD := Vector2(0.94, 0.88)
const PICTURE := 0.88
# The atlas leaves a rim round every picture.
const RIM := 0.06
# A new tin is pushed in from above.
const PUSHED_FROM := 16.0
# How finely the fuse burns down.
const BURN_STEPS := 72.0

var set_piece := false:
	set(value):
		if set_piece != value:
			set_piece = value
			modulate.a = NixieRail.SET_PIECE_ALPHA if value else 1.0

var _held: Array[String] = []
var _capacity := 1
var _pictures: Array[Texture2D] = []
var _duplicator_left := 0.0
var _burn_step := -1
var _overload_armed := false
var _tag_scale := 1.0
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


func _enter_tree() -> void:
	if not get_viewport().size_changed.is_connected(_fit):
		get_viewport().size_changed.connect(_fit)


func _exit_tree() -> void:
	if get_viewport().size_changed.is_connected(_fit):
		get_viewport().size_changed.disconnect(_fit)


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
	var at := roundi(clampf(_duplicator_left / Consumables.DUPLICATOR_WINDOW_S, 0.0, 1.0) * BURN_STEPS) if _duplicator_left > 0.0 else -1
	if at == _burn_step and overload_armed == _overload_armed:
		return
	_burn_step = at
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


# The clips and the tags as they stand in the slot, for a test of its room.
func clip_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for i in _clips():
		out.append(_clip_box(i))
	return out


func tag_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var rows := int(_duplicator_left > 0.0) + int(_overload_armed)
	for row in rows:
		out.append(_tag_box(row, rows))
	return out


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
	_tag_scale = tag_scale(get_viewport().get_final_transform().get_scale().y if is_inside_tree() else 1.0)
	var clips := _clips()
	var wide := 0.0 if clips == 0 else _clip_box(clips - 1).end.x
	if _armed():
		wide += TAG.x * _tag_scale + (GAP if clips > 0 else 0.0)
	var want := Vector2(maxf(wide, CLIP.x), SLOT_SIZE.y)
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


# The clips stand left, the tags right of them.
func _clip_box(i: int) -> Rect2:
	return Rect2(Vector2.ZERO, CLIP) if i == 0 else Rect2(Vector2(CLIP.x + GAP, CLIP.y * (1.0 - NEXT)), CLIP * NEXT)


# One tag stands in the middle beside the clip, two stand over each other.
func _tag_box(row: int, rows: int) -> Rect2:
	var tag := TAG * _tag_scale
	var high := tag.y * rows + TAG_GAP * (rows - 1)
	return Rect2(Vector2(size.x - tag.x, maxf(0.0, (CLIP.y - high) * 0.5) + (tag.y + TAG_GAP) * row), tag)


# `window` is how large one unit of the display is on the screen.
static func tag_scale(window: float) -> float:
	return clampf(TAG_SCREEN / maxf(window, 0.01), 1.0, TAG_GROWS)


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


func _draw() -> void:
	if not showing():
		return
	for i in _held.size():
		var field := FIELD * _unit(i)
		var middle := _tin_middle(i)
		# The pictures are drawn for a dark ground.
		draw_rect(Rect2(middle - field * 0.5, field), Kit.ENAMEL_BLACK)
		_picture(_pictures[i], middle, PICTURE * _unit(i))
	var tags := tag_rects()
	if _duplicator_left > 0.0:
		_draw_fuse(tags[0], Consumables.DUPLICATOR_SPOOL, _burn_step / BURN_STEPS)
	if _overload_armed:
		_draw_fuse(tags[-1], Consumables.OVERLOAD_FUSE, 1.0, false)
	if not _held.is_empty():
		Keycap.draw(self, Vector2(_clip_box(0).get_center().x, CLIP.y + 5.0 + Keycap.cap_height(CAP_H) * 0.5), Glyphs.consumable(), NixieRail.BONE, CAP_H)


func _picture(of: Texture2D, middle: Vector2, side: float) -> void:
	var whole := of.get_size()
	draw_texture_rect_region(of, Rect2(middle - Vector2.ONE * side * 0.5, Vector2.ONE * side), Rect2(whole * RIM, whole * (1.0 - 2.0 * RIM)))


# The fuse burns from its free end towards the picture. What waits for its moment has no time: its fuse lies loose, with
# a dark tip nobody has lit.
func _draw_fuse(box: Rect2, id: String, left: float, lit := true) -> void:
	draw_set_transform(box.position, 0.0, Vector2.ONE * _tag_scale)
	Kit.tag(self, Rect2(Vector2.ZERO, TAG))
	var y := TAG.y * 0.5
	var middle := Vector2(CORD_FROM * 0.5 + 2.0, y)
	draw_rect(Rect2(middle - Vector2.ONE * TAG_PICTURE * 0.5, Vector2.ONE * TAG_PICTURE), Kit.ENAMEL_BLACK)
	_picture(EquipmentMarks.for_id("consumable:" + id), middle, TAG_PICTURE)
	if lit:
		_draw_burning(y, clampf(left, 0.0, 1.0))
	else:
		_draw_loose(y)
	draw_set_transform(Vector2.ZERO)


func _draw_burning(y: float, left: float) -> void:
	var from := Vector2(CORD_FROM, y)
	var end := Vector2(lerpf(CORD_FROM, CORD_TO, left), y)
	draw_rect(Rect2(CORD_FROM - 2.0, y - CORD - 1.0, CORD_TO - CORD_FROM + 4.0, CORD * 2.0 + 2.0), Kit.PRINT_DARK)
	draw_line(from, end, Kit.PRINT_CREAM, CORD)
	# The twist of the cord.
	var x := from.x + 3.0
	while x < end.x - 1.0:
		draw_line(Vector2(x - 1.5, y + CORD * 0.5), Vector2(x + 1.5, y - CORD * 0.5), Kit.CARD.darkened(0.45), 1.2, true)
		x += 6.0
	var turn := 0.0 if UiTokens.reduced_motion or _burn_step % 2 == 0 else PI / 8.0
	draw_texture_rect(Kit.halo(), Rect2(end - Vector2.ONE * SPARK * 1.6, Vector2.ONE * SPARK * 3.2), false, Kit.PRINT_CREAM)
	for i in 8:
		var way := Vector2.from_angle(turn + TAU * i / 8.0)
		draw_line(end + way * 2.0, end + way * SPARK * (1.0 if i % 2 == 0 else 0.62), Color.WHITE, 1.6, true)
	draw_circle(end, 3.4, Color.WHITE, true, -1.0, true)


func _draw_loose(y: float) -> void:
	var cord := PackedVector2Array()
	for i in LOOSE_STEPS + 1:
		var along := float(i) / LOOSE_STEPS
		cord.append(Vector2(lerpf(CORD_FROM, CORD_TO - 6.0, along), y - sin(along * TAU * 2.0) * LOOSE))
	draw_polyline(cord, Kit.PRINT_DARK, 6.5, true)
	draw_polyline(cord, Kit.PRINT_CREAM.darkened(0.12), 3.4, true)
	draw_circle(cord[-1], 6.0, Kit.STEEL, true, -1.0, true)
	draw_circle(cord[-1], 4.4, Kit.PRINT_DARK, true, -1.0, true)
