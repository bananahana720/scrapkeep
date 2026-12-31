extends VBoxContainer

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const WorkOrders := preload("res://src/core/work_orders.gd")
const Achievements := preload("res://src/core/achievements.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const MenuSounds := preload("res://src/presentation/menu_sounds.gd")


const STATUS_TEXT := {"none": "", "unencountered": "Unencountered", "new": "New", "available": "Available"}
const TABS := ["entries", "arcs", "pairs", "trail", "foreman"]
const TAB_WORDS := {"entries": "Entries", "arcs": "Crew arcs", "pairs": "Chemistry", "trail": "Wire trail", "foreman": "Foreman"}
const Icons := preload("res://src/ui/icons.gd")
const MARKS := {
	"build": ["bolt", Palette.AMBER],
	"world": ["diamond", Palette.TURQUOISE],
	"enemy": ["target", Palette.COPPER],
	"npc": ["tag", Palette.SAND],
	"coop": ["rings", Palette.SLATE_INK],
}
const WIDTH := 1152.0
const SERIAL := 81
const OPEN_FADE := 0.12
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
const HINT_PARTS := [
	{"cap": "key_q", "say": "Q"},
	{"cap": "key_e", "say": "E"},
	{"say": "tabs"},
	{"cap": "key_enter", "say": "Enter"},
	{"say": "read"},
]
const HINT_PARTS_PAD := [
	{"cap": "pad_lb", "say": "LB"},
	{"cap": "pad_rb", "say": "RB"},
	{"say": "tabs"},
	{"cap": "pad_a", "say": "A"},
	{"say": "read"},
]

var rows := {}
var arc_rows := {}
var pair_rows := {}
var trail_rows := {}
var tab_buttons := {}
var active_tab := "entries"
var detail: Label
var back: Button
var audio = null
var last_audio_cue := ""

var _list: VBoxContainer
var _scroll: ScrollContainer
var _detail_panel: PanelContainer
var _summary_label: Label
var _stamp: TextureRect
var _badge: Label
var _progress: ProgressBar
var _codex
var _profile
var _sitting := false
var _pages: Array = []
var _focus_ring: Array[Control] = []
var _menu_sounds := MenuSounds.new()
var _open_tween: Tween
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

	var header := PanelContainer.new()
	header.name = "LogbookHeader"
	header.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	header.custom_minimum_size = Vector2(WIDTH, 0.0)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(header, UiTokens.Hand.KEEPER, UiTokens.GAP_XL, UiTokens.GAP_L)
	add_child(header)

	var hcol := VBoxContainer.new()
	hcol.add_theme_constant_override("separation", UiTokens.GAP_XS)
	hcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(hcol)

	var strip := HBoxContainer.new()
	strip.name = "TabStrip"
	strip.add_theme_constant_override("separation", UiTokens.GAP_S)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hcol.add_child(strip)
	for tab_id in TABS:
		var btn := PageShell.tab_button("Tab_" + tab_id, TAB_WORDS[tab_id], 106.0, UiTokens.CAPTION, UiTokens.Hand.KEEPER, 110 + tab_id.hash())
		btn.pressed.connect(func(): show_tab(tab_id))
		strip.add_child(btn)
		tab_buttons[tab_id] = btn

	_summary_label = UiDraw.label(UiTokens.CAPTION, Palette.SAND, "", HORIZONTAL_ALIGNMENT_LEFT)
	hcol.add_child(_summary_label)

	var split := HBoxContainer.new()
	split.name = "SplitView"
	split.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.custom_minimum_size = Vector2(WIDTH, 0.0)
	split.add_theme_constant_override("separation", UiTokens.GAP_M)
	split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(split)

	var list_plate := PanelContainer.new()
	list_plate.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_plate.custom_minimum_size = Vector2(506.0, 0.0)
	list_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(list_plate, UiTokens.Hand.KEEPER, UiTokens.GAP_L, UiTokens.GAP_L)
	split.add_child(list_plate)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	list_plate.add_child(_scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", UiTokens.GAP_S)
	_scroll.add_child(_list)

	_detail_panel = PanelContainer.new()
	_detail_panel.name = "DetailPlate"
	_detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_panel.custom_minimum_size = Vector2(540.0, 0.0)
	_detail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_detail_hand(UiTokens.Hand.KEEPER)
	split.add_child(_detail_panel)

	var sheet := VBoxContainer.new()
	sheet.add_theme_constant_override("separation", UiTokens.GAP_L)
	_detail_panel.add_child(sheet)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", UiTokens.GAP_L)
	sheet.add_child(heading)
	var socket := PanelContainer.new()
	socket.add_theme_stylebox_override("panel", UiTokens.plate(Palette.COPPER, 2))
	heading.add_child(socket)
	_stamp = TextureRect.new()
	_stamp.custom_minimum_size = Vector2(52, 52)
	_stamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stamp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	socket.add_child(_stamp)
	var legend := VBoxContainer.new()
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(legend)
	_badge = UiDraw.label(UiTokens.LABEL, Palette.AMBER, "", HORIZONTAL_ALIGNMENT_LEFT)
	legend.add_child(_badge)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = 8
	for part in ["background", "fill"]:
		var bar := StyleBoxFlat.new()
		bar.bg_color = Palette.AMBER if part == "fill" else Palette.CHARCOAL.darkened(0.55)
		_progress.add_theme_stylebox_override(part, bar)
	legend.add_child(_progress)

	var detail_scroll := ScrollContainer.new()
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(detail_scroll)

	detail = Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("line_spacing", UiTokens.GAP_XS)
	detail.add_theme_font_override("font", UiFonts.bold())
	detail.add_theme_font_size_override("font_size", UiTokens.BODY)
	detail.add_theme_color_override("font_color", Palette.SAND)
	detail_scroll.add_child(detail)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", UiTokens.GAP_XL)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(foot)

	var hints := CreditsHint.new()
	hints.name = "Keys"
	hints.setup(HINT_PARTS, HINT_PARTS_PAD)
	foot.add_child(hints)

	back = ChoiceButton.new("back", "key_esc", "Back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): _play_ui("menu_back"))
	foot.add_child(back)

	var bottom_pad := Control.new()
	bottom_pad.custom_minimum_size.y = UiTokens.GAP_L
	bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_pad)


func _ready() -> void:
	PageShell.hush_radio_toasts(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and is_inside_tree():
		_play_open_transition()


func _schematic(category: String, mark: Array) -> void:
	_stamp.texture = Icons.shape(mark[0])
	_stamp.modulate = mark[1]
	_badge.text = category.to_upper()


func _discovery(count: int, total: int) -> void:
	_progress.visible = total > 0
	_progress.max_value = maxi(total, 1)
	_progress.value = count


func _play_open_transition() -> void:
	if _open_tween != null:
		_open_tween.kill()
		_open_tween = null
	if UiTokens.reduced_motion:
		modulate.a = 1.0
		return
	modulate.a = 0.78
	_open_tween = create_tween()
	_open_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(self, "modulate:a", 1.0, OPEN_FADE)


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


func _resolve_audio() -> Variant:
	if audio != null and audio.has_method("play"):
		return audio
	var node := get_parent()
	while node != null:
		var g = node.get("game")
		if g != null and g.has_method("audio"):
			var a = g.audio()
			if a != null and a.has_method("play"):
				audio = a
				return audio
		var direct = node.get("audio")
		if direct != null and direct.has_method("play"):
			audio = direct
			return audio
		node = node.get_parent()
	return null


func _play_ui(cue: String) -> void:
	last_audio_cue = cue
	var target = _resolve_audio()
	if target == null:
		return
	var pitch := _menu_sounds.tactile_pitch(cue)
	target.play(cue, 0.0, pitch, "UI", cue, 0 if cue == "menu_move" else 1)


func refresh(codex, profile, sitting := false, pages: Array = []) -> void:
	_codex = codex
	_profile = profile
	_sitting = sitting
	_pages = pages
	active_tab = "entries"
	_rebuild()


func show_tab(tab_id: String) -> void:
	if not tab_id in TABS:
		return
	var changed := tab_id != active_tab
	active_tab = tab_id
	_rebuild()
	focus_first()
	if changed:
		_play_ui("menu_move")


func step_tab(delta: int) -> void:
	show_tab(PageShell.step_tab(TABS, active_tab, delta))


func focus_first() -> void:
	_suppress_focus_audio = true
	PageShell.focus_first(self, _focus_ring, back)
	_suppress_focus_audio = false


func open_entry(id: String) -> void:
	if _codex == null or not rows.has(id):
		return
	_codex.open_entry(id, _profile)
	for entry in _codex.entries("", _profile):
		if entry["id"] != id:
			continue
		_read_row(id, entry)
		_preview_entry(entry)
		return


func _preview_entry(entry: Dictionary) -> void:
	var words: String = _codex.entry_detail(entry.id, _profile)
	if words.is_empty():
		words = "Look for this out on the line."
	var status: String = STATUS_TEXT.get(_codex.status(entry.id, _profile), "")
	var category: String = {"npc": "Crew", "coop": "Teamwork"}.get(entry.category, String(entry.category).capitalize())
	_schematic(category + ("   /   " + status if status != "" else ""), MARKS.get(entry.category, MARKS.world))
	detail.text = "%s\n%s" % [entry.name, words]
	var scroll := detail.get_parent() as ScrollContainer
	scroll.scroll_vertical = 0


func open_arc(cast_id: String) -> void:
	var card := PilotStory.card_for(cast_id, _profile, _sitting, _codex)
	if card.is_empty():
		return
	var who := _cast_label(cast_id)
	var lines := PackedStringArray()
	var ot := int(card.get("overtime", 0))
	var head := "%s   %d of %d chapters punched" % [who, int(card.get("punched", 0)), int(card.get("total", 0))]
	if ot > 0:
		head += "   Overtime rung %d" % ot
	lines.append(head)
	lines.append("")
	for ch in card.get("chapters", []):
		var num := int(ch.get("num", 0))
		var mark := "●" if bool(ch.get("punched", false)) else "○"
		if bool(ch.get("punched", false)):
			lines.append("%s Chapter %d   %s" % [mark, num, String(ch.get("title", ""))])
			lines.append(String(ch.get("note", "")))
		else:
			lines.append("%s Chapter %d   Open" % [mark, num])
			var chase := _chapter_chase(ch)
			if chase != "":
				lines.append(chase)
		lines.append("")
	var next_ch: Dictionary = card.get("next_chase", {})
	if not next_ch.is_empty():
		var next_line := _chapter_chase(next_ch)
		if next_line != "":
			lines.append("Next lead   %s" % next_line)
	detail.text = "\n".join(lines).strip_edges()


func open_pair(pair_id: String) -> void:
	var pair: Dictionary = PilotStory.PAIRS.get(pair_id, {})
	if pair.is_empty():
		return
	var known := _known_cb()
	var stage := PilotStory.pair_stage(pair_id, known)
	var names := _pair_title(pair)
	var lines := PackedStringArray()
	lines.append("%s   %d of 3 beats" % [names, stage])
	lines.append("")
	var b1 = pair.get("spark", [])
	if stage >= 1 and b1 is Array:
		lines.append("Beat 1   Camp spark logged")
		for row in b1:
			if row is Dictionary:
				lines.append("%s   %s" % [_cast_name(String(row.get("speaker", ""))), String(row.get("text", ""))])
	else:
		lines.append("Beat 1   Walk past both pilots in camp.")
	lines.append("")
	if stage >= 2:
		var b2: Dictionary = pair.get("field", {})
		lines.append("Beat 2   Field call logged")
		var variants: Dictionary = b2.get("variants", {})
		for spk in variants:
			var vlist = variants[spk]
			if vlist is Array and not vlist.is_empty():
				lines.append("%s   %s" % [_cast_name(String(spk)), String(vlist[0])])
	else:
		lines.append("Beat 2   " + PilotStory.next_pair_beat(pair_id, _profile, _codex))
	lines.append("")
	var payoff: Dictionary = pair.get("payoff", {})
	if stage >= 3:
		lines.append("Beat 3   %s" % String(payoff.get("name", "")))
		lines.append(String(payoff.get("codex_text", "")))
		var margin := PilotStory.synthesis_margin("pair." + pair_id + ".3", known)
		if margin != "":
			lines.append(margin.strip_edges())
	else:
		lines.append("Beat 3   " + (PilotStory.next_pair_beat(pair_id, _profile, _codex) if stage == 2 else "Return to camp after a boss clear."))
	detail.text = "\n".join(lines).strip_edges()


func open_trail_node(node_id: String) -> void:
	var row: Dictionary = PilotStory.PATCH_TRAIL.get(node_id, {})
	if row.is_empty():
		return
	var known := _known_cb()
	var found := bool(known.call(node_id))
	var lines := PackedStringArray()
	lines.append("%s   %s" % [String(row.get("name", node_id)), "Logged" if found else "Signal tracked"])
	lines.append("")
	if found:
		lines.append(String(row.get("log", "")))
	else:
		lines.append(String(row.get("hint", "")))
		var clue := String(row.get("clue", ""))
		if clue != "":
			lines.append(clue)
	detail.text = "\n".join(lines).strip_edges()


func _rebuild() -> void:
	PageShell.sync_tabs(tab_buttons, active_tab)
	PageShell.clear_children(_list)
	rows.clear()
	arc_rows.clear()
	pair_rows.clear()
	trail_rows.clear()
	_focus_ring.clear()
	_apply_detail_hand(UiTokens.Hand.OLD_WORKS if active_tab == "foreman" else UiTokens.Hand.KEEPER)

	_schematic(TAB_WORDS[active_tab], {"arcs": MARKS.npc, "pairs": ["rings", Palette.AMBER], "trail": MARKS.build}.get(active_tab, MARKS.world))
	_progress.hide()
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
	_scroll.scroll_vertical = 0


func _build_entries() -> void:
	detail.text = "Select an entry to read."
	if _codex == null:
		_summary_label.text = "No codex loaded."
		return
	var listed: Array = _codex.entries("", _profile)
	var known_count := listed.filter(func(e): return bool(e.get("known", false))).size()
	_discovery(known_count, listed.size())
	_summary_label.text = "%d of %d field entries logged" % [known_count, listed.size()]
	for entry in listed:
		var id: String = entry["id"]
		var button := _row_button(id)
		_list.add_child(button)
		rows[id] = button
		_focus_ring.append(button)
		_read_row(id, entry)
		if rows.size() == 1:
			_preview_entry(entry)
		button.focus_entered.connect(_preview_entry.bind(entry))
		button.pressed.connect(func():
			_play_ui("menu_confirm")
			open_entry(id)
			_pulse_detail())


func _build_arcs() -> void:
	var shown := 0
	var punched_total := 0
	var chapters_total := 0
	var first_cast := ""
	for cast_id in PilotStory.CAST_ORDER:
		if not PilotStory.card_visible(cast_id, _profile, _sitting, _codex):
			continue
		shown += 1
		var card := PilotStory.card_for(cast_id, _profile, _sitting, _codex)
		var count := int(card.get("punched", 0))
		var chapters := int(card.get("total", 0))
		punched_total += count
		chapters_total += chapters
		var holes := ""
		for ch in card.get("chapters", []):
			holes += "●" if bool(ch.get("punched", false)) else "○"
		var btn := _row_button("arc_" + cast_id)
		btn.text = "%s   %s" % [_cast_label(cast_id), holes]
		btn.add_theme_color_override("font_color", Palette.AMBER if count >= chapters else Palette.SAND)
		btn.pressed.connect(func():
			_play_ui("menu_confirm")
			open_arc(cast_id)
			_pulse_detail())
		_list.add_child(btn)
		arc_rows[cast_id] = btn
		_focus_ring.append(btn)
		if first_cast == "":
			first_cast = cast_id
	_discovery(punched_total, chapters_total)
	_summary_label.text = "%d of %d chapters punched across %d time cards" % [punched_total, chapters_total, shown]
	if first_cast != "":
		open_arc(first_cast)
	else:
		detail.text = "No crew cards punched yet."


func _build_pairs() -> void:
	var known := _known_cb()
	var payoffs := 0
	var payable := 0
	var first_pid := ""
	for pid in PilotStory.pair_ids():
		var pair: Dictionary = PilotStory.PAIRS[pid]
		var stage := PilotStory.pair_stage(pid, known)
		var waits := PilotStory.pair_waits(pid)
		if waits and stage == 0:
			continue
		if stage >= 3:
			payoffs += 1
		if stage >= 3 or not waits:
			payable += 1
		var pips := ""
		for i in 3:
			pips += "●" if i < stage else "○"
		var btn := _row_button("pair_" + pid)
		btn.text = "%s   %s" % [_pair_title(pair), pips]
		btn.add_theme_color_override("font_color", Palette.AMBER if stage >= 3 else (Palette.SAND if stage > 0 else UiTokens.quiet()))
		btn.pressed.connect(func():
			_play_ui("menu_confirm")
			open_pair(pid)
			_pulse_detail())
		_list.add_child(btn)
		pair_rows[pid] = btn
		_focus_ring.append(btn)
		if first_pid == "":
			first_pid = pid
	_discovery(payoffs, payable)
	_summary_label.text = "%d of %d pilot pairings completed" % [payoffs, payable]
	if first_pid != "":
		open_pair(first_pid)


func _build_trail() -> void:
	var known := _known_cb()
	var visible_nodes: Array[String] = []
	var logged := 0
	for nid in PATCH_TRAIL_ORDER:
		var is_known := bool(known.call(nid))
		var is_vis := is_known or PilotStory.entry_visible(nid, known)
		if not is_vis:
			continue
		visible_nodes.append(nid)
		if is_known:
			logged += 1
		var row: Dictionary = PilotStory.PATCH_TRAIL[nid]
		var btn := _row_button("trail_" + nid)
		btn.text = "%s   %s" % [String(row.get("name", nid)), "Logged" if is_known else "Open lead"]
		btn.add_theme_color_override("font_color", Palette.AMBER if is_known else Palette.SAND)
		btn.pressed.connect(func():
			_play_ui("menu_confirm")
			open_trail_node(nid)
			_pulse_detail())
		_list.add_child(btn)
		trail_rows[nid] = btn
		_focus_ring.append(btn)
	var who := "Patch" if _patch_revealed() else "Unsigned"
	_discovery(logged, visible_nodes.size())
	_summary_label.text = "%s trail   %d of %d nodes logged" % [who, logged, visible_nodes.size()] if not visible_nodes.is_empty() else "%s trail   No leads logged yet" % who
	if visible_nodes.is_empty():
		detail.text = "No unsigned signals logged yet. Watch for rogue machines on the line."
	else:
		open_trail_node(visible_nodes[0])


func _build_foreman() -> void:
	var habits := PilotStory.classify_habits(_profile, _pages)
	var dormant := bool(habits.get("dormant", true))
	var active_axis := String(habits.get("axis", ""))
	var suppressed := bool(habits.get("suppressed", false))
	var scores: Dictionary = habits.get("scores", {})
	var runs := int(habits.get("total_runs", 0))
	_summary_label.text = "Foreman habit audit   %d shifts recorded" % runs
	for axis in PilotStory.FOREMAN_AXIS_ORDER:
		var sc := float(scores.get(axis, 0.0))
		var btn := _row_button("axis_" + axis)
		var tag := "Active" if axis == active_axis else ("Dormant" if dormant else ("Observed" if sc > 0.0 else "Quiet"))
		btn.text = "%s   %s" % [AXIS_NAMES.get(axis, axis.capitalize()), tag]
		btn.disabled = dormant
		btn.add_theme_color_override("font_color", Palette.AMBER if axis == active_axis else UiTokens.HANDS[UiTokens.Hand.OLD_WORKS].ink)
		btn.add_theme_color_override("font_disabled_color", UiTokens.HANDS[UiTokens.Hand.OLD_WORKS].quiet)
		btn.pressed.connect(func():
			_play_ui("menu_confirm")
			_show_foreman_axis(axis, habits)
			_pulse_detail())
		_list.add_child(btn)
		if not dormant:
			_focus_ring.append(btn)
	if dormant:
		detail.text = "AUDIT DORMANT\nComplete three shifts before the Foreman opens a habit column."
	elif active_axis != "":
		_show_foreman_axis(active_axis, habits)
	elif suppressed:
		detail.text = "AUDIT COOLDOWN\nThe Foreman filed an observation last shift and is holding comment for one cycle."
	else:
		detail.text = "AUDIT NOMINAL\nNo single operating habit leads your record yet."


func _show_foreman_axis(axis: String, habits: Dictionary) -> void:
	if bool(habits.get("dormant", true)):
		detail.text = "AUDIT DORMANT\nComplete three shifts before the Foreman opens a habit column."
		return
	var active_axis := String(habits.get("axis", ""))
	var sc := float(habits.get("scores", {}).get(axis, 0.0))
	var runs := int(habits.get("total_runs", 0))
	var lines := PackedStringArray()
	lines.append(String(AXIS_NAMES.get(axis, axis.capitalize())))
	lines.append("%s   %d shifts recorded" % ["Active habit" if axis == active_axis else ("Observed" if sc > 0.0 else "Quiet"), runs])
	lines.append("")
	if sc <= 0.0 and axis != active_axis:
		lines.append("No observation filed on this habit yet.")
		detail.text = "\n".join(lines)
		return
	var row: Dictionary = PilotStory.FOREMAN_AXES.get(axis, {})
	var stage_memos: Array = row.get("stage_memos", [])
	var loss_memos: Array = row.get("loss_memos", [])
	var crown_lines: Array = row.get("crown_lines", [])
	if not stage_memos.is_empty():
		lines.append(String(stage_memos[0]))
	if not loss_memos.is_empty():
		lines.append(String(loss_memos[0]))
	if not crown_lines.is_empty() and _profile != null and _profile.earned("highdraft_reached"):
		lines.append(String(crown_lines[0]))
	detail.text = "\n".join(lines)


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
	if detail != null:
		detail.add_theme_font_override("font", UiFonts.face(hand))
		detail.add_theme_color_override("font_color", UiTokens.HANDS[hand].ink)


func _known_cb() -> Callable:
	return func(id: String) -> bool:
		return _codex != null and _codex.known(id)


func _pair_title(pair: Dictionary) -> String:
	var pilots: Array = pair.get("pilots", [])
	var names: Array[String] = []
	for pid in pilots:
		names.append(_cast_name(String(pid)))
	return " and ".join(names)


func _read_row(id: String, entry: Dictionary) -> void:
	var status: String = entry["status"]
	var mark: Array = MARKS.get(entry.get("category"), MARKS.world)
	var button: Button = rows[id]
	button.icon = Icons.shape(mark[0])
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 28)
	button.add_theme_color_override("icon_normal_color", mark[1])
	var suffix: String = STATUS_TEXT.get(status, "")
	rows[id].text = ("%s   %s" % [entry["name"], suffix]) if suffix != "" else String(entry["name"])
	rows[id].add_theme_color_override("font_color", Palette.AMBER if status == "new" else Palette.SAND if entry["known"] else UiTokens.quiet())


func _row_button(id: String) -> Button:
	var button := Button.new()
	button.name = id
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size = Vector2(410.0, UiTokens.TARGET)
	button.add_theme_constant_override("h_separation", UiTokens.GAP_M)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", UiFonts.bold())
	button.add_theme_font_size_override("font_size", UiTokens.CAPTION)
	PageShell.dress_inset_row(button)
	button.focus_entered.connect(func():
		if not _suppress_focus_audio:
			_play_ui("menu_move"))
	return button


func _move(direction: int) -> void:
	PageShell.move_focus(_focus_ring + [back], get_viewport(), direction)


func _input(event: InputEvent) -> void:
	PageShell.handle_tabbed_input(self, event, step_tab, _move)
