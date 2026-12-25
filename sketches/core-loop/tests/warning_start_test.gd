# PLANT --plant=dull -> [starts where the band leaves room]
extends SceneTree

# Rule: a warning is heard over a band by the part of it that lies at 1 to 6 kHz, so each of these begins with one. In its
# first half second its strongest 50 ms there are at most ROOM_DB under its loudest 0.1 s, ear-weighted: all it may have
# under the ball's hard blow (warning_under_blow_test) is then spent where it is heard.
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
	quit(_t.verdict())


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
