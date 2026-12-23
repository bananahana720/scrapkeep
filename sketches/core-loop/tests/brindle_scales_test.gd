# the weighing plate feels every ball that rolls over it, and the beam says how heavy it is
extends SceneTree

const Scales := preload("res://src/core/brindle_scales.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_scales_test")


func _init() -> void:
	for hz in [60, 90, 120]:
		_t.eq("a ball at 35 m/s is felt, %d Hz" % hz, _crossed(hz, 35.0, 0.0, 0.0), true)
		_t.eq("also when it jumps right over it between two frames, %d Hz" % hz, _crossed(hz, 1200.0, 0.0, 0.0), true)
		_t.eq("not beside it, %d Hz" % hz, _crossed(hz, 35.0, 2.4, 0.0), false)
		_t.eq("not above it, %d Hz" % hz, _crossed(hz, 35.0, 0.0, 3.0), false)
	_heavier_shows()
	_book()
	_same_swing()
	quit(_t.verdict())


func _crossed(hz: int, speed: float, x: float, y: float) -> bool:
	var last := Vector3(x, y, -31.7)
	while last.z < 40.0:
		var now := last + Vector3(0, 0, speed / hz)
		if Scales.rolled_over(last, now):
			return true
		last = now
	return false


func _heavier_shows() -> void:
	var before := 0.0
	for heft in [1.0, 1.3, 1.7, 2.2, 3.0, 4.0]:
		var now := Scales.reading(heft)
		_t.check("heft %.1f stands visibly further out" % heft, now > before + 0.05 and now <= 1.0, "%.2f after %.2f" % [now, before])
		before = now


func _book() -> void:
	_t.eq("an empty page", Scales.entry(1.2, 0.0).found, "first")
	_t.eq("a little more", Scales.entry(1.3, 1.2).found, "heavier")
	_t.eq("the same", Scales.entry(1.2, 1.2).found, "same")
	_t.eq("a new run starts lighter", Scales.entry(1.0, 2.0).found, "lighter")
	var impressed := Scales.entry(1.8, 1.2)
	_t.eq("much more", impressed.found, "much_heavier")
	_t.eq("and he forgets to charge", impressed.charged, false)
	_t.eq("he writes the ball's own weight", impressed.heft, 1.8)


func _same_swing() -> void:
	var tops := []
	for hz in [60, 90, 120]:
		var scales := Scales.new()
		scales.weigh(1.5)
		var top := 0.0
		for i in hz * 4:
			scales.step(1.0 / hz)
			top = maxf(top, scales.beam)
		_t.near("it settles on the weight, %d Hz" % hz, scales.beam, Scales.reading(1.5), 0.01)
		_t.check("after it was thrown beyond it, %d Hz" % hz, top > Scales.reading(1.5) * 1.2, "%.2f" % top)
		tops.append(top)
		for i in hz * 6:
			scales.step(1.0 / hz)
		_t.near("and falls back when you are gone, %d Hz" % hz, scales.beam, 0.0, 0.01)
	_t.near("alike at every rate", tops.max() - tops.min(), 0.0, 0.01)
