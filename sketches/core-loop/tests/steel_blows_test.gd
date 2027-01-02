# guards: src/presentation/steel.gd ram hook throw_off smash
# guards: src/presentation/audio.gd _voice_of
# guards: src/presentation/mix_rows.gd blow_pitch
# PLANT --plant=old_ram -> [a hard ram has its weight below 90 Hz]
# PLANT --plant=one_take -> [no blow sounds like the one before it], [ball_blow uses all its takes], [line_bite uses all its takes], [grapple_clink uses all its takes], [throw_plain uses all its takes], [pin_double_thwack uses all its takes]
# PLANT --plant=bright_hook -> [the hook leaves 1.5 to 5 kHz to the warnings]
extends SceneTree

# Rule: what the player's hits do is heard without the picture. A ram, a hook that catches, a machine that leaves and a
# machine that lands differ more from each other than the takes of any one of them do. A hard ram is heavier than a soft
# one. No blow sounds twice in a row, and every one of them leaves the height of the warnings free.
# It compares spectra. Whether it sounds like steel is for an ear to say.
const Audio := preload("res://src/presentation/audio.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")
const T := preload("res://tests/support/t.gd")

const KINDS := {"ram": "ball_blow_hard", "hook": "line_bite", "throw": "throw_plain", "smash": "pin_double_thwack"}
# The edges of the bands, in Hz.
const BANDS: Array[float] = [25.0, 65.0, 90.0, 130.0, 300.0, 700.0, 1500.0, 5000.0, 12000.0]
const WARNINGS_BAND := 6
# Of its whole energy, in dB.
const WARNINGS_MOST := {"ram": -12.0, "hook": -12.0, "throw": -6.0, "smash": -12.0}
const WEIGHT_LEAST := -5.0
# A length twice as long counts as much as this many dB in one band.
const LENGTH_DB := 12.0
const LATE_S := 0.1

var _t := T.new("steel_blows_test")
var _plant := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plant="):
			_plant = arg.trim_prefix("--plant=")
	var heard := {}
	for kind: String in KINDS:
		heard[kind] = []
		for id: String in SfxBank.TAKES[KINDS[kind]]:
			heard[kind].append(_ear(_sound(kind, id)))
	_apart(heard)
	for kind: String in KINDS:
		for take: Array in heard[kind]:
			_t.check("the %s leaves 1.5 to 5 kHz to the warnings" % kind, take[WARNINGS_BAND] <= WARNINGS_MOST[kind], "%.1f dB of it" % take[WARNINGS_BAND])
	_heavier(heard["ram"])
	_grows()
	_takes()
	quit(_t.verdict())


func _sound(kind: String, id: String) -> PackedFloat32Array:
	if _plant == "old_ram" and kind == "ram":
		return SfxBank._tone(0.08, 215.0, 150.0, "sine", 32.0)
	if _plant == "bright_hook" and kind == "hook":
		return SfxBank._fm(0.24, 880.0, 3.5, 5.0, 16.0)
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
			_t.check("a %s is no %s" % [kinds[i], kinds[j]], between > within * 1.5, "%.1f dB apart, its own takes %.1f" % [between, within])


func _heavier(hard: Array) -> void:
	for i in hard.size():
		var soft := _ear(SfxBank.from_source(SfxBank.TAKES["ball_blow"][i]))
		_t.check("a hard ram has its weight below 90 Hz", _low(hard[i]) >= WEIGHT_LEAST and _low(hard[i]) > _low(soft), "%.1f dB of it, a soft one %.1f" % [_low(hard[i]), _low(soft)])


# Each of these is a clearly harder ram than the last.
func _grows() -> void:
	var pitches: Array = [5.0, 30.0, MixRows.HARD_BLOW_FORCE, 90.0, 160.0].map(MixRows.blow_pitch)
	for i in range(1, pitches.size()):
		_t.check("a harder ram rings lower", pitches[i] < pitches[i - 1], "%.3f after %.3f" % [pitches[i], pitches[i - 1]])


func _low(ear: Array) -> float:
	return linear_to_db(sqrt(pow(10.0, ear[0] / 10.0) + pow(10.0, ear[1] / 10.0)))


func _takes() -> void:
	var audio := Audio.new()
	for sound: String in SfxBank.TAKES:
		if sound == "ball_blow_hard":
			continue
		var was := ""
		var used := {}
		var again := 0
		for i in 60:
			var id: String = audio._voice_of(sound, 1.0)["id"] if _plant != "one_take" else sound
			again += int(id == was)
			was = id
			used[id] = true
		_t.check("no blow sounds like the one before it", again == 0, "%s: %d of 60" % [sound, again])
		_t.eq("%s uses all its takes" % sound, used.size(), SfxBank.TAKES[sound].size())
	audio._hard_blow_at = audio.clock
	_t.check("a hard ram is the heavy one", audio._voice_of("ball_blow", 1.0)["id"] in SfxBank.TAKES["ball_blow_hard"])
	audio._thrown_lands = true
	_t.check("a thrown machine that lands hard is no ram", audio._voice_of("ball_blow", 1.0)["id"] in SfxBank.TAKES["pin_double_thwack"])
	audio._hard_blow_at = -100.0
	_t.check("the next soft ram is a ram again", audio._voice_of("ball_blow", 1.0)["id"] in SfxBank.TAKES["ball_blow"])
	audio.free()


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
