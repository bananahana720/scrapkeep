extends SceneTree

# A Warden on a hoist is solid. Whatever happens to it on the way, it never covers in one tick what would strike the ball
# faster than SolidWatch allows. Two hoists: the Pit's own, and the plain one that the swarm band test hangs a hive on.
#
# Evidence limit: the hoists alone, without the park and the ball.

const T := preload("res://tests/support/t.gd")
const PitHoist := preload("res://src/combat/pit_hoist.gd")
const HiveHoist := preload("res://tests/support/hive_hoist.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const RUNS := 40
const SECONDS := 60.0


class Hive extends RefCounted:
	var open := false

	func staggered() -> bool:
		return open

	func state_name() -> String:
		return "idle"


func _initialize() -> void:
	var t := T.new("warden_hoist_no_jump_test")
	for hz in [60, 90, 120]:
		var pit := 0.0
		var hive := 0.0
		var early := 0
		for run in RUNS:
			pit = maxf(pit, _pit_peak(hz, run))
			var row := _hive_peak(hz, run)
			hive = maxf(hive, row.x)
			early += int(row.y)
		t.check("the Pit's hoist at %d Hz" % hz, pit > 20.0 and pit < SolidWatch.LIMIT_MPS, "%.1f m/s" % pit)
		t.check("the plain hoist at %d Hz" % hz, hive > 20.0 and hive < SolidWatch.LIMIT_MPS, "%.1f m/s" % hive)
		t.check("staggers ended on the way down at %d Hz" % hz, early > RUNS, "%d" % early)
	quit(t.verdict())


# Blows, slams and lost pieces at random moments, down to the last fall.
func _pit_peak(hz: int, run: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7100 + run
	var hoist := PitHoist.new()
	var left := 4
	var next := 0.5
	var peak := 0.0
	for tick in int(SECONDS * hz):
		var before := hoist.height
		if tick >= next * hz:
			next += rng.randf_range(0.2, 2.5)
			if hoist.hanging():
				hoist.hit_prop(rng.randf_range(5.0, 40.0), 2.0)
			elif hoist.is_open() and left > 0 and rng.randf() < 0.6:
				left -= 1
				hoist.lose_chunk(left)
			else:
				hoist.strike(rng.randi() % 2, rng.randf_range(0.0, 45.0), rng.randf_range(1.0, 4.6), false,
					hoist.slam_speed() if rng.randf() < 0.5 else 0.0)
		hoist.step(1.0 / hz)
		peak = maxf(peak, absf(hoist.height - before) * hz)
	return peak


# The fastest step, and how many staggers ended before the floor.
func _hive_peak(hz: int, run: int) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8100 + run
	var driver := HiveHoist.new()
	var hive := Hive.new()
	var next := rng.randf_range(4.0, 9.0)
	var peak := 0.0
	var early := 0
	for tick in int(SECONDS * hz):
		var before := driver.height
		if tick >= next * hz:
			if hive.open and before > 0.0:
				early += 1
			hive.open = not hive.open
			next += rng.randf_range(0.1, 1.2) if hive.open else rng.randf_range(4.0, 9.0)
		driver.mount_offset(hive, (tick + 1.0) / hz)
		peak = maxf(peak, absf(driver.height - before) * hz)
	return Vector2(peak, early)
