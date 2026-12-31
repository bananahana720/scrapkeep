extends SceneTree

# PLANT --plant-late-step -> [nobody stands in the groove when the great ball passes, 60 Hz]
# PLANT --plant-late-step -> [they are off the groove 0.9 s before it, 60 Hz]
# PLANT --plant-by-luck -> [nobody stands in the groove when the great ball passes, 60 Hz]
# PLANT --plant-nearest-mark -> [they know when it comes wherever they stand, few marks]

const T := preload("res://tests/support/t.gd")
const GreatPath := preload("res://src/world/great_path.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GrooveWalk := preload("res://src/world/groove_walk.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")

# Who works in the groove (world/groove_walk.gd) is off it whenever the great ball comes by: from every place, both ways
# round, in every manner, where it is slow and where it is fast, at 60, 90 and 120 Hz. They leave early enough to be seen, and go back.

# A round like the real one: smooth, 300 by 340 m, from 5 m/s at its top to 48 at the far side.
const POINTS := 120
const WIDE := Vector2(300, 340)
const SLOW := 5.0
const FAST := 48.0
# The part of the lap they work on, and one that takes in the slow top.
const STRETCH := Vector2(0.26, 0.74)
const STRETCH_TOO_SLOW := Vector2(0.02, 0.5)
const STARTS := 16
# From so long before the great ball reaches where they start, to well after it has gone.
const BEFORE_S := 15.0
const WATCHED_S := 34.0
# A quarter of a metre of air beside the great ball, at least.
const AIR := 0.25
const SEEN_S := 0.9
# A round with a mark at its corners only.
const FEW_MARKS := [[0, 0, 0, 40], [0, 0, 600, 40], [300, 0, 600, 20], [0, 0, 0, 40]]
const PLACES := 97


# Goes by the nearest mark, put right along the way there.
class ByMarks:
	extends GrooveWalk

	func beat_in(clock: float) -> float:
		var at: Vector3 = path.along(gone).at
		var wait := path.wait_for(at, clock)
		for i in 3:
			var there := path.where(clock + wait)
			var mark_at: Vector3 = there.at
			var way: Vector3 = there.way
			wait += (at - mark_at).dot(way) / maxf(there.speed, 1.0)
		return fposmod(wait, path.lap_s())


func _initialize() -> void:
	var t := T.new("groove_walk_test")
	await process_frame
	var path := GreatPath.new()
	path.setup(range(POINTS + 1).map(_point))
	var ends := {}
	for rate: int in [60, 90, 120]:
		var least := INF
		var early := INF
		var passes := 0
		var steps := 0
		var ran: Array = []
		ends[rate] = ran
		for start in STARTS:
			var told := _walk(path, rate, start)
			least = minf(least, told.least)
			early = minf(early, told.early)
			passes += told.passes
			steps += told.steps
			ran.append(told.end)
		var _r1 := t.check("nobody stands in the groove when the great ball passes, %d Hz" % rate, least > AIR, "nearest %.2f m" % least)
		var _r2 := t.check("the great ball did come by, %d Hz" % rate, passes >= STARTS, "%d times" % passes)
		var _r3 := t.check("they are off the groove %.1f s before it, %d Hz" % [SEEN_S, rate], early >= SEEN_S - 0.05, "%.2f s" % early)
		var _r4 := t.check("one step for one pass, %d Hz" % rate, steps == passes, "%d steps, %d passes" % [steps, passes])
	var worst := 0.0
	for start in STARTS:
		worst = maxf(worst, maxf(absf(ends[60][start] - ends[90][start]), absf(ends[90][start] - ends[120][start])))
	var _r5 := t.check("60, 90 and 120 Hz work the same stretch", worst < 1.5, "%.2f m apart after %.0f s" % [worst, WATCHED_S])
	for stretch: Vector2 in [STRETCH, STRETCH_TOO_SLOW]:
		var walk := GrooveWalk.new()
		walk.setup(path, CrewDefs.SWEEPERS.walk, stretch.x * path.lap_m(), stretch.y * path.lap_m(), 0.0, 1, 1)
		var _r6 := t.eq("a stretch where the great ball is slower than they are is refused, %.0f %%" % (stretch.x * 100.0), walk.fits(), stretch == STRETCH)
	var few := GreatPath.new()
	few.setup(FEW_MARKS)
	var _r7 := t.check("they know when it comes wherever they stand, many marks", _beat_misses(path) < 0.1, "%.2f m off at worst" % _beat_misses(path))
	var _r8 := t.check("they know when it comes wherever they stand, few marks", _beat_misses(few) < 0.1, "%.2f m off at worst" % _beat_misses(few))
	var _r9 := t.check("the same start ends at the same place", _walk(path, 90, 5).end == _walk(path, 90, 5).end)
	quit(t.verdict())


# How far from them the heavy thing is at worst when they say it is there, all round the lap and at any time of it.
func _beat_misses(path: GreatPath) -> float:
	var walk: GrooveWalk = ByMarks.new() if T.plant_active("--plant-nearest-mark") else GrooveWalk.new()
	walk.setup(path, CrewDefs.SWEEPERS.walk, 0.0, path.lap_m(), 0.0, 1, 1)
	var worst := 0.0
	for i in PLACES:
		walk.gone = path.lap_m() * i / PLACES
		for k in 5:
			var clock := path.lap_s() * (0.13 + 0.41 * k)
			worst = maxf(worst, Vector3(path.where(clock + walk.beat_in(clock)).at).distance_to(path.along(walk.gone).at))
	return worst


func _point(i: int) -> Array:
	var turn := TAU * i / POINTS
	return [WIDE.x * sin(turn), 50.0 + 50.0 * cos(turn), WIDE.y * cos(turn), lerpf(SLOW, FAST, 0.5 - 0.5 * cos(turn))]


func _walk(path: GreatPath, rate: int, start: int) -> Dictionary:
	var walk := GrooveWalk.new()
	# Every way of working in turn.
	var manners: Array = CrewDefs.SWEEPERS.manners
	var row: Dictionary = CrewDefs.SWEEPERS.walk.merged(manners[floori(start / 2.0) % manners.size()])
	if T.plant_active("--plant-late-step"):
		row.lead_s = 0.0
	if T.plant_active("--plant-by-luck"):
		row.lead_s = -99.0
	var from := path.lap_m() * STRETCH.x
	var to := path.lap_m() * STRETCH.y
	walk.setup(path, row, from, to, lerpf(from, to, float(start) / STARTS), 1 if start % 2 == 0 else -1, 1 if start % 3 == 0 else -1)
	var told := {"least": INF, "early": INF, "passes": 0, "steps": 0, "end": 0.0}
	var began := path.lap_s() - BEFORE_S + path.wait_for(path.along(walk.gone).at, 0.0)
	var clock := began
	var was_off := false
	var off_at := 0.0
	var near_before := INF
	var nearer := false
	for i in int(WATCHED_S * rate):
		clock = began + (i + 1) / float(rate)
		walk.step(1.0 / rate, clock)
		var stone: Vector3 = path.where(clock).at
		for right: float in CrewDefs.SWEEPERS.spots:
			var off := walk.spot(right, 0.0) - stone
			told.least = minf(told.least, Vector2(off.x, off.z).length() - GreatBall.RADIUS - CrewDefs.SWEEPERS.wide * 0.5)
		if walk.out > 0.99 and not was_off:
			off_at = clock
		was_off = walk.out > 0.99
		var gap: float = Vector3(path.along(walk.gone).at).distance_to(stone)
		if gap > near_before and nearer and near_before < 3.0:
			told.passes += 1
			told.early = minf(told.early, clock - off_at + CrewDefs.SWEEPERS.walk.step_s if was_off else 0.0)
		nearer = gap < near_before
		near_before = gap
	told.steps = walk.steps
	told.end = walk.gone
	return told
