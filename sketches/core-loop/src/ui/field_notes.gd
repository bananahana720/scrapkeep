extends CanvasLayer

const MorningCard := preload("res://src/ui/morning_card.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Palette := preload("res://src/core/palette.gd")
const Icons := preload("res://src/ui/icons.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Bindings := preload("res://src/core/bindings.gd")
const ControlsDiagram := preload("res://src/ui/controls_diagram.gd")
const PadDiagram := preload("res://src/ui/pad_diagram.gd")
const ThreatSheet := preload("res://src/ui/threat_sheet.gd")
const GrowthSheet := preload("res://src/ui/growth_sheet.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")

const OBJECTIVE := "A machine runs your world \"perfectly\" and locked up your runner. Take it back. Get heavy, break the Wardens, smash their cores."

const TESTING := [
	"A run goes from the title and a pilot through two stages in each world, each sealed by a Warden at its beacon. Grow, crack its guard, smash its open core, then roll through a reward gate and launch into the next stage. Each world's last stage launches you into its boss arena, where you beat the boss that holds that world. Admiral Brindle holds the first. The last boss ends the run.",
	"Scrap you roll up becomes heft, parts add more, and heft multiplies your punch. The plate at the top of the screen is the Warden's guard. Every Warden opens its own way. Watch what it does, find the way in, then hit the open core before it seals. Each good hit breaks off one of its chunks.",
	"Outweigh fodder and you roll straight through it with no speed lost. Events and vaults drop bonus cores (the diamonds beside the objective) that raise the gate tiers.",
	"Sable's pylon banks the speed you plant with. While mounted, jump slingshots you off along the face with a boost added, and use drops you off where you are. The camera goes to the shoulder while mounted.",
	"Death ends the run, and the next one starts from world 1 as the same pilot. The one second chance is a part you earn, the Spare Frame, which leaves you at 20% health once a run. Hold restart in play to abandon the run and start a new one.",
]

const QUESTIONS := [
	"Was the Warden a goal or a chore? Did growth feel like enough growth?",
	"Does the loop read without instructions? Do you know where to go, what the beacon wants and what a gate gives?",
	"Does the launch into the next stage feel like momentum carried, or like a load screen?",
	"Is the shoulder view while mounted enough to see what you are shooting?",
	"Does dying and starting again feel quick enough that you want one more run?",
]

const TRY_FIRST := [
	"Pick a pilot with a number key or a click. You drop in already rolling; the Warden is at the beacon you can see from the drop, and a chevron at the screen edge points to it when it is out of view.",
	"Roll up the scrap lines on the way down. Scrap is your heft, and a heavier ball hits harder.",
	"Break the Warden. The line at the top of the screen says what it wants next. At the dam, ride the water sheet up the face into its core. At the flume, hook your line onto it and fire. Its gates open when it breaks, and rolling through one takes its part.",
	"As Sable, hit a steep face at speed, plant a pylon, fire, then hold and release jump to slingshot off.",
	"Get scrapped on purpose, then hold restart for a new run as the same pilot from world 1.",
	"Against Brindle, hook a load off his crane and swing it into his furnace in phase 1, and roll over the valves on the rim in phase 2. In phase 3, lure his charge into the wall. Then ram or stomp the scooter when he runs.",
]

const VERB_ROWS := ControlsDiagram.VERB_ROWS
const MENU_ROWS := ControlsDiagram.MENU_ROWS
static var CONTROLS := ControlsDiagram.controls()

const FIELD_RULES := [
	{"id": "grip", "say": "Stay fast against a wall and you climb it."},
	{"id": "radio", "say": "Radio", "keys": [["cl_radio_next", "next"], ["cl_radio_prev", "back"], ["cl_radio_skip", "skip"]]},
	{"id": "stake", "say": "Hold", "verb": "interact", "then": "at a relay mast to raise the bet."},
	{"id": "active", "verb": "active", "then": "fire your active"},
]

const SCREEN_KEYS := [
	{"keys": "Space", "does": "starts from the title and chooses a pilot on the summary (pad B on the summary)"},
	{"keys": "H", "does": "how to play from the title, and back"},
	{"keys": "1, 2, ...", "does": "one number per pilot card on pilot select, left to right"},
	{"keys": "N", "does": "new run as the same pilot, on the summary (pad A on the summary)"},
]

static func rule_parts(rule: Dictionary) -> Array:
	var parts := []
	if rule.has("say"):
		parts.append({"say": rule["say"]})
	for pair in rule.get("keys", []):
		var cap := Glyphs.of_action(pair[0], "key_" + OS.get_keycode_string(Bindings.EXTRA_ACTIONS[pair[0]]["keys"][0]).to_lower())
		parts.append({"cap": cap, "say": Keycap.label(cap)})
		parts.append({"say": pair[1]})
	if rule.has("verb"):
		var glyph := Glyphs.of(rule["verb"])
		parts.append({"cap": glyph, "say": Keycap.label(glyph)})
	if rule.has("then"):
		parts.append({"say": rule["then"]})
	return parts


const SHAPE_GLYPHS := {
	"diamond": "◆", "wave": "≈", "burst": "*", "square": "■", "chevron": "›", "star": "✶",
	"ring": "○", "arrow": "»", "bar": "=", "cross": "×", "core": "◆", "none": "",
}
const MOUSE_STEPS := {MOUSE_BUTTON_LEFT: 1, MOUSE_BUTTON_WHEEL_DOWN: 1, MOUSE_BUTTON_RIGHT: -1, MOUSE_BUTTON_WHEEL_UP: -1}
const PICTURE_PAGES := {
	"keys": {"label": "Keys", "icon": "key_lmb"},
	"hurts": {"label": "What hurts", "icon": "thr_instant"},
	"grow": {"label": "Growth", "icon": "res_heft"},
}

var game

var _notes: Control
var _tabs
var _diagram
var _pad_diagram: Control
var _pictures := {}
var _codex_page: RichTextLabel
var _page := 0
var _glyph_device := ""


static func legend_bbcode() -> String:
	var lines := PackedStringArray(["What the colours mean"])
	for kind in EventKinds.ROWS:
		var row: Dictionary = EventKinds.ROWS[kind]
		if row["priority"] < EventKinds.TOAST_PRIORITY:
			continue
		var words: String = row["hud"] if row["hud"] != "" else kind.replace("_", " ")
		lines.append("[color=#%s]%s  %s[/color]" % [(row["color"] as Color).to_html(false), SHAPE_GLYPHS.get(row["shape"], ""), words])
	return "\n".join(lines)


func setup(game_ref) -> void:
	game = game_ref
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10

	_notes = PanelContainer.new()
	_notes.set_anchors_preset(Control.PRESET_FULL_RECT)
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(_notes, UiTokens.Hand.KEEPER, UiTokens.GAP_XXXL, UiTokens.GAP_XXL)
	add_child(_notes)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_notes.add_child(box)
	_tabs = TabStrip.new()
	_tabs.notes = self
	box.add_child(_tabs)

	_codex_page = _reader()
	_codex_page.visible = false
	box.add_child(_codex_page)

	_diagram = ControlsDiagram.new()
	var sheets := {"keys": _diagram, "hurts": ThreatSheet.new(), "grow": GrowthSheet.new()}
	for id in PICTURE_PAGES:
		var holder := CenterContainer.new()
		holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(sheets[id])
		box.add_child(holder)
		_pictures[id] = holder
	_pad_diagram = PadDiagram.new(_diagram.custom_minimum_size)
	_pictures["keys"].add_child(_pad_diagram)
	_notes.visible = false
	show_page(0)


func pages() -> Array[String]:
	var list: Array[String] = []
	list.append_array(PICTURE_PAGES.keys())
	for id in EventKinds.CODEX_CATEGORIES:
		var reserved: bool = EventKinds.CODEX_CATEGORIES[id]["reserved"]
		if not reserved or (_codex() != null and not _codex().entries(id).is_empty()):
			list.append(id)
	list.append("found")
	list.append("notes")
	return list


func _codex() -> Variant:
	return game.codex if game != null else null


func show_page(index: int) -> void:
	var list := pages()
	_page = posmod(index, list.size())
	var page: String = list[_page]
	for id in _pictures:
		_pictures[id].visible = id == page
	_codex_page.visible = not PICTURE_PAGES.has(page)
	if page == "keys":
		_diagram.set_class(game.run.class_def if game != null and game.run != null else null)
	elif not PICTURE_PAGES.has(page):
		render_page(page)
	_show_diagram()
	_tabs.queue_redraw()


# The Keys page shows the thing that is in the player's hands.
func _show_diagram() -> void:
	_diagram.visible = not Glyphs.is_pad()
	_pad_diagram.visible = Glyphs.is_pad()


func current_page() -> String:
	return pages()[_page]


func diagram() -> Variant:
	return _diagram


func short_tab_name(page: String) -> String:
	if PICTURE_PAGES.has(page):
		return String(PICTURE_PAGES[page]["label"])
	if page == "notes":
		return "Notes"
	if page == "found":
		return "Found"
	return String(EventKinds.category(page)["label"])


func tab_label(page := "") -> String:
	if page == "":
		page = current_page()
	if PICTURE_PAGES.has(page):
		return PICTURE_PAGES[page]["label"]
	if page == "notes":
		return "Notes"
	if page == "found":
		return "Found %d" % (_codex().found().size() if _codex() != null else 0)
	return "%s %d%%" % [EventKinds.category(page)["label"], int(_codex().completion(page) * 100.0) if _codex() != null else 0]


func _tab_icon(page: String) -> Texture2D:
	if PICTURE_PAGES.has(page):
		return Icons.texture(PICTURE_PAGES[page]["icon"])
	if page == "notes":
		return Icons.shape("tag")
	if page == "found":
		return Icons.shape("star")
	return Icons.shape(EventKinds.category(page)["shape"])


func _tab_color(page: String) -> Color:
	if page == "hurts":
		return Palette.HAZARD
	if page == "grow":
		return Palette.AMBER
	if page == "keys":
		var def = game.run.class_def if game != null and game.run != null else null
		return ClassDef.screen_color(def.color) if def != null else Palette.SAND
	if page in ["found", "notes"]:
		return Palette.SAND
	return EventKinds.category(page)["color"]


class TabStrip:
	extends Control

	const H := 40.0
	const CAP := 26.0
	const ICON := 26.0
	const STEP := 46.0
	const FONT := 20

	var notes
	var _spots: Array = []

	func _init() -> void:
		custom_minimum_size = Vector2(0.0, H)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _tab_caps() -> PackedStringArray:
		return PackedStringArray(["pad_dl", "pad_dr"] if Glyphs.is_pad() else ["key_q", "key_e"])

	func drawn_words() -> PackedStringArray:
		var caps := _tab_caps()
		var out := PackedStringArray()
		out.append_array(Keycap.words(caps[0]))
		out.append_array(Keycap.words(caps[1]))
		out.append(notes.tab_label())
		return out

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			for spot in _spots:
				if spot["rect"].has_point(event.position) and spot["index"] != notes._page:
					notes.show_page(spot["index"])
					return

	func _draw() -> void:
		var list: Array[String] = notes.pages()
		var x := 0.0
		var mid := H * 0.5
		var caps := _tab_caps()
		x += Keycap.draw(self, Vector2(CAP * 0.5, mid), caps[0], Palette.SAND, CAP).size.x + 14.0
		_spots.clear()
		var font := UiFonts.bold()
		var tab_font := UiTokens.CAPTION
		for i in list.size():
			var page: String = list[i]
			var color: Color = notes._tab_color(page)
			var open: bool = i == notes._page
			var short_name := String(notes.short_tab_name(page))
			var tw := UiFonts.width(short_name, tab_font)
			var icon := Rect2(Vector2(x, mid - ICON * 0.5), Vector2(ICON, ICON))
			draw_texture_rect(notes._tab_icon(page), icon, false, Color(color, 1.0 if open else 0.72))
			draw_string(font, Vector2(x + ICON + 5.0, mid + font.get_ascent(tab_font) * 0.5 - 2.0),
				short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, tab_font, Color(color if open else Palette.SAND, 1.0 if open else 0.72))
			var slot_w := ICON + 5.0 + tw
			if open:
				draw_line(Vector2(x, H - 1.0), Vector2(x + slot_w, H - 1.0), color, 3.0)
			_spots.append({"index": i, "rect": Rect2(Vector2(x - 6.0, 0.0), Vector2(slot_w + 12.0, H))})
			x += slot_w + 18.0
		Keycap.draw(self, Vector2(x + 4.0 + CAP * 0.5, mid), caps[1], Palette.SAND, CAP)


func render_page(page: String) -> int:
	_codex_page.get_v_scroll_bar().value = 0.0
	if page == "notes":
		return _render_notes()
	var codex = _codex()
	if codex == null:
		return 0
	if page == "found":
		return _render_found(codex)
	var style: Dictionary = EventKinds.category(page)
	var listed: Array = codex.entries(page)
	var glyph: String = SHAPE_GLYPHS.get(style.shape, "")
	var accent := (style.color as Color).lerp(Palette.SAND, 0.3).to_html(false)
	var lines := PackedStringArray()
	var clues := {}
	for entry in listed:
		if entry.known:
			lines.append("[color=#%s][b]%s %s[/b][/color]\n%s" % [accent, glyph, entry.name, codex.entry_detail(entry.id)])
		elif entry.hint != "" or entry.clue != "":
			var clue := hint_card_text(glyph, entry.hint, entry.clue)
			clues[clue] = int(clues.get(clue, 0)) + 1
	if not clues.is_empty():
		lines.append("[color=#%s][b]Clues[/b][/color]" % accent)
		for clue: String in clues:
			var pair := clue.split("\n", false, 1)
			var copies := "     [font_size=%d]%d to find[/font_size]" % [UiTokens.BODY, clues[clue]] if clues[clue] > 1 else ""
			var more := "\n[font_size=%d]%s[/font_size]" % [UiTokens.BODY, pair[1]] if pair.size() > 1 else ""
			lines.append("[b]%s[/b]%s%s" % [pair[0], copies, more])
	_codex_page.text = "\n\n".join(lines) if not lines.is_empty() else "Nothing recorded here yet."
	return listed.size()


func note_entries() -> Array:
	var codex = _codex()
	if codex == null:
		return []
	var notes := {}
	for row in LoreRows.ROWS:
		if row.kind == "field_note" and codex.known(row.id):
			notes[row.id] = row
	var ids: Array = codex.discovered()
	ids.reverse()
	var listed := []
	for id in ids:
		if notes.has(id):
			listed.append(notes[id])
	return listed


func _reader() -> RichTextLabel:
	var list := RichTextLabel.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.bbcode_enabled = true
	list.add_theme_font_size_override("normal_font_size", UiTokens.LABEL)
	list.add_theme_font_size_override("bold_font_size", UiTokens.LABEL)
	list.add_theme_color_override("default_color", Palette.SAND)
	list.add_theme_font_override("bold_font", UiFonts.face(UiTokens.Hand.KEEPER))
	list.add_theme_constant_override("line_separation", UiTokens.GAP_XS)
	return list


func _morning() -> Variant:
	return game.get("next_morning") if game != null else null


# What the last death had to teach, over what the crew left behind.
func _last_time() -> String:
	var said: Dictionary = _morning().last_words() if _morning() != null else {}
	if said.is_empty():
		return ""
	var gone := PackedStringArray()
	for what: String in MorningCard.ONE:
		if int(said.get(what, 0)) > 0:
			gone.append(MorningCard.counted(what, said[what]))
	var text := "[color=#%s][b]What broke you last[/b][/color]\n%s" % [Palette.AMBER.to_html(false), said.line]
	if not gone.is_empty():
		text += "\nGone: %s. Kept: %s." % [", ".join(gone), MorningCard.KEPT]
	return text + "\n\n"


func _render_notes() -> int:
	var list := _codex_page
	var entries := note_entries()
	if entries.is_empty():
		list.text = _last_time() + "Roll over a glowing brass plate to read what the crew left behind."
		return 0
	var places := {}
	for stage in ParkDefs.DEFS:
		places["%d-%d" % [stage.world, ParkDefs.local(stage.stage)]] = stage.name
	var notes := PackedStringArray()
	for row in entries:
		var title := String(row.text).get_slice(": ", 0)
		var body := String(row.text).trim_prefix(title + ": ")
		notes.append("[color=#%s][b]%s[/b][/color]     [font_size=%d]%s[/font_size]\n%s" % [
			Palette.AMBER.to_html(false), title, UiTokens.BODY, places[row.zone], body.left(1).to_upper() + body.substr(1)])
	list.text = _last_time() + "\n\n".join(notes)
	return entries.size()


static func hint_card_text(glyph: String, hint: String, clue: String) -> String:
	var lines := PackedStringArray([("%s %s" % [glyph, hint]).strip_edges()])
	if clue != "" and not hint.contains(clue):
		lines.append(clue if clue.begins_with("+") else "Try " + clue)
	return "\n".join(lines)


func _render_found(codex) -> int:
	var list := _codex_page
	var lines := PackedStringArray(["Found by accident, no name yet"])
	for text in codex.found():
		var style: Dictionary = EventKinds.category(codex.found_category(text))
		lines.append("[color=#%s]%s %s[/color]" % [(style["color"] as Color).to_html(false), SHAPE_GLYPHS.get(style["shape"], ""), text])
	if codex.found().is_empty():
		lines.append("Nothing yet. Mix elements, patterns and terrain and see what happens.")
	list.text = "\n".join(lines)
	return codex.found().size()


func shortcut(event: InputEvent) -> bool:
	if event is InputEventKey:
		return not event.echo and event.physical_keycode == KEY_TAB
	return event is InputEventJoypadButton and event.button_index == JOY_BUTTON_BACK


func dismisses(event: InputEvent) -> bool:
	if not event.is_pressed():
		return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return not _tabs.get_parent().get_global_rect().has_point(event.position)
	return shortcut(event)


func _input(event: InputEvent) -> void:
	if game == null:
		return
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	if shortcut(event):
		var menu = game.get_node_or_null("PauseMenu")
		if menu != null and menu.is_open():
			return
		if event.is_pressed():
			if game.has_method("notes_blocked") and game.notes_blocked():
				return
			game.hold_notes(true)
			if game.hud != null and game.hud.lore_pulse_visible():
				show_page(pages().find("notes"))
				game.hud.dismiss_lore()
			elif _morning() != null and _morning().unread():
				show_page(pages().find("notes"))
				_morning().note_read()
			else:
				show_page(_page)
			get_viewport().set_input_as_handled()
			return
		if game.notes_held():
			game.hold_notes(false)
			get_viewport().set_input_as_handled()
		return
	if not game.notes_held() or not event.is_pressed():
		return
	if _codex_page.visible:
		if event is InputEventMouseButton:
			return
		if event.is_action_pressed("ui_up", true) or event.is_action_pressed("ui_down", true):
			var bar := _codex_page.get_v_scroll_bar()
			var distance := maxf(UiTokens.GAP_XXXL, bar.page * 0.75) if pad else float(UiTokens.GAP_XXXL)
			bar.value += (1 if event.is_action_pressed("ui_down", true) else -1) * distance
			get_viewport().set_input_as_handled()
			return
	if key and not key.echo and key.physical_keycode in [KEY_Q, KEY_E]:
		show_page(_page + (1 if key.physical_keycode == KEY_E else -1))
	elif pad and pad.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		show_page(_page + (1 if pad.button_index == JOY_BUTTON_DPAD_RIGHT else -1))
	elif event is InputEventMouseButton and MOUSE_STEPS.has(event.button_index):
		show_page(_page + MOUSE_STEPS[event.button_index])
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if game == null:
		return
	_notes.visible = game.notes_held()
	if _notes.visible and _glyph_device != Glyphs.device:
		_glyph_device = Glyphs.device
		_show_diagram()
		_tabs.queue_redraw()
