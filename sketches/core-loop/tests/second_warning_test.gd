extends SceneTree

# Rule: a danger that begins near the ball while another warning sounds is heard on its own. The other falls at least 15 dB,
# the new one stays silent for a fifth of its time at most, 0.2 s at the longest, and speaks in full into that hole. Then
# the other comes back. What rises to its blow keeps its time, what begins with a stroke begins at its stroke. A far
# danger, two that begin together, and any warning of a Warden or a boss change nothing: they start at once and hush nobody.
const Game := preload("res://src/game.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const T := preload("res://tests/support/t.gd")

const HUSHED_DB := -15.0
const SILENT_DB := -50.0
const LONGEST_S := 0.2
const SHARE := 0.2
# The first word of the second danger is heard for this long before the other comes back.
const WORD_S := 0.1
const SETTLED_S := 0.8


class Mark extends Node3D:
	signal went_live
	var kind := "threat_instant"
	var at := Vector3.ZERO
	var left := 1.0
	var warn_seconds := 1.0
	var struck := false
	var struck_by := ""
	var attack_id := ""
	var mechanic_tag := ""

	func threat_kind() -> String:
		return kind

	func threat_at() -> Vector3:
		return at

	func seconds_until_hit(_heard_s: float) -> float:
		return maxf(0.0, left)

	func warn_fraction() -> float:
		return 1.0 if struck else 0.0


var _t := T.new("second_warning_test")
var _game
var _audio
var _ball := Vector3.ZERO
var _done := false
var _marks: Array[Mark] = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _done or _game.flow == null or _game.presentation == null:
		return false
	_done = true
	_audio = _game.presentation.audio
	_audio.bake_now()
	_audio.allow_spatial_without_live_output = true
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	_ball = _game.player.shown_position()
	_audio.tend_fight_room("combat", 10.0)
	for hz: int in [60, 90, 120]:
		_behind(hz)
		_as_it_strikes(hz)
	_short()
	_behind_the_first()
	_with_its_layers()
	_from_its_stroke()
	_called_off()
	_left_alone()
	_near_its_blow()
	_in_a_crowd()
	_wind_up()
	_game.free()
	quit(_t.verdict())
	return true


func _fresh() -> void:
	for mark in _marks:
		mark.free()
	_marks.clear()
	_audio.clock += 20.0
	_audio.clear_sound_gap()
	for slot in _audio.spatial_slots():
		slot["player"].stop()
		slot["playing"] = false
	_audio.lane_hums.clear()
	_audio.cue_log.clear()
	_audio.advance_warnings(0.0)


func _begin(kind: String, off: Vector3, seconds: float, struck_by := "", attack_id := "", tag := "") -> Mark:
	var mark := Mark.new()
	mark.kind = kind
	mark.at = _ball + off
	mark.left = seconds
	mark.warn_seconds = seconds
	mark.struck_by = struck_by
	mark.attack_id = attack_id
	mark.mechanic_tag = tag
	mark.add_to_group("threat")
	root.add_child(mark)
	_marks.append(mark)
	_audio.warn_threat_now(mark)
	return mark


func _db(mark: Mark) -> float:
	for voice in _audio.warning_voices():
		if not voice["under"] and voice["attacks"].any(func(one): return one["id"] == mark.get_instance_id()):
			return voice["db"]
	return -99.0


func _step(seconds: float, hz: int) -> void:
	for i in maxi(1, roundi(seconds * hz)):
		_audio.clock += 1.0 / hz
		for mark in _marks:
			mark.left -= 1.0 / hz
			mark.struck = mark.left <= 0.0001
		_audio.advance_warnings(1.0 / hz)


func _starts() -> Array:
	return _audio.cue_log.filter(func(cue): return cue[2] == "now").map(func(cue): return cue[1])


# Runs until `second` is heard. Returns how long it was silent, and the loudest of `first` in the last half of that time.
func _until_heard(first: Mark, second: Mark, hz: int) -> Dictionary:
	var beside: Array[float] = []
	while _db(second) < SILENT_DB and beside.size() < hz:
		beside.append(_db(first))
		_step(1.0 / hz, hz)
	var late := beside.slice(ceili(beside.size() / 2.0))
	return {"silent_s": beside.size() / float(hz), "beside_db": late.max() if not late.is_empty() else 0.0}


func _behind(hz: int) -> void:
	_fresh()
	var first := _begin("threat_instant", Vector3(6.0, 0.0, 0.0), 1.5)
	_step(0.4, hz)
	var second := _begin("threat_lane", Vector3(-6.0, 0.0, 0.0), 1.4)
	_t.eq("a second danger has not begun yet, at %d Hz" % hz, _starts(), ["threat_tick"])
	var heard := _until_heard(first, second, hz)
	_t.check("it waits for a breath, at %d Hz" % hz, heard["silent_s"] > 0.1 and heard["silent_s"] <= LONGEST_S + 1.5 / hz, "%.3f s" % heard["silent_s"])
	_t.check("the first is hushed before it speaks, at %d Hz" % hz, heard["beside_db"] <= HUSHED_DB, "%.1f dB" % heard["beside_db"])
	_t.eq("then it begins, at %d Hz" % hz, _starts(), ["threat_tick", "threat_hum"])
	var word := 0.0
	var own := 99.0
	var over := -99.0
	while word < WORD_S:
		own = minf(own, _db(second))
		over = maxf(over, _db(first))
		word += 1.0 / hz
		_step(1.0 / hz, hz)
	_t.check("it speaks in full, at %d Hz" % hz, own >= 0.0, "%.1f dB" % own)
	_t.check("the first stays hushed for its word, at %d Hz" % hz, over <= HUSHED_DB, "%.1f dB" % over)
	_step(0.4, hz)
	_t.check("and the first comes back, at %d Hz" % hz, _db(first) >= -0.01, "%.1f dB" % _db(first))


# The first danger strikes in the very moment the second begins: its last note has only just gone.
func _as_it_strikes(hz: int) -> void:
	_fresh()
	var first := _begin("threat_instant", Vector3(60.0, 0.0, 0.0), 0.8)
	_step(0.8, hz)
	var second := _begin("threat_lane", Vector3(6.0, 0.0, 0.0), 1.4)
	var heard := _until_heard(first, second, hz)
	_t.check("one that begins as another strikes waits too, at %d Hz" % hz, heard["silent_s"] > 0.1, "%.3f s" % heard["silent_s"])
	_fresh()
	first = _begin("threat_instant", Vector3(60.0, 0.0, 0.0), 0.8)
	_step(0.8 + SETTLED_S, hz)
	second = _begin("threat_lane", Vector3(6.0, 0.0, 0.0), 1.4)
	_t.check("one that begins later starts at once, at %d Hz" % hz, _db(second) >= 0.0, "%.1f dB" % _db(second))


func _short() -> void:
	_fresh()
	var first := _begin("threat_instant", Vector3(6.0, 0.0, 0.0), 1.5)
	_step(0.4, 120)
	var second := _begin("threat_lane", Vector3(-6.0, 0.0, 0.0), 0.5)
	var heard := _until_heard(first, second, 120)
	_t.check("a short warning gives away a fifth of its time at most", heard["silent_s"] > 0.0 and heard["silent_s"] <= 0.5 * SHARE + 1.5 / 120.0, "%.3f s" % heard["silent_s"])


# Two dangers are on their way when a third begins right behind them: it is announced in full, then takes its place.
func _behind_the_first() -> void:
	_fresh()
	var first := _begin("threat_instant", Vector3(6.0, 0.0, 0.0), 1.2)
	_begin("threat_wave", Vector3(-6.0, 0.0, 0.0), 1.3)
	_step(0.3, 120)
	var third := _begin("threat_lane", Vector3(0.0, 0.0, 6.0), 1.6)
	_until_heard(first, third, 120)
	_t.check("a third danger is announced in full", _db(third) >= 0.0, "%.1f dB" % _db(third))
	_step(0.4, 120)
	_t.near("and then waits behind the two that land before it", _db(third), float(MixRows.WARNINGS["back_db"]), 0.01)


func _with_its_layers() -> void:
	_fresh()
	var first := _begin("threat_instant", Vector3(6.0, 0.0, 0.0), 1.5)
	_step(0.4, 120)
	var lane := _begin("threat_lane", Vector3(-6.0, 0.0, 0.0), 1.4, "", "", "hold_tether")
	_t.eq("what sounds with a second danger waits with it", _starts(), ["threat_tick"])
	_until_heard(first, lane, 120)
	_t.eq("and starts with it", _starts(), ["threat_tick", "threat_hum", "hold_tether"])


func _from_its_stroke() -> void:
	_fresh()
	_begin("threat_wave", Vector3(6.0, 0.0, 0.0), 1.5)
	_step(0.4, 120)
	_audio.rev_start(7, _ball + Vector3(-6.0, 0.0, 0.0), 1.0)
	var engine: Dictionary = _audio.warning_voices().back()
	var held: AudioStreamPlayer3D = _audio.spatial_slots()[engine["handle"]["slot"]]["player"]
	var first_run := held.get_stream_playback()
	_step(LONGEST_S + 0.02, 120)
	_t.check("an engine on a slow ball fires up after the breath", held.get_stream_playback() != first_run and engine["db"] >= -0.01, "%.1f dB" % engine["db"])
	_audio.rev_stop(7)
	for kind: String in ["threat_lane", "threat_instant"]:
		_fresh()
		var first := _begin("threat_wave", Vector3(6.0, 0.0, 0.0), 1.5)
		_step(0.4, 120)
		var second := _begin(kind, Vector3(-6.0, 0.0, 0.0), 1.4)
		var handle: Dictionary = _audio.warning_voices().filter(func(voice): return voice["attacks"][0]["id"] == second.get_instance_id())[0]["handle"]
		var speaker: AudioStreamPlayer3D = _audio.spatial_slots()[handle["slot"]]["player"]
		var before := speaker.get_stream_playback()
		_until_heard(first, second, 120)
		var again := speaker.get_stream_playback() != before
		_t.eq("%s begins at its %s" % [kind, "stroke" if kind == "threat_lane" else "time, and rises to its blow"], again, kind == "threat_lane")


func _called_off() -> void:
	_fresh()
	var first := _begin("threat_instant", Vector3(6.0, 0.0, 0.0), 1.5)
	_step(0.4, 120)
	var second := _begin("threat_lane", Vector3(-6.0, 0.0, 0.0), 1.4)
	_step(0.05, 120)
	_marks.erase(second)
	second.free()
	_step(0.8, 120)
	_t.eq("one that is called off in its breath is never heard", _starts(), ["threat_tick"])
	_t.check("and the first is back", _db(first) >= -0.01, "%.1f dB" % _db(first))


# The first strikes the ball before the second's first word would be over: its last moments stay.
func _near_its_blow() -> void:
	_fresh()
	var first := _begin("threat_instant", Vector3(6.0, 0.0, 0.0), 0.6)
	_step(0.3, 120)
	_begin("threat_lane", Vector3(-6.0, 0.0, 0.0), 1.4)
	var lowest := 0.0
	while first.left > 0.01:
		lowest = minf(lowest, _db(first))
		_step(1.0 / 120.0, 120)
	_t.check("a warning is not hushed right before its own blow", lowest >= -0.01, "%.1f dB" % lowest)


# Attacks that begin one after the other all the time would only take the word from each other.
func _in_a_crowd() -> void:
	_fresh()
	for i in 3:
		_begin(["threat_instant", "threat_wave", "threat_projectile"][i], Vector3(6.0, 0.0, 3.0 * i), 1.5)
	_step(0.3, 120)
	_begin("threat_lane", Vector3(-6.0, 0.0, 0.0), 1.4)
	_t.check("behind three near ones a fourth begins at once", "threat_hum" in _starts(), str(_starts()))


# The draw of a lobber is the wind-up of its shell: it falls silent before the throw, and the shell is heard at the throw.
func _wind_up() -> void:
	for hz: int in [60, 90, 120]:
		_fresh()
		var one: Dictionary = _audio.attack_warning("lob_draw", _ball + Vector3(8.0, 0.0, 0.0), 1.3, null, 1.0, 0.0, true)
		var draw := func() -> float: return _audio.warning_voices().filter(func(voice): return voice["sound"] == "lob_draw")[0]["db"]
		_step(1.3 - LONGEST_S - 0.05, hz)
		_t.check("a draw is in full until its last breath, at %d Hz" % hz, draw.call() >= -0.01, "%.1f dB" % draw.call())
		_step(0.15, hz)
		_t.check("it holds its breath before the throw, at %d Hz" % hz, draw.call() <= HUSHED_DB, "%.1f dB" % draw.call())
		_step(0.09, hz)
		_audio.end_attack_warning(one)
		_begin("threat_projectile", Vector3(6.0, 0.0, 0.0), 1.4)
		_t.eq("and the shell is heard at the throw, at %d Hz" % hz, _starts(), ["lob_draw", "leave_spot"])


func _left_alone() -> void:
	# What begins, from where, whose the first and the second are, and how long after the first.
	for row: Array in [["a far danger", Vector3(70.0, 0.0, 0.0), "", "", 0.4], ["one that begins with the first", Vector3(-6.0, 0.0, 0.0), "", "", 0.05],
			["one behind a Warden's", Vector3(-6.0, 0.0, 0.0), "warden", "", 0.4], ["a Warden's behind another", Vector3(-6.0, 0.0, 0.0), "", "warden", 0.4],
			["a boss's behind another", Vector3(-6.0, 0.0, 0.0), "", "waking", 0.4]]:
		_fresh()
		var first := _begin("threat_instant", Vector3(6.0, 0.0, 0.0), 1.5, row[2])
		_step(row[4], 120)
		var second := _begin("threat_lane", row[1], 1.4, row[3])
		_t.eq("%s begins at once" % row[0], _starts(), ["threat_tick", "threat_hum"])
		var lowest := 0.0
		for i in 60:
			lowest = minf(lowest, _db(first))
			_step(1.0 / 120.0, 120)
		_t.check("%s hushes nobody" % row[0], lowest >= -0.01, "%.1f dB" % lowest)
		_t.check("%s is heard" % row[0], _db(second) >= float(MixRows.WARNINGS["back_db"]) - 0.01, "%.1f dB" % _db(second))
