extends SceneTree
# guards: src/presentation/sfx_bank.gd _bake


# Rule: an attack's warning stands on at least three thirds of an octave side by side, somewhere from 1 to 5 kHz, and there it
# is louder than a full band. One thin tone is lost as soon as the tune plays it, however loud it is.
# Counted from its first loud hundredth of a second, at most 0.3 s, at the level its row gives it. What is measured is the
# sound alone: in a real fight it stands with the rest of the mix, and machines at a distance are duller.
const EventKinds := preload("res://src/core/event_kinds.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

# The level of each third, dB, that the recorded music of parks 1 and 3 stays under nine times out of ten while it makes
# room for a warning.
const BAND := {1000.0: -35.0, 1260.0: -38.0, 1587.0: -41.0, 2000.0: -43.0, 2520.0: -44.0, 3175.0: -42.0, 4000.0: -41.0, 5040.0: -43.0}
const SIDE_BY_SIDE := 3
const LISTEN_S := 0.3

var t := T.new("warning_body_test")


func _initialize() -> void:
	var ids := {"lob_draw": true, "leave_spot": true, "sluice_valve_warning": true, "stop_rev": true}
	for kind: String in EventKinds.THREAT_ROWS:
		ids[String(EventKinds.THREAT_ROWS[kind]["sound"])] = true
	for id: String in SfxBank.DANGER_SOUNDS:
		if id.begins_with("warn_") or id.begins_with("threat_t"):
			ids[id] = true
	var _found := t.check("the warnings are found", ids.size() > 25, "%d" % ids.size())
	for id: String in ids:
		var best := over_band(SfxBank.from_source(id), SfxBank.trim_db(id))
		var _seen := t.check("%s stands over a full band on three thirds side by side" % id, best > 0.0, "%.1f dB" % best)
	var thin := PackedFloat32Array()
	for i in int(0.3 * SfxBank.RATE):
		var _more := thin.append(0.9 * sin(TAU * 1260.0 * i / SfxBank.RATE))
	var _thin := t.check("one thin tone does not", over_band(thin, 0.0) < 0.0, "%.1f dB" % over_band(thin, 0.0))
	quit(t.verdict())


# How far the sound is over the band in the weakest of its best thirds side by side.
static func over_band(heard: PackedFloat32Array, trim: float) -> float:
	var x := _while_loud(heard)
	var over: Array[float] = []
	for hz: float in BAND:
		over.append(_third_db(x, hz) + trim - 1.0 + float(MixRows.BUS_DB["SFX"]) - float(BAND[hz]))
	var level: Array = range(over.size()).map(func(i: int) -> float: return over[i] + float(BAND.values()[i]))
	for i in over.size():
		# What is so far below its own loudest third is not heard beside it.
		if float(level[i]) < float(level.max()) - 12.0:
			over[i] = -INF
	var best := -INF
	for i in over.size() - SIDE_BY_SIDE + 1:
		best = maxf(best, float(over.slice(i, i + SIDE_BY_SIDE).min()))
	return best


static func _while_loud(x: PackedFloat32Array) -> PackedFloat32Array:
	var step := int(SfxBank.RATE * 0.01)
	var level: Array[float] = []
	for at in range(0, mini(x.size(), int(SfxBank.RATE * LISTEN_S)) - step + 1, step):
		var sum := 0.0
		for i in step:
			sum += x[at + i] * x[at + i]
		level.append(sum)
	var least := float(level.max()) / 30.0
	var from := 0
	while level[from] < least:
		from += 1
	var to := level.size() - 1
	while level[to] < least:
		to -= 1
	return x.slice(from * step, (to + 1) * step)


# Level in the third of an octave round hz: two passes of a band filter, one each way.
static func _third_db(x: PackedFloat32Array, hz: float) -> float:
	var w := TAU * hz / SfxBank.RATE
	var alpha := sin(w) * sinh(log(2.0) / 2.0 / 3.0 * w / sin(w))
	var b := alpha / (1.0 + alpha)
	var a1 := -2.0 * cos(w) / (1.0 + alpha)
	var a2 := (1.0 - alpha) / (1.0 + alpha)
	var y := x
	for pass_index in 2:
		var out := PackedFloat32Array()
		var _sized := out.resize(y.size())
		var x1 := 0.0
		var x2 := 0.0
		var y1 := 0.0
		var y2 := 0.0
		for i in y.size():
			var now := b * (y[i] - x2) - a1 * y1 - a2 * y2
			x2 = x1
			x1 = y[i]
			y2 = y1
			y1 = now
			out[i] = now
		y = out
	var sum := 0.0
	for v in y:
		sum += v * v
	return linear_to_db(sqrt(sum / maxi(y.size(), 1)))
