extends Button

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Icons := preload("res://src/ui/icons.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const JobCard := preload("res://src/ui/job_card.gd")
const Makers := preload("res://src/ui/makers.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")
const WorldOneCards := preload("res://src/core/trees/world_one_cards.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const PageShell := preload("res://src/ui/page_shell.gd")


const KEY_H := 28.0
const SLOT := 88.0
const NOTCH := 9.0
const WIDTH := 340.0
const HEIGHT := 390.0
const SKIP_PROMPT := "Swap once"
const FOCUS_SNAP_S := 0.105
const STAMP_SNAP_S := 0.11

var node := {}
var key := ""
var depth := 1
var color := Palette.SAND
# The picture of the tool a craft turn changes, or none.
var tool_sign: Texture2D:
	set(picture):
		tool_sign = picture
		queue_redraw()
var _art := {}
var _comparisons: Array = []
var _piece := ""
var _print: Control
var _clips: Control
# What the line does to a hanging poster: how far off its place it is, and how it swings (x, y, turn).
var hang := Vector3.ZERO:
	set(value):
		if value != hang:
			hang = value
			_hang_up()
var _torn := 0.0
var _effect := ""
var _glint := 0.0
var _set_piece: Label
var _skip_prompt: ChoiceButton
var _taken := false
var _lift := 0.0
var _focus_t := 0.0
var _was_focused := false
var _stamp_t := 0.0
var _serial := 0
var _slot: StyleBox
var _backing: PageShell.PlateBacking
var _slot_plates := {}
var _plinth_plates := {}


static func snap_curve(x: float, reduced := false) -> float:
	if reduced:
		return 1.0
	var u := clampf(x, 0.0, 1.0)
	var inv := 1.0 - u
	return 1.0 - inv * inv * inv + 0.08 * sin(u * PI) * inv


func focus_lift() -> float:
	return _lift


func focus_pop_scale() -> float:
	if UiTokens.reduced_motion:
		return 1.0
	var pop := snap_curve(_lift, false) if _was_focused else _lift
	return 1.0 + 0.05 * pop


func stamp_progress() -> float:
	return _stamp_t


func _init(node_row := {}, key_id := "", class_color := Palette.SAND, node_depth := 1, world_one := false, shell := false, set_piece_table := WorldOneCards.SET_PIECE_LINES, pilot := "", offer_kind := UpgradeTree.OFFER_PAIR) -> void:
	node = node_row
	key = key_id
	color = ClassDef.screen_color(class_color)
	depth = node_depth
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	accessibility_name = String(node.get("name", ""))
	_effect = WorldOneCards.effect_line(node, world_one, shell)
	_piece = WorldOneCards.set_piece_line(node, set_piece_table, pilot)
	accessibility_description = _effect if _piece.is_empty() else "%s\n%s" % [_effect, _piece]
	if node.has("icon"):
		_art = KitArt.for_node(node_id())
	custom_minimum_size = Vector2(WIDTH, HEIGHT) if _art.is_empty() else KitArt.SIZE
	pivot_offset = custom_minimum_size * 0.5
	mouse_entered.connect(func():
		if not disabled:
			grab_focus())
	_serial = hash(String(node.get("id", node.get("name", ""))))
	add_theme_stylebox_override("normal", ClassCard.keeper_plate(Color(color, 0.7), _serial, 2))
	add_theme_stylebox_override("hover", ClassCard.keeper_plate(color, _serial, 4))
	add_theme_stylebox_override("pressed", ClassCard.keeper_plate(Palette.AMBER, _serial, 4))
	add_theme_stylebox_override("focus", ClassCard.keeper_plate(UiTokens.TEXT, _serial, 3, false))
	add_theme_stylebox_override("disabled", ClassCard.keeper_plate(Color(color, 0.3), _serial, 2))
	_slot = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, _serial + 1)
	_slot.border_width = 3.0
	_slot.bg_color = Color(_slot.bg_color, 0.0)
	_slot.fade = 0.0
	if offer_kind == UpgradeTree.OFFER_TAKE_OR_SKIP:
		_skip_prompt = ChoiceButton.new("skip", "pad_dr" if Glyphs.is_pad() else "key_2", SKIP_PROMPT)
		_skip_prompt.mouse_entered.connect(func():
			if not disabled:
				_skip_prompt.grab_focus())
		add_child(_skip_prompt)
		_skip_prompt.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_skip_prompt.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	if not _art.is_empty():
		var empty := StyleBoxEmpty.new()
		add_theme_stylebox_override("normal", empty)
		add_theme_stylebox_override("hover", empty)
		add_theme_stylebox_override("pressed", empty)
		add_theme_stylebox_override("focus", empty)
		add_theme_stylebox_override("disabled", empty)
		_comparisons = KitArt.comparisons(node, _art, world_one, shell, _piece)
		if Makers.cards != "":
			_print = JobCard.print_picture(self, KitArt.SIZE, _job())
			_clips = Control.new()
			_clips.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_clips.draw.connect(_draw_clips)
			add_child(_clips)
		return
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_top = 28.0 + SLOT + 24.0
	box.offset_left = 22.0
	box.offset_right = -22.0
	box.offset_bottom = -58.0
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.add_theme_constant_override("separation", UiTokens.GAP_S)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_backing = PageShell.attach_plate_backing(self, UiTokens.Hand.KEEPER)
	box.add_child(_text(accessibility_name, UiTokens.LABEL, color))
	box.add_child(_text(_effect, UiTokens.BODY, Palette.LEDGER_CREAM))
	_set_piece = _text(_piece, UiTokens.BODY, UiTokens.quiet(Palette.SAND))
	_set_piece.visible = _piece != ""
	box.add_child(_set_piece)


# A sentence with more words than this stands too small on a poster.
const LONG_LINE := 11

# The poster's words: one plain line, then what a hold adds, what it costs, or what a set piece brings.
const PLAIN := {
	"s_static_flutter": ["Each tap throws three sparks.", "Hold for six pulses."],
	"s_rail_lance": ["Hold, and one lance goes through them all.", "Tap for a single bolt."],
}


func _says() -> Array:
	if PLAIN.has(node_id()) and _piece.is_empty():
		return PLAIN[node_id()]
	var plain := _effect.strip_edges()
	var small: Array = _comparisons[1] if _comparisons.size() > 1 else []
	if plain.split(" ").size() > LONG_LINE:
		# The strip already tells the first thing in fewer words.
		plain = " ".join(_comparisons[0])
	elif small.size() == 1 and _piece.is_empty():
		# Words without a press or a number tell the plain line again.
		small = []
	return [plain, " ".join(small)]


func _job() -> Dictionary:
	return {"id": node_id(), "name": accessibility_name, "family": String(node.get("key", "")), "rows": _comparisons, "says": _says(), "mark": _art.mark,
		"key": KitArt.pick_key(key, has_focus() or _taken), "sign": tool_sign}


# Torn off the line: `t` runs from 0 to 1 while the poster falls and the scraps stay in the clips.
func tear(t: float) -> void:
	_torn = t
	# The scraps and the clips go with the line.
	if _clips != null:
		_clips.modulate.a = 1.0 - smoothstep(0.55, 1.0, t)
	_hang_up()


# Whether this card hangs as a poster; a row without a picture stays a plain plate.
func is_poster() -> bool:
	return _print != null


func picture_rect() -> Rect2:
	return JobCard.layout(KitArt.SIZE, _job()).picture


func _side() -> float:
	return -1.0 if get_index() % 2 == 0 else 0.8


func _poster_pose() -> Transform2D:
	var base := JobCard.pose(KitArt.SIZE, _side(), _lit(), hang)
	if _torn <= 0.0:
		return base
	var pivot := base * (KitArt.SIZE * 0.5)
	var fall := Vector2(_side() * 46.0 * _torn, JobCard.FALL * _torn * _torn - 26.0 * sin(minf(1.0, _torn * 3.0) * PI))
	return Transform2D(0.0, pivot + fall) * Transform2D(_side() * 0.30 * _torn, Vector2.ZERO) * Transform2D(0.0, -pivot) * base


func _lit() -> float:
	return maxf(_lift, 1.0 if _taken else 0.0)


func _hang_up() -> void:
	queue_redraw()
	if _clips != null:
		_clips.queue_redraw()


func _draw_clips() -> void:
	var base := JobCard.pose(KitArt.SIZE, _side(), 0.0 if _torn > 0.0 else _lit(), hang)
	if _torn > 0.0:
		JobCard.draw_scraps(_clips, KitArt.SIZE, base)
	JobCard.draw_clips(_clips, KitArt.SIZE, base)


func mark_taken() -> void:
	_taken = true
	_stamp_t = 1.0 if UiTokens.reduced_motion else 0.001
	scale = Vector2.ONE
	add_theme_stylebox_override("disabled", ClassCard.keeper_plate(Palette.AMBER, _serial, 4))
	queue_redraw()


func is_taken() -> bool:
	return _taken


func effect_text() -> String:
	return _effect


func set_piece_text() -> String:
	return _piece if set_piece_visible() else ""


func set_piece_visible() -> bool:
	return not _piece.is_empty() if not _art.is_empty() else _set_piece != null and _set_piece.visible


func swap_button() -> ChoiceButton:
	return _skip_prompt


func skip_prompt_text() -> String:
	return _skip_prompt.text if skip_prompt_visible() else ""


func skip_prompt_visible() -> bool:
	return _skip_prompt != null and _skip_prompt.visible


static func depth_rows() -> Array:
	var rows: Array = []
	var world := 1
	while true:
		var depth := UpgradeTree.depth_cap(world)
		rows.append({"world": world, "depth": depth})
		if depth == UpgradeTree.DEPTHS:
			break
		world += 1
	return rows


static func depth_sentence() -> String:
	var parts: Array = []
	for row in depth_rows():
		parts.append(("%d deep in world %d" if parts.is_empty() else "%d in world %d") % [row["depth"], row["world"]])
	return "Picks go " + ", ".join(parts) + "."


func depth_text() -> String:
	return depth_sentence()


func node_id() -> String:
	return String(node.get("id", ""))


func emblem() -> Dictionary:
	if not _art.is_empty():
		return {"rect": KitArt.SOCKET, "texture": _art.mark, "ink": _art.ink, "picture": _art.picture,
			"part": Makers.part(node_id()), "family": Makers.family(String(node.get("key", "")))}
	var icon := String(node.get("icon", ""))
	return {"rect": Rect2((size.x - SLOT) * 0.5, 28.0, SLOT, SLOT), "texture": Icons.texture(icon), "ink": Palette.SODIUM}


func drawn_words() -> PackedStringArray:
	var words := Keycap.words(KitArt.pick_key(key, has_focus() or _taken))
	if not _art.is_empty():
		words.append(accessibility_name)
		for row in _comparisons:
			words.append_array(PackedStringArray(row))
	return words


func _text(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", UiFonts.bold())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _process(delta: float) -> void:
	var focused := (is_hovered() or has_focus()) and not disabled
	if not _art.is_empty() and has_focus() and not disabled and not UiTokens.reduced_motion and not FlashGuard.on:
		_glint = fmod(_glint + delta, KitArt.GLINT_PERIOD)
		queue_redraw()
	elif _glint != 0.0:
		_glint = 0.0
		queue_redraw()
	var prev_lift := _lift
	var prev_focus := _focus_t
	var prev_stamp := _stamp_t
	var prev_was := _was_focused
	if UiTokens.reduced_motion:
		_lift = 1.0 if focused else 0.0
		_focus_t = 1.0 if focused else 0.0
		if _taken:
			_stamp_t = 1.0
	else:
		var up := 1.0 if focused else 0.0
		_lift = move_toward(_lift, up, delta / FOCUS_SNAP_S)
		if focused and not _was_focused:
			_focus_t = 0.0
		_focus_t = minf(_focus_t + delta / FOCUS_SNAP_S, 1.0) if focused else 0.0
		if _taken and _stamp_t < 1.0:
			_stamp_t = minf(_stamp_t + delta / STAMP_SNAP_S, 1.0)
	_was_focused = focused
	if not is_equal_approx(_lift, prev_lift) or not is_equal_approx(_focus_t, prev_focus) or not is_equal_approx(_stamp_t, prev_stamp) or _was_focused != prev_was:
		if _backing != null:
			_backing.sync()
		queue_redraw()


func _draw() -> void:
	if not _art.is_empty():
		var lit := has_focus() or _taken
		if Makers.cards != "":
			var pose := _poster_pose()
			var gone := smoothstep(0.62, 1.0, _torn)
			self_modulate.a = 1.0 - gone
			JobCard.draw(self, KitArt.SIZE, _job(), pose, _lit())
			if _print != null:
				_print.rotation = pose.get_rotation()
				_print.scale = pose.get_scale()
				_print.position = pose * (_print.get_meta(&"at") as Vector2)
				_print.visible = _torn <= 0.0
			if _clips != null:
				_clips.queue_redraw()
			return
		var breath := 0.0 if UiTokens.reduced_motion or FlashGuard.on else sin(_glint * TAU / KitArt.GLINT_PERIOD)
		KitArt.draw_face(self, _art, node, _comparisons, key, lit, _lift, breath, tool_sign)
		if _glint > 0.0:
			draw_set_transform_matrix(KitArt.focus_transform(lit, _lift))
			KitArt.glint(self, _art, _glint)
			draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	var rm := UiTokens.reduced_motion
	var focused := (is_hovered() or has_focus()) and not disabled
	var rim_pop := 0.0 if rm or not focused else (1.0 - _focus_t)
	var accent := Palette.AMBER if _taken else (Palette.AMBER.lerp(color, 0.35) if focused else color).lerp(Color.WHITE, 0.25 * rim_pop)
	var bar_alpha := 1.0 if _taken or not disabled else 0.35
	draw_rect(Rect2(18.0, 10.0, size.x - 36.0, 4.0), Color(accent, bar_alpha))
	var lift_px := 0.0 if rm else 6.0 * snap_curve(_lift, false)
	var slot_side := SLOT * focus_pop_scale()
	var centre := Vector2(size.x * 0.5, 28.0 + SLOT * 0.5 - lift_px)
	var rect := Rect2(centre - Vector2(slot_side, slot_side) * 0.5, Vector2(slot_side, slot_side))
	draw_line(Vector2(18.0, centre.y), Vector2(rect.position.x - 4.0, centre.y), Color(accent if focused or _taken else Palette.COPPER, 0.65), 2.5)
	draw_line(Vector2(rect.end.x + 4.0, centre.y), Vector2(size.x - 18.0, centre.y), Color(accent if focused or _taken else Palette.COPPER, 0.65), 2.5)
	var slot_key := "active" if focused or _taken else "normal"
	if not _slot_plates.has(slot_key):
		_slot_plates[slot_key] = PageShell.hand_nine_patch(UiTokens.Hand.KEEPER, UiTokens.GAP_XS, UiTokens.GAP_XS,
			Color(1.22, 1.12, 0.94, 1.0) if slot_key == "active" else Color.WHITE)
	PageShell.draw_plate_box(self, _slot_plates[slot_key], rect)
	_slot.border_color = accent if _lift > 0.35 or _taken else Palette.SAND
	var icon_id := String(node.get("icon", ""))
	var inset := rect.grow(-14.0)
	draw_texture_rect(Icons.texture(icon_id), inset, false, Icons.tint(icon_id, color))
	for i in depth:
		var x := rect.position.x + rect.size.x * 0.5 + (float(i) - (depth - 1) * 0.5) * (NOTCH + 4.0)
		draw_rect(Rect2(x - NOTCH * 0.5, rect.position.y - 5.0, NOTCH, 8.0), Palette.CHARCOAL)
		draw_rect(Rect2(x - NOTCH * 0.5 + 1.5, rect.position.y - 3.5, NOTCH - 3.0, 5.0), color)
	var rule_y := 28.0 + SLOT + 14.0
	draw_line(Vector2(24.0, rule_y), Vector2(size.x - 24.0, rule_y), Color(accent if focused or _taken else Palette.COPPER, 0.7 if focused or _taken else 0.4), 1.5)
	var plinth := Rect2(Vector2(size.x * 0.5 - 58.0, size.y - 46.0), Vector2(116.0, 34.0))
	var plinth_key := "active" if focused or _taken else "normal"
	if not _plinth_plates.has(plinth_key):
		_plinth_plates[plinth_key] = PageShell.button_nine_patch(UiTokens.Hand.KEEPER, plinth_key, UiTokens.GAP_S, UiTokens.GAP_S, UiTokens.GAP_XS, UiTokens.GAP_XS)
	PageShell.draw_plate_box(self, _plinth_plates[plinth_key], plinth)
	if focused or _taken:
		draw_line(Vector2(plinth.position.x + 18.0, plinth.position.y + 3.0), Vector2(plinth.end.x - 18.0, plinth.position.y + 3.0), Color(Palette.AMBER, 0.85), 1.8)
		draw_line(Vector2(plinth.position.x + 18.0, plinth.end.y - 3.0), Vector2(plinth.end.x - 18.0, plinth.end.y - 3.0), Color(Palette.AMBER, 0.85), 1.8)
	var bright := UiTokens.TEXT if focused else Palette.SAND
	Keycap.draw(self, plinth.get_center(), KitArt.pick_key(key, has_focus() or _taken), bright, KEY_H - 4.0)
	if _taken:
		var badge := Vector2(size.x - 28.0, 30.0)
		var sc := 1.0 if rm else lerpf(1.24, 1.0, snap_curve(_stamp_t, false))
		var r := 13.0 * sc
		draw_circle(badge, r, Palette.AMBER)
		draw_arc(badge, r, 0.0, TAU, 24, Palette.CHARCOAL, 2.0, true)
		var pts := PackedVector2Array([badge + Vector2(-5.5, 0.5) * sc, badge + Vector2(-1.5, 4.5) * sc, badge + Vector2(6.0, -4.5) * sc])
		draw_polyline(pts, Palette.CHARCOAL, 2.8, true)
