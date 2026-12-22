extends SceneTree

# PLANT --plant-no-gap -> [60 Hz: a hop over a seam is still contact]

const T := preload("res://tests/support/t.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")

# Hot floor (combat/hot_floor.gd), at 60, 90 and 120 physics ticks a second:
# a burn after half a second in contact, then every 1.2 s in contact; a gap of
# up to 0.25 s stops the count and a longer one starts it again.

const RATES := [60, 90, 120]


func _initialize() -> void:
	var t := T.new("hot_floor_test")
	for rate in RATES:
		var burns := _burns(rate, [[true, 4.0]])
		var want := [0.5, 1.7, 2.9]
		var on_time := burns.size() == want.size()
		for i in mini(burns.size(), want.size()):
			on_time = on_time and absf(burns[i] - want[i]) < 0.001
		t.check("%d Hz: burns at 0.5 s and then every 1.2 s" % rate, on_time, str(burns))
		t.check("%d Hz: a quick crossing is free" % rate, _burns(rate, [[true, 0.4], [false, 1.0]]).is_empty())
		var hopped := _burns(rate, [[true, 0.3], [false, 0.1], [true, 0.3]])
		t.check("%d Hz: a hop over a seam is still contact" % rate, hopped.size() == 1 and absf(hopped[0] - 0.6) < 0.001, str(hopped))
		var aloft := _burns(rate, [[true, 0.3], [false, 0.2], [true, 0.1]])
		t.check("%d Hz: time in the air does not count" % rate, aloft.is_empty(), str(aloft))
		var left := _burns(rate, [[true, 0.4], [false, 0.3], [true, 0.4]])
		t.check("%d Hz: leaving the floor starts the count again" % rate, left.is_empty(), str(left))
		var over := _burns(rate, [[true, 0.45], [false, 0.1], [true, 0.1]])
		t.check("%d Hz: a burn due in the air waits for the ball to touch" % rate,
			over.size() == 1 and over[0] > 0.55, str(over))
	quit(t.verdict())


# Runs spans of [touching, seconds] and returns the clock time of each burn.
func _burns(rate: int, spans: Array) -> Array:
	var floor_patch := HotFloor.new()
	var ticks := 0
	var burns: Array = []
	for span in spans:
		for i in roundi(span[1] * rate):
			ticks += 1
			if not span[0] and T.plant_active("--plant-no-gap"):
				floor_patch = HotFloor.new()
			if floor_patch.step(1.0 / rate, span[0]):
				burns.append(snappedf(float(ticks) / rate, 0.001))
	return burns
