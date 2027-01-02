extends Control

const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const InPieces := preload("res://src/core/in_pieces.gd")
const ScrapbookStore := preload("res://src/core/scrapbook_store.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Icons := preload("res://src/ui/icons.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const PrologueRows := preload("res://src/core/prologue_rows.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const InstrumentKit := preload("res://src/ui/instruments/instrument_kit.gd")
const CallerTile := preload("res://src/ui/caller_tile.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const KeyRoom := preload("res://src/ui/key_room.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
const MomentRows := preload("res://src/core/moment_rows.gd")


const TEXT_WIDTH := 330.0
const FONT := UiTokens.BODY
const PAD := Vector2(24.0, 16.0)
const TAIL := 28.0
const MAX_EXASPERATION := 5
const SLOT := "moss"
const HOLD_BASE := 1.6
const HOLD_PER_WORD := 0.3
const FADE := 0.25
const HAND := 15.0
const GESTURE_SECONDS := 0.6
const INTRO_HOLD := 4.0
# A line on a boss or a Warden belongs to the meeting. One that has waited longer than this is
# dropped unread, and the retry brings it.
const INTRO_FRESH_S := 12.0
# A Warden's line is not begun with less than this left before his fight takes it away.
const INTRO_READ_S := 2.0
# The boss's title comes up in the arena's first frames, and his line leaves it the screen.
const DOOR_S := 0.1
const KEEP_CLEAR_GROUP := "speech_keep_clear"
const KEEP_CLEAR_GAP := 8.0
const SEAT_SPEED := 900.0
const YIELD_S := 1.0 / 30.0
const PLATE_AT := Vector2(6.0, 4.0)
const EDGE_PAD_X := 12.0
const PLATE_LEAD := CallerTile.SIDE - 8.0
const PLATE_HEAD := 10.0
# The box of a caller is never lower than the plate, or the plate would hang out of it beside one line of words.
const PLATE_BOX := CallerTile.SIDE + PLATE_AT.y * 2.0
const CALL_DEFER_FRESH_S := 12.0
const CALL_BREATHE_S := 1.2
const BEAT_PHASE_TOL := 0.14
# A line a codex entry hangs on: refused, it is kept and comes later.
const OWED_KINDS := ["patch_trail", "pair_field"]
# A park's own line that could not be said in this long is no longer about where the ball is.
const TALK_FRESH_S := 12.0
# A ball that rolls for this long after a line of the crew's talk could be read has rolled on, however slowly. A
# shorter stop than ROLL_PAUSE_S is a bump on the way; one that stands longer has come back to listen.
const ROLLS_ON_S := 5.0
# A greeting that is held this long after it began is not taken up again: others have something to say.
const GREET_FRESH_S := 30.0
const ROLLING_MPS := 3.0
const ROLL_PAUSE_S := 1.0

static var reduced_motion := false

# Words went up; `said_mood` is what kind.
signal said(said_mood: String)

var text := ""
var kind := "moss_beat"
var mood := ""
var exasperation := 0.0
var shown_exasperation := 0.0
var grumble := false
var sticky := false
var gesture := ""
var _label: Label
var _tile: CallerTile
var _lead := 0.0
var _head := 0.0
var _clock := 0.0
var _rolls_for := 0.0
var _stops_for := 0.0
var _hold := 0.0
var _gesture_clock := 0.0
var _body := Vector2.ZERO
var _seat_base := 0.0
var _seated_y := -1.0
var _yield_speed := SEAT_SPEED
var _spin := 0.0
var _pop := 1.0
var _tween: Tween
var _fading := false
var _game
var _exchange: Array = []
var _exchange_index := 0
var _exchange_held := false
# The first line of a talk has been up for as long as it takes to read, and whether the player has gone on before that.
var _opener_read := false
var _leaves_talk := false
var _greets_for := 0.0
# Whether the line that was taken down last had been up long enough to be read.
var _was_read := false
var _zones_played := {}
var _acts_played := {}
var _intros_played := {}
# The boss's announced attack has this long to run.
var _attack_s := 0.0
var _intro_queue: Array = []
var _intro_showing := false
var _intro_row := {}
var _hello_due := 0
var _hello_retry := false
var _calls_played := {}
var _pair_call_used := false
var _call := {}
var _call_fresh := 0.0
var _call_quiet := LoreRows.CALL_GAP_S
var _on_air := {}
var _deferred_call := {}
var _deferred_fresh := 0.0
var _owed: Array = []
var _breathe_quiet := CALL_BREATHE_S
# Seconds since the last warning lay on the ground.
var _mark_quiet := CALL_BREATHE_S
var _talk: Array = []
var _talk_fresh := 0.0
var _beat_wait_from := -1
var _took_interact := -1000
var _call_index_ready := false
var _story_events := {}


func _ensure_call_index() -> void:
	if _call_index_ready:
		return
	_call_index_ready = true
	for pid in PilotStory.PAIRS:
		var ev := String(PilotStory.PAIRS[pid]["field"]["on"])
		_story_events[ev] = true
	for row in LoreRows.WORLD_CALLS:
		if row.get("spoken", false):
			_story_events[String(row["on"])] = true


class ExchangeInput extends Node:
	var bubble

	func _input(event: InputEvent) -> void:
		bubble._exchange_input(event)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(TEXT_WIDTH, 0.0)
	_label.add_theme_font_override("font", UiFonts.bold())
	_label.add_theme_font_size_override("font_size", FONT)
	_label.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_tile = CallerTile.new()
	_tile.name = "Caller"
	_tile.position = PLATE_AT
	add_child(_tile)


func _ready() -> void:
	_game = get_parent().game
	add_to_group(ScreenCards.GROUP)
	@warning_ignore("return_value_discarded")
	get_viewport().size_changed.connect(_keep_side)
	_install_exchange_input.call_deferred()
	_game.events.run_started.connect(_on_run_started)
	_game.events.stage_entered.connect(_on_stage_entered)
	# What Moss says about a new park is late once a cage in it is open. Whoever comes out speaks first.
	var opened: Signal = _game.events.rescue_completed
	var _heard := opened.connect(_on_rescue_completed)
	_game.events.warden_sighted.connect(_on_warden_sighted)
	_game.events.warden_engaged.connect(_on_warden_engaged)
	_game.events.boss_arena_entered.connect(_on_boss_arena_entered)
	_game.events.boss_spoke.connect(_on_boss_spoke)
	_game.events.boss_attack_telegraphed.connect(func(_id: String, seconds: float): _attack_s = maxf(_attack_s, seconds))
	_connect_calls()
	_game.events.shot_fired.connect(func(_w: String, _from: Vector3, _to: Vector3): _moved_on())
	_game.events.grapple_fired.connect(func(_anchor: Vector3): _moved_on())
	_game.events.flow_changed.connect(func(_state: String):
		if not _game.flow.in_stage():
			_end_exchange()
		if not _game.flow.in_play():
			_end_intro()
			_end_call())


func _install_exchange_input() -> void:
	var listener := ExchangeInput.new()
	listener.name = "LoreExchangeInput"
	listener.bubble = self
	listener.process_mode = Node.PROCESS_MODE_ALWAYS
	_game.add_child(listener)


func _on_run_started(_class_id: String) -> void:
	_end_exchange(false)
	_end_intro()
	_calls_played.clear()
	_pair_call_used = false
	_call = {}
	_on_air = {}
	_deferred_call = {}
	_deferred_fresh = 0.0
	_owed.clear()
	_breathe_quiet = CALL_BREATHE_S
	_mark_quiet = CALL_BREATHE_S
	_beat_wait_from = -1
	_call_quiet = LoreRows.CALL_GAP_S
	if mood == "call":
		_clear_line()
	_talk.clear()
	_hello_due = 0
	_hello_retry = false
	_took_interact = -1000
	_zones_played.clear()
	_acts_played.clear()
	_intros_played.clear()


func _on_stage_entered(stage: int, retry: bool) -> void:
	# What was told on the way is over before this park looks whether anybody has spoken in it yet.
	end_of_the_way()
	if not retry:
		for clue in PilotStory.PATCH_ROGUES.values():
			_calls_played.erase(clue)
	# A trail's directions are about the park it was found in: left behind unsaid, the entry is
	# still the player's.
	for row in _owed + [_call, _deferred_call]:
		if row.get("kind") == "patch_trail":
			_know(row)
	_owed = _owed.filter(func(row): return row.kind != "patch_trail")
	if _call.get("kind") == "patch_trail" or _deferred_call.get("kind") == "patch_trail":
		_end_call()
	_end_exchange(false)
	_end_intro()
	_hello_due = 0
	_hello_retry = retry
	InPieces.last(_begin_exchange.bind(stage, retry))
	_talk.clear()
	if not retry:
		InPieces.last(_queue_talk.bind(_arrival()))


func _on_rescue_completed(_quest: String) -> void:
	_talk.clear()


func _begin_exchange(stage: int, retry := false) -> void:
	_hello_due = 0
	if _hushed():
		return
	if stage != _game.run.stage or not _game.flow.in_stage() or _game.flow.engaged():
		return
	if _waits() or _field_fight() or _reading() or _call_up() or not _unwarned() or _danger_due():
		_hello_due = stage
		_hello_retry = retry
		return
	var world: int = _game.ctx.stages.world_of(stage)
	var local: int = _game.ctx.stages.local(stage)
	var zone := "%d-%d" % [world, local]
	if _zones_played.has(zone):
		return
	if not retry and local == 1 and stage > 1 and PrologueRows.ACT_NOTES.has(world) and not _acts_played.has(world):
		_acts_played[world] = true
		for act_row in PrologueRows.for_world(world):
			_exchange.append(act_row)
	var first_run: bool = stage == 1 and _game.screens != null and _game.screens.take_prologue()
	if first_run:
		_exchange.append(PrologueRows.FIRST_WORDS)
	var exchange_id := ""
	for row in [] if first_run else LoreRows.ROWS:
		if row["kind"] == "exchange" and row["zone"] == zone:
			if exchange_id == "":
				exchange_id = row["exchange"]
			if row["exchange"] == exchange_id:
				_exchange.append(row)
	if _exchange.is_empty():
		return
	_zones_played[zone] = true
	_exchange_index = 0
	_show_exchange_line()


func _zone_of(stage: int) -> String:
	return "%d-%d" % [_game.ctx.stages.world_of(stage), _game.ctx.stages.local(stage)]


func _on_warden_sighted(stage: int) -> void:
	_queue_intro(_zone_of(stage), true)


# A Warden that says on which floor it is introduced keeps its line through the start of its fight,
# which begins a few metres further on.
func _on_warden_engaged(_stage: int) -> void:
	_end_exchange(false)
	if _game.flow.warden != null and _game.flow.warden.has_meta("intro_within_m"):
		return
	_end_intro()


func _on_boss_arena_entered() -> void:
	_attack_s = 0.0
	# A hello that found no moment before the arena has none left, and the boss's line waits behind none.
	_hello_due = 0
	_talk.clear()
	_queue_intro(_zone_of(_game.run.stage), false)


func _on_boss_spoke(line_id: String) -> void:
	var row: Dictionary = LoreRows.BOSS_LINES.get(line_id, {})
	if row.is_empty():
		return
	_end_exchange(false)
	_end_intro()
	_end_call()
	var who := String(row["speaker"])
	var words := String(row["text"])
	var voice_s := _voice(who, words)
	_say("%s: %s" % [LoreRows.SPEAKERS[who], words], "moss_beat", "boss", 0.0, false, "", who, voice_s)
	_hold = maxf(_hold, voice_s)


func _queue_intro(zone: String, warden: bool) -> void:
	if _hushed():
		return
	var key := "%s/%s" % [zone, "warden" if warden else "boss"]
	if _intros_played.has(key) or _intro_queue.any(func(queued): return queued["intro_key"] == key):
		return
	var pilot: String = _game.run.class_id()
	var chosen := {}
	if zone == "3-2" and not warden and _game.ctx != null and _game.ctx.profile != null:
		var where = _game.get("storage_dir")
		var pages: Array = ScrapbookStore.new(where).summaries() if where != null else []
		var crown := PilotStory.foreman_crown_line(int(_game.run.run_seed), _game.ctx.profile, pages, _game.run)
		if crown != "":
			var foreman_name := String(LoreRows.SPEAKERS.get("mind", "The Foreman"))
			chosen = {
				"id": "lore.highdraft_core.intro.foreman_crown",
				"kind": "intro",
				"zone": "3-2",
				"subject": "mind",
				"speaker": foreman_name,
				"text": "%s: %s" % [foreman_name, crown],
			}
	if chosen.is_empty():
		for row in LoreRows.ROWS:
			if row["kind"] == "intro" and row["zone"] == zone and (row.get("subject", "") == "warden") == warden:
				if row.get("pilot", pilot) != pilot:
					continue
				chosen = row
				if row.has("pilot"):
					break
	if not chosen.is_empty():
		var entry := chosen.duplicate()
		entry["intro_key"] = key
		_intro_queue.append(entry)
	_flush_intro()


# A scene has asked everybody to be quiet (hush.gd): nothing starts, and nothing is kept for later.
func _hushed() -> bool:
	var lines := _lines()
	@warning_ignore("unsafe_method_access")
	return lines != null and lines.hushed()


func _lines() -> Object:
	var ctx = _game.get("ctx") if _game != null else null
	return ctx.get("lines") if ctx != null else null


# A danger call does not wait for a thrown or just-hit ball to settle.
func _waits(urgent := false, meeting := false) -> bool:
	if get_tree().paused or _close_up():
		return true
	if not (urgent or meeting) and not _voice_free():
		return true
	# The player chooses by the gates' own words: a line begins when those are gone.
	if not urgent and not _kept_clear().is_empty():
		return true
	var busy = _busy()
	# A line starts over a message or a note, never over a find's card already up: it waits.
	if busy != null and _game.flow.in_play() and not busy.open_to(SLOT, busy.Rank.BOSS if urgent else busy.Rank.FIND, true):
		return true
	# The stage name and the first driving lesson take the card: a line begun just before them would be lost.
	var hud = _game.get("hud")
	if not urgent and hud != null and hud.has_method("arriving") and hud.arriving():
		return true
	# A crew holding something up for the ball to read has the picture: no line begins over it. A danger call does.
	var people = _game.ctx.get("neighbours") if _game.ctx != null else null
	if not urgent and people != null and people.showing():
		return true
	var opening = _game.get("opening")
	return opening != null and opening.waits("moss")


# In a park's first seconds one voice speaks (hud.gd).
func _voice_free() -> bool:
	var hud = _game.get("hud")
	return hud == null or not hud.has_method("voice_free") or hud.voice_free()


func _words_wait() -> bool:
	var hud = _game.get("hud")
	return hud != null and hud.has_method("words_wait") and hud.words_wait()


func card_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if is_visible_in_tree():
		out.append(get_global_rect())
	return out


func _busy() -> Variant:
	return _game.ctx.get("screen_busy") if _game.ctx != null else null


# While it is up in a run the bubble is the screen's one card (screen_busy.gd).
func _holds_card() -> bool:
	var busy = _busy()
	if busy == null:
		return true
	if not visible or not _game.flow.in_play():
		busy.done(SLOT)
		return true
	if not busy.lost.is_connected(_on_card_lost):
		busy.lost.connect(_on_card_lost)
	var held: bool = busy.claim(SLOT, busy.Rank.BOSS if _call_up() and _is_urgent_call(_on_air) else busy.Rank.LINE)
	busy.keep(SLOT, _stands())
	return held


# The line that is up stays for its whole time, whatever happens.
func _stands() -> bool:
	return _call_up() and not _fading and _on_air.has("to_end")


# Something that matters more came up. The hello and the line on a Warden or a boss wait for it to
# go, any other line is dropped: nothing is stacked.
func _drop_line() -> void:
	if not _set_aside():
		hush()


func _set_aside() -> bool:
	if not _exchange.is_empty() and not _exchange_held:
		_exchange_held = true
	elif _intro_showing:
		_intro_row["aside"] = true
		_intros_played.erase(String(_intro_row["intro_key"]))
		_intro_queue.push_front(_intro_row)
		_intro_showing = false
	else:
		return false
	_clear_line()
	return true


# The player shoots or hooks on: the talk is over, also the part of it that waits for a card to go.
func _moved_on() -> void:
	if not _intro_queue.is_empty() and _yields(_intro_queue[0]) and _intro_queue[0].get("aside", false):
		_intro_queue.pop_front()
	_leave_talk()


func _on_card_lost(key: String) -> void:
	if key == SLOT and visible:
		_drop_line()


func _close_up() -> bool:
	var presentation = _game.get("presentation")
	return presentation != null and presentation.close_up()


func _flush_intro() -> void:
	if _intro_queue.is_empty() or get_tree().paused or _stands():
		return
	if not _exchange.is_empty() or _hello_due > 0 and _voice_free() or _waits(false, true) or _intro_held():
		return
	# The name card goes first, also one that still waits its own turn.
	if _yields(_intro_queue[0]) and (_reading() or _game.get("presentation") != null and _game.presentation.introducing(true)):
		return
	if _yields(_intro_queue[0]) and _game.flow.warden_fight_in() < INTRO_READ_S:
		return
	if not _yields(_intro_queue[0]) and (_attack_s > 0.0 or float(_intro_queue[0].get("waited", 0.0)) < DOOR_S):
		return
	var row: Dictionary = _intro_queue.pop_front()
	row.erase("aside")
	_intro_row = row
	_intros_played[String(row["intro_key"])] = true
	var who := LoreRows.world_voice_of(row)
	var voice_s := _voice(who, LoreRows.spoken(row))
	_say(String(row["text"]), "moss_beat", "intro", 0.0, false, "", who, voice_s)
	_hold = maxf(INTRO_HOLD, voice_s)
	_intro_showing = true


# A Warden's line waits for the fight before it to be over, and for the ball to be on its floor.
func _intro_held() -> bool:
	if _intro_queue.is_empty() or not _yields(_intro_queue[0]):
		return false
	# The Warden's own fight is no reason to wait: the line belongs to its start.
	if _screen_fighting() and not _game.flow.engaged():
		return true
	var warden = _game.flow.warden
	if not is_instance_valid(warden) or not warden.has_meta("intro_within_m"):
		return false
	var away: Vector3 = _game.player.shown_position() - warden.home
	return Vector2(away.x, away.z).length() > float(warden.get_meta("intro_within_m"))


# Nothing is queued that could go up now.
func _no_intro_due() -> bool:
	return _intro_queue.is_empty() or _intro_held()


func _age_intro(delta: float) -> void:
	var row: Dictionary = _intro_queue[0]
	if get_tree().paused:
		return
	row["waited"] = float(row.get("waited", 0.0)) + delta
	if row["waited"] > INTRO_FRESH_S:
		_intro_queue.pop_front()


func _yields(row: Dictionary) -> bool:
	return row.get("subject", "") == "warden"


# A line cut off by anything but the player has not been read, and the retry writes it again.
func _end_intro(read := false) -> void:
	_intro_queue.clear()
	if _intro_showing and not read:
		_intros_played.erase(String(_intro_row["intro_key"]))
	_intro_row = {}
	if _intro_showing:
		_intro_showing = false
		_clear_line()


func _show_exchange_line() -> void:
	var line: Dictionary = _exchange[_exchange_index]
	var who := LoreRows.world_voice_of(line)
	_say("%s: %s" % [line["speaker"], line["text"]], "moss_beat", "exchange", 0.0, false, "", who, _voice(who, String(line["text"])))


func _advance_exchange() -> void:
	_exchange_index += 1
	_opener_read = true
	if _leaves_talk or _exchange_index >= _exchange.size():
		_end_exchange()
	elif not _voice_free():
		_set_aside()
	else:
		_show_exchange_line()


# Who drives, shoots or hooks on hears the first line to its end and nothing after it: it holds nobody up, and most balls
# arrive shooting.
func _leave_talk() -> void:
	if _exchange.is_empty() or _opener_read:
		_end_exchange()
	else:
		_leaves_talk = true


func _end_exchange(flush := true) -> void:
	if _exchange.is_empty():
		return
	_exchange.clear()
	_exchange_index = 0
	_exchange_held = false
	_opener_read = false
	_leaves_talk = false
	_greets_for = 0.0
	_clear_line()
	if flush:
		_flush_intro()


func _mark_leaving(on: bool) -> void:
	var busy = _busy()
	if busy != null:
		busy.leaving(SLOT, on)


func _clear_line() -> void:
	_mark_leaving(false)
	if _tween != null:
		_tween.kill()
	if visible:
		_was_read = _clock >= _hold
	_hold = 0.0
	_fading = false
	text = ""
	_label.text = ""
	_tile.clear()
	_end_voice()
	visible = false
	modulate.a = 0.0


func _exchange_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if _intro_showing:
		if event.is_action_pressed("cl_interact") or event.is_action_pressed("cl_fire") or event.is_action_pressed("cl_harpoon"):
			if event.is_action_pressed("cl_interact"):
				_took_interact = Engine.get_physics_frames()
			_end_intro(true)
		return
	if _exchange.is_empty():
		return
	if event.is_action_pressed("cl_interact"):
		if _exchange_held:
			return
		_took_interact = Engine.get_physics_frames()
		_advance_exchange()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cl_fire") or event.is_action_pressed("cl_harpoon"):
		_leave_talk()


func takes_interact() -> bool:
	return _intro_showing or (not _exchange.is_empty() and not _exchange_held) \
			or Engine.get_physics_frames() - _took_interact <= 1


func dismiss_exchange() -> void:
	_end_exchange()


func stand_down() -> void:
	_talk.clear()
	_hello_due = 0
	_hello_retry = false
	_keep_owed(_call)
	_keep_owed(_deferred_call)
	_call = {}
	_on_air = {}
	_deferred_call = {}
	_deferred_fresh = 0.0
	_beat_wait_from = -1
	_end_exchange(false)
	_end_intro()
	hush()


func _connect_calls() -> void:
	var relays := [_call_event_0, _call_event_1, _call_event_2, _call_event_3, _call_event_4]
	# player_hit starts the breath over; activity_done hands over to the next job.
	var wanted := {"player_hit": true, "activity_done": true}
	for row in LoreRows.WORLD_CALLS:
		if row.get("spoken", false):
			wanted[String(row["on"])] = true
	for pid in PilotStory.PAIRS:
		wanted[String(PilotStory.PAIRS[pid]["field"]["on"])] = true
	wanted["enemy_killed"] = true
	wanted["world_fact"] = true
	for sig in _game.events.get_signal_list():
		var arity: int = (sig["args"] as Array).size()
		if wanted.has(sig["name"]) and arity < relays.size():
			_game.events.connect(sig["name"], relays[arity].bind(sig["name"]))


func _call_event_0(event: String) -> void:
	call_caused(event, [])


func _call_event_1(a, event: String) -> void:
	call_caused(event, [a])


func _call_event_2(a, b, event: String) -> void:
	call_caused(event, [a, b])


func _call_event_3(a, b, c, event: String) -> void:
	call_caused(event, [a, b, c])


func _call_event_4(a, b, c, d, event: String) -> void:
	call_caused(event, [a, b, c, d])


func call_caused(event: String, args: Array) -> Dictionary:
	if event == "player_hit":
		_breathe_quiet = 0.0
		_beat_wait_from = -1
	if not _game.flow.in_play():
		return {}
	var lead := event == "enemy_killed" and not args.is_empty() and PilotStory.PATCH_ROGUES.has(args[0])
	var found := event == "world_fact" and not args.is_empty() and PilotStory.is_wire(String(args[0]))
	if found:
		var directions: String = PilotStory.PATCH_TRAIL[args[0]].requires
		_calls_played[directions] = true
		if _call_up() and _on_air.get("id") == directions:
			hush()
	var trail := lead or found
	if not trail and (_call_quiet < LoreRows.CALL_GAP_S or not _call.is_empty()):
		return {}
	var row := _call_for(event, args, trail)
	if row.is_empty() or _pending(row):
		return {}
	if trail:
		_hello_due = 0
		_end_exchange()
	if not _is_urgent_call(row):
		if _deferred_call.get("kind") == "patch_trail" and not trail:
			return {}
		if (_in_combat() and not row.has("through_fight")) or (trail and not _call_may_speak()):
			if trail or _deferred_call.is_empty():
				_keep_owed(_deferred_call)
				_deferred_call = row
				_deferred_fresh = INF if lead else CALL_DEFER_FRESH_S
				_beat_wait_from = -1
			return {}
	_keep_owed(_deferred_call)
	_keep_owed(_call)
	_deferred_call = {}
	_deferred_fresh = 0.0
	_beat_wait_from = -1
	_call = row
	_call_fresh = LoreRows.CALL_FRESH_S
	_tick_call(0.0)
	return row


func _job_target() -> Dictionary:
	var gate = _game.flow.get("gate")
	return gate.open_part() if gate != null and gate.has_method("open_part") else {}


func _call_for(event: String, args: Array, trail: bool) -> Dictionary:
	if event == "activity_done" and not args.is_empty():
		var handoff := LoreRows.job_handoff(String(args[0]), _job_target())
		if not handoff.is_empty() and not _calls_played.has(handoff.id):
			return handoff
	_ensure_call_index()
	if not _story_events.has(event) and not trail:
		return {}
	var world: int = _game.ctx.stages.world_of(_game.run.stage)
	var unlocked: Array = []
	for def in _game.flow.classes:
		if _game.pilot_unlocked(def):
			unlocked.append(String(def.id))
	return PilotStory.pick_run_call(
		event, args, world, _game.run.class_id(), _game.run.run_seed,
		unlocked, _game.ctx.profile, _game.codex, _calls_played, _pair_call_used,
		_game.ctx.stages.of(_game.run.stage).get("map", "") if trail else "", _game.run
	)


# The row already waits to be said.
func _pending(row: Dictionary) -> bool:
	return (_owed + [_call, _deferred_call]).any(func(held): return held.get("id") == row.id \
		or (held.get("kind") == "pair_field" and row.get("kind") == "pair_field"))


func _keep_owed(row: Dictionary) -> void:
	if row.get("kind", "") in OWED_KINDS:
		_owed.append(row)


func _call_holds(row: Dictionary) -> bool:
	if row.has("next_stop"):
		return row == LoreRows.job_handoff(row.after, _job_target())
	if row.get("when", "") != "low_hull":
		return true
	return _game.run.hp > 0.0 and _game.run.hp < _game.run.max_hp * LoreRows.CALL_LOW_HULL


func _is_urgent_call(row: Dictionary) -> bool:
	return String(row.get("when", "")) == "low_hull"


# Whether a line may start now. An urgent one may come in a fight and past a warning mark;
# `in_fight` alone still yields to the mark; `past_marks` passes it but yields to a find's card.
func open_for_line(urgent: bool, in_fight := false, past_marks := false) -> bool:
	return (urgent or not _card_waiting()) and _has_room(urgent, in_fight, past_marks)


# A pilot's first words go before a find that only waits: after a fight those come one behind the other, until
# the next fight is there. Nobody else's line does.
func open_for_first_words() -> bool:
	@warning_ignore("unsafe_cast")
	var busy := _busy() as ScreenBusy
	return _has_room(false, false, false, busy != null and busy.calm_for(CALL_BREATHE_S))


# `breathed`: the breath after a fight is had already. The first words count it from the last blow, as a find's card does.
func _has_room(urgent: bool, in_fight: bool, past_marks: bool, breathed := false) -> bool:
	if not (urgent or past_marks) and WhyCallout.threat_live(get_tree() if is_inside_tree() else null):
		return false
	# The gap between two attacks is too short to read in: a quiet line waits for a breath without either.
	if not urgent and not _voice_free():
		return false
	if not (urgent or in_fight or past_marks) and minf(INF if breathed else _breathe_quiet, _mark_quiet) < CALL_BREATHE_S:
		return false
	# Who fights the ball does not joke over the line that says what to do.
	if in_fight and not (urgent or past_marks) and _order_up():
		return false
	var opening = _game.get("opening")
	return _game.flow.in_play() and not _waits(urgent or (in_fight and not past_marks)) and not _reading() and not (opening != null and opening.live) \
		and not visible and (urgent or _exchange.is_empty() and _no_intro_due() and _hello_due == 0)


# While water or a high throw takes the ball out of a park, far from every fight, a pilot may tell something.
func open_on_the_way() -> bool:
	@warning_ignore("unsafe_cast")
	var busy := _busy() as ScreenBusy
	@warning_ignore("unsafe_method_access")
	return busy != null and busy.showing() == "" and _game.flow.on_the_way() and not get_tree().paused and not _close_up() \
		and not _words_up() and not visible and _exchange.is_empty() and not _intro_showing


# Whether an attack is being shown to the player.
func warned() -> bool:
	return WhyCallout.threat_live(get_tree() if is_inside_tree() else null)


func tell_on_the_way(speaker: String, words: String) -> void:
	@warning_ignore("unsafe_cast")
	var busy := _busy() as ScreenBusy
	if busy != null and busy.tell(SLOT):
		say_line(speaker, words, false, false, true)
		_on_air.on_the_way = true


# The next park or its boss has the screen from its first moment.
func end_of_the_way() -> void:
	if _call_up() and _on_air.has("on_the_way"):
		_on_air = {}
		_clear_line()
		var _free := _holds_card()


func _order_up() -> bool:
	@warning_ignore("unsafe_method_access")
	var hud: Object = _game.get("hud")
	@warning_ignore("unsafe_method_access")
	return hud != null and hud.has_method("order_up") and hud.order_up()


# A find card that has asked for the screen has it before the next line does.
func _card_waiting() -> bool:
	var busy = _game.ctx.get("screen_busy") if _game != null and _game.get("ctx") != null else null
	return busy != null and busy.has_method("card_waiting") and busy.card_waiting()


func say_line(speaker: String, words: String, urgent := false, through_fight := false, to_end := false) -> void:
	# A warning goes up over a hello that only waits its turn, and the hello is over.
	if urgent:
		_end_exchange(false)
	_call_quiet = 0.0
	_on_air = {"when": "low_hull"} if urgent else ({"through_fight": true} if through_fight else {})
	if to_end:
		_on_air.to_end = true
	# A machine's chatter in a fight is read, not heard: no voice covers a danger.
	var hushed := speaker.begins_with("fleet_") and _in_combat()
	if hushed:
		_end_voice()
	_present(speaker, words, 0.0 if hushed else _voice(speaker, words))


func in_combat() -> bool:
	return _in_combat()


func _fight() -> bool:
	var flow = _game.flow
	return WhyCallout.warden_fight_live(flow) or (flow.state_name() == "boss" and flow.boss_active)


func _field_fight() -> bool:
	var busy = _busy()
	return busy != null and busy.field_fight()


func _screen_fighting() -> bool:
	var busy = _game.ctx.get("screen_busy") if _game != null and _game.get("ctx") != null else null
	return busy != null and busy.has_method("fighting") and busy.fighting()


func _in_combat() -> bool:
	return _fight() or _screen_fighting()


func _beat_release_ready() -> bool:
	var audio = _audio()
	var engine = audio.get("engine") if audio != null else null
	if engine == null or not engine.has_method("beat_len") or not engine.has_method("bpm"):
		return true
	var blen: int = int(engine.beat_len())
	var clk: int = int(engine.get("clock"))
	if blen <= 0 or clk <= 0:
		return true
	var cur_beat: int = clk / blen
	var phase: float = float(clk % blen) / float(blen)
	var period: float = 60.0 / maxf(float(engine.bpm()), 120.0)
	if _beat_wait_from < 0:
		if phase <= BEAT_PHASE_TOL:
			return true
		_beat_wait_from = cur_beat
		return false
	return cur_beat > _beat_wait_from or _breathe_quiet >= CALL_BREATHE_S + period


func _reading() -> bool:
	var presentation = _game.get("presentation")
	return presentation != null and presentation.reading()


# A crew's words that only wait for their card do not hold a pilot up on the way out: the park they are about is behind.
func _words_up() -> bool:
	@warning_ignore("unsafe_method_access")
	var presentation: Variant = _game.get("presentation")
	@warning_ignore("unsafe_method_access")
	return presentation != null and presentation.speaking()


func _call_up() -> bool:
	return visible and mood == "call"


func _end_call() -> void:
	_talk.clear()
	_call = {}
	_on_air = {}
	_deferred_call = {}
	_deferred_fresh = 0.0
	_beat_wait_from = -1
	if _call_up():
		hush()


# The chooser's word (moment_watch.gd) on a line picked here, so that two never talk at once.
func _granted(row: Dictionary) -> bool:
	var ctx = _game.get("ctx")
	var lines = ctx.get("lines") if ctx != null else null
	return lines == null or not lines.has_method("claim_words") \
		or lines.claim_words(String(row.id), not row.get("kind", "") in OWED_KINDS)


func _call_may_speak(urgent := false, through_fight := false) -> bool:
	if not _game.flow.in_play() or _waits(urgent) or _reading():
		return false
	if not urgent and (not through_fight and _in_combat() or not _game.flow.presenting_gates()):
		return false
	var opening = _game.get("opening")
	if opening != null and opening.live:
		return false
	# Danger goes before a line that only waits its turn.
	return not visible and (urgent or _exchange.is_empty() and _no_intro_due() and _hello_due == 0 and not _card_waiting())


func _deliver_call(row: Dictionary) -> void:
	if _hushed() or not _call_holds(row):
		return
	_calls_played[row["id"]] = true
	if bool(row.get("consumes_pair_budget", false)):
		_pair_call_used = true
	_know(row)
	_call_quiet = 0.0
	_on_air = row
	var words := LoreRows.call_text(row, _game.run.run_seed)
	_present(String(row["speaker"]), words, _voice(String(row["speaker"]), words))


func _know(row: Dictionary) -> void:
	var codex_id := String(row.get("codex_id", ""))
	if codex_id != "" and _game.codex != null and _game.codex.has_method("mark_known"):
		_game.codex.mark_known(codex_id)


func _tick_call(delta: float) -> void:
	if _call_up() and _on_air.has("next_stop") and not _call_holds(_on_air):
		_on_air = {}
		hush()
	_call_quiet += delta
	var combat := _in_combat()
	if combat:
		_breathe_quiet = 0.0
		_beat_wait_from = -1
		if _tile.talking() and caller().begins_with("fleet_"):
			_end_voice()
			_tile.quiet()
		if _call_up() and not _is_urgent_call(_on_air) and not _on_air.has("through_fight") and not _stands():
			hush()
	else:
		_breathe_quiet += delta
	_mark_quiet = 0.0 if WhyCallout.threat_live(get_tree() if is_inside_tree() else null) else _mark_quiet + delta
	if not _call.is_empty():
		var urgent := _is_urgent_call(_call)
		if _call_may_speak(urgent, _call.has("through_fight")) and _granted(_call):
			var row := _call
			_call = {}
			_end_exchange(false)
			_deliver_call(row)
			return
		_call_fresh -= delta
		if _call_fresh <= 0.0:
			_keep_owed(_call)
			_call = {}
		return
	if _deferred_call.is_empty():
		if not _owed.is_empty() and not combat and _breathe_quiet >= CALL_BREATHE_S and _call_may_speak() and _granted(_owed[0]):
			_deliver_call(_owed.pop_front())
		return
	if not combat and _breathe_quiet >= CALL_BREATHE_S and _call_may_speak(false) and _beat_release_ready() and _granted(_deferred_call):
		var held := _deferred_call
		_deferred_call = {}
		_deferred_fresh = 0.0
		_beat_wait_from = -1
		_deliver_call(held)
		return
	_deferred_fresh -= delta
	if _deferred_fresh <= 0.0:
		_keep_owed(_deferred_call)
		_deferred_call = {}
		_beat_wait_from = -1


func _arrival() -> Array:
	var terrain = _game.ctx.get("terrain") if _game.ctx != null else null
	var map = terrain.map() if terrain != null else null
	if map == null or not "park" in map:
		return []
	var line := LoreRows.arrival_line(String(map.park.get("landmark", {}).get("kind", "")), String(map.park.get("map", "")))
	return [] if line.is_empty() else [line]


func _queue_talk(lines: Array) -> void:
	_talk.append_array(lines)
	_talk_fresh = TALK_FRESH_S


# The park's own lines, each said like a call: behind every hello and every other voice, never in a fight.
func _tick_talk(delta: float) -> void:
	if _talk.is_empty():
		return
	if _call_may_speak() and _granted(_talk[0]):
		_on_air = _talk.pop_front()
		_talk_fresh = TALK_FRESH_S
		var who := LoreRows.world_voice_of(_on_air)
		_present(who, String(_on_air["line"]), _voice(who, String(_on_air["line"])))
	elif not visible and _exchange.is_empty() and _hello_due == 0:
		_talk_fresh -= delta
		if _talk_fresh <= 0.0:
			_talk.clear()


func _voice(speaker: String, words: String) -> float:
	_end_voice()
	var audio = _audio()
	return float(audio.call_in("call_in", speaker, words)) if audio != null and speaker != "" else 0.0


func _end_voice() -> void:
	var audio = _audio()
	if audio != null:
		audio.call_end()


func _audio() -> Variant:
	var presentation = _game.get("presentation") if _game != null else null
	return presentation.get("audio") if presentation != null else null


func _present(speaker: String, words: String, voice_s: float) -> void:
	_say("%s: %s" % [LoreRows.SPEAKERS.get(speaker, MomentRows.VOICES.get(speaker, speaker)), words], "moss_beat", "call", 0.0, false, "", speaker, voice_s)
	_hold = maxf(_hold, voice_s)


func row() -> Dictionary:
	return EventKinds.LOOT_ROWS.get(kind, EventKinds.LOOT_ROWS["moss_beat"])


func showing() -> bool:
	return visible and modulate.a > 0.05 and text != ""


# Whether these words are still up, not taken down and not replaced.
func still_up(words: String) -> bool:
	return visible and _hold > 0.0 and text.ends_with(words)


func greeting() -> bool:
	return visible and mood == "exchange" and _clock < _hold


# The hello has been up for as long as it takes to read, whether it is still there or not.
func greeted() -> bool:
	return mood == "exchange" and (_clock >= _hold if visible else _was_read)


func beat(record: Dictionary) -> void:
	if record.is_empty() or _hushed():
		return
	_end_exchange(false)
	_intro_showing = false
	_end_voice()
	var mood_now := "beat"
	if record.get("relent", false):
		mood_now = "relent"
	elif record.get("restart", false):
		mood_now = "restart"
	var level := 0.0 if mood_now != "beat" else float(record.get("exasperation", 0))
	_say(String(record.get("text", "")), "moss_relent" if mood_now == "relent" else "moss_beat", mood_now,
		level, bool(record.get("grumble", false)), "give" if mood_now == "relent" else "tap")


func bark(line: Dictionary, fact: String) -> void:
	if line.is_empty() or _hushed():
		return
	_end_exchange(false)
	_intro_showing = false
	_end_voice()
	var refused := fact == "shop_refused"
	_say(String(line.get("text", "")), fact, "refuse" if refused else "bark", 0.0, refused,
		"refuse" if refused else ("give" if fact in ["shop_bought", "shop_charge", "shop_sold"] else ""))


func hush(spoken := false) -> void:
	_end_exchange(false)
	_intro_showing = false
	_hold = 0.0
	if not visible:
		return
	_tile.quiet()
	if not spoken:
		_end_voice()
	# Asked again every frame (a fight, the gates' words), a fade begun anew would never end, and the empty line
	# would keep the screen's one card.
	if _fading:
		return
	_fading = true
	_mark_leaving(true)
	if _tween != null:
		_tween.kill()
	# In real time, so slow motion does not keep a card that is leaving up beside the next.
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "modulate:a", 0.0, FADE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(func():
		_fading = false
		visible = false
		_mark_leaving(false))


func _say(line: String, fact: String, mood_now: String, level: float, grumbles: bool, hand: String, who := "", voice_s := 0.0) -> void:
	var words := _seat_caller(who, line, voice_s)
	# A box without words is never drawn.
	if words.strip_edges() == "":
		_clear_line()
		return
	text = line
	kind = fact
	mood = mood_now
	exasperation = clampf(level, 0.0, MAX_EXASPERATION)
	grumble = grumbles
	gesture = hand
	_gesture_clock = 0.0
	_clock = 0.0
	_rolls_for = 0.0
	_stops_for = 0.0
	_label.text = words
	_label.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	_label.size = Vector2(TEXT_WIDTH, 0.0)
	_body = Vector2(TEXT_WIDTH, _label.get_minimum_size().y + _head) + PAD * 2.0
	var spare := maxf(0.0, PLATE_BOX - _body.y) if _lead > 0.0 else 0.0
	_body.y += spare
	_head += spare * 0.5
	_label.position = Vector2(TAIL + _lead, _head) + PAD
	size = Vector2(TAIL + _lead + _body.x + 12.0, _body.y + HAND * 3.5)
	pivot_offset = Vector2(0.0, _body.y * 0.5)
	position = _free_seat()
	_hold = HOLD_BASE + HOLD_PER_WORD * line.split(" ", false).size()
	_fading = false
	_mark_leaving(false)
	visible = true
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.12).set_ease(Tween.EASE_OUT)
	var still := reduced_motion
	match mood_now:
		"restart":
			_spin = 0.0 if still else -0.35
			_pop = 1.0 if still else 0.7
			_tween.tween_property(self, "_spin", 0.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_tween.tween_property(self, "_pop", 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_tween.tween_property(self, "shown_exasperation", 0.0, 0.45)
		"relent":
			_spin = 0.0
			_pop = 1.0 if still else 0.6
			_tween.tween_property(self, "_pop", 1.0, 0.4).set_trans(UiTokens.hand(UiTokens.Hand.KEEPER).trans).set_ease(Tween.EASE_OUT)
			_tween.tween_property(self, "shown_exasperation", 0.0, 0.3)
		_:
			_spin = 0.0
			_pop = 1.0 if still else (0.9 if grumbles else 0.96)
			_tween.tween_property(self, "_pop", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_tween.tween_property(self, "shown_exasperation", exasperation, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# It is on screen now, so it takes the card now: a ball leaving the ground before the next frame
	# must not count it as something new and drop it.
	_holds_card()
	said.emit(mood)


func _seat_caller(who: String, line: String, voice_s: float) -> String:
	var shown := String(LoreRows.SPEAKERS.get(who, MomentRows.VOICES.get(who, "")))
	CallerTile.reduced_motion = reduced_motion
	if _game != null and _game.flow != null:
		_tile.pilots = _game.flow.classes
	# A machine or a neighbour is known by its sign, and outside a fight by its voice: one name less to read.
	var tag := "" if MomentRows.VOICES.has(who) else shown
	var named := shown != "" and _tile.present(who, tag, voice_s)
	if not named:
		_tile.clear()
	_lead = PLATE_LEAD if named else 0.0
	_head = PLATE_HEAD if named and tag != "" else 0.0
	if not named:
		return line
	var stripped := LoreRows.spoken({"text": line})
	return stripped.trim_prefix(shown + ": ") if stripped.begins_with(shown + ": ") else stripped


func caller() -> String:
	return _tile.speaker if visible and _tile.visible else ""


func _tick_turn() -> void:
	if _exchange_held:
		if _opener_read and _rolled_off() or _greets_for > GREET_FRESH_S:
			_end_exchange()
		elif not _reading() and not _waits() and not _field_fight() and _unwarned():
			_exchange_held = false
			_show_exchange_line()
		return
	if visible and _reading() and (not _intro_showing or _yields(_intro_row)):
		_set_aside()
	elif visible and not _exchange.is_empty() and WhyCallout.threat_live(get_tree() if is_inside_tree() else null):
		# A greeting makes way for a warning, and comes back once it is over.
		var _aside := _set_aside()


# A word of danger is waiting for its moment: no greeting gets in before it.
func _danger_due() -> bool:
	var lines := _lines()
	@warning_ignore("unsafe_method_access")
	return lines != null and lines.has_method("danger_due") and lines.danger_due()


# No attack is shown, and none was a breath ago.
func _unwarned() -> bool:
	return _mark_quiet >= CALL_BREATHE_S and not WhyCallout.threat_live(get_tree() if is_inside_tree() else null)


func _rolled_off() -> bool:
	return _rolls_for >= ROLLS_ON_S or _game.player != null and _game.player.state.velocity.length() > _game.ctx.tuning.f("cruise")


func _count_rolling(delta: float) -> void:
	if _game.player != null and _game.player.state.velocity.length() > ROLLING_MPS:
		_rolls_for += delta
		_stops_for = 0.0
		return
	_stops_for += delta
	if _stops_for > ROLL_PAUSE_S:
		_rolls_for = 0.0


var _moss_accum := 0.0


func _process(delta: float) -> void:
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	if not visible and root != null and bool(root.get_meta("crowd_paced", false)) and delta > 0.0:
		_moss_accum += delta
		if _moss_accum < 0.064:
			return
		delta = _moss_accum
		_moss_accum = 0.0
	else:
		_moss_accum = 0.0
	if tree != null and not tree.paused:
		_attack_s = maxf(0.0, _attack_s - delta)
	_tick_call(delta)
	_tick_talk(delta)
	if not _exchange.is_empty() and tree != null and not tree.paused:
		_greets_for += delta
	_tick_turn()
	if _hello_due > 0 and not _intro_showing and not _waits() and not _field_fight():
		_begin_exchange(_hello_due, _hello_retry)
	if not _intro_queue.is_empty() and not visible:
		_age_intro(delta)
		_flush_intro()
	if not _holds_card():
		_drop_line()
		# It fades, and the words of a choice may come up meanwhile.
		if visible:
			_seat(delta)
		return
	if not visible:
		return
	_clock += delta
	_gesture_clock += delta
	_seat(delta)
	# A ball that rolls on ends the talk, but not before the line that is up could be read.
	if not _exchange.is_empty() and _clock >= _hold and not get_tree().paused:
		_opener_read = true
		_count_rolling(delta)
		if _leaves_talk or _rolled_off():
			_end_exchange()
			return
		if _words_wait():
			_advance_exchange()
			return
	if _exchange.is_empty() and not sticky and _hold > 0.0 and not get_tree().paused:
		_hold -= delta
		if _hold <= 0.0:
			hush(true)
	queue_redraw()


# Where the words may stand: high at the left or the right edge, over the heads of the machines and clear of the ball.
static func seats(screen: Vector2, box: Vector2) -> Array[Rect2]:
	var y := ScreenRegions.rect("toasts", screen).position.y
	return [Rect2(Vector2(EDGE_PAD_X, y), box), Rect2(Vector2(screen.x - EDGE_PAD_X - box.x, y), box)]


# The left one, unless a machine that reaches that high stands behind it. The line keeps its side until it is gone.
func _free_seat() -> Vector2:
	var places := seats(get_viewport().get_visible_rect().size, Vector2(size.x, _body.y))
	var cam := get_viewport().get_camera_3d()
	@warning_ignore("unsafe_method_access")
	var player: Object = _game.get("player")
	if cam == null or player == null:
		return places[0].position
	var ball: Vector3 = player.call("shown_position")
	var taken := KeyRoom.machines(cam, ball, get_tree().get_nodes_in_group("enemy"))
	var spot := KeyRoom.pick(places, 0, taken)
	return places[spot if spot >= 0 else KeyRoom.least(places, taken, [ScreenRegions.ball_box(cam, ball)])].position


# The picture changed its shape or its text size under a standing line: the line stays at its own edge.
func _keep_side() -> void:
	if visible:
		position = seats(get_viewport().get_visible_rect().size, Vector2(size.x, _body.y))[int(position.x > EDGE_PAD_X)].position


func _seat(delta: float) -> void:
	if not is_inside_tree():
		return
	if not is_equal_approx(position.y, _seated_y):
		_seat_base = position.y
	var rects := _kept_clear()
	var limit := ScreenRegions.rect("prompts", get_viewport().get_visible_rect().size).position.y
	var want := seat_y(_seat_base, Rect2(position.x, _seat_base, size.x, size.y), rects, limit)
	# A choice's words that come up over it have the place within a blink, however far it has to go.
	var covers := Rect2(position, size)
	if rects.any(func(kept: Rect2) -> bool: return kept.intersects(covers)):
		_yield_speed = maxf(_yield_speed, absf(want - position.y) / YIELD_S)
	else:
		_yield_speed = SEAT_SPEED
	position.y = move_toward(position.y, want, _yield_speed * delta)
	_seated_y = position.y
	if _stands():
		return
	# No free place left beside the gates' words: those stay, the line goes. Only a danger call stays too.
	var seat := Rect2(position.x, want, size.x, size.y)
	if not (_call_up() and _is_urgent_call(_on_air)) and rects.any(func(kept: Rect2): return kept.intersects(seat)):
		_drop_line()
		# No fade over those words.
		if visible:
			_clear_line()


func _kept_clear() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for node in get_tree().get_nodes_in_group(KEEP_CLEAR_GROUP):
		if node.has_method("keep_clear_rects"):
			rects.append_array(node.keep_clear_rects())
	return rects


static func seat_y(base_y: float, box: Rect2, rects: Array[Rect2], limit_y: float) -> float:
	var y := base_y
	for _pass in rects.size() + 1:
		var moved := false
		for r in rects:
			if r.intersects(Rect2(box.position.x, y, box.size.x, box.size.y)):
				y = r.end.y + KEEP_CLEAR_GAP
				moved = true
		if not moved:
			break
	return minf(y, maxf(base_y, limit_y - box.size.y))


func _draw() -> void:
	if text == "":
		return
	var e := shown_exasperation
	var shake := Vector2(sin(_clock * TAU * 13.0), cos(_clock * TAU * 11.0)) * (e * 0.8 + (3.0 if grumble else 0.0)) * exp(-_clock * 5.0)
	if reduced_motion:
		shake = Vector2.ZERO
	var squash := Vector2(1.0 / _pop, _pop) if grumble and mood == "beat" else Vector2(_pop, _pop)
	var bubble_xform := Transform2D(_spin, squash, 0.0, pivot_offset + shake)
	draw_set_transform_matrix(bubble_xform)
	var root := -pivot_offset
	var edge: Color = _tile.tint() if _tile.visible else row().get("color", Palette.COPPER)
	var lifted_edge := UiTokens.lift_contrast(edge, UiTokens.hand_fill(UiTokens.Hand.KEEPER), 3.2)
	if mood == "relent":
		var star := Icons.shape(String(row().get("shape", "star")))
		var burst := _body.y * 1.6
		draw_texture_rect(star, Rect2(root + Vector2(TAIL + _lead + _body.x - burst * 0.5, -burst * 0.3), Vector2(burst, burst)), false, Color(lifted_edge, 0.35))
	InstrumentKit.speaker(self, Rect2(root + Vector2(TAIL + _lead, 0.0), _body), _lead)
	var glyph := String(row().get("shape", "none"))
	if glyph != "none" and mood in ["refuse", "bark"]:
		var badge := Rect2(root + Vector2(TAIL + _lead + _body.x - 16.0, -10.0), Vector2(24.0, 24.0))
		UiDraw.badge_circle(self, badge.get_center(), 13.0, UiTokens.hand_fill(UiTokens.Hand.KEEPER), lifted_edge)
		UiDraw.icon(self, Icons.shape(glyph), badge.grow(-3.0), lifted_edge)
	draw_set_transform(Vector2.ZERO)
	_label.position = Vector2(TAIL + _lead, _head) + PAD + shake
	_draw_hand(Vector2(0.0, _body.y + HAND * 1.8), edge)


func _draw_hand(at: Vector2, edge: Color) -> void:
	var t := clampf(_gesture_clock / GESTURE_SECONDS, 0.0, 1.0)
	if gesture == "" or t >= 1.0:
		return
	var reach := sin(t * PI)
	var p := at
	var angle := 0.0
	match gesture:
		"give":
			p.x += -HAND + reach * HAND * 3.0
		"tap":
			p.x += HAND * 0.8
			p.y += -absf(sin(t * TAU * 2.0)) * HAND * 0.7
		"refuse":
			p.x += HAND * 1.2 * reach
			angle = sin(t * TAU * 3.0) * 0.35
	draw_set_transform(p, angle, Vector2.ONE)
	var palm := PackedVector2Array()
	for i in 12:
		var a := TAU * i / 12.0
		palm.append(Vector2(cos(a) * HAND, sin(a) * HAND * 0.8))
	draw_colored_polygon(palm, Palette.SANDSTONE)
	palm.append(palm[0])
	draw_polyline(palm, Palette.CHARCOAL, 2.0)
	var fingers := 4
	for i in fingers:
		var x := -HAND * 0.6 + i * HAND * 0.4
		var tip := Vector2(x, -HAND * 1.35) if gesture == "refuse" else Vector2(HAND * 1.35, -HAND * 0.5 + i * HAND * 0.33)
		var base := Vector2(x, -HAND * 0.5) if gesture == "refuse" else Vector2(HAND * 0.5, -HAND * 0.5 + i * HAND * 0.33)
		draw_line(base, tip, Palette.CHARCOAL, 7.0)
		draw_line(base, tip, Palette.SANDSTONE, 4.5)
	draw_set_transform(Vector2.ZERO)
