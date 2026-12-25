extends Node

signal finished(id: String, skipped: bool)
signal started(id: String)

const Rows := preload("res://src/presentation/flourish_rows.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const WordBudget := preload("res://src/core/word_budget.gd")
const CrewTicket := preload("res://src/presentation/crew_ticket.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const CrestMark := preload("res://src/core/crest_mark.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const Inset := preload("res://src/presentation/flourish_inset.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")

const LAYER := 39
const SKIP_GRACE := 1.5
const SEEN_SHARE := 0.6
const MAX_QUEUED := 3
const QUEUE_WAIT := 6.0
const PLAY_ACTIONS := ["cl_forward", "cl_back", "cl_left", "cl_right", "cl_jump", "cl_boost", "cl_haul", "cl_fire", "cl_harpoon"]
const AVOID_GROUP := "flourish_avoid"
const SPEECH_KEEP_CLEAR_GROUP := "speech_keep_clear"
# A caption that waits for the gates comes back only when they are this far from it.
const GATE_BACK := 24.0
const AVOID_GAP := 12.0
const FACT_KINDS := ["card", "caption", "stamp", "inset"]
const WRITTEN := ["card", "caption"]
const HOLDS_VOICES := ["card", "caption", "stamp"]
const SLOT := "flourish"
const WORLD_LAYER := 1
# A speaker is in the picture this far in from its edges, and whatever stands this near them does not hide them.
const SEEN_INSET := 0.06
const SEEN_SLACK_M := 6.0
const NO_TICKET := ".no_ticket"
# A win's beats move on at any key, driving keys included.
const WIN_BEATS := ["rout", "sign_on"]
# With the win's beats, the rows that belong to a fight and are not held back by one.
const FIGHT_BEATS := ["warden_reveal", "arrival", "phase"]
const INK := Color("17141a")
const PAPER := Color("f3ecdc")
const SFX_FILL := Color("ffd23f")
const COLUMN_X := 0.03
const COLUMN_WIDTH := 0.30
const SLOT_Y := {"left_top": 0.30, "left_low": 0.50}
const STAMP_OVERLAP := 0.0
const STAMP_GAP := 14.0
const STAMP_RIGHT := 0.58
const STAMP_MIN_SHARE := 0.25
const STAMP_CENTRE_Y := 0.40
const PLAY_VIEW := Rect2(0.34, 0.30, 0.60, 0.28)
const INSET_VIEW := Rect2(0.715, 0.295, 0.25, 0.32)
const INSET_TILT := 2.0
const BASE_HEIGHT := 1080.0

static var reduced_motion := false

var ctx
var playing := false
var id := ""
var short := false
var clock := 0.0
var _wall := 0.0
var run_seed := 0
var played: Array = []
var hold_intro := Callable()
# Told the plate's rects and whether it is already waiting: true while play is behind them.
var in_the_way := Callable()
# Whether a line that `waits` may be said yet. Without it nothing keeps the line back.
var may_say := Callable()
# When the waiting line was first allowed, and when it was said.
var _allowed_at := INF
var _said_at := INF
var _card_waiting := false
# The plate gave the card slot up for the view and has not had it back; `_behind_card` says that
# only another card stands in its way now.
var _gave_way := false
var _behind_card := false
var _waited := 0.0

var _pieces: Array = []
var _started: Array[bool] = []
var _live: Array = []
var _anchors := {}
var _queue: Array = []
var _form := ""
var _seen_key := ""
var _wait := 0.0
# This playing draws no ticket: see `no_ticket_first_time` in flourish_rows.gd.
var _ticketless := false
var _layer: CanvasLayer
var _overlay: Control
var _lines: Control
var _tweens: Array[Tween] = []


func setup(ctx_ref) -> void:
	name = "FlourishPlayer"
	add_to_group(PlayerFx.KEEP_GROUP)
	add_to_group(PlayerFx.FLOURISH_GROUP)
	add_to_group(ScreenCards.GROUP)
	ctx = ctx_ref
	if ctx != null and ctx.get("events") != null:
		ctx.events.achievement_earned.connect(func(earned: String):
			if earned == "patch_spliced":
				play("patch_sign_on"))
		ctx.events.player_hit.connect(func(_amount: float, _source: String): _drop_introduction())
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _busy() != null:
		_busy().lost.connect(func(key: String):
			if key == SLOT:
				_layer.visible = false)
	_layer = CanvasLayer.new()
	_layer.name = "Flourish"
	_layer.layer = LAYER
	add_child(_layer)
	_lines = Lines.new()
	_lines.name = "FlourishLines"
	_lines.player = self
	_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_lines)
	_overlay = Control.new()
	_overlay.name = "FlourishOverlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_overlay)
	set_process(false)


func play(row_id: String, seed_value := -1, anchors := {}, form := "") -> bool:
	if not Rows.has(row_id):
		return false
	if playing:
		if Rows.priority(row_id) <= Rows.priority(id):
			_expire_queue()
			if _queue.size() >= MAX_QUEUED:
				return false
			_queue.append([row_id, seed_value, anchors, form, 0.0])
			return true
		# A card that gives something and was held back the whole time is not cut: it follows.
		if _card_waiting and clock <= 0.0 and _gives(id):
			_queue.push_front([id, run_seed, _anchors, _form, 0.0])
		else:
			_finish("preempted", false)
			if playing:
				_queue.push_front([row_id, seed_value, anchors, form, 0.0])
				return true
	_start(row_id, seed_value, anchors, form)
	return true


func length() -> float:
	if id == "":
		return 0.0
	var longest := Rows.length(id, short)
	for piece in _pieces:
		if piece.has("waits") and _said_at < INF:
			return minf(longest, _said_at + float(piece["for"]) + float(Rows.row(id).get("settle", 0.0)))
	return longest


func skip() -> void:
	if playing:
		_finish("skipped")


func stop_all() -> void:
	_queue.clear()
	if playing:
		_finish("stopped", false)


func queued() -> Array:
	return _queue.map(func(entry): return entry[0])


func reading(row_id := "") -> bool:
	if row_id != "" and row_id in queued():
		return true
	if not playing or (row_id != "" and id != row_id):
		return false
	var quiet := float(Rows.row(id).get("quiet", 0.0))
	return _pieces.any(func(piece): return String(piece.kind) in HOLDS_VOICES and clock < _ends(piece) + quiet)


func _ends(piece: Dictionary) -> float:
	return (_said_at if piece.has("waits") else float(piece.at)) + float(piece["for"])


func holding_rout() -> bool:
	return playing and Rows.row(id).get("on") == "rout" and reading()


func has(row_id: String) -> bool:
	return (playing and id == row_id) or row_id in queued()


func in_window(row_id: String, from: float, to: float) -> bool:
	return playing and id == row_id and clock >= from and clock < to


func close_up() -> bool:
	if not playing:
		return false
	for piece in _pieces:
		if String(piece.kind) == "inset" and clock < float(piece.at) + float(piece["for"]) and _subject_of(piece) != null:
			return true
	return false


func live_kinds() -> Array:
	return _live.map(func(entry): return String(entry.piece.kind))


func live_nodes() -> Array:
	return _live.map(func(entry): return entry.node)


func _start(row_id: String, seed_value: int, anchors: Dictionary, form: String) -> void:
	id = row_id
	_form = form
	run_seed = seed_value if seed_value >= 0 else _run_seed()
	var profile = _profile() if form == "" else null
	var key: String = Rows.SEEN_PREFIX + row_id
	short = form == "short" or (profile != null and profile.is_seen(key))
	_ticketless = profile != null and not short and Rows.row(row_id).get("no_ticket_first_time", false) \
		and not profile.is_seen(key + NO_TICKET)
	# A ticket nobody was shown is not seen: it comes in full the next time.
	_seen_key = key if profile != null and not short and not _ticketless else ""
	if _ticketless:
		_mark_seen(key + NO_TICKET)
	for entry in _live.duplicate():
		_drop(entry)
	_clear_lines()
	var cage = anchors.get("cage")
	var way: String = cage.story_way() if is_instance_valid(cage) and cage.has_method("story_way") else ""
	_pieces = Rows.resolve(row_id, short, run_seed, way)
	_started.clear()
	_started.resize(_pieces.size())
	_started.fill(false)
	_anchors = anchors
	clock = 0.0
	_allowed_at = INF
	_said_at = INF
	_wall = 0.0
	_wait = Rows.wait(row_id)
	_waited = 0.0
	_gave_way = false
	_behind_card = false
	_free_card()
	playing = true
	set_process(true)
	started.emit(row_id)
	advance(0.0)


func _run_seed() -> int:
	if ctx != null and ctx.get("run") != null:
		return int(ctx.run.run_seed)
	return 0


func _profile():
	return ctx.get("profile") if ctx != null else null


func _process(delta: float) -> void:
	if not playing:
		return
	if _sync_layer():
		_waited = 0.0
		_advance(delta)
	elif _card_waiting and not _behind_card and not _gives(id):
		# Words held back this long are about a moment that has passed.
		_waited += delta
		if _waited > QUEUE_WAIT:
			_finish("expired")


func _busy():
	return ctx.get("screen_busy") if ctx != null else null


# The row's words are the screen's one card while it is speaking (screen_busy.gd).
func _has_card() -> bool:
	var busy = _busy()
	if busy == null or not reading():
		return true
	var row := Rows.row(id)
	var on := String(row.get("on", ""))
	# A card already up stays when a named fight begins; one not yet up waits it out.
	if not busy.holds(SLOT) and busy.named_fight() and not (on in WIN_BEATS or on in FIGHT_BEATS):
		return false
	# STAGE, STORY, BOSS and VICTORY in ScreenBusy.Rank; a crew line or a phase line is a LINE.
	var rank: int = busy.Rank.LINE
	if on == "rout":
		rank = busy.Rank.VICTORY
	elif on == "arrival":
		rank = busy.Rank.BOSS
	elif on in ["sign_on", "rescue", "handoff"] or row.has("pilot"):
		rank = busy.Rank.STORY
	elif on in ["warden_reveal", "stage_clear", "world_clear"]:
		rank = busy.Rank.STAGE
	return busy.claim(SLOT, rank)


# A crew member's card is what the player gets for the deed: it is never let go unseen.
static func _gives(row_id: String) -> bool:
	return Rows.row(row_id).has("pilot")


func _slot_free() -> bool:
	var busy = _busy()
	return busy == null or busy.showing() in ["", SLOT]


func _free_card() -> void:
	var busy = _busy()
	if busy != null:
		busy.done(SLOT)


func _introducing() -> bool:
	return id.ends_with("warden_reveal") or String(Rows.row(id).get("on", "")) == "arrival"


# The fight has reached the player: a boss's name card is not read after that.
func _drop_introduction() -> void:
	if not playing or not _introducing():
		return
	for i in _pieces.size():
		if String(_pieces[i].kind) == "card":
			_started[i] = true
	for entry in _live.duplicate():
		if String(entry.piece.kind) == "card":
			_drop(entry)


# A boss's name plate never hides the ball or the thing to hit: it waits.
func _covers_play() -> bool:
	if not in_the_way.is_valid() or not _introducing():
		return false
	var plates: Array[Rect2] = []
	for entry in _live:
		if String(entry.piece.kind) != "sfx_word" and is_instance_valid(entry.node) and entry.node is Control:
			plates.append(entry.node.get_global_rect())
	return in_the_way.call(plates, _card_waiting)


# The player chooses by the gates' own words: a crew line over them waits.
func _covers_gates() -> bool:
	if not is_inside_tree():
		return false
	var grow := GATE_BACK if _card_waiting else 0.0
	for node in get_tree().get_nodes_in_group(SPEECH_KEEP_CLEAR_GROUP):
		for kept: Rect2 in node.keep_clear_rects():
			for entry in _live:
				if is_instance_valid(entry.node) and entry.node is Control and String(entry.piece.kind) != "sfx_word" and entry.node.get_global_rect().grow(grow).intersects(kept):
					return true
	return false


func _sync_layer() -> bool:
	var paused := (is_inside_tree() and get_tree().paused) or (id == "cold_open" and hold_intro.is_valid() and bool(hold_intro.call()))
	# A plate nobody sees holds no card slot. Once the view is clear it waits for the slot to be free:
	# taking it by rank would cut off the card that came up meanwhile.
	var covering := not paused and (_covers_play() or _covers_gates())
	if covering:
		_free_card()
		_gave_way = true
	_behind_card = not paused and not covering and _gave_way and not _slot_free()
	_card_waiting = covering or _behind_card or (not paused and not _has_card())
	if Rows.row(id).get("own_clock", false):
		_card_waiting = false
	if not paused and not _card_waiting:
		_gave_way = false
	paused = paused or _card_waiting
	if _layer.visible == paused:
		_layer.visible = not paused
		# _start builds the ticket at time zero, while Drive can still hold it
		# completely offstage. Only fold a line the player has actually seen.
		if paused and clock > 0.0:
			for entry in _live:
				if entry.node is CrewTicket:
					entry.node.fold()
	return not paused


func _input(event: InputEvent) -> void:
	if skippable() and not get_tree().paused and skips(event) and (String(Rows.row(id).get("on", "")) in WIN_BEATS or not play_verb(event)):
		skip()


func skippable() -> bool:
	return playing and _wall >= SKIP_GRACE and not bool(Rows.row(id).get("play_out", false))


static func play_verb(event: InputEvent) -> bool:
	for action in PLAY_ACTIONS:
		if InputMap.has_action(action) and InputMap.event_is_action(event, action):
			return true
	return false


const WHEEL := [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]


static func skips(event: InputEvent) -> bool:
	return (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed and not event.button_index in WHEEL) \
		or (event is InputEventJoypadButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed)


func advance(delta: float) -> void:
	if not playing:
		return
	# A skip can start the next row before another process frame. Apply its
	# visibility even when the caller is stepping the clock by hand.
	_sync_layer()
	_advance(delta)


func _advance(delta: float) -> void:
	# What is queued behind a row that holds back does not grow old meanwhile.
	if _wait > 0.0:
		_wait -= delta
		if _wait > 0.0:
			return
		delta = -_wait
		_wait = 0.0
	clock += delta
	_wall += delta / maxf(Engine.time_scale, 0.01)
	for entry in _queue:
		entry[4] = float(entry[4]) + delta
	if clock >= length():
		_finish("")
		return
	for words_pass in [false, true]:
		for i in _pieces.size():
			var piece: Dictionary = _pieces[i]
			if (String(piece.kind) == "sfx_word") != words_pass:
				continue
			if not _started[i] and _due(piece):
				_started[i] = true
				if piece.has("waits"):
					_said_at = clock
				var node := _build(piece) if not (_ticketless and piece.get("slot", "") == "ticket") else null
				if node != null:
					node.set_meta("flourish_kind", String(piece.kind))
					_live.append({"piece": piece, "node": node, "end": _ends(piece)})
					if String(piece.kind) in FACT_KINDS:
						_yield_words(node)
	for entry in _live.duplicate():
		if clock >= float(entry.end):
			_drop(entry)
		elif entry.node is CrewTicket:
			entry.node.advance(clock, reduced_motion)
		elif String(entry.piece.kind) == "sfx_word" and is_instance_valid(entry.node) and entry.node.visible:
			_place_word(entry.node, entry.piece)
		elif String(entry.piece.kind) == "stamp" and entry.piece.has("anchor"):
			var at := _stamp_above(entry.node, _subject_of(entry.piece))
			if entry.node.position != at:
				entry.node.position = at
				_yield_words(entry.node)
	if not reading():
		_free_card()
	if _lines != null and String(_lines.get("mode")) != "":
		_lines.queue_redraw()


func _due(piece: Dictionary) -> bool:
	if clock < float(piece.at) or not piece.has("waits"):
		return clock >= float(piece.at)
	# However long it is kept back, the row has the time left to say it whole.
	if clock >= Rows.length(id, short) - float(piece["for"]) - float(Rows.row(id).get("settle", 0.0)):
		return true
	if may_say.is_valid() and not bool(may_say.call()):
		return false
	_allowed_at = minf(_allowed_at, clock)
	return clock >= _allowed_at + float(piece.waits) or _before_the_speaker(float(piece.near))


# The ball is near whoever speaks, and the player sees them.
func _before_the_speaker(near: float) -> bool:
	var who := _speaker()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if who == null or camera == null or ctx == null or ctx.get("player") == null:
		return false
	var at := who.global_position
	if ctx.player.shown_position().distance_to(at) > near or camera.is_position_behind(at):
		return false
	var screen := _screen()
	if not Rect2(screen * SEEN_INSET, screen * (1.0 - 2.0 * SEEN_INSET)).has_point(camera.unproject_position(at)):
		return false
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position, at, WORLD_LAYER))
	return hit.is_empty() or hit["position"].distance_to(at) <= SEEN_SLACK_M


func _speaker() -> Node3D:
	return get_tree().get_first_node_in_group(ScreenCards.SPEAKER) as Node3D if is_inside_tree() else null


func _finish(cut: String, next := true) -> void:
	var skipped := cut != ""
	var record := {"id": id, "s": snappedf(minf(clock, length()), 0.01), "full": not short, "skipped": skipped, "held": 0.0, "cut": cut}
	if _seen_key != "" and (not skipped or clock >= length() * SEEN_SHARE):
		_mark_seen(_seen_key)
	_seen_key = ""
	played.append(record)
	playing = false
	_free_card()
	set_process(false)
	for entry in _live.duplicate():
		_drop(entry)
	for tween in _tweens:
		if tween.is_valid():
			tween.kill()
	_tweens.clear()
	_clear_lines()
	var done := id
	id = ""
	_anchors = {}
	finished.emit(done, skipped)
	_log(record)
	if next:
		_expire_queue()
	if next and not _queue.is_empty() and not playing:
		var entry: Array = _queue.pop_front()
		_start(entry[0], entry[1], entry[2], entry[3])


func _expire_queue() -> void:
	for entry in _queue.duplicate():
		if float(entry[4]) > QUEUE_WAIT and not _gives(entry[0]) or not _anchors_alive(entry[2]):
			_queue.erase(entry)
			var record := {"id": entry[0], "s": 0.0, "full": false, "skipped": true, "held": 0.0, "cut": "expired"}
			played.append(record)
			finished.emit(entry[0], true)
			_log(record)


func _log(record: Dictionary) -> void:
	if ctx != null and ctx.get("run") != null:
		var log: Array = ctx.run.get_meta("flourishes", [])
		log.append(record)
		ctx.run.set_meta("flourishes", log)


func _anchors_alive(anchors: Dictionary) -> bool:
	for name in anchors:
		if not is_instance_valid(anchors[name]):
			return false
	return true


func _mark_seen(key: String) -> void:
	var profile = _profile()
	if profile == null or not profile.mark_seen(key):
		return
	if profile.get("can_save") and not profile.save():
		push_warning("flourish: profile not saved: %s" % profile.last_error)


func _drop(entry: Dictionary) -> void:
	_live.erase(entry)
	if String(entry.piece.kind) in FACT_KINDS:
		_room_changed()
	if String(entry.piece.kind) == "speed_lines":
		_clear_lines()
	var node = entry.node
	if is_instance_valid(node) and node is Node:
		if node is CanvasItem:
			node.hide()
		node.queue_free()


func _clear_lines() -> void:
	if _lines == null:
		return
	_lines.set("mode", "")
	_lines.set("tint", Color.WHITE)
	_lines.queue_redraw()


func _yield_words(node: Control) -> void:
	_room_changed()
	var rect := node.get_global_rect()
	for entry in _live:
		if String(entry.piece.kind) == "sfx_word" and is_instance_valid(entry.node) and entry.node.visible \
				and entry.node.get_global_rect().intersects(rect):
			entry.node.visible = false


func _room_changed() -> void:
	var room = get_tree().get_first_node_in_group(PlayerFx.ROOM_GROUP) if is_inside_tree() else null
	if room != null:
		room.keep_clear_changed()


func _screen() -> Vector2:
	return get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920.0, 1080.0)


func _scale() -> float:
	return maxf(0.5, _screen().y / BASE_HEIGHT)


func _build(piece: Dictionary) -> Node:
	if piece.get("slot", "") == "ticket":
		return _ticket(piece)
	match String(piece.kind):
		"card":
			return _card(piece.card, String(piece.get("slot", "left_top")))
		"stamp":
			return _stamp(piece)
		"caption":
			if piece.get("slot", "") == "spoken":
				return _spoken(String(piece.text), float(piece["for"]))
			return _caption(String(piece.text), String(piece.get("slot", "left_top")))
		"sfx_word":
			var label := _label(String(piece.text), int(72 * _scale()), SFX_FILL, int(10 * _scale()))
			label.name = "FlourishWord"
			label.rotation_degrees = -6.0
			_overlay.add_child(label)
			if not _place_word(label, piece):
				label.queue_free()
				return null
			_pop(label, 1.5)
			return label
		"inset":
			return _inset(piece)
		"speed_lines":
			if reduced_motion:
				return null
			_lines.set("mode", "speed")
			var line_colour: Color = _colour(String(piece.get("colour", ""))) if piece.has("colour") else Color.WHITE
			_lines.set("tint", line_colour)
			var marker := Control.new()
			_overlay.add_child(marker)
			return marker
	push_warning("flourish: unknown piece kind %s in %s" % [piece.kind, id])
	return null


func _colour(palette_name: String) -> Color:
	return (Palette as Script).get_script_constant_map().get(palette_name, Palette.HAZARD)


func _column_at(slot: String) -> Vector2:
	return Vector2(COLUMN_X, float(SLOT_Y.get(slot, SLOT_Y.left_top))) * _screen()


func _label(text: String, font_size: int, color: Color, outline := 0) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", UiFonts.bold())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if outline > 0:
		label.add_theme_color_override("font_outline_color", INK)
		label.add_theme_constant_override("outline_size", outline)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _wrapped(text: String, font_size: int) -> Label:
	var label := _label(text, font_size, INK)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = _column_right() - _screen().x * COLUMN_X - 40.0 * _scale()
	return label


func _panel(fill: Color, border: int) -> PanelContainer:
	var s := _scale()
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = INK
	box.set_border_width_all(maxi(2, int(border * s)))
	box.shadow_color = INK
	box.shadow_offset = Vector2(5.0, 5.0) * s
	box.shadow_size = 1
	box.content_margin_left = 14.0 * s
	box.content_margin_right = 14.0 * s
	box.content_margin_top = 8.0 * s
	box.content_margin_bottom = 10.0 * s
	panel.add_theme_stylebox_override("panel", box)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


func _ticket(piece: Dictionary) -> Control:
	var at := _column_at("left_top")
	var s := _scale()
	var width := floorf(minf(424.0 * s, _column_right() - at.x))
	var size := maxi(WordBudget.CAPTION_MIN_PX, roundi(21.0 * s))
	if id == "cold_open":
		var crew_size := maxi(WordBudget.CAPTION_MIN_PX, roundi(24.0 * s))
		var line := _label(piece.text, crew_size, Palette.LEDGER_CREAM) if piece.kind == "caption" else null
		var crew := CrewTicket.new(line, width, maxf(44.0, roundf(64.0 * s)))
		_overlay.add_child(crew)
		_seat(crew, at)
		return crew
	var stamp := _colour(piece.colour)
	var ticket := VBoxContainer.new()
	ticket.name = "ShiftTicket"
	ticket.add_theme_constant_override("separation", 0)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 0)
	ticket.add_child(header)
	if piece.kind == "caption":
		ticket.custom_minimum_size.x = width
		header.add_child(_ticket_tab(piece.card[0], size, INK, PAPER))
		header.add_child(_ticket_tab(piece.card[1], size, stamp))
		var body := _panel(PAPER, 2)
		var line := _label(piece.text, size, INK)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = width - 28.0 * s
		body.add_child(line)
		ticket.add_child(body)
	else:
		header.add_child(_ticket_tab(piece.text, size, stamp))
	_overlay.add_child(ticket)
	_seat(ticket, at)
	return ticket


func _ticket_tab(text: String, size: int, fill: Color, ink := INK) -> PanelContainer:
	var tab := _panel(fill, 2)
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label := _label(text, size, ink)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tab.add_child(label)
	return tab


# The same dark steel plate the boss wears at the top of the screen.
func _steel() -> PanelContainer:
	var panel := _panel(Palette.STEEL_PLATE, 1)
	var plate := panel.get_theme_stylebox("panel") as StyleBoxFlat
	plate.border_color = Palette.STEEL_RIM
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(4)
	plate.shadow_offset = Vector2.ZERO
	plate.shadow_size = 2
	return panel


func _card(card: Array, slot: String) -> Control:
	var s := _scale()
	var panel := _steel()
	panel.name = "FlourishCard"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(2 * s))
	panel.add_child(column)
	column.add_child(_label(String(card[0]), int(40 * s), Palette.LEDGER_CREAM))
	if card.size() > 1:
		column.add_child(_label(String(card[1]), maxi(WordBudget.CAPTION_MIN_PX, int(22 * s)), Palette.STEEL_QUIET))
	_overlay.add_child(panel)
	_seat(panel, _column_at(slot))
	_pop(panel, 1.12, 0.0)
	return panel


func _caption(text: String, slot: String) -> Control:
	var line := _wrapped(text, maxi(WordBudget.CAPTION_MIN_PX, int(24 * _scale())))
	line.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	var plate := _steel()
	plate.name = "FlourishCaption"
	plate.add_child(line)
	_overlay.add_child(plate)
	_seat(plate, _column_at(slot))
	return plate


# A line said to the player: in the middle, low, straight on the picture, and the speaker's lamp goes with it.
func _spoken(text: String, seconds: float) -> Control:
	var line := _label(text, WordBudget.SPOKEN_PX, Palette.SAND, 6)
	line.name = "FlourishSpoken"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	line.offset_left = WordBudget.SPOKEN_SIDE
	line.offset_right = -WordBudget.SPOKEN_SIDE
	line.offset_top = -WordBudget.SPOKEN_UP
	line.offset_bottom = -WordBudget.SPOKEN_UP + WordBudget.SPOKEN_HEIGHT
	var who := _speaker()
	if who != null and who.has_method("speak"):
		who.speak(seconds)
	return line


func _anchor(name: String) -> Node3D:
	var node = _anchors.get(name)
	return node if is_instance_valid(node) and node is Node3D and node.is_inside_tree() else null


func _subject_of(piece: Dictionary) -> Node3D:
	return _anchor(String(piece.get("anchor", "")))


func _inset(piece: Dictionary) -> Control:
	var subject := _subject_of(piece)
	if subject == null:
		return null
	var home := _anchor(String(piece.get("home", "")))
	var toward := _anchor(String(piece.get("toward", "")))
	var rests: Vector3 = home.global_position if home != null else subject.global_position
	var screen := _screen()
	var inset := Inset.new()
	inset.name = "FlourishInset"
	inset.add_to_group(AVOID_GROUP)
	_overlay.add_child(inset)
	inset.frame(subject, rests, toward.global_position if toward != null else rests + Vector3.BACK,
		INSET_VIEW.size * screen, maxi(3, int(6 * _scale())))
	inset.position = INSET_VIEW.position * screen
	inset.rotation_degrees = INSET_TILT
	inset.still = reduced_motion
	_pop(inset, 1.2)
	return inset


func _seat(node: Control, at: Vector2) -> void:
	node.reset_size()
	var screen := _screen()
	var tilt_y := node.size.x * absf(sin(deg_to_rad(node.rotation_degrees))) + 2.0
	var floor_y := ScreenRegions.rect("prompts", screen).position.y - 8.0 * _scale() - tilt_y
	var ceiling := ScreenRegions.rect("toasts", screen).end.y + tilt_y
	node.position = Vector2(at.x, maxf(ceiling, minf(at.y, floor_y - node.size.y)))


func _stamp_above(label: Control, subject: Node3D) -> Vector2:
	var screen := _screen()
	var centre := Vector2(0.5, STAMP_CENTRE_Y) * screen
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if subject != null and camera != null and not camera.is_position_behind(subject.global_position):
		centre = camera.unproject_position(subject.global_position) - Vector2(0.0, screen.y * 0.19)
	var margin := (label.size + Vector2(label.size.y, label.size.x) * absf(sin(label.rotation))) * 0.7 + Vector2.ONE * 30.0 * _scale()
	return centre.clamp(margin, screen - margin) - label.size * 0.5


func _stamp_tag(label: Label, colour: Color) -> void:
	var pad := 18.0 * _scale()
	var wide := label.size.x
	var high := label.size.y
	var middle := wide * 0.5
	var plate := Polygon2D.new()
	plate.show_behind_parent = true
	plate.color = INK
	plate.polygon = PackedVector2Array([Vector2(0, 0), Vector2(wide + pad, 0), Vector2(wide, high),
		Vector2(middle + pad, high), Vector2(middle, high + pad), Vector2(middle - pad, high), Vector2(-pad, high)])
	label.add_child(plate)
	var notch := Polygon2D.new()
	notch.color = colour
	notch.polygon = PackedVector2Array([Vector2(middle - pad * 0.6, high), Vector2(middle + pad * 0.6, high), Vector2(middle, high + pad * 0.6)])
	label.add_child(notch)


func _stamp(piece: Dictionary) -> Control:
	var colour := _colour(String(piece.get("colour", "HAZARD")))
	var pilot := String(Rows.row(id).get("pilot", ""))
	if pilot != "":
		return _crew_badge(pilot, piece.text, colour)
	var label := _label(String(piece.text), int(56 * _scale()), colour, int(12 * _scale()))
	label.name = "FlourishStamp"
	label.rotation_degrees = -8.0
	_overlay.add_child(label)
	label.reset_size()
	if piece.get("slot", "column") == "centre":
		if piece.has("anchor"):
			_stamp_tag(label, colour)
		label.position = _stamp_above(label, _subject_of(piece))
		_pop(label, 1.4)
	else:
		_seat(label, _stamp_at(label))
		_pop(label, 1.4, 0.0)
	return label


func _crew_badge(pilot: String, caption: String, colour: Color) -> Control:
	var badge := Control.new()
	badge.name = "CrewBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fit := maxf(0.75, _scale())
	badge.custom_minimum_size = Vector2(246, 178) * fit
	badge.rotation_degrees = -6.0
	badge.draw.connect(CrestMark.crew_mark.bind(badge, pilot))
	_overlay.add_child(badge)
	var title := _label(pilot.to_upper(), int(36 * fit), CrestMark.IVORY, int(9 * fit))
	var line := _label(caption, maxi(WordBudget.CAPTION_MIN_PX, int(20 * fit)), colour, int(7 * fit))
	for label in [title, line]:
		badge.add_child(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size.x = badge.custom_minimum_size.x
		label.position.y = (101.0 if label == title else 144.0) * fit
	badge.reset_size()
	_seat(badge, _stamp_at(badge))
	_pop(badge, 1.2)
	return badge


func _avoid_rects() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	for node in get_tree().get_nodes_in_group(AVOID_GROUP):
		if node is Control and node.is_visible_in_tree():
			out.append(node.get_global_rect())
	return out


func _column_right() -> float:
	return minf(_screen().x * (COLUMN_X + COLUMN_WIDTH), _avoid_right())


func _avoid_right() -> float:
	var screen := _screen()
	var right := INF
	var top: float = screen.y * SLOT_Y.left_top
	var band := Rect2(0.0, top, screen.x, ScreenRegions.rect("prompts", screen).position.y - top)
	for rect in _avoid_rects():
		if rect.intersects(band) and rect.position.x > screen.x * COLUMN_X:
			right = minf(right, rect.position.x - AVOID_GAP * _scale())
	return right


func _stamp_at(label: Control) -> Vector2:
	var screen := _screen()
	var top: Control = null
	for entry in _live:
		if String(entry.piece.kind) in WRITTEN and is_instance_valid(entry.node):
			if top == null or entry.node.position.y < top.position.y:
				top = entry.node
	if top == null:
		return _column_at("left_top")
	var top_tilt := top.size.y * absf(sin(deg_to_rad(top.rotation_degrees)))
	var stamp_tilt := label.size.y * absf(sin(deg_to_rad(label.rotation_degrees)))
	var start := top.position.x + top.size.x + top_tilt + stamp_tilt + STAMP_GAP * _scale()
	var limit := minf(screen.x * STAMP_RIGHT, _avoid_right())
	var room := maxf(0.0, limit - start)
	if label is Label and label.size.x * (1.0 - STAMP_OVERLAP) > room:
		var share := clampf(room / (label.size.x * (1.0 - STAMP_OVERLAP)), STAMP_MIN_SHARE, 1.0)
		label.add_theme_font_size_override("font_size", int(label.get_theme_font_size("font_size") * share))
		label.reset_size()
	var x := maxf(screen.x * COLUMN_X, minf(start - label.size.x * STAMP_OVERLAP, limit - label.size.x))
	return Vector2(x, top.position.y + top.size.y * 0.5 - label.size.y * 0.5)


func keep_clear_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for entry in _live:
		if String(entry.piece.kind) == "sfx_word" or not is_instance_valid(entry.node) or not entry.node is Control:
			continue
		var node: Control = entry.node
		if node.is_visible_in_tree():
			out.append(node.get_global_rect())
	return out


func card_rects() -> Array[Rect2]:
	return keep_clear_rects()


func word_rects(exclude = null) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for entry in _live:
		if String(entry.piece.kind) != "sfx_word" or not is_instance_valid(entry.node) or not entry.node is Control:
			continue
		if exclude != null and entry.node == exclude:
			continue
		var node: Control = entry.node
		if node.is_visible_in_tree():
			out.append(node.get_global_rect().grow(PlayerFx.WORD_WARNING_GAP * 0.5))
	return out


func _place_word(label: Control, piece: Dictionary) -> bool:
	var screen := _screen()
	var share: Vector2 = piece.get("at_share", Vector2(0.62, 0.36))
	var anchor = _anchors.get(String(piece.get("anchor", "")))
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if is_instance_valid(anchor) and anchor is Node3D and anchor.is_inside_tree() and camera != null \
			and not camera.is_position_behind(anchor.global_position):
		share = camera.unproject_position(anchor.global_position + Vector3.UP * 2.0) / screen
	label.reset_size()
	var view := Rect2(PLAY_VIEW.position * screen, PLAY_VIEW.size * screen)
	var asked := share * screen - label.size * 0.5
	var gap := AVOID_GAP * _scale()
	var pop_scale := 1.0 if reduced_motion else 1.5
	var rot := absf(sin(label.rotation))
	var extent := Vector2(label.size.x * pop_scale + label.size.y * pop_scale * rot,
		label.size.y * pop_scale + label.size.x * pop_scale * rot)
	var pad := (extent - label.size) * 0.5
	var spots: Array[Vector2] = [asked, asked + Vector2(0.0, -label.size.y - gap), asked + Vector2(0.0, label.size.y + gap),
		asked + Vector2(label.size.x + gap, 0.0), asked - Vector2(label.size.x + gap, 0.0),
		asked + Vector2(0.0, extent.y + gap), asked - Vector2(extent.x + gap, 0.0), asked + Vector2(extent.x + gap, 0.0)]
	var room = get_tree().get_first_node_in_group(PlayerFx.ROOM_GROUP) if is_inside_tree() else null
	var avoid := _avoid_rects()
	var facts := keep_clear_rects()
	for i in spots.size():
		var at := Vector2(clampf(spots[i].x, view.position.x, maxf(view.position.x, view.end.x - label.size.x)),
			clampf(spots[i].y, view.position.y, maxf(view.position.y, view.end.y - label.size.y)))
		var rect := Rect2(at, label.size)
		var pop_rect := Rect2(at - pad, extent)
		if avoid.any(func(r): return r.intersects(rect)) or facts.any(func(fact): return fact.intersects(pop_rect)):
			continue
		if room != null:
			var free: bool = room.flourish_spot_free(rect, pop_rect, label) if room.has_method("flourish_spot_free") else room.spot_free(rect)
			if not free:
				continue
		label.position = at
		return true
	return false


func _pop(node: Control, from: float, pivot_x := 0.5) -> void:
	if reduced_motion or not is_inside_tree():
		return
	node.pivot_offset = Vector2(node.size.x * pivot_x, node.size.y * 0.5)
	node.scale = Vector2.ONE * from
	var tween := create_tween()
	tween.tween_property(node, "scale", Vector2.ONE, 0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tweens.append(tween)


class Lines extends Control:
	var player
	var mode := ""
	var tint := Color.WHITE

	func _draw() -> void:
		if mode == "" or player == null:
			return
		var centre := size * 0.5
		var reach := size.length()
		var calm: bool = player.reduced_motion or MotionPrefs.reduced_motion
		var clock: float = 0.0 if calm else floorf(float(player.clock) * 30.0) / 30.0
		var primary := Color(tint.r, tint.g, tint.b, 0.28)
		var bright := Color(1.0, 1.0, 1.0, 0.34)
		for i in 48:
			var angle := TAU * i / 48.0 + clock * 0.4
			var inner := centre + Vector2.from_angle(angle) * size.y * (0.46 + 0.04 * sin(i * 7.0 + clock * 9.0))
			var width := 4.5 if i % 4 == 0 else 2.5
			draw_line(inner, centre + Vector2.from_angle(angle) * reach, bright if i % 4 == 0 else primary, width)
