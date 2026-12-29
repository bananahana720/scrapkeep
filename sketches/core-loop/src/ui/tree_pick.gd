extends Control

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const TreeCard := preload("res://src/ui/tree_card.gd")
const Makers := preload("res://src/ui/makers.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const KitArrival := preload("res://src/ui/kit_arrival.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const KitTransfer := preload("res://src/ui/kit_transfer.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const PickQuiet := preload("res://src/ui/pick_quiet.gd")
const BuildReadout := preload("res://src/ui/build_readout.gd")
const Parts := preload("res://src/build/parts.gd")
const Icons := preload("res://src/ui/icons.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const KeycapView := preload("res://src/ui/keycap_view.gd")


signal chosen(index: int)
signal later
signal swap_requested

const FADE_OUT := 0.16
const POP := KitTransfer.POP
const CARD_GAP := 36.0
const PART_ICONS := 6
const PART_ICON := 26.0
const TAKEN_TOAST := "%s taken"

var depth := 0
var _veil: Control
var _line: _Line
var _column: VBoxContainer
var _arrival := KitArrival.new()
var _dealing: Array = []
var _hidden: Array = []
var _taken_names: Array = []
var _taken_emblem := {}
var _offered: Array = []
var _row: HBoxContainer
var _later: ChoiceButton
var _swap: ChoiceButton
var _parts: Button
var _part_icons: HBoxContainer
var _parts_key: KeycapView
var _foot: HBoxContainer
var _tween: Tween
var _open := false
var _pad_ready := false
var _generation := 0
var _transfer := KitTransfer.new()


class _Backdrop:
	extends Control

	var anchor := Vector2.ZERO
	var glow_tex: Texture2D = null

	func _draw() -> void:
		if Makers.cards != "":
			# The place stays in sight: evening falls over it, and one lamp burns over the line.
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.040, 0.030, 0.045, 0.46))
			return
		# Warm workshop shade letting the sunlit canyon read through around the edges.
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.075, 0.085, 0.78))
		var focus := size * Vector2(0.5, 0.50)
		var base_at := anchor if anchor != Vector2.ZERO else size * Vector2(0.5, 0.78)
		if glow_tex != null:
			var wide := Vector2(size.x * 0.94, size.y * 0.98)
			draw_texture_rect(glow_tex, Rect2(focus - wide * 0.5, wide), false, Color(Palette.SODIUM, 0.28))
			var low := Vector2(size.x * 0.54, size.y * 0.6)
			draw_texture_rect(glow_tex, Rect2(base_at - low * 0.5, low), false, Color(Palette.COPPER, 0.22))
		# Subtle drafting rings & sweeping workshop light arcs compose the reward as an authored ceremony.
		var r := minf(size.x, size.y) * 0.45
		draw_arc(focus, r, 0.0, TAU, 72, Color(Palette.SODIUM, 0.24), 2.2, true)
		draw_arc(focus, r * 0.80, 0.0, TAU, 64, Color(Palette.COPPER, 0.20), 1.6, true)
		draw_arc(focus, r * 0.62, -PI * 0.75, -PI * 0.25, 32, Color(Palette.SODIUM, 0.26), 2.4, true)
		draw_arc(focus, r * 0.62, PI * 0.25, PI * 0.75, 32, Color(Palette.SODIUM, 0.22), 2.0, true)
		for i in 12:
			var a := TAU * i / 12.0 + 0.12
			draw_line(focus + Vector2.from_angle(a) * r * 0.94, focus + Vector2.from_angle(a) * r * 1.07, Color(Palette.SODIUM, 0.26), 1.8, true)
		for side in [-1.0, 1.0]:
			var fan := Vector2(size.x * 0.5 + side * r * 1.18, focus.y)
			draw_colored_polygon(PackedVector2Array([
				focus + Vector2(side * 40.0, -24.0),
				fan + Vector2(0.0, -140.0),
				fan + Vector2(0.0, 140.0),
				focus + Vector2(side * 40.0, 24.0),
			]), Color(Palette.SODIUM, 0.06))
		# Delicate lower ceremony rules flanking the footer button for unified collector framing.
		var rule_y := size.y * 0.91
		for side in [-1.0, 1.0]:
			var inner := Vector2(size.x * 0.5 + side * 96.0, rule_y)
			var outer := Vector2(size.x * 0.5 + side * 340.0, rule_y)
			draw_line(inner, outer, Color(Palette.COPPER, 0.42), 1.5, true)
			draw_colored_polygon(PackedVector2Array([
				inner + Vector2(0, -4), inner + Vector2(4, 0), inner + Vector2(0, 4), inner + Vector2(-4, 0)
			]), Color(Palette.SODIUM, 0.55))
		# Warm vertical anchor shaft linking the ball spot below to the composed reward stage.
		var shaft_w := 76.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(base_at.x - shaft_w, base_at.y),
			Vector2(base_at.x + shaft_w, base_at.y),
			Vector2(focus.x + shaft_w * 2.4, focus.y),
			Vector2(focus.x - shaft_w * 2.4, focus.y),
		]), Color(Palette.SODIUM, 0.16))


# The line the posters hang from, and the lamp over it.
class _Line:
	extends Control

	const SHADE := Vector2(168.0, 94.0)
	const SAG := 16.0

	var hung: Callable
	var glow_tex: Texture2D

	func _process(_delta: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		if Makers.cards == "":
			return
		var tops: Array = hung.call()
		if tops.is_empty():
			return
		var middle := size.x * 0.5
		var lamp := Vector2(middle, maxf(40.0, tops[0].y - 104.0))
		if glow_tex != null:
			var pool := Vector2(size.x * 0.86, size.y * 1.15)
			draw_texture_rect(glow_tex, Rect2(lamp + Vector2(-pool.x * 0.5, 20.0 - pool.y * 0.36), pool), false, Color(Makers.LAMP, 0.34))
		draw_line(Vector2(middle, 0.0), lamp, Color("15110e"), 4.0, true)
		var rope := PackedVector2Array([Vector2(-10.0, tops[0].y - 54.0)])
		for i in tops.size():
			var next: Vector2 = tops[i]
			var last := rope[-1]
			for step in range(1, 9):
				var t := step / 8.0
				rope.append(last.lerp(next, t) + Vector2(0.0, SAG * 4.0 * t * (1.0 - t)))
		var end := Vector2(size.x + 10.0, tops[-1].y - 54.0)
		var from := rope[-1]
		for step in range(1, 9):
			var t := step / 8.0
			rope.append(from.lerp(end, t) + Vector2(0.0, SAG * 4.0 * t * (1.0 - t)))
		draw_polyline(rope * Transform2D(0.0, Vector2(0.0, -3.0)), Color(0.0, 0.0, 0.0, 0.45), 7.0, true)
		draw_polyline(rope, Color("5a4630"), 6.0, true)
		draw_polyline(rope * Transform2D(0.0, Vector2(0.0, 1.4)), Color("a98a5c"), 2.0, true)
		Makers.draw(self, "shade", Rect2(lamp - Vector2(SHADE.x * 0.5, SHADE.y * 0.55), SHADE))


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_veil = _Backdrop.new()
	_veil.modulate.a = 0.0
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	_line = _Line.new()
	_line.hung = _clip_points
	_line.set_anchors_preset(Control.PRESET_FULL_RECT)
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_line)
	_column = VBoxContainer.new()
	_column.set_anchors_preset(Control.PRESET_FULL_RECT)
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_theme_constant_override("separation", UiTokens.GAP_XXL)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	_column.add_child(_arrival)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", int(CARD_GAP))
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(_row)
	_foot = HBoxContainer.new()
	_foot.alignment = BoxContainer.ALIGNMENT_CENTER
	_foot.add_theme_constant_override("separation", int(CARD_GAP))
	_foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(_foot)
	_parts = BuildReadout.new()
	_parts.text = ""
	_parts.accessibility_name = "Parts"
	_parts.tooltip_text = TreeCard.depth_sentence()
	_parts.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_parts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_part_icons = HBoxContainer.new()
	_part_icons.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_part_icons.alignment = BoxContainer.ALIGNMENT_CENTER
	_part_icons.add_theme_constant_override("separation", UiTokens.GAP_XS)
	_part_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_parts.add_child(_part_icons)
	_parts.visible = false
	_foot.add_child(_parts)
	_later = ChoiceButton.new("later", "key_esc", "Later")
	_later.set_hand(UiTokens.Hand.ROGUE)
	_later.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_later.pressed.connect(func(): later.emit())
	_later.mouse_entered.connect(func():
		if not _later.disabled:
			_later.grab_focus())
	if Makers.cards != "":
		_later.made_of("tag")
	_foot.add_child(_later)
	add_child(_transfer)


func _ready() -> void:
	set_process_input(false)
	set_process(_open)
	var host = get_parent()
	if host != null and host.get("game") != null:
		host.game.events.tree_picked.connect(_on_picked)
		host.game.events.run_started.connect(func(_id: String):
			_taken_names.clear()
			_taken_emblem = {}
			_transfer.hide())


func _process(delta: float) -> void:
	if _arrival.opening():
		_deal(delta)
	var back := "pad_b" if Glyphs.is_pad() else "key_esc"
	if _later.key != back:
		_later.set_key(back)
		if _parts_key != null:
			_parts_key.set_key(Glyphs.notes())
		if _swap != null:
			_swap.set_key("pad_dr" if Glyphs.is_pad() else "key_2")
		for card in cards():
			card.queue_redraw()


func is_open() -> bool:
	return _open


# Where the clips bite, from left to right, in this control's own space.
func _clip_points() -> Array:
	var out := []
	var mine := get_global_transform().affine_inverse()
	for card in cards():
		if card.get("hang") == null or card.size.x <= 1.0:
			continue
		var seat: Transform2D = mine * card.get_global_transform()
		for x: float in [TreeCard.JobCard.CLIP_IN, card.size.x - TreeCard.JobCard.CLIP_IN]:
			out.append(seat * (Vector2(x, -18.0) + Vector2(card.hang.x, card.hang.y)))
	return out


func prize() -> KitArrival:
	return _arrival


func cards() -> Array:
	return _row.get_children().filter(func(c): return not c.is_queued_for_deletion())


func later_button() -> Button:
	return _later


func parts_button() -> Button:
	return _parts


func read_parts() -> void:
	if _open and _parts.visible:
		_finish_deal()
		_parts.pressed.emit()


func open(class_id: String, pick_depth: int, nodes: Array, path: Array, color: Color, offer_kind := TreeCard.UpgradeTree.OFFER_PAIR) -> void:
	_generation += 1
	_open = true
	_pad_ready = false
	depth = pick_depth
	visible = true
	_offered = nodes
	_later.set_key("pad_b" if Glyphs.is_pad() else "key_esc")
	if _hidden.is_empty():
		_hidden = PickQuiet.hush(get_parent())
		_quiet_host(true)
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_swap = null
	for i in nodes.size():
		var card := TreeCard.new(nodes[i], "key_%d" % (i + 1), color, pick_depth, _world_one(), _shell(), TreeCard.WorldOneCards.SET_PIECE_LINES, class_id, offer_kind)
		var tool := CraftTurns.tool(card.node_id())
		if tool != "" and _hud() != null:
			card.tool_sign = _hud().tool_sign(tool)
		if card.swap_button() != null:
			_swap = card.swap_button()
			_swap.pressed.connect(func(): swap_requested.emit())
		card.pressed.connect(func(): chosen.emit(i))
		_row.add_child(card)
	_show_parts(pick_depth)
	_set_live(true)
	var first: Array = cards()
	if not first.is_empty():
		first[0].grab_focus()
	_play_in(first)


func _show_parts(pick_depth: int) -> void:
	_parts_key = null
	for child in _part_icons.get_children():
		_part_icons.remove_child(child)
		child.queue_free()
	var held := _held_parts()
	_parts.visible = pick_depth > 1 and not held.is_empty()
	if not _parts.visible:
		return
	_parts_key = KeycapView.new(Glyphs.notes(), Palette.SAND)
	_part_icons.add_child(_parts_key)
	for id in held.slice(0, PART_ICONS):
		var icon := EquipmentMarks.chip(id, PART_ICON)
		if icon.texture == null:
			var icon_id := Parts.icon_of(String(id))
			icon.texture = Icons.texture(icon_id)
			icon.modulate = Icons.tint(icon_id, Palette.SAND)
			icon.visible = icon.texture != null
		_part_icons.add_child(icon)
	if held.size() > PART_ICONS:
		var more := Label.new()
		more.text = "+%d" % (held.size() - PART_ICONS)
		more.add_theme_font_override("font", UiFonts.bold())
		more.add_theme_font_size_override("font_size", UiTokens.CAPTION)
		more.add_theme_color_override("font_color", Palette.SAND)
		more.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_part_icons.add_child(more)
	var width := _part_icons.get_combined_minimum_size().x + 2.0 * UiTokens.GAP_L
	_parts.custom_minimum_size = Vector2(maxf(UiTokens.TARGET, width), UiTokens.TARGET)


func _held_parts() -> Array:
	var host = get_parent()
	if host == null or host.get("game") == null or host.game.get("run") == null:
		return []
	return host.game.run.parts


func _world_one() -> bool:
	var host = get_parent()
	if host == null or host.get("game") == null:
		return false
	var game = host.game
	return game.tuning != null and game.tuning.world_one()


func _shell() -> bool:
	var host = get_parent()
	if host == null or host.get("game") == null:
		return false
	var game = host.game
	return game.tuning != null and game.tuning.option("hotwire_shell") == "on"


func _exit_tree() -> void:
	if not _hidden.is_empty():
		PickQuiet.restore(_hidden)
		_hidden = []
		_quiet_host(false)


func _quiet_host(on: bool) -> void:
	var host = get_parent()
	if host != null and host.has_method("quiet"):
		host.quiet(on)


func close(chosen_index := -1) -> void:
	if not _open:
		return
	_generation += 1
	_open = false
	_set_live(false)
	var hud = _hud()
	if hud != null and not _taken_names.is_empty():
		hud.begin_kit_confirmation(_taken_emblem.texture)
	PickQuiet.restore(_hidden)
	_quiet_host(false)
	_hidden = []
	_play_out(chosen_index)


func _on_picked(_class_id: String, node_id: String, _depth: int) -> void:
	if not _open:
		return
	for card in cards():
		if card.node_id() == node_id:
			card.mark_taken()
			_taken_names.append(String(card.node.get("name", "")))
			_taken_emblem = card.emblem()
			_taken_emblem["slot"] = String(card.node.get("key", ""))


func _hud() -> Variant:
	var host = get_parent()
	return host.game.hud if host != null and host.get("game") != null else null


func _confirm_taken() -> void:
	var names := _taken_names
	_taken_names = []
	var mark := _taken_emblem
	_taken_emblem = {}
	var hud = _hud()
	if hud == null or names.is_empty():
		return
	hud.confirm_kit(TAKEN_TOAST % ", ".join(names), mark.texture, mark.ink, mark.slot if names.size() == 1 else "")


func focused_index() -> int:
	var list := cards()
	for i in list.size():
		if list[i].has_focus():
			return i
	return -1


func step_focus(direction: int) -> void:
	var list := cards()
	if list.is_empty() or not _open:
		return
	_finish_deal()
	if _swap != null:
		if direction > 0:
			_swap.grab_focus()
		else:
			list[0].grab_focus()
		_pad_ready = true
		return
	var at := focused_index()
	var next := clampi((0 if at < 0 else at) + direction, 0, list.size() - 1)
	if at < 0:
		next = 0 if direction >= 0 else list.size() - 1
	list[next].grab_focus()
	_pad_ready = true


func confirm() -> void:
	if not _open:
		return
	if _swap != null and _swap.has_focus():
		swap_requested.emit()
		return
	if _later.has_focus():
		later.emit()
		return
	var at := focused_index()
	chosen.emit(0 if at < 0 else at)


func confirm_pad() -> void:
	if not _open:
		return
	_finish_deal()
	if not _pad_ready:
		_pad_ready = true
		var list := cards()
		if focused_index() < 0 and not _later.has_focus() and not list.is_empty():
			list[0].grab_focus()
		return
	confirm()


func _set_live(live: bool) -> void:
	set_process(live)
	_veil.mouse_filter = Control.MOUSE_FILTER_STOP if live else Control.MOUSE_FILTER_IGNORE
	var buttons: Array = cards()
	if _swap != null:
		buttons.append(_swap)
	buttons.append(_later)
	buttons.append(_parts)
	for button in buttons:
		(button as BaseButton).disabled = not live
		(button as Control).mouse_filter = Control.MOUSE_FILTER_STOP if live else Control.MOUSE_FILTER_IGNORE
		if not live and (button as Control).has_focus():
			(button as Control).release_focus()


func _play_in(list: Array) -> void:
	if _tween != null:
		_tween.kill()
	_transfer.hide()
	var host := get_parent()
	_dealing = list
	_arrival.launch(host.game.player if host != null and host.get("game") != null else null)
	if _veil is _Backdrop:
		_veil.anchor = _arrival.origin
		_veil.glow_tex = load("res://assets/ui/kit_glow.svg")
		_veil.queue_redraw()
		_line.glow_tex = _veil.glow_tex
		_line.modulate.a = 1.0
	set_process_input(_arrival.opening())
	_deal(0.0)


func _input(event: InputEvent) -> void:
	# Commit the button rectangles before Godot dispatches the press to the GUI.
	if event is InputEventMouseButton and event.pressed:
		_finish_deal()


func _finish_deal() -> void:
	if _arrival.opening():
		_deal(KitArrival.SETTLE)


func _deal(delta: float) -> void:
	_arrival.advance(delta)
	_veil.modulate.a = lerpf(0.28, 1.0, smoothstep(0.0, KitArrival.SPLIT, _arrival.elapsed))
	var t := _arrival.spread()
	_foot.modulate.a = smoothstep(0.28, 1.0, t)
	if Makers.cards != "":
		_let_down(_arrival.elapsed / KitArrival.SETTLE)
		return
	for i in _dealing.size():
		var card: Control = _dealing[i]
		# Stagger reveal slightly so cards fan out in crisp sequence while staying anchored on the seam.
		var delay := float(i) * 0.14
		var local_t := clampf((t - delay) / maxf(0.1, 1.0 - delay), 0.0, 1.0)
		card.modulate.a = smoothstep(0.0, 0.42, local_t)
		if t <= 0.0 or t >= 1.0:
			card.pivot_offset = card.custom_minimum_size * 0.5
			card.scale = Vector2.ONE
			card.rotation = 0.0
			continue
		var hinge := (0.5 * (_dealing.size() - 1) - i) * (card.size.x + CARD_GAP)
		card.pivot_offset = card.size * 0.5 + Vector2.RIGHT * hinge
		var spread := 1.0 - pow(1.0 - local_t, 3.0) + 0.06 * sin(local_t * PI)
		card.scale = Vector2(0.12, 0.32).lerp(Vector2.ONE, spread)
		card.rotation = signf(hinge) * 0.13 * (1.0 - spread)
	if not _arrival.opening():
		_dealing = []
		set_process_input(false)


# The line comes down with its posters, passes its place a little and swings out.
func _let_down(t: float) -> void:
	for i in _dealing.size():
		var card: TreeCard = _dealing[i]
		card.modulate.a = 1.0
		var u := clampf(t * 1.12 - i * 0.12, 0.0, 1.0)
		var back := 1.0 + 2.2 * pow(u - 1.0, 3.0) + 1.2 * pow(u - 1.0, 2.0)
		var swing := 0.05 * sin(u * 9.0 + i) * (1.0 - u)
		card.hang = Vector3.ZERO if t >= 1.0 else Vector3(0.0, -(card.size.y + 260.0) * (1.0 - back), swing)
	if not _arrival.opening():
		_dealing = []
		set_process_input(false)


func _ball_screen() -> Vector2:
	var host := get_parent()
	if host != null and host.get("game") != null:
		var view := get_viewport()
		var camera := view.get_camera_3d() if view != null else null
		var player = host.game.player
		if player != null and camera != null:
			var ball: Vector3 = player.shown_position()
			if not camera.is_position_behind(ball):
				var point := camera.unproject_position(ball)
				if view.get_visible_rect().has_point(point):
					return point
	return _arrival.origin


func _send_to_bar(card: Control) -> void:
	var hud = _hud()
	var destination := Rect2()
	if hud != null and hud.ability_bar != null:
		destination = hud.ability_bar.socket_on_screen(String(card.node.get("key", "")))
	var duration := _transfer.launch(card, card.emblem(), destination, _ball_screen())
	_tween.tween_method(_transfer.advance, 0.0, 1.0, duration)


func _play_out(chosen_index: int) -> void:
	_finish_deal()
	if _tween != null:
		_tween.kill()
	var generation := _generation
	_tween = create_tween().set_parallel(true)
	var list := cards()
	for i in list.size():
		var card: Control = list[i]
		if i == chosen_index:
			if not UiTokens.reduced_motion:
				_send_to_bar(card)
				if card.is_poster():
					_tween.tween_method(card.tear, 0.0, 1.0, FADE_OUT * 1.45)
					continue
			var pop := 1.0 if UiTokens.reduced_motion else POP
			_tween.tween_property(card, "scale", Vector2.ONE * pop, FADE_OUT * 0.45).set_trans(UiTokens.hand(UiTokens.Hand.KEEPER).trans).set_ease(Tween.EASE_OUT)
			var dissolve := FADE_OUT if UiTokens.reduced_motion else 0.085
			_tween.tween_property(card, "modulate:a", 0.0, dissolve).set_delay(FADE_OUT * 0.45).set_ease(Tween.EASE_IN)
		else:
			if card.is_poster() and not UiTokens.reduced_motion:
				_tween.tween_property(card, "hang", Vector3(0.0, -card.size.y - 260.0, 0.10), FADE_OUT * 1.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
				continue
			_tween.tween_property(card, "modulate:a", 0.0, FADE_OUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(_veil, "modulate:a", 0.0, FADE_OUT * 1.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(_line, "modulate:a", 0.0, FADE_OUT * 1.45).set_ease(Tween.EASE_IN)
	_tween.tween_property(_arrival, "modulate:a", 0.0, FADE_OUT).set_ease(Tween.EASE_IN)
	_tween.tween_property(_foot, "modulate:a", 0.0, FADE_OUT).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(func():
		if generation == _generation and not _open:
			visible = false
			_confirm_taken())
