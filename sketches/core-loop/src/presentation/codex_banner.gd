extends Control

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
const ScreenBusy := preload("res://src/ui/screen_busy.gd")


const HOLD := 2.5
const IN_TIME := 0.22
const OUT_TIME := 0.3
const WIDTH := 360.0
const MARGIN := 18.0
const TOAST_COLUMN := 800.0
const CARD_HOLD := 4.0
const CARD_WORDS := 18
const CARD_WORD_HOLD := 0.2
const CARD_HOLD_MAX := 8.0
const MAX_HELD := 3
const GLYPH_CARD := 120.0
const BANNER_HEIGHT := 125.0
const CARD_HEIGHT := 184.0
const CARD_LINES := 7
const GLYPH_PERIOD := 1.2
const DEFAULT_KIND := "synergy_discovered"
const TINT_KICKER_LIFT := 0.35

var shown := 0
var last_title := ""
var cards := false
var profile = null
var storage_dir := ""
var last_style := ""
var last_audio_cue := ""
var cards_shown := 0
var now_ms: Callable = SimClock.msec
var audio = null

signal came_up(key: String)

var _queue: Array = []
var _events = null
var _flow = null
var _busy = null
var _slot := ""
var _session_seen := {}
var _style_name := "banner"
var _hold := HOLD
var _in_time := IN_TIME
var _out_time := OUT_TIME
var _glyph: Control
var _glyph_shape := "star"
var _equipment: Texture2D
var _ingredients: Array = []
var _glyph_color := Color.WHITE
var _started_ms := -1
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
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(Palette.CHARCOAL.darkened(0.24), 0.97)
	_style.set_border_width_all(2)
	_style.border_width_bottom = 4
	_style.border_width_top = 1
	_style.corner_radius_top_left = 6
	_style.corner_radius_top_right = 6
	_style.corner_radius_bottom_left = 6
	_style.corner_radius_bottom_right = 6
	_style.content_margin_left = 14
	_style.content_margin_right = 16
	_style.content_margin_top = 10
	_style.content_margin_bottom = 12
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
	_glyph = Control.new()
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glyph.custom_minimum_size = Vector2(GLYPH_CARD, GLYPH_CARD)
	_glyph.visible = false
	_glyph.draw.connect(_draw_glyph)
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
	_body.custom_minimum_size = Vector2(WIDTH - 90.0, 0.0)
	_body.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78))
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
							dismiss(false))
				watch(ctx.events)
		node = node.get_parent()


func _resolve_audio():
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
	return _busy == null or _busy.settled(ScreenBusy.FIND_HOLD)


func held() -> bool:
	return not showing() and not _queue.is_empty()


func show_discovery(title: String, category: String, detail := "", kicker := "New synergy", id := "", kind := DEFAULT_KIND,
		tint = null, every_time := false) -> void:
	if title.strip_edges() == "":
		return
	var style := "banner"
	var key := id if id != "" else "%s:%s" % [category, title]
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


func showing() -> bool:
	return _started_ms >= 0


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
	if not showing() or _style_name == "banner":
		return
	var pressed := false
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		pressed = event.is_pressed() and not (event is InputEventKey and event.echo)
	elif event is InputEventJoypadMotion:
		pressed = absf(event.axis_value) > 0.6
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
	_style.content_margin_bottom = 6 if card else 12
	_body.add_theme_constant_override("line_spacing", -2 if card else 3)
	_icon.visible = not card
	_glyph.visible = card
	_kicker.visible = true
	_hold = HOLD
	_in_time = IN_TIME
	_out_time = OUT_TIME
	_panel.custom_minimum_size = Vector2(WIDTH, 0.0)
	_body.custom_minimum_size = Vector2(WIDTH - 90.0, 0.0)
	_body.max_lines_visible = -1
	_body.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_title.add_theme_font_size_override("font_size", 24)
	_body.add_theme_font_size_override("font_size", WordBudget.CAPTION_MIN_PX)
	if card:
		var side := GLYPH_CARD
		_glyph.custom_minimum_size = Vector2(side, side)
		_body.custom_minimum_size = Vector2(WIDTH - side - 12.0 - 30.0, 0.0)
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


func show_next() -> void:
	if _queue.is_empty():
		return
	var head: Array = _queue[0]
	if head[4] == "auto" and _was_seen(head[6]):
		if _busy != null:
			_busy.done(head[6])
		_queue.pop_front()
		show_next()
		return
	if _busy != null and not _busy.may_show(head[6], ScreenBusy.FIND_HOLD):
		return
	_slot = head[6]
	var item: Array = _queue.pop_front()
	var entry := CodexStyle.category(item[1])
	var color: Color = item[7] if item[7] is Color else entry["color"]
	var style: String = item[4]
	if style == "auto":
		style = "card"
		_mark_seen(item[6])
	_apply_style(style, entry, item[5])
	if item[7] is Color:
		_glyph_color = color
	var id := String(item[6]).trim_prefix("set:").trim_prefix("part:")
	_equipment = EquipmentAtlas.for_id(id)
	_ingredients = ingredients(id) if _equipment != null and style == "card" else []
	_icon.texture = _equipment if _equipment != null else CodexStyle.icon(item[1], item[7])
	_kicker.visible = _equipment == null
	if _equipment != null and style == "banner":
		# Keep the same landing space when the emblem replaces the category line.
		_panel.custom_minimum_size.y = minf(BANNER_HEIGHT, ScreenRegions.rect("toasts", _screen()).size.y)
	_glyph.queue_redraw()
	_kicker.text = String(entry["label"]).to_upper()
	if item[8]:
		_kicker.text = "%s  ·  %s" % [String(item[3]).to_upper(), _kicker.text]
	_kicker.add_theme_color_override("font_color", color.lightened(TINT_KICKER_LIFT) if item[7] is Color else color)
	_panel.accessibility_name = "%s. %s" % [_kicker.text, item[0]]
	_title.text = item[0]
	_body.text = item[2]
	_body.visible = item[2] != ""
	if _style_name == "card":
		_hold = card_hold(item[2])
	_panel.reset_size()
	_style.border_color = color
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
	if _started_ms < 0:
		show_next()
		return
	# A bigger card took the screen: this one has been read or missed.
	if WhyCallout.warden_fight_live(_flow) or _busy != null and not _busy.holds(_slot):
		dismiss(false)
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
		_glyph.queue_redraw()


func _place(slide: float) -> void:
	_panel.position = Vector2(lerpf(_screen().x + MARGIN, rest_position().x, slide), rest_position().y)
	_panel.modulate.a = clampf(slide * 1.4, 0.0, 1.0)


func rest_position() -> Vector2:
	var screen := _screen()
	var band := ScreenRegions.rect("toasts", screen)
	var panel := _panel.get_combined_minimum_size()
	var x := screen.x - MARGIN - panel.x
	var beside := x >= (screen.x + TOAST_COLUMN) * 0.5 + MARGIN and panel.y <= band.size.y
	if beside:
		return Vector2(x, band.position.y)
	return Vector2(x, band.end.y + MARGIN)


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


func _draw_ingredients(at: Vector2, tint: Color) -> void:
	if _ingredients.size() == 2:
		for i in 2:
			var center := at + Vector2.RIGHT * (i * 66.0 - 33.0)
			_glyph.draw_texture_rect(_ingredients[i], Rect2(center - Vector2.ONE * 22.0, Vector2.ONE * 44.0), false)
		for axis in [Vector2.RIGHT, Vector2.DOWN]:
			_glyph.draw_line(at - axis * 6.0, at + axis * 6.0, Color.WHITE, 2.0, true)
	else:
		_glyph.draw_texture_rect(_ingredients[0], Rect2(at - Vector2.ONE * 24.0, Vector2.ONE * 48.0), false)
		for i in Synergies.AT:
			var x := (i - (Synergies.AT - 1) * 0.5) * 68.0
			_glyph.draw_colored_polygon(_poly(at + Vector2(x, 0), 6.0, 4, 0.0), tint)
	var tip := at + Vector2.DOWN * 36.0
	_glyph.draw_polyline(PackedVector2Array([tip + Vector2(-9, -6), tip, tip + Vector2(9, -6)]), tint, 3.0, true)


func _draw_glyph() -> void:
	if _started_ms < 0:
		return
	var side := _glyph.size.x
	var c := Vector2(side, _glyph.size.y) * 0.5
	var r := minf(side, _glyph.size.y) * 0.32
	var t := (int(now_ms.call()) - _started_ms) / 1000.0
	var ph := 0.25 if MotionPrefs.reduced_motion else fmod(t / GLYPH_PERIOD, 1.0)
	var pulse := 1.0 if MotionPrefs.reduced_motion else 1.0 + 0.1 * sin(ph * TAU)
	var col := _glyph_color
	if not _ingredients.is_empty():
		_draw_ingredients(Vector2(c.x, 26.0), col)
		c.y = (_glyph.size.y + 64.0) * 0.5
		r = (_glyph.size.y - 66.0) * 0.30
	_glyph.draw_circle(c, r * 1.5, Color(Palette.CHARCOAL.darkened(0.5), 0.9))
	_glyph.draw_arc(c, r * 1.5, 0.0, TAU, 48, Palette.COPPER, 2.0, true)
	for i in 4:
		_glyph.draw_circle(c + Vector2.from_angle(i * PI * 0.5) * r * 1.5, 2.5, Palette.BRASS)
	_glyph.draw_arc(c, r * (1.0 + 0.55 * ph), 0.0, TAU, 40, Color(col, 1.0 - ph), 2.0)
	if _equipment != null:
		var ext := Vector2.ONE * r * 1.3 * pulse
		_glyph.draw_texture_rect(_equipment, Rect2(c - ext, ext * 2.0), false)
		return
	var lw := maxf(2.0, r * 0.14)
	match _glyph_shape:
		"ring":
			_glyph.draw_arc(c, r * pulse, 0.0, TAU, 40, col, lw)
			_glyph.draw_circle(c, r * 0.22, col)
		"diamond":
			_glyph.draw_colored_polygon(_poly(c, r * pulse, 4, ph * PI * 0.5), col)
		"square":
			_glyph.draw_colored_polygon(_poly(c, r * pulse * 1.15, 4, PI * 0.25 + 0.25 * sin(ph * TAU)), col)
		"chevron", "arrow":
			for i in 3:
				var o := fmod(ph + i / 3.0, 1.0)
				var x := lerpf(-r, r, o)
				var a := sin(o * PI)
				var pts := PackedVector2Array([c + Vector2(x - r * 0.35, -r * 0.6), c + Vector2(x + r * 0.25, 0.0), c + Vector2(x - r * 0.35, r * 0.6)])
				_glyph.draw_polyline(pts, Color(col, a), lw)
			if _glyph_shape == "arrow":
				_glyph.draw_line(c + Vector2(-r, 0.0), c + Vector2(r * 0.6, 0.0), Color(col, 0.6), lw)
		"burst":
			for i in 8:
				var ang := i * TAU / 8.0 + ph * 0.5
				var d := Vector2.from_angle(ang)
				_glyph.draw_line(c + d * r * 0.35, c + d * r * (0.7 + 0.5 * ph), col, lw)
		"bar":
			var w := r * 2.0
			_glyph.draw_rect(Rect2(c + Vector2(-r, -r * 0.25), Vector2(w, r * 0.5)), Color(col, 0.35), true)
			_glyph.draw_rect(Rect2(c + Vector2(-r, -r * 0.25), Vector2(w * ph, r * 0.5)), col, true)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI * 0.5 + i * PI / 5.0 + ph * TAU * 0.25) * r * pulse * (1.0 if i % 2 == 0 else 0.45))
			_glyph.draw_colored_polygon(pts, col)
		"cross":
			var d := Vector2.from_angle(PI * 0.25 + ph * TAU * 0.25) * r * pulse
			var e := Vector2(-d.y, d.x)
			_glyph.draw_line(c - d, c + d, col, lw)
			_glyph.draw_line(c - e, c + e, col, lw)
		"wave":
			for i in 3:
				var o := fmod(ph + i / 3.0, 1.0)
				_glyph.draw_arc(c, r * (0.3 + 0.9 * o), 0.0, TAU, 40, Color(col, 1.0 - o), lw)
		"core":
			_glyph.draw_circle(c, r * 0.6 * pulse, col)
			_glyph.draw_arc(c, r, ph * TAU, ph * TAU + TAU * 0.7, 32, col, lw)
		_:
			_glyph.draw_circle(c, r * 0.5 * pulse, col)


static func _poly(c: Vector2, radius: float, n: int, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(c + Vector2.from_angle(rot + i * TAU / n) * radius)
	return pts


func _exit_tree() -> void:
	if profile != null and profile.has_method("flush_pending"):
		profile.flush_pending()
