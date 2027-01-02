# guards: assets/audio/metal
# guards: src/presentation/audio.gd _voice_of
# guards: src/presentation/mix_rows.gd blow_pitch
# PLANT --plant=driven -> [no ram is pressed flat], [no throw is pressed flat], [no smash is pressed flat], [no hook is pressed flat]
# PLANT --plant=one_take -> [no ball_blow sounds like the one before it], [ball_blow uses all its takes], [no ball_blow_hard sounds like the one before it], [ball_blow_hard uses all its takes], [no line_bite sounds like the one before it], [line_bite uses all its takes], [no throw_plain sounds like the one before it], [throw_plain uses all its takes], [no pin_double_thwack sounds like the one before it], [pin_double_thwack uses all its takes], [every ball_blow_hard is told as one], [every pin_double_thwack is told as one]
# PLANT --plant=boom -> [what lies under a heavy hit is recorded metal too]
# PLANT --plant=rings -> [a near warning is heard 0.1 s into every ball_blow_hard]
# PLANT --plant=light_ram -> [a hard ram is heavier than a soft one]
extends SceneTree

# Rule: what the player's hits do is heard without the picture. A ram, a hook that catches, a machine that leaves and a
# machine that lands differ more from each other than the takes of any one of them do. A hard ram is heavier than a soft
# one. No blow sounds twice in a row. None is overdriven: a struck sheet of steel peaks far above its own mean, and one that
# was driven to sound dense was heard as distorted.
# It compares spectra. Whether it sounds like steel is for an ear to say.
const Ctx := preload("res://src/core/context.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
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
# How far the peak of a blow stands above the mean of its first moments. The overdriven ram had 5 dB, a kicked steel bin has 12.
const SHARP_DB := 8.0
const SHARP_S := 0.06
# A length twice as long counts as much as this many dB in one band.
const LENGTH_DB := 12.0
# The low end of a blow, and how much more of it a hard ram has.
const LOW_HZ := 90.0
const LOW_S := 0.15
const HEAVY_DB := 4.0
# The middle of the band of near warnings. From `ROOM_S` on a blow is this far down there.
const WARNED_HZ := 2740.0
const WARNED_Q := 0.78
const ROOM_S := 0.1
const ROOM_DB := 12.0
const LATE_S := 0.1
# A machine that lands bounces about here.
const AGAIN_S := 0.22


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
	_heavier()
	_leaves_room()
	_sharp()
	_weights()
	_grows()
	_takes()
	quit(_t.verdict())


# The low end of a hit used to be a computed tone, driven hard, louder than the blow above it.
func _weights() -> void:
	for size: String in EventKinds.WEIGHT:
		var body := String(EventKinds.WEIGHT[size]["body"])
		if body == "":
			continue
		if _plant == "boom" and size == "heavy":
			body = "womp"
		_t.check("what lies under a %s hit is recorded metal too" % size, String(SfxBank.FILE_SOUNDS.get(body, "")).begins_with("metal/"), body)


func _sound(kind: String, id: String) -> PackedFloat32Array:
	if _plant == "light_ram" and kind == "ram":
		return SfxBank.from_source("hit_tick")
	return SfxBank.from_source(id)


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
			_t.check("a %s is no %s" % [kinds[i], kinds[j]], between > within, "%.1f dB apart, its own takes %.1f" % [between, within])


# A hard ram as the game tells it: the blow and the low end under it, at their levels.
func _heavier() -> void:
	for i in SfxBank.TAKES["ball_blow"].size():
		var soft := _low_db("ball_blow", i)
		var hard := _low_db("hit_tick" if _plant == "light_ram" else "ball_blow_hard", i)
		if _plant != "light_ram":
			hard = linear_to_db(db_to_linear(hard) + db_to_linear(_low_db("blow_weight", i)))
		_t.check("a hard ram is heavier than a soft one", hard >= soft + HEAVY_DB, "%.1f dB more below %.0f Hz" % [hard - soft, LOW_HZ])


func _low_db(blow: String, take: int) -> float:
	var id: String = SfxBank.TAKES[blow][take] if SfxBank.TAKES.has(blow) else blow
	var low := _passed(SfxBank.from_source(id), LOW_HZ, 0.7, false)
	return linear_to_db(Synth.rms(low.slice(0, Synth.seconds(LOW_S)))) + SfxBank.trim_db(id)


# Near warnings speak between 1.5 and 5 kHz. Metal is loud there as it is struck and has to leave at once.
func _leaves_room() -> void:
	for blow: String in SfxBank.TAKES:
		for id: String in SfxBank.TAKES[blow]:
			var whole := SfxBank.from_source(id)
			var first := Synth.rms(whole.slice(0, Synth.seconds(0.05)))
			if _plant == "rings" and id == "ball_blow_hard":
				for i in whole.size():
					whole[i] += 0.3 * sin(TAU * 2700.0 * i / SfxBank.RATE)
			var there := _passed(whole, WARNED_HZ, WARNED_Q, true)
			var worst := -INF
			for at in range(Synth.seconds(ROOM_S), there.size() - Synth.seconds(0.05), Synth.seconds(0.05)):
				worst = maxf(worst, linear_to_db(Synth.rms(there.slice(at, at + Synth.seconds(0.05))) / first))
			_t.check("a near warning is heard %.1f s into every %s" % [ROOM_S, blow], worst <= -ROOM_DB, "%s: %.1f dB" % [id, worst])


# A filter of the second order: what lies round `hz` (`near`), or below it.
func _passed(wave: PackedFloat32Array, hz: float, q: float, near: bool) -> PackedFloat32Array:
	var w := TAU * hz / SfxBank.RATE
	var alpha := sin(w) / (2.0 * q)
	var b0 := alpha if near else (1.0 - cos(w)) / 2.0
	var b1 := 0.0 if near else 1.0 - cos(w)
	var b2 := -alpha if near else b0
	var out := PackedFloat32Array()
	out.resize(wave.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in wave.size():
		var y := (b0 * wave[i] + b1 * x1 + b2 * x2 + 2.0 * cos(w) * y1 - (1.0 - alpha) * y2) / (1.0 + alpha)
		x2 = x1
		x1 = wave[i]
		y2 = y1
		y1 = y
		out[i] = y
	return out


func _sharp() -> void:
	for kind: String in KINDS:
		for blow: String in [KINDS[kind], "ball_blow"] if kind == "ram" else [KINDS[kind]]:
			for id: String in SfxBank.TAKES[blow]:
				var whole := SfxBank.from_source(id)
				if _plant == "driven":
					for i in whole.size():
						whole[i] = tanh(whole[i] * 6.0)
				var peak := Synth.peak(whole)
				var over := linear_to_db(peak / Synth.rms(whole.slice(0, Synth.seconds(SHARP_S))))
				_t.check("no %s is pressed flat" % kind, over >= SHARP_DB and peak < 0.95, "%s: peak %.2f, %.1f dB over the mean" % [id, peak, over])


# Each of these is a clearly harder ram than the last.
func _grows() -> void:
	var pitches: Array = [5.0, 30.0, MixRows.HARD_BLOW_FORCE, 90.0, 160.0].map(MixRows.blow_pitch)
	for i in range(1, pitches.size()):
		_t.check("a harder ram rings lower", pitches[i] < pitches[i - 1], "%.3f after %.3f" % [pitches[i], pitches[i - 1]])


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


# How much of a sound lies in each band and how much comes after LATE_S, in dB of the whole, how strong its second blow is
# beside its first, and how long it lasts.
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
	out.append(maxf(-30.0, _loudest_db(samples.slice(Synth.seconds(AGAIN_S))) - _loudest_db(samples)))
	for i in samples.size():
		left -= samples[i] * samples[i]
		if left < whole * 0.01:
			last = i
			break
	out.append(LENGTH_DB * log(last / float(Synth.RATE) / 0.05) / log(2.0))
	return out


func _loudest_db(samples: PackedFloat32Array) -> float:
	var most := 0.0001
	var step := Synth.seconds(0.02)
	for at in range(0, samples.size(), step):
		most = maxf(most, Synth.rms(samples.slice(at, at + step)))
	return linear_to_db(most)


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
