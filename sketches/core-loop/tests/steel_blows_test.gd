# guards: src/presentation/steel.gd ram hook throw_off smash
# guards: src/presentation/audio.gd _voice_of
# guards: src/presentation/mix_rows.gd blow_pitch
# PLANT --plant=old_ram -> [a hard ram has its weight below 90 Hz]
# PLANT --plant=one_take -> [no ball_blow sounds like the one before it], [ball_blow uses all its takes], [no ball_blow_hard sounds like the one before it], [ball_blow_hard uses all its takes], [no line_bite sounds like the one before it], [line_bite uses all its takes], [no throw_plain sounds like the one before it], [throw_plain uses all its takes], [no pin_double_thwack sounds like the one before it], [pin_double_thwack uses all its takes], [every ball_blow_hard is told as one], [every pin_double_thwack is told as one]
# PLANT --plant=long_tear -> [the tear of a ram is over in 0.08 s]
# PLANT --plant=bright_hook -> [the hook leaves 1.5 to 5 kHz to the warnings]
extends SceneTree

# Rule: what the player's hits do is heard without the picture. A ram, a hook that catches, a machine that leaves and a
# machine that lands differ more from each other than the takes of any one of them do. A hard ram is heavier than a soft
# one. No blow sounds twice in a row. The height of the warnings stays mostly free: only a hard ram reaches
# into it, and only for a moment.
# It compares spectra. Whether it sounds like steel is for an ear to say.
const Ctx := preload("res://src/core/context.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const RunState := preload("res://src/core/run_state.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const Synth := preload("res://src/presentation/synth.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const KINDS := {"ram": "ball_blow_hard", "hook": "line_bite", "throw": "throw_plain", "smash": "pin_double_thwack"}
# The edges of the bands, in Hz.
const BANDS: Array[float] = [25.0, 65.0, 90.0, 130.0, 300.0, 700.0, 1500.0, 5000.0, 12000.0]
const WARNINGS_BAND := 6
# Of its whole energy, in dB.
const WARNINGS_MOST := {"ram": -6.0, "hook": -12.0, "throw": -10.0, "smash": -12.0}
const BRIEF_S := 0.08
const BRIEF_LEFT_DB := -30.0
const WEIGHT_LEAST := -7.0
# A length twice as long counts as much as this many dB in one band.
const LENGTH_DB := 12.0
const LATE_S := 0.1


# Keeps what it would play. It is always in a fight.
class FightAudio extends "res://src/presentation/audio.gd":
	var heard: Array[AudioStream] = []
	var stuck := false

	func mix_state() -> String:
		return "combat"

	func _start(_kind: String, sound: String, stream: AudioStream, _volume: float, _pitch: float, _bus: String) -> void:
		heard.append(SfxBank.stream(sound) if stuck else stream)


var _t := T.new("steel_blows_test")
var _plant := ""


@warning_ignore_start("return_value_discarded", "integer_division")
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plant="):
			_plant = arg.trim_prefix("--plant=")
	var heard := {}
	for kind: String in KINDS:
		var ears: Array = []
		heard[kind] = ears
		for id: String in SfxBank.TAKES[KINDS[kind]]:
			ears.append(_ear(_sound(kind, id)))
	_apart(heard)
	for kind: String in KINDS:
		for take: Array in heard[kind]:
			_t.check("the %s leaves 1.5 to 5 kHz to the warnings" % kind, take[WARNINGS_BAND] <= WARNINGS_MOST[kind], "%.1f dB of it" % take[WARNINGS_BAND])
	_heavier(heard["ram"])
	_brief()
	_grows()
	_takes()
	quit(_t.verdict())


func _sound(kind: String, id: String) -> PackedFloat32Array:
	if _plant == "old_ram" and kind == "ram":
		return _tone(180.0)
	if _plant == "bright_hook" and kind == "hook":
		return _tone(2200.0)
	return SfxBank.from_source(id)


func _tone(hz: float) -> PackedFloat32Array:
	var out := Synth.buffer(Synth.seconds(0.1))
	for i in out.size():
		out[i] = sin(TAU * hz * i * Synth.INV_RATE) * exp(-i * Synth.INV_RATE * 30.0)
	return out


func _apart(heard: Dictionary) -> void:
	var kinds := heard.keys()
	for i in kinds.size():
		var within := 0.0
		for a: Array in heard[kinds[i]]:
			for b: Array in heard[kinds[i]]:
				within = maxf(within, _far(a, b))
		for j in kinds.size():
			if i == j:
				continue
			var between := INF
			for a: Array in heard[kinds[i]]:
				for b: Array in heard[kinds[j]]:
					between = minf(between, _far(a, b))
			_t.check("a %s is no %s" % [kinds[i], kinds[j]], between > within * 1.5, "%.1f dB apart, its own takes %.1f" % [between, within])


func _heavier(hard: Array) -> void:
	for i in hard.size():
		var soft := _ear(SfxBank.from_source(SfxBank.TAKES["ball_blow"][i]))
		_t.check("a hard ram has its weight below 90 Hz", _low(hard[i]) >= WEIGHT_LEAST and _low(hard[i]) > _low(soft), "%.1f dB of it, a soft one %.1f" % [_low(hard[i]), _low(soft)])


# The tear of a ram lies where the warnings are, so it must be over at once.
func _brief() -> void:
	for blow: String in ["ball_blow", "ball_blow_hard"]:
		for id: String in SfxBank.TAKES[blow]:
			var whole := SfxBank.from_source(id) if _plant != "long_tear" else _tone(2200.0)
			var rest := whole.slice(Synth.seconds(BRIEF_S))
			var left: float = _ear(rest)[WARNINGS_BAND] + linear_to_db(Synth.rms(rest) / Synth.peak(whole))
			_t.check("the tear of a ram is over in 0.08 s", left <= BRIEF_LEFT_DB, "%s: %.1f dB under its peak after it" % [id, left])


# Each of these is a clearly harder ram than the last.
func _grows() -> void:
	var pitches: Array = [5.0, 30.0, MixRows.HARD_BLOW_FORCE, 90.0, 160.0].map(MixRows.blow_pitch)
	for i in range(1, pitches.size()):
		_t.check("a harder ram rings lower", pitches[i] < pitches[i - 1], "%.3f after %.3f" % [pitches[i], pitches[i - 1]])


func _low(ear: Array) -> float:
	return linear_to_db(sqrt(pow(10.0, ear[0] / 10.0) + pow(10.0, ear[1] / 10.0)))


# The blows as the game tells them, in a fight.
func _takes() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	var ctx := Ctx.new()
	ctx.events = events
	ctx.run = RunState.new(events)
	ctx.tuning = Tuning.new()
	ctx.stages = StageDefs
	ctx.flow = Flow.new()
	var audio := FightAudio.new()
	audio.stuck = _plant == "one_take"
	root.add_child(audio)
	audio.setup(ctx)
	audio.sound_ready = true
	var foe := Node3D.new()
	root.add_child(foe)
	var tells := {
		"ball_blow": func() -> void: events.enemy_struck.emit(foe, "ram", 20.0),
		"ball_blow_hard": func() -> void: events.enemy_struck.emit(foe, "ram", 90.0),
		"line_bite": func() -> void: events.line_state_changed.emit("latched_body", null, Vector3.ZERO, ""),
		"throw_plain": func() -> void: events.machine_thrown.emit(foe, Vector3.ZERO, Vector3.FORWARD, false),
		"pin_double_thwack": func() -> void: events.enemy_struck.emit(foe, "pin", 90.0),
	}
	for blow: String in tells:
		var tell: Callable = tells[blow]
		var takes: Array = SfxBank.TAKES[blow]
		var was := ""
		var used := {}
		var again := 0
		var other := 0
		for i in 40:
			audio.clock += 1.0
			audio.clear_sound_gap()
			audio.heard.clear()
			tell.call()
			var ids: Array = takes.filter(func(one: String) -> bool: return SfxBank.stream(one) in audio.heard)
			other += int(ids.size() != 1)
			var id: String = ids[0] if ids.size() > 0 else ""
			again += int(id == was)
			was = id
			used[id] = true
		_t.check("every %s is told as one" % blow, other == 0, "%d of 40 are not" % other)
		_t.check("no %s sounds like the one before it" % blow, again == 0, "%d of 40" % again)
		_t.eq("%s uses all its takes" % blow, used.size(), takes.size())
	audio.free()
	foe.free()
	events.free()
	ctx.flow.free()


# How much of a sound lies in each band and how much comes after LATE_S, in dB of the whole, and how long it lasts.
func _ear(samples: PackedFloat32Array) -> Array:
	var n := 16384
	var re := PackedFloat64Array()
	var im := PackedFloat64Array()
	var _a := re.resize(n)
	var _b := im.resize(n)
	var whole := 0.0
	for i in mini(n, samples.size()):
		re[i] = samples[i]
		whole += samples[i] * samples[i]
	_fft(re, im)
	var share := PackedFloat64Array()
	var _c := share.resize(BANDS.size() - 1)
	var all := 0.0
	for k in range(1, n / 2):
		var hz := k * float(Synth.RATE) / n
		var power := re[k] * re[k] + im[k] * im[k]
		all += power
		for band in BANDS.size() - 1:
			if hz >= BANDS[band] and hz < BANDS[band + 1]:
				share[band] += power
	var out: Array = []
	for power in share:
		out.append(maxf(-30.0, linear_to_db(sqrt(power / all))))
	var left := whole
	var last := 0
	var late := 0.0
	for i in range(Synth.seconds(LATE_S), samples.size()):
		late += samples[i] * samples[i]
	out.append(maxf(-30.0, linear_to_db(sqrt(late / whole))))
	for i in samples.size():
		left -= samples[i] * samples[i]
		if left < whole * 0.01:
			last = i
			break
	out.append(LENGTH_DB * log(last / float(Synth.RATE) / 0.05) / log(2.0))
	return out


func _far(a: Array, b: Array) -> float:
	var sum := 0.0
	for i in a.size():
		sum += pow(float(a[i]) - float(b[i]), 2.0)
	return sqrt(sum)


func _fft(re: PackedFloat64Array, im: PackedFloat64Array) -> void:
	var n := re.size()
	var j := 0
	for i in range(1, n):
		var bit := n >> 1
		while j & bit:
			j ^= bit
			bit >>= 1
		j ^= bit
		if i < j:
			var x := re[i]
			re[i] = re[j]
			re[j] = x
	var size := 2
	while size <= n:
		var turn := -TAU / size
		for at in range(0, n, size):
			for k in size / 2:
				var c := cos(turn * k)
				var s := sin(turn * k)
				var p := at + k
				var q := p + size / 2
				var x := re[q] * c - im[q] * s
				var y := re[q] * s + im[q] * c
				re[q] = re[p] - x
				im[q] = im[p] - y
				re[p] += x
				im[p] += y
		size *= 2
