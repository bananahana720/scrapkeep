extends VBoxContainer

const Secrets := preload("res://src/core/secrets.gd")
const ScrapbookStore := preload("res://src/core/scrapbook_store.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Palette := preload("res://src/core/palette.gd")
const Achievements := preload("res://src/core/achievements.gd")
const Companion := preload("res://src/core/companion.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Keycap := preload("res://src/ui/keycap.gd")


const NO_PIECES := "No SPIL-9 pieces yet. They turn up in runs."
const WALK_HINTS := [{"say": "roll"}, {"say": "·"}, {"cap": "key_space", "say": "Space"}, {"say": "jump"}, {"say": "·"}, {"say": "mouse to look"}, {"say": "·"},
	{"cap": "key_k", "say": "K"}, {"say": "back to the menu"}]
const STRIP_LIFT := 14
const LEAVE_HINT := [{"cap": "key_k", "say": "K"}, {"say": "back to the menu"}]
const WALK_HINTS_PAD := [{"cap": "pad_ls", "say": "L"}, {"say": "roll"}, {"say": "·"}, {"cap": "pad_a", "say": "A"}, {"say": "jump"}, {"say": "·"},
	{"cap": "pad_rs", "say": "R"}, {"say": "look"}, {"say": "·"}, {"cap": "pad_start", "say": "Start"}, {"say": "back to the menu"}]
const LEAVE_HINT_PAD := [{"cap": "pad_start", "say": "Start"}, {"say": "back to the menu"}]
const PAINT := "Choose paint on each pilot's card after Launch."

var back: Button
var walk := false
var walked := false
var customize
var customize_entry: Button

var _lines: VBoxContainer
var _lines_plate: PanelContainer
var _strip: HBoxContainer
var _buttons: HBoxContainer
var _companion: Button
var _walk_keys: Control
var _practice := ""


func _init() -> void:
	name = "CampMenu"
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 24)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines_plate = PanelContainer.new()
	_lines_plate.name = "CampLedgerPlate"
	_lines_plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_lines_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(_lines_plate, UiTokens.Hand.KEEPER, UiTokens.GAP_XL, UiTokens.GAP_XL)
	add_child(_lines_plate)
	_lines = VBoxContainer.new()
	_lines.alignment = BoxContainer.ALIGNMENT_CENTER
	_lines.add_theme_constant_override("separation", UiTokens.GAP_XS)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines_plate.add_child(_lines)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 16)
	_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_buttons)
	_buttons.add_child(ChoiceButton.new("launch", "key_space", "Launch"))
	_companion = ChoiceButton.new("companion", "key_m", "Companion")
	_buttons.add_child(ChoiceButton.new("work_orders", "key_o", "Work orders"))
	_buttons.add_child(ChoiceButton.new("logbook", "key_l", "Logbook"))
	_buttons.add_child(ChoiceButton.new("achievements", "key_a", "Achievements"))
	_buttons.add_child(ChoiceButton.new("settings", "key_s", "Settings"))
	_buttons.add_child(ChoiceButton.new("jukebox", "key_j", "Jukebox"))
	_buttons.add_child(ChoiceButton.new("radio", "key_r", "Radio"))
	back = ChoiceButton.new("back", "key_esc", "Back")
	_buttons.add_child(back)
	_strip = HBoxContainer.new()
	_strip.name = "WalkStrip"
	_strip.alignment = BoxContainer.ALIGNMENT_CENTER
	_strip.add_theme_constant_override("separation", 24)
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.visible = false
	add_child(_strip)
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(plate, UiTokens.Hand.KEEPER, UiTokens.GAP_L, UiTokens.GAP_S)
	_walk_keys = CreditsHint.new()
	_walk_keys.name = "WalkKeys"
	_walk_keys.setup(walk_hints(), WALK_HINTS_PAD)
	plate.add_child(_walk_keys)
	var lifted := MarginContainer.new()
	lifted.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lifted.add_theme_constant_override("margin_bottom", STRIP_LIFT)
	lifted.add_child(plate)
	_strip.add_child(lifted)
	preload("res://src/ui/customize_page.gd").attach(self)


# The keys the player rolls with, then the rest of the line.
static func walk_hints() -> Array:
	var out := Bindings.live_caps("roll").map(func(cap: String) -> Dictionary: return {"cap": cap, "say": Keycap.label(cap)})
	return out + WALK_HINTS


func walk_words() -> String:
	return _walk_keys.text()


func practice_hint(line: String) -> void:
	if line == _practice:
		return
	_practice = line
	var told := [] if line == "" else [{"say": line}, {"say": "·"}]
	_walk_keys.setup(told + LEAVE_HINT, told + LEAVE_HINT_PAD)
	if line != "":
		_walk_keys.custom_minimum_size.x = maxf(_walk_keys.custom_minimum_size.x, 440.0)


func set_walk(on: bool) -> void:
	if on and not walk:
		if walked:
			_walk_keys.setup(LEAVE_HINT, LEAVE_HINT_PAD)
		else:
			_walk_keys.setup(walk_hints(), WALK_HINTS_PAD)
		walked = true
	walk = on
	_strip.visible = on
	_lines_plate.visible = not on
	_lines.visible = not on
	_buttons.visible = not on
	if customize_entry != null:
		customize_entry.visible = not on


func page_opened() -> void:
	_lines_plate.hide()
	_lines.hide()
	_buttons.hide()
	_strip.hide()
	if customize_entry != null:
		customize_entry.hide()


func page_closed() -> void:
	_lines_plate.visible = not walk
	_lines.visible = not walk
	_buttons.visible = not walk
	_strip.visible = walk
	if customize_entry != null:
		customize_entry.visible = not walk


func button_for(action: String) -> Button:
	for child in _buttons.get_children():
		if child.action == action:
			return child
	return null


func companion_button() -> Button:
	return _companion


static func reading(game) -> Dictionary:
	var profile = game.ctx.profile
	var pilots: Array = []
	var ready := 0
	for def in game.flow.roster():
		var is_ready: bool = game.pilot_choosable(def)
		if is_ready:
			ready += 1
		pilots.append({"id": def.id, "name": def.display_name, "ready": is_ready,
			"hint": ClassCard.unlock_hint(def, game.progress)})
	var model = Companion.new()
	var doc: Dictionary = game.flow.profile_companion() if profile != null and game.flow != null else {}
	if not doc.is_empty() and not model.from_dict(doc):
		model = Companion.new()
	var seated: Array = []
	for id in model.sockets:
		for piece in Companion.PIECES:
			if piece["id"] == id:
				seated.append(String(piece["name"]))
	var ids: Array = Achievements.ids().filter(func(id): return not Secrets.shut_row(id, profile))
	var earned := 0
	for id in ids:
		if profile != null and profile.earned(id):
			earned += 1
	var lines := PackedStringArray()
	lines.append("%d / %d pilots ready" % [ready, pilots.size()])
	for p in pilots:
		if p["ready"]:
			lines.append("%s is ready" % p["name"])
		else:
			lines.append(("%s is locked. %s" % [p["name"], p["hint"]]) if p["hint"] != "" else "%s is locked" % p["name"])
	var pieces: int = model.owned.size()
	if pieces > 0:
		lines.append("%d / %d companion pieces" % [pieces, Companion.PIECES.size()])
		lines.append(("%s seated" % " + ".join(PackedStringArray(seated))) if not seated.is_empty() else "Nothing seated")
	else:
		lines.append(NO_PIECES)
	lines.append(PAINT)
	lines.append("%d / %d achievements earned" % [earned, ids.size()])
	var codex = game.ctx.get("codex")
	var secrets: Array = []
	for world in Secrets.WORLD_CODEX:
		var count := Secrets.world_count(world, func(id): return codex != null and codex.known(id))
		secrets.append(count)
		lines.append("%d / %d %s secrets found" % [count["found"], count["total"], count["name"]])
	var dir: String = game.storage_dir if game != null and game.get("storage_dir") != null else "user://"
	var page_count := ScrapbookStore.new(dir).summaries().size()
	lines.append("No scrapbook comic pages yet" if page_count == 0 else ("1 scrapbook comic page" if page_count == 1 else "%d scrapbook comic pages" % page_count))
	return {"pilots": pilots, "pieces": pieces, "piece_total": Companion.PIECES.size(),
		"seated": seated, "earned": earned, "achievement_total": ids.size(), "secrets": secrets, "scrapbook_pages": page_count, "lines": lines}


func refresh(game) -> void:
	for child in _lines.get_children():
		_lines.remove_child(child)
		child.queue_free()
	var read := reading(game)
	var pilots: Array = read["pilots"]
	var lines: PackedStringArray = read["lines"]
	for i in lines.size():
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", UiFonts.bold())
		label.add_theme_font_size_override("font_size", UiTokens.LABEL)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var color: Color = Palette.AMBER
		if i >= 1 and i <= pilots.size():
			color = Palette.SAND if pilots[i - 1]["ready"] else Palette.SLATE
		label.add_theme_color_override("font_color", color)
		label.text = lines[i]
		_lines.add_child(label)
	var wanted: bool = read["pieces"] > 0
	if wanted and _companion.get_parent() == null:
		_buttons.add_child(_companion)
		_buttons.move_child(_companion, 1)
	elif not wanted and _companion.get_parent() == _buttons:
		_buttons.remove_child(_companion)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_companion) and _companion.get_parent() == null:
		_companion.free()


func labels() -> PackedStringArray:
	var out := PackedStringArray()
	for child in _lines.get_children():
		out.append(child.text)
	return out
