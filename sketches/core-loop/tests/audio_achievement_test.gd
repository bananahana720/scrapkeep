extends SceneTree

const Audio := preload("res://src/presentation/audio.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const BrindleWorks := preload("res://src/boss/brindle_works.gd")
const Ctx := preload("res://src/core/context.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Palette := preload("res://src/core/palette.gd")
const RunState := preload("res://src/core/run_state.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# An earned pilot unlock is heard: achievement_earned plays achievement_chime once, and
# several unlocks in one frame play it once. The row is no longer a quiet grammar signal.
# An active fired with saved-up pieces is heard too: one rung for each piece, four at most.
# A thrown machine is heard, and a throw on the beat sounds bigger than one off it.
# Two horns can be counted, and "you can hit this now" never sounds like danger or a broken line.

# Counts the cues the director starts.
class CountingAudio extends "res://src/presentation/audio.gd":
	var started: Array = []

	func _start(_kind: String, sound: String, _stream: AudioStream, _volume: float, _pitch: float, _bus: String) -> void:
		started.append(sound)

var _t := T.new("audio_achievement_test")


func _initialize() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	var ctx := Ctx.new()
	ctx.events = events
	ctx.run = RunState.new(events)
	ctx.tuning = Tuning.new()
	ctx.stages = StageDefs
	ctx.flow = Flow.new()
	var audio := CountingAudio.new()
	root.add_child(audio)
	audio.setup(ctx)
	audio.sound_ready = true
	_t.check("row is not a quiet grammar signal", not EventKinds.GRAMMAR_SIGNALS.has("achievement_earned"), str(EventKinds.GRAMMAR_SIGNALS))
	_t.eq("row names the chime", EventKinds.ROWS["achievement_earned"]["sound"], "achievement_chime")
	_t.check("row priority is at least 1", int(EventKinds.ROWS["achievement_earned"]["priority"]) >= 1, "")
	events.achievement_earned.emit("first_win")
	_t.eq("one emit plays the chime once", audio.started.count("achievement_chime"), 1)
	audio.started.clear()
	audio._last_start.clear()
	events.achievement_earned.emit("first_win")
	events.achievement_earned.emit("first_event")
	events.achievement_earned.emit("full_rack")
	_t.eq("three emits in one frame play it once", audio.started.count("achievement_chime"), 1)
	_check_overflow(audio, events)
	_check_throw(audio, events)
	_check_boss_calls()
	audio.free()
	events.free()
	ctx.flow.free()
	quit(_t.verdict())


func _check_overflow(audio: CountingAudio, events: GameEvents) -> void:
	var heard: Array = []
	for pieces: int in [1, 2, 3, 4, 9]:
		audio.started.clear()
		audio.clear_sound_gap()
		events.overflow_cashed.emit("scrap_rockets", pieces)
		heard.append(audio.started.duplicate())
	var _same := _t.eq("1, 2, 3, 4 and 9 saved-up pieces each play their own cue", heard,
		[["overflow_cash_1"], ["overflow_cash_2"], ["overflow_cash_3"], ["overflow_cash_4"], ["overflow_cash_4"]])
	var lengths: Array[float] = []
	for pieces: int in [1, 2, 3, 4]:
		lengths.append(SfxBank.stream("overflow_cash_%d" % pieces).get_length())
	var _longer := _t.check("each saved-up piece makes the cue longer",
		lengths[0] > 0.0 and lengths[0] < lengths[1] and lengths[1] < lengths[2] and lengths[2] < lengths[3], str(lengths))


func _check_throw(audio: CountingAudio, events: GameEvents) -> void:
	var heard: Array = []
	for on_beat: bool in [false, true]:
		audio.started.clear()
		audio.clear_sound_gap()
		events.machine_thrown.emit(null, Vector3.ZERO, Vector3.FORWARD, on_beat)
		heard.append(audio.started.duplicate())
	var _own := _t.eq("a throw off the beat and one on it each play only their own cue", heard,
		[["throw_plain"], ["throw_beat"]])
	var plain := SfxBank.samples("throw_plain")
	var beat := SfxBank.samples("throw_beat")
	var _longer := _t.check("a throw on the beat sounds at least twice as long",
		plain.size() > 0 and beat.size() >= plain.size() * 2, "%d and %d samples" % [plain.size(), beat.size()])
	var plain_db := _loudest_db(plain) + SfxBank.trim_db("throw_plain")
	var beat_db := _loudest_db(beat) + SfxBank.trim_db("throw_beat")
	var _louder := _t.check("a throw on the beat is at least 3 dB stronger",
		beat_db >= plain_db + 3.0, "%.1f dB and %.1f dB" % [plain_db, beat_db])


# The level of the loudest 0.1 s, before the trim. A shorter sound counts as padded with silence.
func _loudest_db(samples: PackedFloat32Array) -> float:
	var window := int(SfxBank.RATE * 0.1)
	var power := 0.0
	var most := 0.0
	for i: int in samples.size():
		power += samples[i] * samples[i]
		if i >= window:
			power -= samples[i - window] * samples[i - window]
		most = maxf(most, power)
	return 10.0 * log(maxf(most / window, 1e-12)) / log(10.0)


func _check_boss_calls() -> void:
	var horn_s := SfxBank.stream(BrindleWorks.HORN).get_length()
	var _apart := _t.check("one horn is over 0.08 s before the second starts",
		horn_s > 0.0 and horn_s + 0.08 <= BossRules.SECOND_HORN, "%s lasts %.2f s, the second starts at %.2f s" % [BrindleWorks.HORN, horn_s, BossRules.SECOND_HORN])
	var bad := {}
	for sound: String in SfxBank.DANGER_SOUNDS + Audio.BRINDLE_TELEGRAPHS.values():
		bad[sound] = "a warning"
	for id: String in EventKinds.ATTACK_ROWS:
		bad[EventKinds.attack_warn_cue(id)] = id
	for rows: Dictionary in [EventKinds.ROWS, EventKinds.THREAT_ROWS, EventKinds.WORLD_ROWS]:
		for kind: String in rows:
			var row: Dictionary = rows[kind]
			if row.get("color") == Palette.HAZARD:
				bad[row.get("sound", "")] = kind
				bad[row.get("sound_next", "")] = kind
	bad[EventKinds.line_sound("broke")] = "a broken line"
	for kind: String in ["hoist_ore_hung", "hand_calls_jar", "relief_valve"]:
		var sound: String = EventKinds.WORLD_ROWS[kind]["sound"]
		var _safe := _t.check("%s has a sound that never means danger or a broken line" % kind,
			SfxBank.has_recipe(sound) and not bad.has(sound), "%s is also %s" % [sound, bad.get(sound, "nothing bad")])
