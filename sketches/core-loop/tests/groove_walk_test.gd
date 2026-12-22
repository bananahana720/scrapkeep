extends SceneTree

# PLANT --plant-late-step -> [nobody stands in the groove when the great ball passes, 60 Hz]
# PLANT --plant-by-luck -> [nobody stands in the groove when the great ball passes, 60 Hz]

const T := preload("res://tests/support/t.gd")
const GreatPath := preload("res://src/world/great_path.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GrooveWalk := preload("res://src/world/groove_walk.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")

# Who works in the groove (world/groove_walk.gd) is off it whenever the great ball comes by: from every place, both ways
# round, over a slow and a fast stretch, at 60, 90 and 120 Hz. They leave early enough to be seen, and go back.

const ROUND := [[0, 40, 0, 5], [200, 10, 0, 40], [200, 0, 200, 40], [0, 20, 200, 20], [0, 40, 0, 5]]
const STARTS := 24
const LAPS := 3.0
# A quarter of a metre of air beside the great ball, at least.
const AIR := 0.25
const SEEN_S := 0.9


func _initialize() -> void:
	var t := T.new("groove_walk_test")
	await process_frame
	var path := GreatPath.new()
	path.setup(ROUND)
	var ends := {}
	for rate: int in [60, 90, 120]:
		var least := INF
		var early := INF
		var passes := 0
		var steps := 0
		ends[rate] = []
		for start in STARTS:
			var told := _walk(path, rate, start)
			least = minf(least, told.least)
			early = minf(early, told.early)
			passes += told.passes
			steps += told.steps
			ends[rate].append(told.end)
		t.check("nobody stands in the groove when the great ball passes, %d Hz" % rate, least > AIR, "nearest %.2f m" % least)
		t.check("the great ball did come by, %d Hz" % rate, passes >= STARTS * 2, "%d times" % passes)
		t.check("they are off the groove %.1f s before it, %d Hz" % [SEEN_S, rate], early >= SEEN_S - 0.05, "%.2f s" % early)
		t.check("one step for one pass, %d Hz" % rate, absi(steps - passes) <= STARTS, "%d steps, %d passes" % [steps, passes])
	var worst := 0.0
	for start in STARTS:
		worst = maxf(worst, maxf(absf(ends[60][start] - ends[90][start]), absf(ends[90][start] - ends[120][start])))
	t.check("60, 90 and 120 Hz work the same stretch", worst < 1.5, "%.2f m apart after %.0f laps" % [worst, LAPS])
	t.check("the same start ends at the same place", _walk(path, 90, 5).end == _walk(path, 90, 5).end)
	quit(t.verdict())


func _walk(path: GreatPath, rate: int, start: int) -> Dictionary:
	var walk := GrooveWalk.new()
	var row: Dictionary = CrewDefs.SWEEPERS.walk.duplicate()
	if T.plant_active("--plant-late-step"):
		row.lead_s = 0.0
	if T.plant_active("--plant-by-luck"):
		row.lead_s = -99.0
	var long := path.lap_m()
	walk.setup(path, row, 40.0, long - 60.0, 40.0 + (long - 100.0) * start / STARTS, 1 if start % 2 == 0 else -1, 1 if start % 3 == 0 else -1)
	var told := {"least": INF, "early": INF, "passes": 0, "steps": 0, "end": 0.0}
	var began := path.lap_s() * 0.5 + path.wait_for(path.along(walk.gone).at, 0.0)
	var clock := began
	var was_off := false
	var off_at := 0.0
	var near_before := INF
	var nearer := false
	for i in int(path.lap_s() * LAPS * rate):
		clock = began + (i + 1) / float(rate)
		walk.step(1.0 / rate, clock)
		var stone: Vector3 = path.where(clock).at
		for right: float in CrewDefs.SWEEPERS.spots:
			var off := walk.spot(right, 0.0) - stone
			told.least = minf(told.least, Vector2(off.x, off.z).length() - GreatBall.RADIUS - CrewDefs.SWEEPERS.wide * 0.5)
		if walk.out > 0.99 and not was_off:
			off_at = clock
		was_off = walk.out > 0.99
		var gap: float = path.along(walk.gone).at.distance_to(stone)
		if gap > near_before and nearer and near_before < 3.0:
			told.passes += 1
			told.early = minf(told.early, clock - off_at + (CrewDefs.SWEEPERS.walk.step_s if was_off else 0.0))
		nearer = gap < near_before
		near_before = gap
	told.steps = walk.steps
	told.end = walk.gone
	return told
