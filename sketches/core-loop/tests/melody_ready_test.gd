extends SceneTree

const AceStub := preload("res://tests/support/ace_stub.gd")
const ChainTune := preload("res://src/presentation/chain_tune.gd")
const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const SetDirector := preload("res://src/presentation/set_director.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")
const T := preload("res://tests/support/t.gd")
const Thunder := preload("res://src/core/thunder.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# A melody made from notes (an answer of the set, a pilot's quote) never makes the picture wait, and the player hears it.
#   ahead   the set director names what the next bar may ask for, and that is made a bar before it is needed
#   later   an answer nobody saw coming is asked for again a phrase later, at the same place of the phrase. A song names
#           its key and not its chords, so any other bar could put the notes over a chord they were not written for
#   key     a melody made for one key is never heard over another
#   yields  it is never heard over a warning, a drop, a change of the fight or after the band has stopped
#   chain   the notes of a chain of rams are made for the song's key before a ram asks for one. Each comes behind the steel, no
#           two at once, and one that is not made is left out
#   freed   what was made ahead and not asked for is let go
# Workers are waited for or their work is thrown away on purpose, so no check depends on how fast this machine is.

const STEADY_BARS := 40
const WALKS := 40
const WALK_BARS := 200
# Longer than any warning keeps the music back.
const WARNING_OVER_S := 10.0
# A note louder than this lay over the ram.
const FAR_BEHIND_DB := -10.0

var t := T.new("melody_ready_test")
var _audio


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_foreseen()
	AceStub.install()
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	_audio = game.presentation.audio
	_audio.bake_now()
	_audio.set_process(false)
	_audio.advance_music(2048)
	game.ctx.tuning.set_option(Tuning.SET_DIRECTOR_KEY, "on")
	_audio.engine.warm_stingers = true
	if t.check("fixture: the stage's band plays", _audio.ace_playing()):
		_ahead()
		_later()
		_engine_rule()
		_chain()
		_yields()
	_audio.engine.settle_stingers()
	game.queue_free()
	await process_frame
	quit(t.verdict())


# Rooms that wander like a run does. Whatever a bar asks for without a jump over a mood or a colour that has just
# begun must have been named by the bar before it.
func _foreseen() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var asked := 0
	var named := 0
	var missed: Array = []
	for walk in WALKS:
		var d := SetDirector.new()
		var room := {"pressure": 0.0, "heat": 0}
		var ahead: Array[String] = []
		var colour := ""
		var was := "lull"
		for i in WALK_BARS:
			room["pressure"] = clampf(float(room["pressure"]) + rng.randf_range(-0.15, 0.15), 0.0, 1.0)
			if rng.randf() < 0.04:
				room["heat"] = 2 if int(room["heat"]) == 0 else 0
			var plan := d.read(room)
			if plan.answer != "":
				asked += 1
				named += 1 if plan.answer in ahead else 0
				var next_mood: bool = plan.mood == was or plan.mood == SetDirector.MOOD_AHEAD[was]
				if next_mood and SetDirector.colour(room) == colour and not plan.answer in ahead:
					missed.append([i, was, plan.mood, plan.answer, ahead])
			ahead = d.coming(room)
			colour = SetDirector.colour(room)
			was = plan.mood
	print("foreseen: %d of %d answers" % [named, asked])
	t.check("fixture: the wandering rooms ask for answers", asked > WALKS, str(asked))
	t.check("an answer that follows from the bar before it was named a bar ahead", missed.is_empty(), str(missed.slice(0, 4)))


# Workers that finish within a bar: every answer sounds on the bar the director chose.
func _ahead() -> void:
	var from: int = _audio.set_director.plans.size()
	_clear_logs()
	for i in STEADY_BARS * 4:
		_audio.step_set_for_tests()
		_audio.engine.settle_stingers()
		_quarter()
	var chosen: Array = _audio.set_director.plans.slice(from).filter(func(p): return p[3] != "").map(func(p): return int(p[4]))
	var booked: Array = _answers().map(func(e): return int(e[3]))
	t.check("fixture: the steady room is answered", not chosen.is_empty(), str(_audio.set_director.plans.slice(from).filter(func(p): return p[5] != "")))
	t.eq("every foreseen answer keeps the bar the director chose", booked, chosen)
	t.eq("and none is left out", _notes(), [])
	var kept: Array = []
	for book in SetDirector.BOOK:
		for row in SetDirector.BOOK[book]:
			if SfxBank.cached_at(SfxBank.SET_ANSWER + row.id, _audio.grid_unit(4), _audio.engine.stinger_key(_audio.engine.clock)):
				kept.append(row.id)
	t.check("no more answers are kept than the last one and the next bar's", kept.size() <= 3, str(kept))


# The answer's bar comes and nothing has been made: the bar holds, and a phrase later the answer is there.
func _later() -> void:
	var director = _audio.set_director
	for lost in ["heard", "warned"]:
		_to_phrase_end()
		_forget()
		_clear_logs()
		var turn: Array = director.coming(_audio.set_room(_audio.ace.next_bar()))
		_until_read()
		var plan: Array = director.plans[-1]
		t.eq("an answer that is not made yet is taken back", [plan[2], plan[3], plan[5]], ["hold", "", "not ready"])
		t.eq("nothing is booked", _answers(), [])
		t.eq("the band leaves no room for it", _trims(), [])
		var again: int = int(plan[4]) + SetDirector.PHRASE_BARS * _audio.ace.grid_bar
		for i in SetDirector.PHRASE_BARS - 1:
			_until_read()
			_audio.engine.settle_stingers()
		if lost == "warned":
			_audio.on_beat("threat_rose")
			_until_read()
			t.eq("a warning at that place a phrase later keeps it out", _answers(), [])
			_audio.clock += WARNING_OVER_S
			continue
		_until_read()
		var ids: Array = _answers().map(func(e): return e[1])
		t.eq("a phrase later it is booked at the same place", _answers().map(func(e): return int(e[3])), [again])
		t.check("its turn in the book was not used up", ids.size() == 1 and String(ids[0]).trim_prefix(SfxBank.SET_ANSWER) in turn, "%s of %s" % [ids, turn])
		t.eq("and the band leaves its room there", _trims(), [again - _audio.grid_unit(4)])
		t.eq("while it is booked nothing else is prepared, so nothing is let go", director.coming(_audio.set_room(again)), [] as Array[String])
		_pump_past(again)
		t.eq("and it is heard there", _started(ids[0]) if ids.size() == 1 else [], [again])
		var none: Array[String] = []
		SfxBank.forget_melodies(SfxBank.SET_ANSWER, none)
		_pump_past(again + _audio.ace.grid_beat)
		t.check("one that sounds goes on when the store lets go of it", _audio.engine.stingers_live())


func _engine_rule() -> void:
	var engine = _audio.engine
	var unit: int = _audio.grid_unit(4)
	for id: String in [SfxBank.pilot_quote_id("sable"), SfxBank.SET_ANSWER + "peak_a"]:
		var at: int = engine.clock + unit
		_clear_logs()
		engine.schedule_stinger_at(id, at, 0.0, false, unit)
		_forget()
		var before: int = Synth.made_on_game_thread
		_pump_past(at)
		t.eq("%s, not ready: the game thread makes nothing" % id, Synth.made_on_game_thread - before, 0)
		t.eq("%s, not ready: it is left out and the log says so" % id, [_started(id), _notes()], [[], [["melody_left_out", at, id]]])
		# The song changes key on the very sample the melody was made for.
		at = engine.clock + unit
		_clear_logs()
		engine.schedule_stinger_at(id, at, 0.0, false, unit)
		engine.settle_stingers()
		var old: int = _audio.ace.key_at(at)
		_audio.ace.key_log.append([at, old + 3])
		_pump_past(at)
		t.eq("%s, the song changed key: the old notes are not heard over it" % id, [_started(id), _notes().size()], [[], 1])
		_audio.ace.key_log.append([engine.clock, old])
	var books: Array[String] = ["lull_b"]
	for id in ["lull_a", "lull_b"]:
		SfxBank.samples_at(SfxBank.SET_ANSWER + id, unit)
	SfxBank.forget_melodies(SfxBank.SET_ANSWER, books)
	t.eq("what was made ahead and not asked for is let go", ["lull_a", "lull_b"].map(func(id): return SfxBank.cached_at(SfxBank.SET_ANSWER + id, unit)), [false, true])


# Booked, made and ready, and then something with a better claim to the bar comes up.
func _yields() -> void:
	var ace = _audio.ace
	var claims := {
		"a warning": func(): _audio.on_beat("threat_rose"),
		"a drop that is on its way": func(): ace.pending = _on_its_way("drop"),
		"a phase that opens": func(): ace.pending = _on_its_way("open"),
		"the band stopping": func(): ace.stop(),
	}
	for claim: String in claims:
		_to_phrase_end()
		_clear_logs()
		_until_read()
		var booked: Array = _answers()
		if not t.check("fixture: an answer is booked before %s" % claim, booked.size() == 1, str(_audio.set_director.plans[-1])):
			continue
		var was: Dictionary = ace.pending
		claims[claim].call()
		_audio.step_set_for_tests()
		_pump_past(int(booked[0][3]))
		t.eq("%s keeps the answer out" % claim, _started(booked[0][1]), [])
		_audio.clock += WARNING_OVER_S
		ace.pending = was


func _chain() -> void:
	var engine = _audio.engine
	var old: int = _audio.ace.key_at(engine.clock)
	for shift in [0, 3, 5]:
		_audio.ace.key_log.append([engine.clock, old + shift])
		_forget()
		_audio._warm_grid_key()
		while not _audio._warm_grid_pending.is_empty():
			engine.warm_stinger(String(_audio._warm_grid_pending.pop_back()), engine.clock)
		engine.settle_stingers()
		_clear_logs()
		var made: int = Synth.made_on_game_thread
		var hits := _rams([0.0, 0.4, 0.1, 0.4, 0.4])
		_audio.clock += Thunder.CHAIN_S + 0.1
		_pump_past(engine.clock + int(Thunder.CHAIN_S * Harmony.RATE))
		_audio.tend_ball_chain()
		_pump_past(engine.clock + _audio.ace.grid_bar * 2)
		var heard: Array = engine.stinger_starts.filter(func(s): return String(s[0]).contains(ChainTune.SOLO))
		var due: Array = heard.slice(0, 4).map(func(s): return int(s[1]))
		t.check("key +%d: every ram of a chain has its note, and the band answers" % shift, heard.size() > 4, str(heard))
		t.eq("key +%d: and none was left out or made while the picture waits" % shift, [_notes(), Synth.made_on_game_thread - made], [[], 0])
		t.check("key +%d: the steel is heard first" % shift, range(due.size()).all(func(i): return due[i] - hits[i + 1] >= int(Thunder.TUNE_AFTER_S * Harmony.RATE)), "%s after %s" % [due, hits])
		t.check("key +%d: no two notes at once" % shift, range(1, due.size()).all(func(i): return due[i] > due[i - 1]), str(due))
		var far: Array = heard.slice(0, 4).filter(func(s): return float(s[2]) > FAR_BEHIND_DB)
		t.check("key +%d: and they stay behind it" % shift, far.is_empty(), str(heard))
	_audio.clock += WARNING_OVER_S
	_forget()
	_clear_logs()
	engine.warm_stingers = true
	var id := SfxBank.grid_note_id(ChainTune.SOLO, ChainTune.notes(_audio._pilot_tune())[0])
	var at: int = engine.clock + _audio.grid_unit(4)
	engine.schedule_stinger_at(id, at)
	_forget()
	_pump_past(at)
	t.eq("a note that is not made is left out", [_started(id), _notes()], [[], [["melody_left_out", at, id]]])
	_audio.ace.key_log.append([engine.clock, old])


# Rams this many seconds apart. Gives the music's time of each.
func _rams(gaps: Array) -> Array:
	var hits: Array = []
	_audio.ball_chain = 0
	_audio.clock += WARNING_OVER_S
	for gap: float in gaps:
		_audio.clock += gap
		if gap > 0.0:
			_pump_past(_audio.engine.clock + int(gap * Harmony.RATE) - 1)
		hits.append(_audio.engine.clock)
		_audio._chain_ball_hit()
	return hits


# A section the sequencer has booked, two bars off, without a voice of its own.
func _on_its_way(section: String) -> Dictionary:
	var at: int = _audio.ace.clock + 2 * _audio.ace.grid_bar
	return {"section": section, "at": at, "begin": at, "ramp": 0, "entry": 0, "voices": [], "serial": -2}


# On to the bar before the next phrase end at which the director is free to answer.
func _to_phrase_end() -> void:
	var director = _audio.set_director
	for i in STEADY_BARS:
		_until_read()
		_audio.engine.settle_stingers()
		if director.bar % SetDirector.PHRASE_BARS == SetDirector.PHRASE_BARS - 2 and not director.coming(_audio.set_room(_audio.ace.next_bar())).is_empty():
			return


func _clear_logs() -> void:
	_audio.cue_log.clear()
	_audio.engine.events_log.clear()
	_audio.engine.stinger_starts.clear()


# Everything that was made is gone, as if no worker had come round to it.
func _forget() -> void:
	_audio.engine.settle_stingers()
	SfxBank.reset_for_tests()
	Synth.clear_note_cache()


func _until_read() -> void:
	var seen: int = _audio.set_director.plans.size()
	for i in 12:
		_audio.step_set_for_tests()
		if _audio.set_director.plans.size() > seen:
			return
		_quarter()


func _quarter() -> void:
	_pump_past(_audio.engine.clock + _audio.ace.grid_bar / 4 - 1)


func _pump_past(at: int) -> void:
	while _audio.engine.clock <= at:
		_audio.advance_music(mini(4096, at + 1 - _audio.engine.clock))


func _answers() -> Array:
	return _audio.cue_log.filter(func(e): return e[0] == "set_answer")


func _trims() -> Array:
	return _audio.ace.actions.filter(func(a): return a.type == "trim" and not (a.trims as Dictionary).is_empty()).map(func(a): return int(a.at))


func _notes() -> Array:
	return _audio.engine.events_log.filter(func(e): return String(e[0]).begins_with("melody_"))


func _started(id: String) -> Array:
	return _audio.engine.stinger_starts.filter(func(s): return s[0] == id).map(func(s): return int(s[1]))
