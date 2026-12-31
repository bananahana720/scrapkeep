extends SceneTree
# smoke: fixed-fps=60 timeout=600s (whole stays in a park are played on the game's clock)

# The first ten seconds of steering in a park belong to the view and the ball (world/lock_rows.gd `view_s`). Rules:
#   - What nobody asked for waits until they are over and the park's name and goal have been read: a gift's card, the
#     radio's card and the foreman's note. A park tried again has the same ten seconds.
#   - The radio's card (ui/radio_dial.gd) comes by itself after a song somebody found, or when a song has had its time. Then
#     it takes no other card's place, waits while one is up or a named fight is on, and shows what is on the air when it
#     opens. One waits at most.
#     One that another card takes down before it can have been read waits again, for some seconds at least. One the player
#     opened does not come back.
#   - A press opens it at once, over a gift's card too, and clears the one that waits. A press that can open nothing (a
#     bigger card is up) leaves it waiting. The radio turned off, a new stage, a new run and leaving the run clear it, and
#     none comes along from one place into the next.
#   - The song itself never waits for its card.
#
# PLANT --plant-no-view -> [the gift's card waits for the ten seconds]
# PLANT --plant-no-view -> [the radio's card waits for the ten seconds]
# PLANT --plant-no-view -> [the foreman's note waits for the ten seconds]
# PLANT --plant-no-view -> [tried again: the gift's card waits for the ten seconds]
# PLANT --plant-goal-last -> [after a fight the goal comes before the radio's card]
# PLANT --plant-gift-first -> [a name that comes late goes before the gift]
# PLANT --plant-asked -> [a song that has had its time takes no card's place]
# PLANT --plant-lost -> [the radio's card comes once the place is free]
# PLANT --plant-folded -> [tried again: the radio's card comes after the gift that took its place]
# PLANT --plant-no-rest -> [a card cut short does not come back at once]
# PLANT --plant-pressed -> [a card the player opened does not come back]
# PLANT --plant-refused -> [a press that opens nothing leaves the card waiting]
# PLANT --plant-off -> [the radio turned off clears the card that waits]
# PLANT --plant-kept -> [a press clears the card that waits]
# PLANT --plant-stale -> [the card shows what is on the air when it opens]
# PLANT --plant-fight -> [no radio card comes in a named fight]
# PLANT --plant-comes-along -> [a new stage clears the card that waits]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const FirstWords := preload("res://src/ui/first_words.gd")
const Hud := preload("res://src/ui/hud.gd")
const RadioDial := preload("res://src/ui/radio_dial.gd")
const RadioDeck := preload("res://src/presentation/radio_deck.gd")
const Radio := preload("res://src/core/radio.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Hunts := preload("res://src/build/hunts.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

const VIEW_S := 10.0
const WATCHED_S := 32.0
const FIGHT_S := 12.0
const HELD_S := 12.0
const TICK := 0.05
const OTHER := "test:card"
const FIGHT := "planted_foe"

# The station waits for a song's last note. Here every song stands at it, with music on this machine or without.
class SongAtItsEnd:
	extends Radio

	func tick(delta: float, context: Dictionary) -> bool:
		return super(delta, context.merged({"song_left": 0.0}, true))


var _t := T.new("first_ten_seconds_test")
var _game
var _deck
var _dial
var _busy
var _gifts: Array = []
var _now := 0.0


func _initialize() -> void:
	if T.plant_active("--plant-no-view"):
		_plant(FirstWords, "return not ruled() or not name_due() and", "return true or")
	if T.plant_active("--plant-gift-first"):
		_plant(Hud, "ruled and (not first_words.view_over() or words_wait())", "false")
	if T.plant_active("--plant-asked"):
		_plant(RadioDeck, "_changed(false)", "_changed()")
	if T.plant_active("--plant-lost"):
		_plant(RadioDial, "_owed = _owed or not asked", "pass")
	if T.plant_active("--plant-folded"):
		_plant(RadioDial, "if _by_itself and _swell > SWELL - READ_S:", "if false:")
	if T.plant_active("--plant-no-rest"):
		_plant(RadioDial, "_rest = REST_S", "_rest = 0.0")
	if T.plant_active("--plant-pressed"):
		_plant(RadioDial, "_by_itself = not asked", "_by_itself = true")
	if T.plant_active("--plant-refused"):
		_plant(RadioDial, "_owed = _owed or not asked", "_owed = not asked")
	if T.plant_active("--plant-off"):
		_plant(RadioDeck, "dial.forget()", "pass")
	if T.plant_active("--plant-goal-last"):
		_plant(Hud, "not _busy.view_first and not words_wait() and", "not _busy.view_first and")
	if T.plant_active("--plant-kept"):
		_plant(RadioDial, "\t_owed = false\n\t_by_itself = not asked", "\t_by_itself = not asked")
	if T.plant_active("--plant-stale"):
		_plant(RadioDial, "\t_read = deck.reading()", "\t_read = deck.reading() if _read.is_empty() else _read")
	if T.plant_active("--plant-fight"):
		_plant(Hud, "not words_wait() and not _busy.named_fight() and", "not words_wait() and")
	if T.plant_active("--plant-comes-along"):
		_plant(RadioDeck, "\t\tdial.drop()", "\t\tpass")
	_run.call_deferred()


func _plant(script: GDScript, good: String, bad: String) -> void:
	_t.check("the plant finds its place", script.source_code.count(good) == 1)
	script.source_code = script.source_code.replace(good, bad)
	script.reload()


func _run() -> void:
	await _start()
	await _one_by_one()
	await _late_smash()
	await _tried_again()
	await _fought()
	await _songs()
	await _waiting()
	await _left()
	quit(_t.verdict())


func _start() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.ctx.calm = true
	_game.screens.prologue_enabled = false
	_game.flow.show_title()
	await process_frame
	_game.flow.press_start()
	await process_frame
	_game.flow.choose_class(0)
	_game.player.source = Intent.Scripted.new()
	_deck = _game.radio_deck
	_dial = _deck.dial
	_busy = _game.ctx.screen_busy
	_game.presentation.banner.cards = true
	# The gift's card stands on the game's clock, like everything else here.
	process_frame.connect(func(): _now += _game.get_process_delta_time())
	_game.presentation.banner.now_ms = func() -> int: return roundi(_now * 1000.0)
	_gifts = Synergies.ROWS.keys().filter(func(id): return not Hunts.has(id))
	ClearScreen.openings_heard(_game)
	# This crew says its hello once: the stays below are without it.
	_enter()
	await _step(8.0)


func _enter(retry := false) -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, retry)
	# Without the crew's hello the park's own words come as early as they can.
	_game.get_node("Workshop").bubble.stand_down()


func _gift() -> void:
	_game.events.synergy_discovered.emit(_gifts.pop_front(), "build", true)


# A song somebody found, that plays on another station than the one that is on.
func _find_song() -> void:
	for id: String in RadioTakes.take_ids():
		var home := RadioTakes.station_of(id)
		if home != "" and home != Radio.LIVE and home != _deck.radio.station and not _game.ctx.profile.has_tune(id):
			_t.check("a song is found and moves the dial", _deck.find(id) and _deck.radio.station == home, id)
			return
	_t.check("a song is left to find", false)


func _smash() -> void:
	_game.events.world_fact.emit("piece_shattered", _game.player.shown_position() + Vector3.RIGHT * 5.0)


func _card_up() -> bool:
	return _dial.swollen() and _dial.is_visible_in_tree()


func _step(seconds: float) -> void:
	var clock := 0.0
	while clock < seconds:
		_game.player.set_velocity_now(Vector3.ZERO)
		await process_frame
		clock += _game.get_process_delta_time()


# When each card first came up in this stay, when the name and the goal went, and when the radio's card came up last.
func _stay(smash_at: float, seconds := WATCHED_S, fight_s := 0.0, held_s := 0.0) -> Dictionary:
	var out := {"name": INF, "note": INF, "goal": INF, "gift": INF, "radio": INF, "name_gone": INF, "goal_gone": INF, "radio_last": INF}
	var clock := 0.0
	var radio_was := false
	var smashed := false
	var hud = _game.hud
	if fight_s > 0.0:
		_game.events.fight_phase_changed.emit(FIGHT, 2, 3)
	while clock < seconds:
		if fight_s > 0.0 and clock >= fight_s:
			fight_s = 0.0
			_fight_over()
		if held_s > 0.0 and clock >= held_s:
			held_s = 0.0
			_busy.done(OTHER)
		if clock >= smash_at and not smashed:
			smashed = true
			_smash()
		_game.player.set_velocity_now(Vector3.ZERO)
		await process_frame
		clock += _game.get_process_delta_time()
		var up := {"name": hud.launch_card.showing() and hud.launch_card.title != "", "note": hud.launch_card.showing() and hud.launch_card.title == "",
			"goal": _busy.holds(hud.GOAL_KEY), "gift": _game.presentation.banner.showing(), "radio": _card_up()}
		for key: String in up:
			if up[key]:
				out[key] = minf(out[key], clock)
		if up.radio and not radio_was:
			out.radio_last = clock
		radio_was = up.radio
		for key: String in ["name", "goal"]:
			if not up[key] and out[key] < INF:
				out[key + "_gone"] = minf(out[key + "_gone"], clock)
	return out


# Each of the three by itself, so that none hides behind another.
func _one_by_one() -> void:
	_enter()
	var seen := await _stay(0.3, 20.0)
	_t.check("the name and the goal come inside the ten seconds, after a smash", seen.name < 2.0 and seen.goal < VIEW_S and seen.goal > seen.name, str(seen))
	_t.check("the foreman's note waits for the ten seconds", _in_time(seen.note, 20.0), str(seen))
	_enter()
	_gift()
	seen = await _stay(0.3, 20.0)
	_t.check("the gift's card waits for the ten seconds", _in_time(seen.gift, 20.0), str(seen))
	_enter()
	_find_song()
	seen = await _stay(0.3, 20.0)
	_t.check("the radio's card waits for the ten seconds", _in_time(seen.radio, 20.0), str(seen))


func _in_time(at: float, watched: float) -> bool:
	return at >= VIEW_S - TICK and at < watched


# Name and gift both wait for the same card to go.
func _late_smash() -> void:
	_enter()
	_gift()
	_t.check("a card stands over the end of the ten seconds", _busy.claim(OTHER, ScreenBusy.Rank.LINE), _busy.showing())
	var seen := await _stay(VIEW_S - 0.5, WATCHED_S, 0.0, HELD_S)
	_t.check("a name that comes late goes before the gift", seen.name >= HELD_S - TICK and seen.name < HELD_S + 1.0 and seen.gift >= seen.name_gone - TICK and seen.gift < WATCHED_S, str(seen))
	_t.check("and so does the goal", seen.goal < seen.gift and seen.gift >= seen.goal_gone - TICK, str(seen))


func _tried_again() -> void:
	_enter(true)
	_gift()
	_find_song()
	var seen := await _stay(0.3)
	_t.check("tried again: the gift's card waits for the ten seconds", _in_time(seen.gift, WATCHED_S), str(seen))
	_t.check("tried again: the radio's card comes after the gift that took its place", _in_time(seen.radio, WATCHED_S) and seen.radio_last > seen.gift, str(seen))


func _fight_over() -> void:
	_game.events.enemy_killed.emit(FIGHT, _game.player.shown_position() + Vector3.RIGHT * 200.0, 0)


func _fought() -> void:
	_enter()
	_find_song()
	var seen := await _stay(0.3, WATCHED_S, FIGHT_S)
	_t.check("after a fight the goal comes before the radio's card", seen.goal >= FIGHT_S - TICK and seen.goal < seen.radio and seen.radio < WATCHED_S, str(seen))


# A park whose first words are over, and an empty screen.
func _calm() -> void:
	_enter(true)
	ClearScreen.now(_game)
	await _step(0.2)
	_dial.drop()


# A station with two songs on it, so that one can follow the other.
func _two_songs() -> void:
	var by_station := {}
	for id: String in RadioTakes.take_ids():
		var home := RadioTakes.station_of(id)
		if home == "" or home in [Radio.LIVE, Radio.OFF]:
			continue
		by_station[home] = by_station.get(home, []) + [id]
		if by_station[home].size() == 2:
			for take: String in by_station[home]:
				_game.ctx.profile.hear_tune(take)
			_deck.tune(home)
			_deck.radio.skip(_deck.context())
			return


func _songs() -> void:
	await _calm()
	var ending := SongAtItsEnd.new()
	ending.from_dict(_deck.radio.to_dict())
	_deck.radio = ending
	_two_songs()
	_dial.drop()
	_busy.done(_game.hud.RADIO_KEY)
	_t.check("another card is up", _busy.claim(OTHER, ScreenBusy.Rank.EVENT), _busy.showing())
	var song: String = _deck.radio.track
	_deck.radio.why = "on_air"
	_t.check("a song is on the air and not at its end", song != "" and not _deck.radio.tick(Radio.AIRTIME - 0.1, _deck.context()), song)
	# A song plays to its last note. Held with no band behind it, as here, it has none left.
	_game.audio().radio_hold = song
	_t.eq("(premise) its last note has sounded", _deck.context().song_left, 0.0)
	var changed := INF
	var clock := 0.0
	while clock < 0.4:
		_deck.radio.why = "on_air"
		await process_frame
		clock += _game.get_process_delta_time()
		if _deck.radio.track != song:
			changed = minf(changed, clock)
	_game.audio().radio_hold = ""
	_t.check("the next song is on the moment this one has had its time", changed < 0.2, "%.2f s" % changed)
	_t.check("a song that has had its time takes no card's place", _busy.holds(OTHER) and not _card_up() and _dial.waits(), _busy.showing())
	_deck.turn(1)
	await _step(0.1)
	_t.check("a press opens the radio's card over it", _card_up() and _busy.holds(_game.hud.RADIO_KEY), _busy.showing())
	await _step(RadioDial.SWELL + 1.0)
	_t.check("a press clears the card that waits", not _card_up() and not _dial.waits())
	_deck.turn(1)
	await _step(0.1)
	_cut_short()
	_t.check("a card the player opened does not come back", not _card_up() and not _dial.waits(), _busy.showing())


# Another card takes the place and is gone again.
func _cut_short() -> void:
	_t.check("a card is up and another takes its place", _card_up() and _busy.claim(OTHER, ScreenBusy.Rank.VICTORY), _busy.showing())
	_busy.done(OTHER)


func _waiting() -> void:
	await _calm()
	_busy.claim(OTHER, ScreenBusy.Rank.EVENT)
	_find_song()
	_find_song()
	await _step(0.3)
	_t.check("a found song's card waits behind another card", not _card_up() and _busy.holds(OTHER), _busy.showing())
	_busy.done(OTHER)
	await _step(1.0)
	_t.check("the radio's card comes once the place is free", _card_up(), _busy.showing())
	var call_sign := String(_deck.reading()["call"])
	var drawn: Array = _dial.drawn_texts().map(func(text): return text["text"])
	_t.check("the card shows what is on the air when it opens", call_sign in drawn, "%s, on the air %s" % [drawn, call_sign])
	await _step(RadioDial.SWELL + 0.5)
	_t.check("two songs found bring one card", not _card_up() and not _dial.waits())

	_find_song()
	await _step(0.3)
	_cut_short()
	await _step(1.0)
	_t.check("a card cut short does not come back at once", not _card_up() and _dial.waits(), _busy.showing())
	await _step(RadioDial.REST_S)
	_t.check("but comes back", _card_up(), _busy.showing())
	_dial.drop()

	_game.events.fight_phase_changed.emit(FIGHT, 2, 3)
	_find_song()
	await _step(0.3)
	_t.check("no radio card comes in a named fight", _busy.named_fight() and not _card_up(), _busy.showing())
	_fight_over()
	await _step(0.3)
	_t.check("it comes after it", _card_up(), _busy.showing())
	_dial.drop()

	var clears := {
		"the radio turned off": func(): _deck.toggle_off(),
		"a new stage": func(): _game.events.stage_entered.emit(2, true),
		"a new run": func(): _game.events.run_started.emit(_game.run.class_id()),
	}
	for how: String in clears:
		await _calm()
		if _deck.radio.station == Radio.OFF:
			_deck.toggle_off()
			_dial.drop()
		_busy.claim(OTHER, ScreenBusy.Rank.VICTORY)
		_dial.swell()
		_t.check("a card waits before %s" % how, _dial.waits())
		if how == "a new run":
			_deck.toggle_pin()
			_t.check("a press that opens nothing leaves the card waiting", _dial.waits() and not _dial.swollen())
		clears[how].call()
		_t.check("%s clears the card that waits" % how, not _dial.waits())
		_busy.done(OTHER)


func _left() -> void:
	for open: bool in [true, false]:
		await _calm()
		ClearScreen.now(_game)
		if not open:
			_busy.claim(OTHER, ScreenBusy.Rank.VICTORY)
		_dial.swell()
		_t.check("a card is up, or waits, as the run is left", _dial.swollen() == open and _dial.waits() != open, _busy.showing())
		_game.flow.show_title()
		await process_frame
		await process_frame
		_t.check("and does not come along (it was %s)" % ("up" if open else "waiting"), not _dial.swollen() and not _dial.waits())
		_game.flow.press_start()
		await process_frame
		_game.flow.choose_class(0)
