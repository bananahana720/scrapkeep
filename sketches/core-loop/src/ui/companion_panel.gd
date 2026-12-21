extends CanvasLayer

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Companion := preload("res://src/core/companion.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Icons := preload("res://src/ui/icons.gd")
const MenuSounds := preload("res://src/presentation/menu_sounds.gd")
const PageShell := preload("res://src/ui/page_shell.gd")


signal closed

const LAYER := 6
const MAX_ROWS := 6
const OPEN_FADE := 0.12
const LINE_FULL := "Both sockets are full."
const LINE_FAMILY := "One of each kind."
const PIECE_ICONS := {"primer_coil": "cmp_primer_coil", "primer_mesh": "cmp_primer_mesh",
	"ram_prow": "cmp_ram_prow", "ram_spring": "cmp_ram_spring", "escape_vent": "cmp_escape_vent",
	"escape_rail": "cmp_escape_rail", "cog_scoop": "cmp_cog_scoop", "cartridge_caddy": "cmp_cartridge_caddy"}
const LINE_NONE := "No companion in this run."

var game
var model := Companion.new()
var staged: Array[String] = []
var cursor := 0
var message := ""
var audio = null
var last_audio_cue := ""

var _open := false
var _veil: ColorRect
var _column: VBoxContainer
var _marks: Control
var _rows: VBoxContainer
var _effect: Label
var _line: Label
var _back: ChoiceButton
var _clear: ChoiceButton
var _menu_sounds := MenuSounds.new()
var _open_tween: Tween


func setup(game_ref) -> void:
	game = game_ref
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_veil = ColorRect.new()
	_veil.color = Color(Palette.CHARCOAL, 0.62)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_veil)
	_column = VBoxContainer.new()
	_column.set_anchors_preset(Control.PRESET_FULL_RECT)
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_theme_constant_override("separation", 12)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	var plate := PanelContainer.new()
	plate.name = "CompanionPlate"
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(plate, UiTokens.Hand.KEEPER, UiTokens.GAP_XL, UiTokens.GAP_L)
	_column.add_child(plate)
	var inner := VBoxContainer.new()
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.add_theme_constant_override("separation", UiTokens.GAP_M)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(inner)
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", UiTokens.GAP_L)
	inner.add_child(header)
	header.add_child(UiDraw.label(UiTokens.LABEL, Palette.AMBER, "SPIL-9"))
	_marks = Marks.new(self)
	header.add_child(_marks)
	_clear = ChoiceButton.new("clear", empty_cap(), "Clear sockets")
	_clear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clear.pressed.connect(empty_sockets)
	header.add_child(_clear)
	_rows = VBoxContainer.new()
	_rows.alignment = BoxContainer.ALIGNMENT_CENTER
	_rows.add_theme_constant_override("separation", 8)
	_rows.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(_rows)
	_effect = UiDraw.label(UiTokens.BODY, Palette.SAND)
	_effect.custom_minimum_size = Vector2(520.0, 0.0)
	_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(_effect)
	_line = UiDraw.label(UiTokens.BODY, Palette.AMBER)
	inner.add_child(_line)
	_back = ChoiceButton.new("back", "key_esc", "Back")
	_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back.custom_minimum_size.x = 260.0
	_back.pressed.connect(close)
	inner.add_child(_back)


func is_open() -> bool:
	return _open


func _resolve_audio():
	if audio != null and audio.has_method("play"):
		return audio
	if game != null and game.has_method("audio"):
		var a = game.audio()
		if a != null and a.has_method("play"):
			audio = a
			return audio
	return null


func _play_ui(cue: String) -> void:
	last_audio_cue = cue
	var target = _resolve_audio()
	if target == null:
		return
	var pitch := _menu_sounds.tactile_pitch(cue)
	target.play(cue, 0.0, pitch, "UI", cue, 0 if cue == "menu_move" else 1)


func _play_open_transition() -> void:
	if _open_tween != null:
		_open_tween.kill()
		_open_tween = null
	if not is_inside_tree() or UiTokens.reduced_motion:
		_veil.modulate.a = 1.0
		_column.modulate.a = 1.0
		return
	_veil.modulate.a = 0.78
	_column.modulate.a = 0.78
	_open_tween = create_tween()
	_open_tween.set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(_veil, "modulate:a", 1.0, OPEN_FADE)
	_open_tween.tween_property(_column, "modulate:a", 1.0, OPEN_FADE)


func open() -> bool:
	if _open:
		return true
	var doc: Dictionary = game.run.companion
	if doc.is_empty() or not model.from_dict(doc):
		return false
	staged.assign(model.sockets)
	cursor = 0
	message = ""
	_open = true
	visible = true
	_rebuild()
	_play_open_transition()
	_play_ui("menu_confirm")
	return true


func close() -> void:
	if not _open:
		return
	if _open_tween != null:
		_open_tween.kill()
		_open_tween = null
	_veil.modulate.a = 1.0
	_column.modulate.a = 1.0
	_open = false
	visible = false
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_play_ui("menu_back")
	closed.emit()


func pick(i: int) -> void:
	if not _open or i < 0 or i >= model.owned.size():
		return
	cursor = i
	var id: String = model.owned[i]
	if staged.has(id):
		staged.erase(id)
		_seat_staged()
		message = ""
	elif staged.size() >= game.run.companion_seats():
		message = LINE_FULL
	elif staged.size() == 1 and Companion.family_of(staged[0]) == Companion.family_of(id):
		message = LINE_FAMILY
	else:
		staged.append(id)
		message = ""
		if model.assemble(staged) != "":
			staged.erase(id)
			_seat_staged()
			message = LINE_FAMILY
	_commit()
	_play_ui("menu_confirm" if message == "" else "menu_back")


func _seat_staged() -> void:
	if staged.is_empty():
		model.unassemble()
	else:
		model.assemble(staged)


func empty_sockets() -> void:
	if not _open:
		return
	staged.clear()
	model.unassemble()
	message = ""
	_commit()
	_play_ui("menu_back")


func _commit() -> void:
	game.run.companion = model.to_dict()
	_rebuild()


func handle(event: InputEvent) -> bool:
	if not _open:
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_U:
				empty_sockets()
				return true
			KEY_W:
				step(-1)
				return true
			KEY_S:
				step(1)
				return true
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
				pick(event.physical_keycode - KEY_1)
				return true
			KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6:
				pick(event.physical_keycode - KEY_KP_1)
				return true
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y:
		empty_sockets()
		return true
	if event.is_action_pressed("ui_cancel"):
		close()
		return true
	if event.is_action_pressed("ui_up"):
		step(-1)
		return true
	if event.is_action_pressed("ui_down"):
		step(1)
		return true
	if event.is_action_pressed("ui_accept"):
		pick(cursor)
		return true
	return event is InputEventKey or event is InputEventJoypadButton


func step(direction: int) -> void:
	if not _open or model.owned.is_empty():
		return
	var next := clampi(cursor + direction, 0, model.owned.size() - 1)
	var moved := next != cursor
	cursor = next
	_rebuild()
	if moved:
		_play_ui("menu_move")


func _rebuild() -> void:
	_clear.set_key(empty_cap())
	_marks.queue_redraw()
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	var count := mini(model.owned.size(), MAX_ROWS)
	for i in count:
		var id: String = model.owned[i]
		var row := ChoiceButton.new("piece", "key_%d" % (i + 1), _name_of(id))
		row.icon = Icons.texture(PIECE_ICONS.get(id, "disc"))
		row.add_theme_constant_override("icon_max_width", 24)
		row.add_theme_constant_override("h_separation", 8)
		row.pressed.connect(pick.bind(i))
		row.mouse_entered.connect(func(): cursor = i)
		_rows.add_child(row)
	_focus_cursor.call_deferred()
	_effect.text = String(Companion.row_of(model.owned[cursor]).get("effect", "")) if cursor < model.owned.size() else ""
	_line.text = message


func _focus_cursor() -> void:
	var rows := _rows.get_children().filter(func(r): return not r.is_queued_for_deletion())
	if _open and cursor < rows.size() and rows[cursor].is_inside_tree():
		rows[cursor].grab_focus()


func _name_of(id: String) -> String:
	return String(Companion.row_of(id).get("name", id))


func socket_icons() -> Array[String]:
	var out: Array[String] = []
	var seats: int = game.run.companion_seats()
	for i in Companion.SOCKETS:
		if i >= seats:
			out.append("res_core")
		else:
			out.append(String(PIECE_ICONS.get(staged[i], "disc")) if i < staged.size() else "")
	return out


func empty_cap() -> String:
	return "pad_y" if Glyphs.is_pad() else "key_u"


func icon_room() -> Array[float]:
	var out: Array[float] = []
	for row in _rows.get_children():
		var words: float = row.get_theme_font("font").get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size("font_size")).x
		out.append(row.size.x - row.get_theme_stylebox("normal").get_minimum_size().x - words - float(row.get_theme_constant("h_separation")))
	return out


func screen_text() -> String:
	var lines := PackedStringArray()
	for row in _rows.get_children():
		lines.append(row.text)
	for label in [_effect, _line]:
		if label.text != "":
			lines.append(label.text)
	return "\n".join(lines)


class Marks extends Control:
	const RADIUS := 34.0
	const GAP := 28.0
	var panel

	func _init(owner_panel) -> void:
		panel = owner_panel
		name = "SocketMarks"
		custom_minimum_size = Vector2(4.0 * RADIUS + GAP + 12.0, RADIUS * 2.0 + 16.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var icons: Array[String] = panel.socket_icons()
		var x := RADIUS + 6.0
		var y := size.y * 0.5
		draw_line(Vector2(x, y), Vector2(size.x - x, y), Palette.COPPER, 4.0)
		for icon in icons:
			var at := Vector2(x, y)
			draw_circle(at, RADIUS + 3.0, Color(Palette.COPPER, 0.35 if icon == "" else 0.72))
			if icon == "":
				draw_circle(at, RADIUS, Color(UiTokens.INK, 0.92))
				draw_arc(at, RADIUS, 0.0, TAU, 40, Color(Palette.COPPER, 0.7), 2.5, true)
			else:
				draw_circle(at, RADIUS, Color(Palette.CHARCOAL.darkened(0.35), 0.96))
				draw_arc(at, RADIUS, 0.0, TAU, 40, Palette.AMBER, 3.0, true)
				var side := RADIUS * 1.3
				draw_texture_rect(Icons.texture(icon), Rect2(at - Vector2(side, side) * 0.5, Vector2(side, side)), false, Icons.tint(icon, Palette.SAND))
			x += RADIUS * 2.0 + GAP
