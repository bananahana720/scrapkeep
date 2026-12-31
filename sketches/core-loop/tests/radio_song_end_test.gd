# smoke: timeout=360s (fourteen games are begun, and three takes play to their end)
extends SceneTree

const AceStub := preload("res://tests/support/ace_stub.gd")
const Game := preload("res://src/game.gd")
const Radio := preload("res://src/core/radio.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")

# A song on the radio plays to its last note, and the next one starts on that frame: the longest take once, a take of
# two minutes once, a short one round and round whole. A premiere goes back to the score the same way. What cuts in
# (a skip, the dial, the radio turned off, a Warden, a death, a run left) still cuts at once, in the middle of
# a song and also while the next song is already queued behind its last note, which then never starts over it. A song that
# starts again after a fight plays once more to its end, and a picture that hangs right before an end changes nothing.
#
# A stand-in device steps the music clock at 60, 90 and 120 Hz; far from a song's end it steps at 20 Hz. The Oggs are
# gitignored, so a checkout without them plays the stub tone tree: this proves timing, never how it sounds.

const RATE := 44100
const FAR_HZ := 20
const AT_ONCE_S := 0.1
# A song that is cut goes out under the next one in at most this long.
const FADE_S := 0.85
# A held song stops in 10 ms; a step at 60 Hz is 17 ms.
const AFTER_S := 0.05
const FRAME_EVERY := 50
const CLOSE_FRAMES := 10

@warning_ignore("unsafe_cast")
var _t := T.new((get_script() as Script).resource_path.get_file().get_basename())
var _game
var _audio
var _deck
var _hz := 60
var _since := 0
var _steps := 0


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


# radio_song_end_90_test.gd and radio_song_end_120_test.gd play the other two rates.
func _rates() -> Array:
	return [60]


func _run() -> void:
	var takes := RadioTakes.take_ids()
	takes.sort_custom(func(a, b): return _frames(a) < _frames(b))
	var short: String = takes[0]
	var longest: String = takes[-1]
	var middling: String = takes.filter(func(id): return _seconds(id) > 120.0)[0]
	_t.check("fixture: a short, a two-minute and a long take", _seconds(short) < 100.0 and _seconds(middling) < 150.0 and _seconds(longest) > 200.0,
		"%s %.1f s, %s %.1f s, %s %.1f s" % [short, _seconds(short), middling, _seconds(middling), longest, _seconds(longest)])
	_t.eq("fixture: the long take belongs to the title or summary music, the short one to a park or a Warden", [_runs_on(longest), _runs_on(short)], [true, false])
	for hz in _rates():
		_hz = hz
		await _boot([longest, short, middling])
		await _plays_out(longest, 1)
		await _plays_out(short, 2)
		await _plays_out(middling, 1)
		await _premiere(short, 2)
		await _premiere(longest, 1)
		for left in [Radio.CHANGE_AHEAD + 0.05, 0.3]:
			await _hang(middling, left)
		await _cuts(longest)
		await _close()
		for how in ["a Warden", "a stage begun again", "the next park", "the run left", "a death"]:
			for late in [false, true]:
				await _boot([longest, short])
				await _play_cut(how, longest, late)
				await _close()
		for how in ["a stage begun again", "the next park"]:
			await _boot([longest, short])
			await _play_cut(how, short, false)
			await _close()
		await _boot([longest, short, middling])
		await _after_a_fight(short, 109.0)
		await _after_a_fight(longest, 200.0)
		await _close()
	quit(_t.verdict())


# On the air until its end, `passes` times; then the next one, with neither a gap nor a note of another pass.
func _plays_out(id: String, passes: int) -> void:
	var label := "%d Hz, %s" % [_hz, id]
	await _put_on(id)
	var from := _entered()
	var end := from + passes * _frames(id)
	_since = end - RATE
	await _step_to(end - RATE / 5)
	_t.check("%s: it still sounds just before its last note" % label, _loud(id), "band %s" % _audio.music_state()["pack"])
	await _step_to(end + roundi(AFTER_S * RATE))
	_t.check("%s: it is silent right after it" % label, not _loud(id))
	await _step(1.0)
	_t.check("%s: then another song is on" % label, _audio.radio_hold not in ["", id], _audio.radio_hold)
	_t.eq("%s: it starts on the frame the last note ends" % label, _entered() - end, 0)
	_t.check("%s: and nothing of the old one is left under it" % label, not _loud(id))


# The longest take does not end on a bar line, so its last note and the next bar are two moments.
func _premiere(id: String, passes: int) -> void:
	var label := "%d Hz, a premiere of %s" % [_hz, id]
	_deck.tune(Radio.LIVE)
	await _step(0.5)
	_deck.radio.premiere(id, _deck.context())
	_since = _audio.engine.clock
	await _step(0.5)
	_t.eq("%s: it is on" % label, _audio.radio_hold, id)
	var end: int = _entered() + passes * _frames(id)
	_since = end - RATE
	await _step_to(end - roundi((Radio.CHANGE_AHEAD + 0.05) * RATE))
	_t.eq("%s: it is on until the next one is chosen" % label, _audio.radio_hold, id)
	await _step_to(end - RATE / 5)
	_t.check("%s: it still sounds just before its last note" % label, _loud(id))
	await _step_to(end + roundi(AFTER_S * RATE))
	_t.check("%s: it is silent right after its last note" % label, not _loud(id))
	await _step(1.5)
	_t.eq("%s: then the dial goes back to the score" % label, [_deck.radio.station, _audio.radio_hold], [Radio.LIVE, ""])
	_t.eq("%s: which starts on the frame the last note ends" % label, _entered() - end, 0)


# By hand, in the middle and in the last half second.
func _cuts(id: String) -> void:
	for late in [false, true]:
		for how in ["a skip", "the dial", "the radio turned off"]:
			var label := "%d Hz, %s %s" % [_hz, how, "with the next song queued" if late else "in the middle"]
			await _put_on(id)
			var end := _entered() + _frames(id)
			if late:
				await _step_to(end - RATE / 5)
				_t.check("fixture: %s: the next song waits" % label, _audio.radio_hold != id and _loud(id))
			else:
				await _step(5.0)
			var before: String = _audio.radio_hold
			var at: int = _audio.engine.clock
			match how:
				"a skip":
					_deck.skip()
				"the dial":
					_deck.tune(Radio.LIVE)
				"the radio turned off":
					_deck.toggle_off()
			if how == "the radio turned off":
				_t.check("%s: silent at once" % label, _audio.radio_silenced)
			_since = at
			if how == "a skip":
				await _step(AT_ONCE_S)
				_t.check("%s: the next one plays at once" % label, _entered() >= at and _entered() - at <= AT_ONCE_S * RATE, "%d frames after" % (_entered() - at))
				_t.check("%s: and that song goes out" % label, _goes_out(id) and _goes_out(before))
			await _step(FADE_S if how == "a skip" else 2.5)
			_t.check("%s: that song is gone" % label, _audio.radio_hold != before and not _loud(id) and not _loud(before), "radio %s, was %s" % [_audio.radio_hold, before])
	_deck.tune(Radio.LIVE)


# A picture that hangs for 0.6 s, `left` seconds before the last note ends.
func _hang(id: String, left: float) -> void:
	var label := "%d Hz, a picture that hangs %.2f s before the end" % [_hz, left]
	await _put_on(id)
	var end := _entered() + _frames(id)
	await _step_to(end - roundi(left * RATE))
	_since = end - RATE
	_audio.advance_device(600000)
	_deck._process(0.6)
	await _step(2.0)
	_t.check("%s: the next song is on" % label, _audio.radio_hold not in ["", id] and _audio.ace.is_heard(), _audio.radio_hold)
	_t.eq("%s: from the frame the last note ends" % label, _entered() - end, 0)
	_t.check("%s: and no second pass" % label, not _loud(id))


# What play does, in the middle of a song or in the last moment, when the next song is already chosen.
func _play_cut(how: String, id: String, late: bool) -> void:
	var label := "%d Hz, %s %s of %s" % [_hz, how, "with the next song queued at the end" if late else "in the middle", id]
	await _put_on(id)
	var end := _entered() + _frames(id)
	await _step_to(end - RATE / 5 if late else _entered() + 5 * RATE)
	var chosen: String = _audio.radio_hold
	_t.eq("fixture: %s: the next song is %s" % [label, "chosen" if late else "not chosen"], chosen != id, late)
	var at: int = _audio.engine.clock
	_since = at
	match how:
		"a Warden":
			_game.events.warden_engaged.emit(1)
		"a stage begun again":
			_game.events.stage_entered.emit(1, true)
		"the next park":
			_game.events.stage_entered.emit(2, false)
		"the run left":
			_game.events.flow_changed.emit("title")
		"a death":
			_game.events.player_died.emit()
	_audio.advance_device(1000000 / _hz)
	if how in ["a stage begun again", "the next park"]:
		await _step_alone(AT_ONCE_S)
		if _runs_on(chosen):
			await _step_alone(2.0)
			_t.check("%s: the song runs on" % label, _audio.radio_hold == chosen and _loud(chosen), _audio.radio_hold)
			_t.eq("%s: and does not start again" % label, _entries(), [])
			return
		_t.check("%s: the song on the radio starts from its beginning" % label, _audio.radio_hold == chosen and _entered() >= at and _entered() - at <= AT_ONCE_S * RATE,
			"radio %s, %d frames after" % [_audio.radio_hold, _entered() - at])
		var began := _entered()
		await _step_alone(2.0)
		_t.eq("%s: once" % label, _entries(), [began])
	else:
		_t.eq("%s: it takes the air at once" % label, _audio.radio_hold, "")
		await _step_alone(4.0)
		_t.check("%s: no song of the radio is left or comes after it" % label, not _loud(id) and not _loud(chosen), "%s, then %s" % [id, chosen])


# `counted` seconds on the air, then a fight cuts in: the song starts again and plays exactly once to its end.
func _after_a_fight(id: String, counted: float) -> void:
	var label := "%d Hz, %s cut by a fight after %.0f s" % [_hz, id, counted]
	await _put_on(id)
	await _step(counted - 0.3)
	_since = _audio.engine.clock
	_game.events.warden_engaged.emit(1)
	_audio.advance_device(1000000 / _hz)
	_t.eq("%s: the fight has the air" % label, _audio.radio_hold, "")
	await _step(0.5)
	_t.eq("%s: the song is back" % label, _audio.radio_hold, id)
	var end := _entered() + _frames(id)
	await _step_to(end - RATE / 5)
	_t.check("%s: and sounds to its end" % label, _loud(id))
	_since = end - RATE
	await _step(1.0)
	_t.eq("%s: where the next one starts" % label, [_audio.radio_hold not in ["", id], _entered() - end], [true, 0])


func _put_on(id: String) -> void:
	_deck.cut_in = ""
	_deck.tune(Radio.LIVE)
	await _step(0.3)
	_since = _audio.engine.clock
	_deck.tune(Radio.MIXTAPE)
	for other in 3:
		if _audio.radio_hold != id:
			_deck.skip()
	await _step(0.3)
	_t.eq("fixture: %d Hz: %s is on the air" % [_hz, id], _audio.radio_hold, id)


func _boot(ids: Array) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.player.set_frozen(true)
	_audio = _game.presentation.audio
	_audio.bake_now()
	_audio.set_process(false)
	_audio.advance_music(0)
	_audio.stand_in_device()
	_deck = _game.radio_deck
	_deck.set_process(false)
	for tune in [_audio.score_tune_wanted(), "warden-1-1", "roam-1-2"]:
		_audio.knows_tune(tune)
		_game.ctx.profile.hear_tune(tune)
	for id in ids:
		_game.ctx.profile.hear_tune(id)
		_deck.radio.add_to(0, id)
	await _step(0.5)


func _close() -> void:
	_game.queue_free()
	for i in CLOSE_FRAMES:
		await process_frame


func _step(seconds: float) -> void:
	await _step_to(_audio.engine.clock + roundi(seconds * RATE))


# Two seconds round the frame `until` at the rate under test, the way there faster.
func _step_to(until: int) -> void:
	while _audio.engine.clock < until:
		var hz: int = _hz if until - _audio.engine.clock < 2 * RATE else FAR_HZ
		_audio.advance_device(1000000 / hz)
		_deck._process(1.0 / hz)
		await _breathe()


# The music goes on and the radio's plan stands still, so that only what is queued can start.
func _step_alone(seconds: float) -> void:
	var until: int = _audio.engine.clock + roundi(seconds * RATE)
	while _audio.engine.clock < until:
		_audio.advance_device(1000000 / _hz)
		await _breathe()


# Each step replaces the stand-in device's two rings, about 1 MB, and the engine frees the old ones between frames.
func _breathe() -> void:
	_steps += 1
	if _steps % FRAME_EVERY == 0:
		await process_frame


func _entries() -> Array:
	return _audio.ace.events_log.filter(func(e: Array) -> bool: return e[0] == "enter" and e[1] >= _since).map(func(e: Array) -> int: return e[1])


# The frame the playing band's first section since `_since` began on.
func _entered() -> int:
	for event in _audio.ace.events_log:
		if event[0] == "enter" and event[1] >= _since:
			return event[1]
	return -1


# A stage that begins leaves a song of the title or summary music playing; every other song starts from its beginning.
func _runs_on(id: String) -> bool:
	return TuneRows.row(RadioTakes.record_of(id))["source"]["kind"] == "menu"


func _goes_out(id: String) -> bool:
	var frames := int(_clip(id)["sample_count"])
	return (_audio.ace.voices + _audio.ace.fading).all(func(v) -> bool: return v.count != frames or v.target == 0.0)


# A take is told from the others by its length.
func _loud(id: String) -> bool:
	var frames := int(_clip(id)["sample_count"])
	return (_audio.ace.voices + _audio.ace.fading).any(func(v) -> bool: return v.gain > 0.01 and v.count == frames)


static func _clip(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(MusicRows.take_manifest(id)))["clips"]["main"]


# One pass of the song, from its first note to its last.
static func _frames(id: String) -> int:
	var clip := _clip(id)
	return int(clip["sample_count"]) - int(clip["entry"])


static func _seconds(id: String) -> float:
	return float(_frames(id)) / RATE
