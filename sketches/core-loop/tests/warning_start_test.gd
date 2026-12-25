# PLANT --plant=dull -> [starts where the band leaves room]
# PLANT --plant=alike -> [is told from]
extends SceneTree

# Rule: a warning is heard over a band by the part of it that lies at 1 to 6 kHz, so each of these begins with one. In its
# first half second its strongest 50 ms there are at most ROOM_DB under its loudest 0.1 s, ear-weighted: all it may have
# under the ball's hard blow (warning_under_blow_test) is then spent where it is heard.
# In its first tenth of a second each differs from every other there, in register, grain or rhythm: a second danger right
# after a first is only noticed as another one when it does not begin like it.
# This measures the recordings alone, not a fight.
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")
const T := preload("res://tests/support/t.gd")

const SOUNDS := ["threat_tick", "threat_hum", "stop_rev", "warn_winch", "warn_tether", "warn_flap", "warn_reel", "lob_draw", "sluice_valve_warning", "rock_grind_dust_hiss"]
const ROOM_DB := 9.0
const START_S := 0.5
const FROM_HZ := 1000.0
const TO_HZ := 6000.0
# With --plant=dull a warning has lost what lies above this.
const DULL_HZ := 700.0
# How far apart two first strokes are: the difference of their levels in these many thirds of an octave from FROM_HZ up,
# every STROKE_STEP_S, each against the whole of its stroke, as a root mean square.
const STROKE_S := 0.1
const STROKE_STEP_S := 0.01
const STROKE_THIRDS := 8
const TONES_PER_THIRD := 3
const STROKE_FLOOR := 0.0001
const APART_DB := 7.0
const TYPICAL_DB := 10.0

var _t := T.new("warning_start_test")


func _initialize() -> void:
	SfxBank.load_events()
	var dull := "--plant=dull" in OS.get_cmdline_user_args()
	for sound: String in SOUNDS:
		var buf := SfxBank.samples(sound)
		if dull:
			for i in 4:
				buf = _pass(buf, DULL_HZ, false)
		var heard := _pass(_pass(_pass(_pass(buf, FROM_HZ, true), FROM_HZ, true), TO_HZ, false), TO_HZ, false)
		var start := _best_db(heard.slice(0, Synth.seconds(START_S)), 0.05)
		var loud := _best_db(_weighted(buf), 0.1)
		print("%s: %.1f dB under its loudest" % [sound, loud - start])
		_t.check("%s starts where the band leaves room" % sound, start >= loud - ROOM_DB, "%.1f dB under its loudest 0.1 s" % (loud - start))
	_first_strokes("--plant=alike" in OS.get_cmdline_user_args())
	quit(_t.verdict())


func _first_strokes(alike: bool) -> void:
	var strokes := {}
	for sound: String in SOUNDS:
		strokes[sound] = _stroke(SfxBank.samples(SOUNDS[0] if alike else sound))
	var all: Array[float] = []
	for i in SOUNDS.size():
		for j in range(i + 1, SOUNDS.size()):
			var sum := 0.0
			for k in strokes[SOUNDS[i]].size():
				sum += pow(strokes[SOUNDS[i]][k] - strokes[SOUNDS[j]][k], 2.0)
			var apart := sqrt(sum / strokes[SOUNDS[i]].size())
			all.append(apart)
			_t.check("%s is told from %s by its first stroke" % [SOUNDS[i], SOUNDS[j]], apart >= APART_DB, "%.1f dB" % apart)
	all.sort()
	print("first strokes: closest %.1f dB, typical %.1f dB" % [all[0], all[all.size() / 2]])
	_t.check("a typical first stroke is told from the others", all[all.size() / 2] >= TYPICAL_DB, "%.1f dB" % all[all.size() / 2])


# The level of the first tenth of a second in every third of an octave and step, in dB against all of it.
func _stroke(buf: PackedFloat32Array) -> Array[float]:
	var step := Synth.seconds(STROKE_STEP_S)
	var start := buf.slice(0, Synth.seconds(STROKE_S))
	start.resize(Synth.seconds(STROKE_S) + step)
	var energy: Array[float] = []
	var whole := 0.0
	for at in range(0, Synth.seconds(STROKE_S), step):
		for third in STROKE_THIRDS:
			var sum := 0.0
			for tone in TONES_PER_THIRD:
				sum += _power(start.slice(at, at + 2 * step), FROM_HZ * pow(2.0, (third + (tone + 0.5) / TONES_PER_THIRD) / 3.0))
			energy.append(sum)
			whole += sum
	var out: Array[float] = []
	for one in energy:
		out.append(10.0 * log(one / maxf(whole, 1e-12) + STROKE_FLOOR) / log(10.0))
	return out


# The power of a short piece at one frequency, faded in and out.
func _power(piece: PackedFloat32Array, hz: float) -> float:
	var sum := Vector2.ZERO
	for i in piece.size():
		sum += Vector2.from_angle(TAU * hz * i * Synth.INV_RATE) * piece[i] * (0.5 - 0.5 * cos(TAU * i / piece.size()))
	return sum.length_squared()


# The loudest `seconds`, in steps of a millisecond.
func _best_db(buf: PackedFloat32Array, seconds: float) -> float:
	var length := Synth.seconds(seconds)
	var sum := 0.0
	var best := 0.0
	for i in buf.size():
		sum += buf[i] * buf[i]
		if i >= length:
			sum -= buf[i - length] * buf[i - length]
		best = maxf(best, sum)
	return 10.0 * log(best / length + 1e-13) / log(10.0)


# One pole of a high pass or a low pass.
func _pass(buf: PackedFloat32Array, hz: float, high: bool) -> PackedFloat32Array:
	var follow := 1.0 - exp(-TAU * hz * Synth.INV_RATE)
	var out := buf.duplicate()
	var low := 0.0
	for i in buf.size():
		low += (buf[i] - low) * follow
		out[i] = buf[i] - low if high else low
	return out


# About as the ear weighs it: little of what is low, and 4 dB more above 1.7 kHz.
func _weighted(buf: PackedFloat32Array) -> PackedFloat32Array:
	var out := _pass(buf, 60.0, true)
	var air := _pass(out, 1700.0, true)
	for i in out.size():
		out[i] += 0.58 * air[i]
	return out
