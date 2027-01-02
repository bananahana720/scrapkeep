extends SceneTree

# PLANT --plant-deaf -> [set, it goes in at the next points]
# PLANT --plant-round -> [what is told about its way comes true]
# PLANT --plant-first -> [the one that was set last counts]

# The great ball's round with its sidings: where it goes when the points are set, and whether everybody who asks is told the
# way it will really go. By the clock alone, so 60, 90 and 120 Hz agree.
# guards: src/world/great_ways.gd src/world/great_path.gd src/world/great_crossing.gd src/world/great_rows.gd

const GreatWays := preload("res://src/world/great_ways.gd")
const GreatRound := preload("res://src/world/great_round.gd")
const GreatRows := preload("res://src/world/great_rows.gd")
const ParkLand := preload("res://src/world/park/park_land.gd")
const T := preload("res://tests/support/t.gd")

const PARK := "res://src/world/park/park_track.json"
const WIND := 0
const WATER := 1
const HOIST := 2
var t := T.new("great_ways_test")


func _ways() -> GreatWays:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var row: Dictionary = GreatRows.of("park_track").ball
	return GreatRound.ways_of(park, row)


# On which lines it was, in order, and the longest step it took beside what its speed allows.
func _roll(ways: GreatWays, from: float, to: float) -> Dictionary:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var lines: Array[int] = []
	var jump := 0.0
	var clock := from
	var last := ways.where(clock)
	while clock < to:
		clock += tick
		var now := ways.where(clock)
		var at: Vector3 = now.at
		var went := at.distance_to(last.at)
		var speed := maxf(float(now.speed), float(last.speed))
		jump = maxf(jump, maxf(went - speed * tick, absf(float(now.gone) - float(last.gone) - went)))
		var line: int = ways.on(clock)[0]
		if lines.is_empty() or lines[-1] != line:
			lines.append(line)
		last = now
	return {"lines": lines, "jump": jump}


func _initialize() -> void:
	var ways := _ways()
	var lap := ways.lap_s()
	var _c1 := t.check("three sidings, in the order it comes to them", ways.sidings.size() == 3 and ways.sidings.map(func(s: GreatWays.Siding) -> String: return s.id) == ["wind", "water", "hoist"])
	var plain := _roll(ways, 0.0, lap * 2.0)
	var _c2 := t.check("unset, it keeps to its round", plain.lines == [-1])

	for which in ways.sidings.size():
		ways = _ways()
		if not T.plant_active("--plant-deaf"):
			ways.set_points(which, lap, 0.0)
		var lies := range(ways.sidings.size()).filter(func(i: int) -> bool: return ways.lies_for(i, 0.0))
		var went := _roll(ways, 0.0, lap * 2.0)
		var _c3 := t.check("set, it goes in at the next points", lies == [which] and went.lines == [-1, which, -1], "%s %s" % [lies, went.lines])
		var _c4 := t.check("it leaves and joins without a jump", went.jump < 0.3, "%.2f m" % went.jump)

	# Set, but it does not come by in time.
	ways = _ways()
	ways.set_points(HOIST, 5.0, 0.0)
	var _c5 := t.check("too late, it rolls on by", not is_finite(ways.wait_on_lap(ways.sidings[HOIST].mark + 1.0, 0.0)) and _roll(ways, 0.0, lap).lines == [-1])

	ways = _ways()
	ways.set_points(WATER, lap, 0.0)
	if not T.plant_active("--plant-first"):
		ways.set_points(HOIST, lap, 0.5)
	var _c6 := t.check("the one that was set last counts", _roll(ways, 0.5, lap).lines == [-1, HOIST, -1])

	# What is already in stays in.
	ways = _ways()
	ways.set_points(WATER, lap, 0.0)
	var inside := ways.wait_on_lap(ways.sidings[WATER].mark + 1.0, 0.0) + 2.0
	var _in := ways.where(inside)
	ways.set_points(-1, 0.0, inside)
	var _c7 := t.check("one that is in rolls to the end of it", ways.on(inside)[0] == WATER and _roll(ways, inside, inside + 12.0).lines == [WATER, -1])

	_told(WIND)
	_told(WATER)
	_told(HOIST)
	quit(t.verdict())


# Asks all along the round and the siding when it comes by, then lets it come.
func _told(which: int) -> void:
	var ways := _ways()
	var lap := ways.lap_s()
	ways.set_points(which, lap, 0.0)
	var siding := ways.sidings[which]
	var marks := PackedFloat64Array()
	for i in 12:
		var _a := marks.append(siding.mark + siding.line.lap_m() * (i + 0.5) / 12.0)
		var _b := marks.append(ways.lap_m() * (i + 0.5) / 12.0)
	var _c := marks.append((siding.from + siding.to) * 0.5)
	var worst := 0.0
	var clock := 1.0
	for mark in marks:
		var wait := ways.wait_on_lap(mark, clock)
		if not is_finite(wait):
			worst = INF
			break
		if T.plant_active("--plant-round") and mark > ways.lap_m():
			wait += 1.0
		var there: Vector3 = ways.where(clock + wait).at
		worst = maxf(worst, there.distance_to(ways.along(mark).at))
		worst = maxf(worst, absf(ways.passes(mark, clock + wait - 2.0) - 2.0))
	var _c8 := t.check("what is told about its way comes true", worst < 0.1, "%s: %.2f" % [siding.id, worst])
	# The stretch it leaves out is free on this lap, and it comes there on the next.
	var skipped := ways.wait_on_lap((siding.from + siding.to) * 0.5, clock)
	var _c9 := t.check("nobody is told of it where it does not come", skipped > lap and skipped < lap * 2.5, "%.0f s" % skipped)
	ways.set_points(-1, 0.0, clock)
	var _c10 := t.check("unset again, the siding is quiet", not is_finite(ways.wait_on_lap(siding.mark + 100.0, clock)))
	var _c11 := t.check("and the round is not", ways.wait_on_lap((siding.from + siding.to) * 0.5, clock) < lap)
