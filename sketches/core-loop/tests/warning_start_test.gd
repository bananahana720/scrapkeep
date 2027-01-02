# PLANT --plant=dull -> [warn_cut starts where the band leaves room], [warn_winch starts where the band leaves room]
# PLANT --plant=short -> [warn_cut lasts], [warn_winch lasts]
extends SceneTree

# Rule: a warning is heard over a band by the part of it that lies at 1 to 6 kHz, so each of these begins with one. In its
# first half second its strongest 50 ms there are at most ROOM_DB under its loudest 0.1 s, ear-weighted: all it may have
# under the ball's hard blow (warning_under_blow_test) is then spent where it is heard.
# And it lasts: in the first 0.6 s it is there for at least THERE_MS in all, at most THERE_DB under its loudest. A single
# click falls behind one hit and is gone.
# This measures the recordings alone, not a fight.
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")
const T := preload("res://tests/support/t.gd")

const SOUNDS := ["threat_tick", "threat_hum", "stop_rev", "warn_winch", "warn_tether", "warn_flap", "warn_reel", "warn_leaf", "warn_lunge", "lob_draw", "sluice_valve_warning", "rock_grind_dust_hiss",
	"warn_burrow", "warn_bore", "warn_lure", "warn_cut", "warn_dive", "boil_rumble",
	"warn_jaw", "warn_disc", "warn_tube", "warn_net", "warn_slab", "warn_ballast", "warn_hook", "warn_lens", "warn_vent", "warn_hammer", "warn_rack"]
# These hold a low tone or an engine until the blow, so only their start has to be up there.
const HELD := ["threat_hum", "stop_rev"]
const ROOM_DB := 9.0
const START_S := 0.5
const LASTS_S := 0.6
const THERE_DB := 18.0
const THERE_MS := 120
const SHORT_S := 0.08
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
		if "--plant=short" in OS.get_cmdline_user_args():
			heard = heard.slice(0, Synth.seconds(SHORT_S))
		var start := _best_db(heard.slice(0, Synth.seconds(START_S)), 0.05)
		var loud := _best_db(_weighted(buf), 0.1)
		var there := _there_ms(heard, loud - THERE_DB)
		print("%s: %.1f dB under its loudest, there for %d ms" % [sound, loud - start, there])
		_t.check("%s lasts" % sound, sound in HELD or there >= THERE_MS, "%d ms" % there)
		_t.check("%s starts where the band leaves room" % sound, start >= loud - ROOM_DB, "%.1f dB under its loudest 0.1 s" % (loud - start))
	quit(_t.verdict())


# For how long it is at least this loud, in steps of 20 ms.
func _there_ms(buf: PackedFloat32Array, least_db: float) -> int:
	var step := Synth.seconds(0.02)
	var count := 0
	for from in range(0, mini(buf.size(), Synth.seconds(LASTS_S)) - step + 1, step):
		if _best_db(buf.slice(from, from + step), 0.02) >= least_db:
			count += 1
	return count * 20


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
