extends Control

const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const Palette := preload("res://src/core/palette.gd")
const CodexStyle := preload("res://src/presentation/codex_style.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const EquipmentAtlas := preload("res://src/presentation/equipment_atlas.gd")
const Synergies := preload("res://src/build/synergies.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const WordBudget := preload("res://src/core/word_budget.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const CluePictures := preload("res://src/presentation/clue_pictures.gd")
const CausePlate := preload("res://src/ui/cause_plate.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")


const HOLD := 2.5
const IN_TIME := 0.22
const OUT_TIME := 0.3
const WIDTH := 360.0
const MARGIN := 18.0
const DROP := 22.0
const CARD_HOLD := 4.0
const CARD_WORDS := 18
const CARD_WORD_HOLD := 0.2
const CARD_HOLD_MAX := 8.0
const MAX_HELD := 3
const BANNER_HEIGHT := 125.0
const CARD_HEIGHT := 92.0
const CARD_LINES := 7
const DEFAULT_KIND := "synergy_discovered"
# A knock or a kill the player brought off: its card shows a machine and a name, which says something only in the fight.
const DEEDS := ["build", "enemy"]
const TINT_KICKER_LIFT := 0.35

var shown := 0
var last_title := ""
var cards := false
var profile = null
var storage_dir := ""
var last_style := ""
var last_audio_cue := ""
var cards_shown := 0
# The clue of the entry coming up, by its id: what the two pictures are taken from.
var clue_of := Callable()
var now_ms: Callable = SimClock.msec
var audio = null

signal came_up(key: String)

var _queue: Array = []
var _events = null
var _flow = null
var _busy = null
var _slot := ""
var _up: Array = []
var _session_seen := {}
var _style_name := "banner"
var _hold := HOLD
var _in_time := IN_TIME
var _out_time := OUT_TIME
var _glyph: CausePlate
var _glyph_shape := "star"
var _equipment: Texture2D
var _ingredients: Array = []
var _glyph_color := Palette.LEDGER_CREAM
var _pictures: Array[String] = []
var _started_ms := -1
var _hushed_ms := 0
var _quiet := false
var _panel: PanelContainer
var _icon: TextureRect
var _kicker: Label
var _title: Label
var _body: Label
var _style: StyleBoxFlat


func _init() -> void:
	name = "CodexBanner"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style = CausePlate.ground()
	_panel.add_theme_stylebox_override("panel", _style)
	_panel.custom_minimum_size = Vector2(WIDTH, 0.0)
	add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_panel.add_child(row)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(44, 44)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_icon)
	_glyph = CausePlate.new()
	row.add_child(_glyph)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	_kicker = Label.new()
	_kicker.name = "Category"
	_kicker.add_theme_font_size_override("font_size", WordBudget.CAPTION_MIN_PX)
	column.add_child(_kicker)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 24)
	column.add_child(_title)
	_body = Label.new()
	_body.name = "Description"
	_body.add_theme_font_size_override("font_size", WordBudget.CAPTION_MIN_PX)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(WIDTH - 92.0, 0.0)
	_body.add_theme_color_override("font_color", CausePlate.QUIET)
	_title.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	column.add_child(_body)
	visible = false


func _ready() -> void:
	var node := get_parent()
	while node != null and (_events == null or audio == null):
		if audio == null:
			var found_audio = node.get("audio")
			if found_audio != null and found_audio.has_method("play"):
				audio = found_audio
			elif node.has_method("audio"):
				var via_fn = node.audio()
				if via_fn != null and via_fn.has_method("play"):
					audio = via_fn
		if _events == null:
			var ctx = node.get("ctx")
			if ctx != null and ctx.get("events") != null:
				_flow = ctx.get("flow")
				_busy = ctx.get("screen_busy")
				if _busy != null:
					_busy.lost.connect(func(key: String):
						if key == _slot and _started_ms >= 0:
							var again := _up if _busy.gift_unread(key) else []
							dismiss(false)
							_wait_again(again))
				watch(ctx.events)
		node = node.get_parent()


func _resolve_audio() -> Variant:
	if audio != null and audio.has_method("play"):
		return audio
	var node := get_parent()
	while node != null:
		var found_audio = node.get("audio")
		if found_audio != null and found_audio.has_method("play"):
			audio = found_audio
			return audio
		if node.has_method("audio"):
			var via_fn = node.audio()
			if via_fn != null and via_fn.has_method("play"):
				audio = via_fn
				return audio
		node = node.get_parent()
	return null


func _play_discovery_cue(style: String, kind: String) -> void:
	var cue := "lore_found" if style == "card" else "found_chime"
	last_audio_cue = cue
	var target = _resolve_audio()
	if target != null:
		target.play(kind if kind != "" else DEFAULT_KIND, 0.0, 1.0, "UI", cue, 1)


func watch(events) -> void:
	if _events == events or not events.has_signal("player_hit"):
		return
	_events = events
	if events.has_signal("stage_entered"):
		events.stage_entered.connect(func(_stage: int, retry: bool):
			if profile != null and profile.has_method("flush_pending"):
				profile.flush_pending()
			dismiss(retry or not cards))


func calm() -> bool:
	return _busy == null or _busy.settled(WhyCallout.CALM_SECONDS)


func held() -> bool:
	return not showing() and not _queue.is_empty()


func show_discovery(title: String, category: String, detail := "", kicker := "New synergy", id := "", kind := DEFAULT_KIND,
		tint = null, every_time := false) -> void:
	if title.strip_edges() == "":
		return
	var style := "banner"
	var key := id if id != "" else "%s:%s" % [category, title]
	if _won() and _is_deed([title, category, detail, kicker, style, kind, key, tint, every_time]):
		return
	if cards:
		style = "auto"
		_open_record()
		if _queue.any(func(item: Array): return item[6] == key):
			return
		if every_time:
			style = "banner" if _was_seen(key) else "auto"
		elif _was_seen(key) or _queue.size() >= MAX_HELD:
			return
	var item := [title, category, detail, kicker, style, kind, key, tint, every_time]
	var at := _queue.size()
	if every_time:
		at = 0
		while at < _queue.size() and _queue[at][8]:
			at += 1
	_queue.insert(at, item)
	if _busy != null:
		_busy.request(key, every_time)
	if not showing():
		show_next()


# Taken down before anybody could read it: it goes first once the screen is quiet.
func _wait_again(item: Array) -> void:
	if item.is_empty():
		return
	# It counts as seen already, so it has to say itself which kind of card it is.
	item[4] = _style_name
	_queue.push_front(item)
	var busy: ScreenBusy = _busy
	busy.give_back(String(item[6]))


func showing() -> bool:
	return _started_ms >= 0


func quiet(on: bool) -> void:
	_quiet = on


func queued() -> int:
	return _queue.size()


func has_queued(key: String) -> bool:
	return showing() and _slot == key or _queue.any(func(item: Array): return item[6] == key)


func emblem() -> Texture2D:
	if not showing():
		return null
	return _equipment if _glyph.visible else _icon.texture


func dismiss(clear_queue := true) -> void:
	_started_ms = -1
	visible = false
	if _busy != null:
		_busy.done(_slot)
		_slot = ""
	if clear_queue:
		if _busy != null:
			for item in _queue:
				_busy.done(item[6])
		_queue.clear()


# The fight is won and the gates stand. A deed that still waited for the screen is not told any more. The logbook has it,
# and the next time it is done in a fight its card comes.
func drop_deeds() -> void:
	for item: Array in _queue.filter(_is_deed):
		_queue.erase(item)
		if _busy != null:
			_busy.done(item[6])
	if showing() and _is_deed(_up):
		dismiss(false)


func _won() -> bool:
	return _flow != null and _flow.calm()


static func _is_deed(item: Array) -> bool:
	return item[1] in DEEDS and item[5] == DEFAULT_KIND and not item[8] and Synergies.evolution_pair(item[6]).is_empty() and Synergies.row(item[6]).is_empty()


# Told about on another card: a later find of it raises none here.
func mark_seen(key: String) -> void:
	_open_record()
	_mark_seen(key)


func _open_record() -> void:
	if profile == null and storage_dir != "":
		profile = UiProfile.new(storage_dir)


func _was_seen(key: String) -> bool:
	return profile.discovered(key) if profile != null else _session_seen.has(key)


func _mark_seen(key: String) -> void:
	if profile != null:
		profile.mark_discovered(key)
	else:
		_session_seen[key] = true


func _input(event: InputEvent) -> void:
	# The press that answers a choice does not take away a find nobody can see behind it.
	if not showing() or not visible or _style_name == "banner":
		return
	var pressed := false
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		pressed = event.is_pressed() and not (event is InputEventKey and event.echo)
	elif event is InputEventJoypadMotion:
		pressed = absf(event.axis_value) > 0.6
	# A gift comes while one steers: a key that drives the ball puts it away only once it can have been read.
	if pressed and _busy != null and _busy.gift_unread(_slot) and FlourishPlayer.play_verb(event):
		return
	if pressed:
		dismiss(false)
		show_next()


static func card_hold(line: String) -> float:
	var extra := maxi(line.split(" ", false).size() - CARD_WORDS, 0)
	return minf(CARD_HOLD + CARD_WORD_HOLD * extra, CARD_HOLD_MAX)


func _apply_style(style: String, entry: Dictionary, kind: String) -> void:
	_style_name = style
	var card := style == "card"
	_style.content_margin_top = 6 if card else 10
	_style.content_margin_bottom = 6 if card else 10
	_body.add_theme_constant_override("line_spacing", -2 if card else 3)
	_icon.visible = not card
	_glyph.visible = card
	_kicker.visible = false
	_hold = HOLD
	_in_time = IN_TIME
	_out_time = OUT_TIME
	_panel.custom_minimum_size = Vector2(WIDTH, 0.0)
	_body.custom_minimum_size = Vector2(WIDTH - 92.0, 0.0)
	_body.max_lines_visible = -1
	_body.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_title.add_theme_font_size_override("font_size", 24)
	_body.add_theme_font_size_override("font_size", WordBudget.CAPTION_MIN_PX)
	if card:
		_title.add_theme_font_size_override("font_size", 21)
		_body.add_theme_font_size_override("font_size", WordBudget.CAPTION_MIN_PX)
		_body.max_lines_visible = CARD_LINES
		_body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_panel.custom_minimum_size = Vector2(WIDTH, CARD_HEIGHT)
		_hold = CARD_HOLD
	if card:
		var row := EventKinds.row(kind) if EventKinds.has(kind) else EventKinds.row(DEFAULT_KIND)
		_glyph_shape = String(row["shape"])
		_glyph_color = row["color"]


# What is found while a choice is open waits in the queue, without a sound.
func show_next() -> void:
	if _queue.is_empty() or _quiet:
		return
	var head: Array = _queue[0]
	if head[4] == "auto" and _was_seen(head[6]):
		if _busy != null:
			_busy.done(head[6])
		_queue.pop_front()
		show_next()
		return
	if _busy != null and (_busy.gives_way(head[6], _next_box()) or not _busy.may_show_gift(head[6], head[8])):
		return
	_slot = head[6]
	var item: Array = _queue.pop_front()
	_up = item.duplicate()
	var entry := CodexStyle.category(item[1])
	var color: Color = item[7] if item[7] is Color else entry["color"]
	var style: String = item[4]
	if style == "auto":
		style = "card"
		_mark_seen(item[6])
	_apply_style(style, entry, item[5])
	var id := String(item[6]).trim_prefix("set:").trim_prefix("part:")
	_equipment = EquipmentAtlas.for_id(id)
	_ingredients = ingredients(id) if _equipment != null and style == "card" else []
	_pictures = []
	if style == "card" and clue_of.is_valid() and _ingredients.is_empty():
		_pictures.assign(CluePictures.pair(String(clue_of.call(id))))
	_icon.texture = _equipment if _equipment != null else CodexStyle.icon(item[1], item[7])
	if _equipment != null and style == "banner":
		# Keep the same landing space when the emblem replaces the category line.
		_panel.custom_minimum_size.y = minf(BANNER_HEIGHT, ScreenRegions.rect("toasts", _screen()).size.y)
	if style == "card":
		_lay_card()
	_kicker.text = String(entry["label"]).to_upper()
	if item[8]:
		_kicker.text = "%s  ·  %s" % [String(item[3]).to_upper(), _kicker.text]
	_kicker.add_theme_color_override("font_color", color.lightened(TINT_KICKER_LIFT) if item[7] is Color else color)
	_panel.accessibility_name = "%s. %s" % [_kicker.text, item[0]]
	_title.text = item[0]
	_body.text = item[2]
	# On the card the pictures say it, and the sentence waits in the logbook. The small banner draws none.
	_body.visible = item[2] != "" and _pictures.is_empty() and not (style == "card" and _ingredients.size() == 2)
	if _style_name == "card":
		_hold = card_hold(item[2]) if _body.visible else HOLD
	_panel.reset_size()
	last_style = _style_name
	if _style_name == "card":
		cards_shown += 1
	shown += 1
	last_title = item[0]
	_started_ms = int(now_ms.call())
	visible = true
	_place(1.0 if MotionPrefs.reduced_motion else 0.0)
	_play_discovery_cue(_style_name, String(item[5]))
	came_up.emit(item[6])


func _process(_delta: float) -> void:
	# An open choice has the screen to itself. What was up is read afterwards, for as long as it had left.
	if _quiet:
		if visible:
			visible = false
			_hushed_ms = int(now_ms.call())
		return
	if showing() and not visible:
		visible = true
		_started_ms += int(now_ms.call()) - _hushed_ms
	if _started_ms < 0:
		show_next()
		return
	# A bigger card took the screen: this one has been read or missed.
	if WhyCallout.warden_fight_live(_flow) or _busy != null and not _busy.holds(_slot):
		dismiss(false)
		return
	if _busy != null and _busy.gives_way(_slot, Rect2(rest_position(), _panel.size)):
		return
	var t := (int(now_ms.call()) - _started_ms) / 1000.0
	var total := _in_time + _hold + _out_time
	if t >= total:
		dismiss(false)
		show_next()
		return
	var slide := 1.0
	if not MotionPrefs.reduced_motion:
		if t < _in_time:
			var x := t / _in_time
			slide = 1.0 + 0.08 * sin(x * PI) if x > 0.6 else x / 0.6
		elif t > _in_time + _hold:
			slide = 1.0 - (t - _in_time - _hold) / _out_time
	_place(slide)
	if _glyph.visible and not MotionPrefs.reduced_motion:
		_glyph.step(t)


func _place(slide: float) -> void:
	_panel.position = rest_position() - Vector2(0.0, DROP * (1.0 - slide))
	_panel.modulate.a = clampf(slide * 1.4, 0.0, 1.0)


# Where the card stands now. Empty while there is none.
func card_rect() -> Rect2:
	return _panel.get_global_rect() if showing() and visible else Rect2()


func rest_position() -> Vector2:
	var screen := _screen()
	var band := ScreenRegions.rect("toasts", screen)
	var panel := _panel.get_combined_minimum_size()
	return Vector2((screen.x - panel.x) * 0.5, band.position.y)


# The most room the next card can take.
func _next_box() -> Rect2:
	var band := ScreenRegions.rect("toasts", _screen())
	return Rect2((_screen().x - WIDTH) * 0.5, band.position.y, WIDTH, minf(BANNER_HEIGHT, band.size.y))


func _screen() -> Vector2:
	return get_viewport_rect().size if is_inside_tree() else Vector2(1600.0, 900.0)


static func ingredients(id: String) -> Array:
	var pair := Synergies.evolution_pair(id)
	if pair.size() == 2:
		var parts := pair.map(EquipmentAtlas.for_id)
		return [] if parts.has(null) else parts
	var maker := String(Synergies.row(id).get("maker", ""))
	if maker != "":
		var seal := EquipmentAtlas.for_id("maker:" + maker)
		if seal != null:
			return [seal]
	return []


func _lay_card() -> void:
	if not _ingredients.is_empty() or not _pictures.is_empty():
		_glyph.show_cause(_ingredients, _pictures)
	elif _equipment != null:
		_glyph.show_cause([_equipment], [] as Array[String])
	else:
		_glyph.show_cause([], [_glyph_shape] as Array[String], _glyph_color)
	_body.custom_minimum_size = Vector2(WIDTH - _glyph.custom_minimum_size.x - 48.0, 0.0) if _pictures.is_empty() else Vector2.ZERO
	_panel.custom_minimum_size = Vector2(0.0, CARD_HEIGHT)


func _exit_tree() -> void:
	if profile != null and profile.has_method("flush_pending"):
		profile.flush_pending()
