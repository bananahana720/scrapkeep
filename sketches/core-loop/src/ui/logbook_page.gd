extends "res://src/ui/menu_page.gd"

const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const Codex := preload("res://src/core/codex.gd")
const WorkOrders := preload("res://src/core/work_orders.gd")
const Achievements := preload("res://src/core/achievements.gd")
const ClassDef := preload("res://src/core/class_def.gd")


const TABS := ["entries", "arcs", "pairs", "trail", "foreman"]
const TAB_WORDS := {"entries": "Entries", "arcs": "Crew arcs", "pairs": "Chemistry", "trail": "Wire trail", "foreman": "Foreman"}
const Icons := preload("res://src/ui/icons.gd")
const KINDS := {"build": "Build", "world": "World", "enemy": "Enemy", "npc": "Crew", "coop": "Teamwork"}
# A longer list shows this many rows and opens the rest at a press.
const HANDFUL := 5
const WIDTH := 1152.0
const LIST_WIDTH := 440.0
const DOT := 14
const DETAIL_FADE := 0.10
const AXIS_NAMES := {
	"chronic_gambler": "Risk taker",
	"kindness_regular": "Kindness regular",
	"cursed_runner": "Cursed runner",
	"speed_demon": "Fast mover",
	"heavy_roller": "Heavy roller",
	"sig_circuit": "Circuit builder",
	"sig_burst": "Burst builder",
}
const PATCH_TRAIL_ORDER := [
	"patch.rogue.w1", "patch.wire.w1",
	"patch.rogue.w2", "patch.wire.w2",
	"patch.rogue.w3", "patch.wire.w3",
]
const LEFT_TAB := [[{"cap": "key_q", "say": "Q"}], [{"cap": "pad_lb", "say": "LB"}]]
const RIGHT_TAB := [[{"cap": "key_e", "say": "E"}], [{"cap": "pad_rb", "say": "RB"}]]

# The kinds of the entries or the crew: a press opens one and closes the last.
var groups := {}
# The rows that open what the handful left out: "more" and "unmet".
var folds := {}
var rows := {}
var arc_rows := {}
var pair_rows := {}
var trail_rows := {}
var tab_buttons := {}
var active_tab := "entries"
var title: Label
var detail: Label

var _list: VBoxContainer
var _scroll: ScrollContainer
var _desk: Control
var _detail_panel: PanelContainer
var _codex
var _profile
var _sitting := false
var _group := ""
var _open_folds: Array[String] = []
# What was new when its kind was opened. It stays first until the kind is shut, so that no row moves once it is read.
var _first: Array[String] = []
var _start: Control
var _pages: Array = []
var _focus_ring: Array[Control] = []
var _detail_tween: Tween
var _suppress_focus_audio := false


func _init() -> void:
	name = "LogbookPage"
	alignment = BoxContainer.ALIGNMENT_CENTER
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UiTokens.GAP_M)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top_pad := Control.new()
	top_pad.custom_minimum_size.y = UiTokens.GAP_L
	top_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_pad)

	var strip := HBoxContainer.new()
	strip.name = "TabStrip"
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", UiTokens.GAP_S)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	strip.add_child(_tab_key(LEFT_TAB))
	for tab_id in TABS:
		var btn := PageShell.tab_button("Tab_" + tab_id, TAB_WORDS[tab_id], 150.0, UiTokens.BODY, UiTokens.Hand.KEEPER, 110 + tab_id.hash())
		var _press := btn.pressed.connect(func() -> void: show_tab(tab_id))
		strip.add_child(btn)
		tab_buttons[tab_id] = btn
	strip.add_child(_tab_key(RIGHT_TAB))

	var split := HBoxContainer.new()
	split.name = "SplitView"
	split.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.custom_minimum_size = Vector2(WIDTH, 0.0)
	split.add_theme_constant_override("separation", UiTokens.GAP_M)
	split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(split)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(LIST_WIDTH, 0.0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	split.add_child(_scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", UiTokens.GAP_XS)
	_scroll.add_child(_list)

	_detail_panel = PanelContainer.new()
	_detail_panel.name = "DetailPlate"
	_detail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desk = Control.new()
	_desk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(_desk)
	_desk.add_child(_detail_panel)

	var sheet := VBoxContainer.new()
	sheet.add_theme_constant_override("separation", UiTokens.GAP_L)
	_detail_panel.add_child(sheet)
	title = _reading_label(UiTokens.HEADING)
	sheet.add_child(title)

	var detail_scroll := ScrollContainer.new()
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(detail_scroll)

	detail = _reading_label(UiTokens.LABEL)
	detail.add_theme_constant_override("line_spacing", UiTokens.GAP_XS)
	detail_scroll.add_child(detail)
	_apply_detail_hand(UiTokens.Hand.KEEPER)
	var _a := _desk.resized.connect(_fit_detail)
	var _b := detail.minimum_size_changed.connect(_fit_detail)
	var _c := title.minimum_size_changed.connect(_fit_detail)

	back = ChoiceButton.new("back", "key_esc", "Back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): _play_ui("menu_back"))
	add_child(back)

	var bottom_pad := Control.new()
	bottom_pad.custom_minimum_size.y = UiTokens.GAP_S
	bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_pad)


static func _tab_key(caps: Array) -> CreditsHint:
	var key := CreditsHint.new()
	key.setup(caps[0], caps[1])
	return key


static func _reading_label(font_size: int) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _ready() -> void:
	PageShell.hush_radio_toasts(self)


func _pulse_detail() -> void:
	if _detail_tween != null:
		_detail_tween.kill()
		_detail_tween = null
	if not is_inside_tree() or UiTokens.reduced_motion:
		_detail_panel.modulate.a = 1.0
		return
	_detail_panel.modulate.a = 0.84
	_detail_tween = create_tween()
	_detail_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_detail_tween.tween_property(_detail_panel, "modulate:a", 1.0, DETAIL_FADE)


func refresh(codex, profile, sitting := false, pages: Array = []) -> void:
	_codex = codex
	_profile = profile
	_sitting = sitting
	_pages = pages
	active_tab = "entries"
	_close_all()
	_rebuild()


func show_tab(tab_id: String) -> void:
	if not tab_id in TABS:
		return
	var changed := tab_id != active_tab
	active_tab = tab_id
	if changed:
		_close_all()
	_rebuild()
	focus_first()
	if changed:
		_play_ui("menu_move")


func step_tab(delta: int) -> void:
	show_tab(PageShell.step_tab(TABS, active_tab, delta))


func focus_first() -> void:
	_suppress_focus_audio = true
	PageShell.focus_first(self, [_start] if _start != null else _focus_ring, back)
	_suppress_focus_audio = false


func open_group(id: String) -> void:
	_group = "" if active_tab == "arcs" and _group == id else id
	_open_folds.clear()
	_first.clear()
	_rebuild()
	if groups.has(id):
		_hold(groups[id])


func open_fold(id: String) -> void:
	if not folds.has(id):
		return
	var place := _focus_ring.find(folds[id])
	_open_folds.append(id)
	_rebuild()
	# The first row that came out stands where the fold was.
	_hold(_focus_ring[place])


func open_entry(id: String) -> void:
	if _codex == null:
		return
	_see_entry(id)
	_preview_entry(id)


func _see_entry(id: String) -> void:
	_codex.open_entry(id, _profile)
	if rows.has(id):
		_mark_new(rows[id], _codex.status(id, _profile) == "new")
	for kind: String in groups:
		_mark_new(groups[kind], kind != _group and _has_new(_codex.entries(kind, _profile)))


func _preview_entry(id: String) -> void:
	var codex: Codex = _codex
	_read(codex.name_of(id), codex.entry_detail(id, _profile))


# What to do next for this one, or the last chapter when all are done. `later` reads the leads after the next.
func open_arc(cast_id: String, later := false) -> void:
	var card := PilotStory.card_for(cast_id, _profile, _sitting, _codex)
	if card.is_empty():
		return
	var leads := PackedStringArray()
	var last := {}
	for ch: Dictionary in card.chapters:
		if ch.punched:
			last = ch
		else:
			leads.append(_chapter_chase(ch))
	if leads.is_empty():
		_read(last.title, last.note)
	else:
		_read(_cast_label(cast_id), "\n\n".join(leads.slice(1)) if later else leads[0])


func open_pair(pair_id: String) -> void:
	var pair: Dictionary = PilotStory.PAIRS.get(pair_id, {})
	if pair.is_empty():
		return
	var known := _known_cb()
	var stage := PilotStory.pair_stage(pair_id, known)
	var beats := PackedStringArray()
	if stage >= 1:
		var said := PackedStringArray()
		for row: Dictionary in pair.spark:
			said.append("%s   %s" % [_cast_name(row.speaker), row.text])
		beats.append("\n".join(said))
	if stage >= 2:
		var calls := PackedStringArray()
		for who: String in pair.field.variants:
			calls.append("%s   %s" % [_cast_name(who), pair.field.variants[who][0]])
		beats.append("\n".join(calls))
	if stage >= 3:
		beats.append("%s\n%s%s" % [pair.payoff.name, pair.payoff.codex_text, PilotStory.synthesis_margin("pair." + pair_id + ".3", known)])
	else:
		beats.append(PilotStory.next_pair_beat(pair_id, _profile, _codex))
	_read(_pair_title(pair), "\n\n".join(beats))


func open_trail_node(node_id: String) -> void:
	var row: Dictionary = PilotStory.PATCH_TRAIL.get(node_id, {})
	if row.is_empty():
		return
	_read(row.name, row.log if _known_cb().call(node_id) else "%s\n%s" % [row.hint, row.clue])


func _read(heading: String, words: String) -> void:
	title.text = heading
	title.visible = heading != ""
	detail.text = words
	(detail.get_parent() as ScrollContainer).scroll_vertical = 0


func _close_all() -> void:
	_group = ""
	_open_folds.clear()
	_first.clear()


func _rebuild() -> void:
	PageShell.sync_tabs(tab_buttons, active_tab)
	PageShell.clear_children(_list)
	groups.clear()
	folds.clear()
	rows.clear()
	arc_rows.clear()
	pair_rows.clear()
	trail_rows.clear()
	_focus_ring.clear()
	_start = null
	_apply_detail_hand(UiTokens.Hand.OLD_WORKS if active_tab == "foreman" else UiTokens.Hand.KEEPER)
	_read("", "")
	match active_tab:
		"entries":
			_build_entries()
		"arcs":
			_build_arcs()
		"pairs":
			_build_pairs()
		"trail":
			_build_trail()
		"foreman":
			_build_foreman()
	_scroll.visible = not _focus_ring.is_empty()
	_scroll.scroll_vertical = 0
	_fit_detail()
	# A rebuilt list has no layout until the next frame, so the scroll follows then.
	if is_inside_tree() and not get_tree().process_frame.is_connected(_scroll_to_focus):
		var _later := get_tree().process_frame.connect(_scroll_to_focus, CONNECT_ONE_SHOT)


# The plate is as high as its words, up to the whole desk; with nothing to choose it stands in the middle.
func _fit_detail() -> void:
	var alone := _focus_ring.is_empty()
	var wide := minf(_desk.size.x, 640.0) if alone else _desk.size.x
	var high := minf(_desk.size.y, _detail_panel.get_combined_minimum_size().y + detail.get_combined_minimum_size().y)
	_detail_panel.size = Vector2(wide, high)
	_detail_panel.position = ((_desk.size - _detail_panel.size) * 0.5).round() if alone else Vector2.ZERO


func _build_entries() -> void:
	if _codex == null:
		return
	var by_kind := {}
	for kind: String in KINDS:
		var listed: Array = _codex.entries(kind, _profile)
		if not listed.is_empty():
			by_kind[kind] = listed
	if not by_kind.has(_group):
		_group = _kind_to_open(by_kind)
	for kind: String in by_kind:
		var listed: Array = by_kind[kind]
		var found := listed.filter(func(entry: Dictionary) -> bool: return entry.known)
		var _head := _add_group(kind, "%s   %d / %d" % [KINDS[kind], found.size(), listed.size()])
		_mark_new(groups[kind], kind != _group and _has_new(listed))
		if kind != _group:
			continue
		if _first.is_empty():
			for entry: Dictionary in found:
				if entry.status == "new":
					_first.append(entry.id)
		var fresh := found.filter(func(entry: Dictionary) -> bool: return entry.id in _first)
		var unmet := listed.filter(func(entry: Dictionary) -> bool: return not entry.known)
		_add_entries(fresh + found.filter(func(entry: Dictionary) -> bool: return entry.id not in _first))
		if found.is_empty():
			_add_entries(unmet)
		elif "unmet" in _open_folds:
			_add_entries(unmet, unmet.size())
		elif not unmet.is_empty():
			_add_fold("unmet", "%d to find" % unmet.size())


func _add_entries(listed: Array, most := HANDFUL) -> void:
	var shown := _handful(listed, most)
	for entry: Dictionary in shown:
		var id: String = entry.id
		var row := _add_row(id, entry.name if entry.known else entry.name + "   ○", _preview_entry.bind(id), open_entry.bind(id))
		rows[id] = row
		_mark_new(row, entry.status == "new")
		if entry.status == "new":
			# It was read while the row was in hand.
			var _read_it := row.focus_exited.connect(_see_entry.bind(id))
		if not entry.known:
			row.add_theme_color_override("font_color", UiTokens.quiet())
	_fold_rest(listed, shown, _has_new(listed.slice(shown.size())))


static func _has_new(listed: Array) -> bool:
	return listed.any(func(entry: Dictionary) -> bool: return entry.status == "new")


static func _kind_to_open(by_kind: Dictionary) -> String:
	for kind: String in by_kind:
		if _has_new(by_kind[kind]):
			return kind
	for kind: String in by_kind:
		var listed: Array = by_kind[kind]
		if listed.any(func(entry: Dictionary) -> bool: return entry.known):
			return kind
	return "" if by_kind.is_empty() else by_kind.keys()[0]


func _build_arcs() -> void:
	for cast_id in PilotStory.CAST_ORDER:
		if not PilotStory.card_visible(cast_id, _profile, _sitting, _codex):
			continue
		var card := PilotStory.card_for(cast_id, _profile, _sitting, _codex)
		var open: int = card.total - card.punched
		var words := "%s   %s" % [_cast_label(cast_id), "●".repeat(card.punched) + "○".repeat(open)]
		if card.overtime > 0:
			words += "   Overtime %d" % card.overtime
		var btn := _add_group(cast_id, words, open_arc.bind(cast_id))
		btn.add_theme_color_override("font_color", Palette.ARC if open == 0 else Palette.SAND)
		arc_rows[cast_id] = btn
		if _start == null:
			_start = btn
			open_arc(cast_id)
		if cast_id != _group:
			continue
		for ch: Dictionary in card.chapters:
			if ch.punched:
				var _row := _add_row(ch.id, ch.title, _read.bind(ch.title, ch.note))
		if open > 1:
			var _row := _add_row(cast_id + "_later", "%d later" % (open - 1), open_arc.bind(cast_id, true))


func _build_pairs() -> void:
	var known := _known_cb()
	var begun: Array[String] = []
	var done: Array[String] = []
	var unmet: Array[String] = []
	for pid in PilotStory.pair_ids():
		var stage := PilotStory.pair_stage(pid, known)
		if stage == 0:
			if not PilotStory.pair_waits(pid):
				unmet.append(pid)
		elif stage < 3:
			begun.append(pid)
		else:
			done.append(pid)
	var listed := begun + done + unmet
	var shown := _handful(listed)
	for pid: String in shown:
		var stage := PilotStory.pair_stage(pid, known)
		var btn := _add_row("pair_" + pid, "%s   %s" % [_pair_title(PilotStory.PAIRS[pid]), "●".repeat(stage) + "○".repeat(3 - stage)], open_pair.bind(pid))
		btn.add_theme_color_override("font_color", Palette.ARC if stage >= 3 else (Palette.SAND if stage > 0 else UiTokens.quiet()))
		pair_rows[pid] = btn
	_fold_rest(listed, shown)


func _build_trail() -> void:
	var known := _known_cb()
	for nid: String in PATCH_TRAIL_ORDER:
		var found: bool = known.call(nid)
		if not found and not PilotStory.entry_visible(nid, known):
			continue
		var node_name: String = PilotStory.PATCH_TRAIL[nid].name
		var btn := _add_row("trail_" + nid, node_name if found else node_name + "   ○", open_trail_node.bind(nid))
		trail_rows[nid] = btn
		if not found and _start == trail_rows.values()[0]:
			_start = btn
			open_trail_node(nid)
	if trail_rows.is_empty():
		_read("", "Watch for rogue machines on the line.")


func _build_foreman() -> void:
	var habits := PilotStory.classify_habits(_profile, _pages)
	if habits.dormant:
		_show_foreman_axis("", habits)
		return
	var seen := PilotStory.FOREMAN_AXIS_ORDER.filter(func(axis: String) -> bool: return habits.scores[axis] > 0.0)
	var unseen := PilotStory.FOREMAN_AXIS_ORDER.filter(func(axis: String) -> bool: return not axis in seen)
	if habits.axis != "":
		seen.erase(habits.axis)
		seen.push_front(habits.axis)
	for axis: String in seen:
		var _row := _add_row("axis_" + axis, AXIS_NAMES[axis] + ("   ●" if axis == habits.axis else ""), _show_foreman_axis.bind(axis, habits))
	if "unmet" in _open_folds:
		for axis: String in unseen:
			var row := _add_row("axis_" + axis, AXIS_NAMES[axis], _show_foreman_axis.bind(axis, habits))
			row.add_theme_color_override("font_color", UiTokens.quiet())
	elif not unseen.is_empty():
		_add_fold("unmet", "%d to find" % unseen.size())
	if habits.axis == "":
		# A focused habit would speak over this line.
		_start = folds.get("unmet")
		_read("", "The Foreman filed an observation last shift and is holding comment for one cycle." if habits.suppressed
			else "No single operating habit leads your record yet.")


func _show_foreman_axis(axis: String, habits: Dictionary) -> void:
	if habits.dormant:
		_read("", "Complete three shifts before the Foreman opens a habit column.")
		return
	if habits.scores[axis] <= 0.0:
		_read(AXIS_NAMES[axis], "No observation filed on this habit yet.")
		return
	var row: Dictionary = PilotStory.FOREMAN_AXES[axis]
	var memos := PackedStringArray([row.stage_memos[0], row.loss_memos[0]])
	if _profile.earned("highdraft_reached"):
		memos.append(row.crown_lines[0])
	_read(AXIS_NAMES[axis], "\n\n".join(memos))


func _patch_revealed() -> bool:
	return WorkOrders.completed("wo_patch_2", _profile) or (_profile != null and _profile.has_pilot("line_splicer"))


func _cast_label(cast_id: String) -> String:
	if cast_id == "patch" and not _patch_revealed():
		return "Unsigned"
	return _cast_name(cast_id)


static func _cast_name(id: String) -> String:
	var def = ClassDef.by_id(id)
	return String(def.display_name) if def != null else id.capitalize()


func _chapter_chase(ch: Dictionary) -> String:
	var wo_id := String(ch.get("work_order", ""))
	if wo_id != "":
		var orow: Dictionary = WorkOrders.order(wo_id)
		if not orow.is_empty():
			return String(orow.get("text", ""))
	for raw in ch.get("accepts", []):
		var token := String(raw)
		if token.begins_with("order:"):
			var orow: Dictionary = WorkOrders.order(token.trim_prefix("order:"))
			if not orow.is_empty():
				return String(orow.get("text", ""))
		elif token.begins_with("codex:"):
			var cid := token.trim_prefix("codex:")
			var trow: Dictionary = PilotStory.PATCH_TRAIL.get(cid, {})
			if not trow.is_empty():
				return String(trow.get("clue", trow.get("hint", "")))
		else:
			var arow: Dictionary = Achievements.row(token)
			if not arow.is_empty():
				return String(arow.get("text", ""))
	return "Earn this chapter in the field."


func _apply_detail_hand(hand: int) -> void:
	PageShell.dress_hand_panel(_detail_panel, hand, UiTokens.GAP_XXL, UiTokens.GAP_XXL)
	for label: Label in [title, detail]:
		label.add_theme_font_override("font", UiFonts.face(hand))
		label.add_theme_color_override("font_color", UiTokens.HANDS[hand].ink)


func _known_cb() -> Callable:
	return func(id: String) -> bool:
		return _codex != null and _codex.known(id)


func _pair_title(pair: Dictionary) -> String:
	var pilots: Array = pair.get("pilots", [])
	var names: Array[String] = []
	for pid in pilots:
		names.append(_cast_name(String(pid)))
	return " and ".join(names)


func _handful(listed: Array, most := HANDFUL) -> Array:
	# A fold for a single row would take the room of that row.
	return listed if "more" in _open_folds or listed.size() <= most + 1 else listed.slice(0, most)


func _fold_rest(listed: Array, shown: Array, has_new := false) -> void:
	if shown.size() < listed.size():
		_add_fold("more", "%d more" % (listed.size() - shown.size()))
		_mark_new(folds["more"], has_new)


func _add_group(id: String, words: String, on_focus := Callable()) -> Button:
	var btn := _list_button(id, words, UiTokens.LABEL, UiTokens.GAP_L)
	if on_focus.is_valid():
		var _read_it := btn.focus_entered.connect(on_focus)
	var _press := btn.pressed.connect(func() -> void:
		_play_ui("menu_confirm")
		open_group(id)
		_pulse_detail())
	groups[id] = btn
	return btn


func _add_fold(id: String, words: String) -> void:
	var btn := _list_button(id, words, UiTokens.BODY, _indent())
	btn.add_theme_color_override("font_color", UiTokens.quiet())
	var _press := btn.pressed.connect(func() -> void:
		_play_ui("menu_confirm")
		open_fold(id))
	folds[id] = btn


# The row under the cursor is the one that is read; the first one is read at once.
func _add_row(id: String, words: String, on_focus: Callable, on_press := on_focus) -> Button:
	var btn := _list_button(id, words, UiTokens.BODY, _indent())
	var _read_it := btn.focus_entered.connect(on_focus)
	var _press := btn.pressed.connect(func() -> void:
		_play_ui("menu_confirm")
		on_press.call()
		_pulse_detail())
	if _start == null:
		_start = btn
		on_focus.call()
	return btn


func _indent() -> int:
	return UiTokens.GAP_L if groups.is_empty() else UiTokens.GAP_XXL


func _list_button(id: String, words: String, font_size: int, left: int) -> Button:
	var btn := Button.new()
	btn.name = id
	btn.text = words
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	btn.custom_minimum_size = Vector2(0.0, UiTokens.TARGET)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", UiFonts.bold())
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Palette.SAND)
	btn.add_theme_color_override("icon_normal_color", Palette.LEDGER_CREAM)
	btn.add_theme_constant_override("icon_max_width", DOT)
	PageShell.dress_inset_row(btn, false, UiTokens.GAP_S, left)
	var _focus := btn.focus_entered.connect(func() -> void:
		if not _suppress_focus_audio:
			_play_ui("menu_move"))
	_list.add_child(btn)
	_focus_ring.append(btn)
	return btn


func _mark_new(btn: Button, is_new: bool) -> void:
	btn.icon = Icons.shape("disc") if is_new else null
	btn.accessibility_description = "new" if is_new else ""


func _hold(btn: Control) -> void:
	if not is_visible_in_tree():
		return
	_suppress_focus_audio = true
	btn.grab_focus()
	_suppress_focus_audio = false


func _scroll_to_focus() -> void:
	# A list that became shorter keeps its old bar otherwise.
	_scroll.queue_sort()
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if held != null and _list.is_ancestor_of(held):
		_scroll.ensure_control_visible(held)
		if held in groups.values():
			# What came out below it is what was asked for.
			_scroll.set_deferred("scroll_vertical", int(held.position.y))


func _move(direction: int) -> void:
	PageShell.move_focus(_focus_ring + [back], get_viewport(), direction)


func _input(event: InputEvent) -> void:
	PageShell.handle_tabbed_input(self, event, step_tab, _move)
