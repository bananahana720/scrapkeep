extends SceneTree
# guards: src/presentation/audio.gd _fight_part _in_fight

# Rule: a hard blow of the ball in a fight is one heavy sound. It keeps its own pitch however far the guard has
# climbed, and the softer hits still climb. It keeps its level under a warning that began before it, while a warning
# that begins after it turns it down, and no blow ever turns a warning down. Being hurt never turns it down, before it
# or after. What it breaks answers after it with one sound, what was already sounding steps back, and the notes of an
# opened guard give way to it.
const Audio := preload("res://src/presentation/audio.gd")
const Game := preload("res://src/game.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const T := preload("res://tests/support/t.gd")


class Guard extends Node3D:
	var boss := RefCounted.new()
	var guard := 0.0
	var chunks := 4
	var kind := "runner"

	func fight() -> String:
		return "posture"

	func posture() -> float:
		return guard

	func chunks_left() -> int:
		return chunks

	func phase_chunks_left() -> int:
		return chunks

	func judge_hit(_kind: String, _punch: float, _smash: bool, _tier: int) -> Dictionary:
		return {}


const HARD: float = MixRows.HARD_BLOW_FORCE

var _t := T.new("hard_blow_test")
var _game
var _audio
var _enemy: Guard
var _frames := 0
var _blow_at := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _game.flow == null or _game.presentation == null:
		return false
	_frames += 1
	if _frames == 3:
		_reward()
		_gone()
		_enemy.free()
		_game.free()
		quit(_t.verdict())
		return true
	if _frames > 1:
		return false
	_audio = _game.presentation.audio
	_audio.sound_ready = true
	_enemy = Guard.new()
	root.add_child(_enemy)
	_game.ctx.events.flow_changed.emit("stage")
	_game.ctx.events.pressure_changed.emit(0.5)
	_t.check("the pressure makes it a fight", _audio.mix_state() in MixRows.FIGHT_STATES, _audio.mix_state())
	_pitch()
	_thrown(_audio)
	_level()
	_hurt()
	_order()
	_last_kill()
	_in_time()
	_unbroken()
	_twice()
	_hush()
	_notes()
	_reward_place()
	_audio.engine.track = "warden"
	_hit(HARD)
	_blow_at = _audio.engine.clock
	_game.ctx.events.beacon_unsealed.emit(0)
	_game.ctx.events.heft_class_changed.emit(2, 1.0)
	# The reward is placed before the next frame. Without playback the music is made in pieces and falls behind the game's
	# clock in a long frame, so a place worked out after one could not be compared with the blow's.
	_audio.advance_music(0)
	return false


# The cue rows of one hit of the ball, long after the last.
func _hit(force: float, guard := 0.0, after_s := 10.0, kind := "ram") -> Array:
	_audio.clock += after_s
	_audio.clear_sound_gap()
	_audio.cue_log.clear()
	_enemy.guard = guard
	_game.ctx.events.enemy_struck.emit(_enemy, kind, force)
	return _audio.cue_log.filter(func(c): return c[0] == "enemy_struck" and c[1] == "ball_blow" and c[2] == "now")


func _pitches(force: float) -> Array:
	return [0.0, 30.0, 55.0, 95.0].map(func(guard): return snappedf(_hit(force, guard)[0][4], 0.001))


# A machine thrown hard lands like the ball, in a big crowd too, whose two sounds a tick are gone already. A whole row that
# it goes through is not a row of thuds.
func _thrown(audio: Audio) -> void:
	for crowd: bool in [false, true]:
		audio.clear_crowd_for_tests(crowd)
		var said := " in a big crowd" if crowd else ""
		audio.music_dsp.step_moments(10.0)
		var _ok := _t.eq("a machine thrown hard is one thud%s" % said, _hit(HARD * 2.0, 0.0, 10.0, "pin").size(), 1)
		_ok = _t.check("with room in the music%s" % said, float(audio.music_dsp.snapshot()["kick_db"]) < 0.0)
		_ok = _t.eq("the next one right behind it is none%s" % said, _hit(HARD * 2.0, 0.0, 0.1, "pin").size(), 0)
		_ok = _t.eq("a ram right behind it is one%s" % said, _hit(HARD * 2.0, 0.0, 0.1).size(), 1)
		_ok = _t.eq("a soft throw is none%s" % said, _hit(HARD - 1.0, 0.0, 10.0, "pin").size(), 0)
		_ok = _t.eq("and hushes nothing%s" % said, audio.blow_hush_db(), 0.0)
	audio.clear_crowd_for_tests()


func _pitch() -> void:
	_t.eq("a hard blow keeps its pitch at any guard", _pitches(HARD), [1.0, 1.0, 1.0, 1.0])
	var soft := _pitches(HARD - 1.0)
	_t.check("a softer one climbs with the guard", soft[0] < soft[1] and soft[1] < soft[2] and soft[2] < soft[3], str(soft))


func _warn() -> void:
	_audio.reset_room_for_tests()
	_audio.clock += 10.0
	_audio.play("threat_instant", 0.0, 1.0, "SFX", "threat_whistle")


func _level() -> void:
	var held: float = MixRows.MAKE_ROOM["threat_whistle"]["db"]
	var blow_held: float = MixRows.MAKE_ROOM["threat_whistle"]["blow_db"]
	var body: Array = MixRows.HARD_BLOW["keeps_level"]
	var blow := func(): return body.map(func(id): return _audio.start_room_of("enemy_struck", id))
	_warn()
	_t.check("the warning holds its room", _audio.start_room_of("enemy_struck", "ball_blow") == blow_held and _audio.start_room_of("enemy_struck", "shatter") == blow_held and _audio.start_room_of("scrap_collected", "scrap_tick") == held)
	_hit(HARD, 0.0, 0.3)
	_t.check("a hard blow into that room keeps its level, and its deep body too", body.has("ball_blow") and body.has("blow_weight") and blow.call().max() == 0.0 and blow.call().min() == 0.0, str(blow.call()))
	_t.eq("what else starts then gives way", _audio.start_room_of("enemy_struck", "shatter"), blow_held)
	_t.eq("and so does the same sound of anything else", _audio.start_room_of("slammed", "blow_weight"), blow_held)
	_t.eq("no warning is turned down", _audio.room_offset_of("threat_whistle"), 0.0)
	_warn()
	_hit(HARD - 1.0, 0.0, 0.3)
	_t.eq("a softer hit gives way", _audio.start_room_of("enemy_struck", "ball_blow"), blow_held)
	_audio.reset_room_for_tests()
	_hit(HARD)
	_t.eq("a blow alone holds no room", _audio.room_offset_of("shatter"), 0.0)
	_audio.play("threat_instant", 0.0, 1.0, "SFX", "threat_whistle")
	_t.eq("a warning that begins after the blow turns down what still sounds of it", _audio.room_offset_of("ball_blow"), blow_held)
	_audio.reset_room_for_tests()


# The headless audio driver starts no effect voices, so a real polyphonic player stands in.
func _hurt() -> void:
	var player := AudioStreamPlayer.new()
	player.stream = AudioStreamPolyphonic.new()
	_game.add_child(player)
	player.play()
	_audio.set_voices_for_tests(player.get_stream_playback())
	var own := ["ball_blow", "blow_weight", "kill_crack"]
	for force: float in [HARD, HARD - 1.0]:
		for after_s: float in [0.2, 0.35]:
			_is_hurt()
			_t.eq("a blow of %.0f, %.2f s after a bad hurt, is heard" % [force, after_s], _hit(force, 0.0, after_s).size(), 1)
			_audio.play("enemy_killed", 0.0, 1.0, "SFX", "kill_crack")
			_audio.clock += float(MixRows.HARD_BLOW["answer_s"])
			_audio.tend_blow()
			_t.check("and so is the crack that answers it", _audio.cue_log.any(func(c): return c[1] == "kill_crack" and c[2] == "now"))
			_t.eq("both keep their level", _turned_down(own), {})
	_audio.reset_room_for_tests()
	_hit(HARD)
	_is_hurt(0.1)
	_t.eq("a hurt that begins after a hard blow leaves it whole", _turned_down(own), {})
	for sound: String in own:
		@warning_ignore("unsafe_method_access")
		var bus := AudioServer.get_bus_index(MixRows.lane_bus(_audio.cue_lane("enemy_struck", sound)))
		_t.eq("%s passes beside the filter of a hurt" % sound, AudioServer.get_bus_send(bus), &"SFX")
	_audio.reset_room_for_tests()
	_audio.play("threat_instant", 0.0, 1.0, "SFX", "threat_whistle")
	_hit(HARD, 0.0, 0.3)
	_audio.play("enemy_killed", 0.0, 1.0, "SFX", "kill_crack")
	_audio.clock += float(MixRows.HARD_BLOW["answer_s"])
	_audio.tend_blow()
	_t.eq("under a warning the answer gives way", _turned_down(["kill_crack"]), {"kill_crack": float(MixRows.MAKE_ROOM["threat_whistle"]["blow_db"])})
	_audio.reset_room_for_tests()
	_audio.set_voices_for_tests(null)
	player.free()


func _is_hurt(after_s := 10.0) -> void:
	if after_s > 1.0:
		_audio.reset_room_for_tests()
	_audio.clock += after_s
	_audio.clear_sound_gap()
	_audio.play("player_hit", 0.0, 1.0, "SFX", "hurt")


# By how much each of these was turned down since the last hit.
func _turned_down(sounds: Array) -> Dictionary:
	var out := {}
	for cue in _audio.cue_log:
		if cue[2] == "duck" and cue[1] in sounds:
			out[cue[1]] = cue[5]
	return out


# What starts of all that a blow brings about, in the order the game tells it.
const BROKEN := [["enemy_killed", "kill_crack"], ["ride_sheet", "timber_crack"], ["posture_changed", "shatter"], ["posture_changed", "chunk_low"],
	["enemy_struck", "armor_crack"], ["enemy_struck", "crit_ping"], ["beacon_charge_changed", "beacon_hum"]]


func _heard() -> Array:
	var out: Array = _audio.cue_log.filter(func(c): return c[2] == "now").map(func(c): return c[1])
	_audio.cue_log.clear()
	return out


func _break_all() -> Array:
	_audio.cue_log.clear()
	for row in BROKEN:
		_audio.play(row[0], 0.0, 1.0, "SFX", row[1])
	return _heard()


func _after(seconds: float) -> Array:
	_audio.clock += seconds
	_audio.tend_blow()
	return _heard()


# The kill that ends a fight is answered by the same crack as any other, although the fight is over by then.
func _last_kill() -> void:
	_audio.reset_room_for_tests()
	_hit(HARD)
	_audio.play("enemy_killed", 0.0, 1.0, "SFX", "kill_pop")
	_game.ctx.events.pressure_changed.emit(0.0)
	_t.check("the kill has ended the fight", not _audio.mix_state() in MixRows.FIGHT_STATES, _audio.mix_state())
	_heard()
	_t.eq("its answer is still the crack", _after(MixRows.HARD_BLOW["answer_s"] + 0.01), ["kill_crack"])
	_game.ctx.events.pressure_changed.emit(0.5)


func _order() -> void:
	var wait: float = MixRows.HARD_BLOW["answer_s"]
	_t.eq("no warning is among what waits or is left out", MixRows.HARD_BLOW["answers"].filter(func(id): return id in _audio.DANGER_SOUNDS), [])
	_audio.reset_room_for_tests()
	_hit(HARD)
	_t.eq("a hard blow that breaks a guard has its low hit with it, and nothing else", _break_all(), ["chunk_low"])
	_audio.play("threat_instant", 0.0, 1.0, "SFX", "threat_whistle")
	_t.eq("a warning in that moment is heard at once", _heard(), ["threat_whistle"])
	_audio.reset_room_for_tests()
	_t.eq("nothing answers too early", _after(wait * 0.8), [])
	_t.eq("then one crack answers it", _after(wait * 0.3), ["shatter"])
	_t.eq("and nothing more follows", _after(0.5), [])
	_audio.clear_sound_gap()
	_hit(HARD - 1.0)
	_t.eq("a softer hit changes nothing", _break_all().size(), BROKEN.size())
	_after(1.0)


func _hush() -> void:
	var row: Dictionary = MixRows.HARD_BLOW["hush"]
	_hit(HARD - 1.0)
	_t.eq("no hush under a softer hit", _audio.blow_hush_db(), 0.0)
	_hit(HARD)
	_t.eq("what is already sounding steps back under a hard blow", _audio.blow_hush_db(), row["db"])
	_audio.clock += float(row["hold_s"]) + float(row["back_s"]) * 0.5
	_t.near("comes forward again", _audio.blow_hush_db(), float(row["db"]) * 0.5, 0.01)
	_audio.clock += float(row["back_s"])
	_t.eq("and is back", _audio.blow_hush_db(), 0.0)


func _notes_in(cues: Array) -> int:
	return cues.filter(func(id): return String(id).begins_with("cause_note_")).size()


func _notes() -> void:
	var events = _game.ctx.events
	var open := func():
		_audio.clock += 10.0
		_audio.clear_sound_gap()
		_audio.cue_log.clear()
		events.posture_changed.emit(_enemy, 100.0, true)
	open.call()
	_t.eq("the notes of an opened guard wait", _notes_in(_heard()), 0)
	_t.eq("for the next beat", _notes_in(_after(1.0)), 4)
	events.posture_changed.emit(_enemy, 0.0, false)
	open.call()
	_audio.clear_sound_gap()
	_enemy.guard = 100.0
	events.enemy_struck.emit(_enemy, "ram", HARD)
	_enemy.chunks -= 1
	events.posture_changed.emit(_enemy, 0.0, false)
	var broke := _low_end()
	_t.eq("a hard blow that breaks it takes their place", _notes_in(_heard() + _after(1.0)), 0)
	_t.eq("a hard blow that breaks a piece of the guard is one thud and one low hit, at the same moment", broke, [["ball_blow", 0], ["chunk_low", 0]])
	_audio.clock += 10.0
	_audio.clear_sound_gap()
	_audio.cue_log.clear()
	events.enemy_struck.emit(_enemy, "ram", HARD)
	events.posture_changed.emit(_enemy, 50.0, false)
	_t.eq("one that breaks none is the thud alone", _low_end(), [["ball_blow", 0]])


# The thud of the last blow and the low hits of the guard it broke, each with its samples after the first of them.
func _low_end() -> Array:
	var low: Array = _audio.cue_log.filter(func(c): return c[2] == "now" and (c[1] == "ball_blow" or [c[0], c[1]] == ["posture_changed", "chunk_low"]))
	return low.map(func(c): return [c[1], int(c[3]) - int(low[0][3])])


# The reward of the last blow falls on the first beat of the music after its time.
func _reward_place() -> void:
	var from_s := 0.8
	var engine = _audio.engine
	var was: int = engine.step_len
	for bpm: float in [172.0, 150.0, 129.0, 100.0]:
		engine.step_len = roundi(Harmony.RATE * 60.0 / bpm / Harmony.STEPS_PER_BEAT)
		var least := INF
		var most := 0.0
		var off := 0
		for i in 24:
			engine.render(engine.bar_len() / 12 + 611)
			_hit(HARD)
			var at: int = _audio.blow_reward_at()
			var after := float(at - engine.clock) / Harmony.RATE
			least = minf(least, after)
			most = maxf(most, after)
			off += int(posmod(engine.next_beat() - at, engine.beat_len()) != 0)
		_t.check("%.0f bpm: the reward comes on the first beat after its time" % bpm, least >= from_s and most <= from_s + 60.0 / bpm + 0.01, "%.2f to %.2f s" % [least, most])
		_t.eq("%.0f bpm: and on no other place" % bpm, off, 0)
	engine.step_len = was


# The end of a Warden by the blow above has one reward sound. A class won in that moment has none.
func _reward() -> void:
	var rewards: Array = _audio.cue_log.filter(func(c): return c[1] in ["stinger_unseal", "beacon_open_chime", "class_up"] and c[2] in ["now", "beat"])
	_t.eq("a broken Warden has one reward sound, and a new weight class waits", rewards.map(func(c): return c[1]), ["stinger_unseal"])
	var after := float(rewards[0][3] - _blow_at) / Harmony.RATE if rewards.size() == 1 else -1.0
	_t.check("not before its time", after >= float(MixRows.HARD_BLOW["reward"]["from_s"]), "%.3f s after the blow" % after)
	_t.eq("the weight class is heard once the reward had its time", _classes(2.0), 1)
	_t.eq("and only once", _classes(2.0), 1)


func _classes(seconds: float) -> int:
	_audio.clock += seconds
	_audio.tend_blow()
	return _audio.cue_log.filter(func(c): return c[1] == "class_up" and c[2] in ["now", "beat"]).size()


# At any frame rate the hit is heard in its own frame and the crack in the frame that reaches its time.
func _in_time() -> void:
	var wait: float = MixRows.HARD_BLOW["answer_s"]
	for hz in [60, 90, 120]:
		_hit(HARD)
		_audio.play("posture_changed", 0.0, 1.0, "SFX", "shatter")
		_t.eq("%d Hz: the thud is heard in the hit's frame" % hz, _heard(), ["ball_blow"])
		var frame := 0
		while frame < hz:
			frame += 1
			if "shatter" in _after(1.0 / hz):
				break
		_t.eq("%d Hz: the crack comes in the frame that reaches %.0f ms" % [hz, wait * 1000.0], frame, ceili(wait * hz))


# Only what breaks cracks.
func _unbroken() -> void:
	_hit(HARD)
	_heard()
	_t.eq("a hard blow that breaks nothing has no crack", _after(1.0), [])
	_hit(HARD)
	_heard()
	_audio.play("enemy_struck", 0.0, 1.0, "SFX", "shatter")
	_t.eq("the ice of a cold hit is no crack to wait for", _heard(), ["shatter"])
	_t.eq("and none follows", _after(1.0), [])


# A second hit before the first is answered.
func _twice() -> void:
	var wait: float = MixRows.HARD_BLOW["answer_s"]
	for force: float in [HARD, HARD - 1.0]:
		var case := "a second hit of %.0f" % force
		_hit(HARD)
		_audio.play("posture_changed", 0.0, 1.0, "SFX", "shatter")
		_heard()
		_audio.clock += wait * 0.4
		_game.ctx.events.enemy_struck.emit(_enemy, "ram", force)
		_t.eq(case + " has its own thud", _heard(), ["ball_blow"])
		if force == HARD:
			_audio.play("enemy_killed", 0.0, 1.0, "SFX", "kill_crack")
		_t.eq(case + ": the first one's crack still comes in its time", _after(wait * 0.61), ["shatter"])
		_t.eq(case + ": then only its own", _after(wait * 0.4), ["kill_crack"] if force == HARD else [])
		_t.eq(case + ": and nothing more", _after(1.0), [])


# A crack that waits is not heard in the next scene.
func _gone() -> void:
	var events = _game.ctx.events
	var ends := {"a death": func(): events.player_died.emit(), "a new stage": func(): events.stage_entered.emit(1, false),
		"a restart": func(): events.stage_entered.emit(1, true), "the end of the run": func(): events.run_ended.emit(false),
		"leaving to the title": func(): events.flow_changed.emit("title")}
	for end: String in ends:
		events.flow_changed.emit("stage")
		events.pressure_changed.emit(0.5)
		_audio.engine.track = "warden"
		_hit(HARD)
		_audio.play("posture_changed", 0.0, 1.0, "SFX", "shatter")
		var waited: bool = _audio.cue_log.any(func(c): return c[1] == "shatter" and c[2] == "waits")
		ends[end].call()
		_heard()
		_t.check("no crack is heard after " + end, waited and not "shatter" in _after(MixRows.HARD_BLOW["answer_s"] * 1.1) and not "shatter" in _after(1.0))
