extends VBoxContainer

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const FieldNotes := preload("res://src/ui/field_notes.gd")
const Icons := preload("res://src/ui/icons.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const ControlsDiagram := preload("res://src/ui/controls_diagram.gd")
const MechanicsDiagram := preload("res://src/ui/mechanics_diagram.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const ToolMeaning := preload("res://src/ui/instruments/tool_meaning.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const ToolTries := preload("res://src/ui/tool_tries.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const MusicCreditLine := preload("res://src/ui/music_credit_line.gd")


const GOAL := [
	{"icon": "res_scrap", "kind": "scrap_collected", "words": "Scrap"},
	{"icon": "res_heft", "kind": "heft_class_changed", "words": "Get heavy"},
	{"icon": "obj_warden", "kind": "warden_engaged", "words": "Break Wardens"},
	{"icon": "obj_launch", "kind": "world_entered", "words": "Next world"},
]

var back: Button
# Straight back to the game, where Help stands over a paused one.
var resume: Button
var diagram
var pictures := {}
var page_button: Button
var page := 0
var rules := {}
var tuning
# One clickable credit per tool that made music on disk, on every help page; hidden when none did.
var credits: VBoxContainer
var _mechanics: HBoxContainer
var _rows: Array[HBoxContainer] = []
var _rules: VBoxContainer
var _rules_plate: PanelContainer
var words := {}
# One line for each tool of the run: its keys and what it does. Empty on the title.
var tools := {}
var _tools: VBoxContainer
var _shown_game
var _words_plate: PanelContainer
var _goal: HBoxContainer
var _goal_plate: PanelContainer
var _diagram_plate: PanelContainer
var _glyph_device := ""


func _init() -> void:
	name = "HelpPage"
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 24)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal_plate = PanelContainer.new()
	_goal_plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_goal_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(_goal_plate, UiTokens.Hand.KEEPER, UiTokens.GAP_XL, UiTokens.GAP_M)
	_goal = _goal_row()
	_goal_plate.add_child(_goal)
	add_child(_goal_plate)
	_diagram_plate = PanelContainer.new()
	_diagram_plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_diagram_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(_diagram_plate, UiTokens.Hand.KEEPER, UiTokens.GAP_L, UiTokens.GAP_M)
	diagram = ControlsDiagram.new()
	diagram.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_diagram_plate.add_child(diagram)
	add_child(_diagram_plate)
	for ids in MechanicsDiagram.PAGES:
		var row := _mechanics_row(ids)
		row.visible = false
		_rows.append(row)
		add_child(row)
	_mechanics = _rows[0]
	_rules = _column("FieldRules", FieldNotes.FIELD_RULES, rules)
	_rules_plate = _plate_of(_rules)
	var known := _column("WordRules", FieldNotes.WORD_RULES, words)
	_words_plate = _plate_of(known)
	_tools = _column("ToolWords", [], tools)
	known.add_child(_tools)
	known.move_child(_tools, 0)
	credits = VBoxContainer.new()
	credits.name = "MusicCredits"
	credits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credits.visible = false
	add_child(credits)
	var actions := _hbox(18)
	page_button = ChoiceButton.new("pictures", "", "Words")
	page_button.pressed.connect(toggle_pictures)
	actions.add_child(page_button)
	back = ChoiceButton.new("back", "key_esc", "Back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	actions.add_child(back)
	resume = ChoiceButton.new("resume", Glyphs.of_action("cl_pause", "key_p"), "Resume")
	resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume.visible = false
	actions.add_child(resume)
	add_child(actions)
	visibility_changed.connect(_reset_page)


func pages() -> int:
	return _rows.size() + 3


func toggle_pictures() -> void:
	var words_page := _rows.size() + 2
	if page == 0:
		show_page(words_page)
	else:
		show_page(1 if page == words_page else (page + 1) % words_page)


func show_page(index: int) -> void:
	page = index
	var rules_page := page == _rows.size() + 1
	diagram.visible = page == 0
	if _diagram_plate != null:
		_diagram_plate.visible = page == 0
	for i in _rows.size():
		_rows[i].visible = page == i + 1
	_mechanics = _rows[clampi(page - 1, 0, _rows.size() - 1)]
	_rules.visible = rules_page
	if _rules_plate != null:
		_rules_plate.visible = rules_page
	_words_plate.visible = words_showing()
	rules["active"].visible = actives_on()
	_goal.visible = page <= _rows.size()
	if _goal_plate != null:
		_goal_plate.visible = page <= _rows.size()
	if page == 0:
		page_button.text = "Words"
	elif words_showing():
		page_button.text = "Pictures"
	elif page < _rows.size():
		page_button.text = "More"
	elif page == _rows.size():
		page_button.text = "Rules"
	else:
		page_button.text = "Controls"


func _show(name: String) -> void:
	show_page({"controls": 0, "pictures": 1, "rules": _rows.size() + 1, "words": _rows.size() + 2}[name])


func pictures_showing() -> bool:
	return page > 0 and page <= _rows.size()


# What the park writes, right after the keys: one press from where Help opens.
func words_showing() -> bool:
	return page == _rows.size() + 2


func actives_on() -> bool:
	return tuning != null and tuning.option("actives") == "on"


func _ready() -> void:
	_glyph_device = Glyphs.device
	set_process(visible)


func _process(_delta: float) -> void:
	if visible and _glyph_device != Glyphs.device:
		_glyph_device = Glyphs.device
		refresh_keys()


func _reset_page() -> void:
	set_process(visible)
	if not visible:
		show_page(0)
	else:
		_glyph_device = Glyphs.device
		refresh_keys()
		refresh_credits()


func refresh_credits() -> void:
	for line in credits.get_children():
		credits.remove_child(line)
		line.free()
	for credit in MusicCredit.on_disk():
		var line := MusicCreditLine.new()
		line.show_credit(credit, MusicCredit.about_line(credit))
		credits.add_child(line)
	credits.visible = credits.get_child_count() > 0


func credit_text() -> String:
	var said := PackedStringArray()
	for line in credits.get_children():
		if line.shown() != "":
			said.append(line.shown())
	return " / ".join(said)


func refresh_keys() -> void:
	resume.set_key(Glyphs.of_action("cl_pause", "key_p"))
	if diagram != null and diagram.has_method("set_class"):
		diagram.set_class(diagram.def)
	for rule in FieldNotes.FIELD_RULES:
		rules[rule["id"]].setup(FieldNotes.rule_parts(rule))
	for rule in FieldNotes.WORD_RULES:
		words[rule["id"]].setup(FieldNotes.rule_parts(rule))
	if is_instance_valid(_shown_game):
		set_run(_shown_game)


# The tools of this run: their pictures on the keys, and what each does as the first lines of the words.
func set_run(game) -> void:
	_shown_game = game
	var marks := {}
	for line in _tools.get_children():
		_tools.remove_child(line)
		line.queue_free()
	tools.clear()
	var abilities = game.player.abilities
	for slot: String in AbilityState.BAR:
		var caps := [Glyphs.of_step(ToolTries.select_action(slot))]
		if slot == AbilityState.LINE:
			if not AbilityState.loads_at_once(abilities.id_of(slot)):
				caps.append(Glyphs.of("fire"))
			caps.append(Glyphs.of("harpoon"))
		marks[caps[0]] = AbilitySlots.sign_in(game, slot)
		_tool_line(slot, caps, marks[caps[0]], ToolTries.words_of(slot, abilities.id_of(slot)))
	var rack = game.combat.get("actives")
	if rack != null and rack.active_id != "":
		var key := Glyphs.of("active")
		marks[key] = ToolMeaning.sign_of(ToolMeaning.PLAIN[rack.active_id]) if ToolMeaning.PLAIN.has(rack.active_id) else EquipmentMarks.for_id("active:" + rack.active_id)
		_tool_line("active", [key], marks[key], ToolTries.words_of("active", rack.active_id))
	diagram.set_tools(marks)


func _tool_line(slot: String, caps: Array, mark: Texture2D, words_for: String) -> void:
	if words_for == "":
		return
	var parts := caps.map(func(cap: String) -> Dictionary: return {"cap": cap, "say": Keycap.label(cap)})
	parts.append({"mark": mark})
	parts.append({"say": words_for})
	tools[slot] = _line("Tool_" + slot, parts)
	_tools.add_child(tools[slot])


static func key_rows() -> Array:
	return FieldNotes.CONTROLS.filter(func(row): return row.has("short") and row.has("caps"))


func _mechanics_row(ids: Array) -> HBoxContainer:
	var row := _hbox(18)
	row.name = "MechanicsPictures%d" % (_rows.size() + 1)
	for id in ids:
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 8)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var picture := MechanicsDiagram.new(id)
		card.add_child(picture)
		var caption: Label = null
		if MechanicsDiagram.CAPTIONS.has(id):
			caption = UiDraw.label(UiTokens.BODY, Palette.SAND, MechanicsDiagram.CAPTIONS[id])
			caption.name = "Caption"
			card.add_child(caption)
		row.add_child(card)
		pictures[id] = {"picture": picture, "caption": caption}
	return row


class RuleLine extends CreditsHint:
	func drawn_words() -> PackedStringArray:
		return PackedStringArray([text()])


func _column(id: String, rows: Array, lines: Dictionary) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = id
	column.add_theme_constant_override("separation", 12)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for row in rows:
		var line := _line("Rule_" + String(row["id"]), FieldNotes.rule_parts(row))
		column.add_child(line)
		lines[row["id"]] = line
	return column


func _line(id: String, parts: Array) -> RuleLine:
	var line := RuleLine.new()
	line.name = id
	line.setup(parts)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return line


func _plate_of(column: Control) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.visible = false
	PageShell.dress_hand_panel(plate, UiTokens.Hand.KEEPER, UiTokens.GAP_XL, UiTokens.GAP_L)
	plate.add_child(column)
	add_child(plate)
	return plate


func _goal_row() -> HBoxContainer:
	var row := _hbox(14)
	for i in GOAL.size():
		var step: Dictionary = GOAL[i]
		var color := EventKinds.color(step["kind"])
		if i > 0:
			row.add_child(_icon(Icons.shape("chevron"), Color(Palette.SAND, 0.6), 22.0))
		row.add_child(_icon(Icons.texture(step["icon"]), Icons.tint(step["icon"], color), 36.0))
		row.add_child(UiDraw.label(UiTokens.HEADING, color, step["words"], HORIZONTAL_ALIGNMENT_LEFT))
	return row


func _hbox(separation: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", separation)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


func _icon(texture: Texture2D, tint: Color, side: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.modulate = tint
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(side, side)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon
