extends SceneTree
# The first search for a way out looks along a few lines in one step and goes on in the next. It has to end with the way
# that one long look round would find. Here a ball lies still in a ring and only one piece of the ground round it goes on,
# each time in another direction. The first heading that is tried is a thin ridge, no good for a ball that strays. However
# late in the search the good piece has its turn, the arrow ends on it and not on the ridge.
# Two pushes can leave a ring by nearly the same edge, and a wall may stand across one of them alone. The ball lies off the
# middle then, and no arrow may point at the wall because the other way is free.

# guards: src/combat/way_out.gd _ends_at_wall
# PLANT --plant-one-edge -> [no arrow points at a wall because a way beside it is free]

const WayOut := preload("res://src/combat/way_out.gd")
const PlantLines := preload("res://tests/support/plant_lines.gd")
const T := preload("res://tests/support/t.gd")

const RING_M := 4.0
const TURNS := 32
# Wide enough for one of the headings that are tried, with a ball that strays from it.
const HALF := 0.36
const RIDGE := Vector3.RIGHT
const RIDGE_HALF := 0.05
const STEPS := 12
const TICK := 1.0 / 90.0
# An armoured machine's ring, the ball in it, and a wall that stands aslant to the shortest way out.
const WALLED_RING_M := 5.27
const OFF_MIDDLE_M := 3.16
const WALL_M := 2.3
const WALL_HALF := PI * 0.15

var _t := T.new("way_out_search_test")


func _initialize() -> void:
	PlantLines.lay({"--plant-one-edge": ["res://src/combat/way_out.gd", " and known[1].angle_to(way[\"out\"]) < PI / FAN", ""]})
	var missed := []
	var dark := 0
	var spread := 0
	for i in TURNS:
		var good := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / TURNS)
		var asked := [0]
		var way := WayOut.new()
		way.ground_on = func(line: Array[Vector3]) -> float:
			asked[0] += 1
			return INF if line[-1].angle_to(good) < HALF or line[-1].angle_to(RIDGE) < RIDGE_HALF else RING_M
		var arrow := Vector3.ZERO
		var first := 0
		for step in STEPS:
			arrow = way.pick({"form": "radial", "centre": Vector3.ZERO, "r_out": RING_M}, Vector3.ZERO, Vector3.ZERO, 2.0,
				step * TICK, Callable(), Vector3.ZERO, func(_from: Vector3, _to: Vector3) -> bool: return true)["dir"]
			if step == 0:
				first = asked[0]
				dark += int(arrow == Vector3.ZERO)
		spread += int(asked[0] > first)
		if arrow.angle_to(good) >= HALF:
			missed.append(i)
	_t.check("the arrow shows in the first step", dark == 0, str(dark))
	_t.check("some searches go on after the first step", spread > 0, str(spread))
	_t.check("each search ends on the ground that goes on", missed.is_empty(), "missed %d of %d: %s" % [missed.size(), TURNS, missed])

	var into := []
	for i in TURNS:
		var wall := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / TURNS)
		var ball := wall.rotated(Vector3.UP, -PI * 0.25) * OFF_MIDDLE_M
		var way := WayOut.new()
		# The wall ends the line, so no drop is known behind it. Everywhere else the ground ends far off.
		way.ground_on = func(line: Array[Vector3]) -> float:
			return INF if (line[-1] - ball).angle_to(wall) < WALL_HALF else RING_M * 5.0
		var rolls := func(from: Vector3, to: Vector3) -> bool:
			return (to - from).dot(wall) < WALL_M or (to - from).angle_to(wall) > WALL_HALF
		var arrow := Vector3.ZERO
		for step in STEPS:
			arrow = way.pick({"form": "radial", "centre": Vector3.ZERO, "r_out": WALLED_RING_M}, ball, Vector3.ZERO, 2.0,
				step * TICK, Callable(), Vector3.ZERO, rolls)["dir"]
		if not rolls.call(ball, ball + arrow * WALLED_RING_M):
			into.append(i)
	@warning_ignore("return_value_discarded")
	_t.check("no arrow points at a wall because a way beside it is free", into.is_empty(), "into it %d of %d" % [into.size(), TURNS])
	quit(_t.verdict())
