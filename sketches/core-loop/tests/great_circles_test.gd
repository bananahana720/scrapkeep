extends SceneTree

# PLANT --plant-deaf -> [a bell in time sends the next turn over the short circle, once]
# PLANT --plant-off -> [both circles lie on the ground, and it is flat enough there]

# The great ball kept on a circle at the top of its round: a turn takes as long as its row says, a call in time makes the next one
# short, and it comes on and off its round without a jump. By the clock alone, so 60, 90 and 120 Hz agree.
# guards: src/world/great_ways.gd src/world/great_round.gd src/world/great_rows.gd

const GreatWays := preload("res://src/world/great_ways.gd")
const GreatRound := preload("res://src/world/great_round.gd")
const GreatRows := preload("res://src/world/great_rows.gd")
const ParkLand := preload("res://src/world/park/park_land.gd")
const T := preload("res://tests/support/t.gd")

const PARK := "res://src/world/park/park_track.json"
const LONG := 3
const SHORT := 4
var t := T.new("great_circles_test")
var stone: GreatRound


class Ball:
	extends "res://src/movement/player_ball.gd"

	func ball_position() -> Vector3:
		return Vector3.INF


# Rolls it on so many seconds. The turns as [line, when it set out on it], and the longest step beside what its speed allows.
func _roll(seconds: float) -> Dictionary:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var turns := []
	var jump := 0.0
	var last := stone.ways.where(stone.clock)
	var mark := INF
	for i in roundi(seconds / tick):
		stone.clock += tick
		stone.ways.forget(stone.clock)
		var now := stone.ways.where(stone.clock)
		var at: Vector3 = now.at
		jump = maxf(jump, at.distance_to(last.at) - maxf(float(now.speed), float(last.speed)) * tick)
		var on := stone.ways.on(stone.clock)
		if turns.is_empty() or turns[-1][0] != on[0] or float(on[1]) < mark:
			turns.append([on[0], stone.clock])
		mark = on[1]
		last = now
	return {"turns": turns, "jump": jump, "lines": turns.map(func(turn: Array) -> int: return turn[0])}


func _initialize() -> void:
	await process_frame
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var land := ParkLand.new(park)
	stone = GreatRound.new()
	var row: Dictionary = GreatRows.of("park_track").ball
	var ball := Ball.new()
	stone.ways = GreatRound.ways_of(park, row)
	stone.path = stone.ways
	stone.circles = row.circles
	root.add_child(stone)
	stone.put(ball)
	stone.set_physics_process(false)
	var _c1 := t.check("nobody is sent short who does not circle", not stone.turn_short())
	stone.clock = stone.path.lap_s() - 6.0
	var marks := stone.ways.sidings.map(func(one: GreatWays.Siding) -> float: return one.mark)
	var wait := stone.keep_circling(func(x: float, z: float) -> float: return land.height(x, z + 40.0) if T.plant_active("--plant-off") else land.height(x, z))
	var _c2 := t.check("it says when it will be there", absf(wait - 6.0) < 0.01 and absf(float(stone.next_turn().in_s) - 6.0) < 0.01, "%.2f s" % wait)
	var _c3 := t.check("nobody's marks move", marks == stone.ways.sidings.slice(0, LONG).map(func(one: GreatWays.Siding) -> float: return one.mark))
	var went := _roll(6.0 + 25.0 * 2.0 + 5.0)
	var long_s: float = went.turns[2][1] - went.turns[1][1]
	var _c4 := t.check("then it goes round and round, 25 s a turn", went.lines == [-1, LONG, LONG, LONG] and absf(long_s - 25.0) < 0.05, "%s, %.2f s" % [went.lines, long_s])
	var _c5 := t.check("it comes on and goes round without a jump", went.jump < 0.3, "%.2f m" % went.jump)

	var heard := true if T.plant_active("--plant-deaf") else stone.turn_short()
	var told := stone.next_turn()
	went = _roll(20.0 + 12.0 + 25.0 + 2.0)
	var short_s: float = went.turns[2][1] - went.turns[1][1]
	var _c6 := t.check("a bell in time sends the next turn over the short circle, once", heard and told.short and went.lines == [LONG, SHORT, LONG, LONG] and absf(short_s - 12.0) < 0.05,
		"%s, %.2f s" % [went.lines, short_s])
	var _c7 := t.check("and what was said of it came true", absf(float(told.in_s) - (float(went.turns[1][1]) - float(went.turns[0][1]))) < 0.05, str(told))
	var _c8 := t.check("without a jump", went.jump < 0.3, "%.2f m" % went.jump)

	var _on := _roll(float(stone.next_turn().in_s) - 2.0)
	var _c9 := t.check("too late, this turn's end is settled", not stone.turn_short() and _roll(3.0).lines == [LONG, LONG])
	stone.stop_circling()
	went = _roll(30.0)
	var _c10 := t.check("let go, it is back on its round", went.lines == [LONG, -1] and went.jump < 0.3 and not stone.turn_short(), "%s %.2f m" % [went.lines, went.jump])

	var bends := 0.0
	for which: int in [LONG, SHORT]:
		var line := stone.ways.sidings[which].line
		var ways: Array[Vector3] = [stone.ways.along(0.0).way, line.along(0.0).way, line.along(line.lap_m()).way]
		for i in 2:
			bends = maxf(bends, rad_to_deg(ways[i].angle_to(ways[i + 1])))
	var _c11 := t.check("they leave and meet the round the way it goes", bends < 8.0, "%.1f degrees" % bends)
	var worst := 0.0
	var steep := 0.0
	for which: int in [LONG, SHORT]:
		var points := stone.ways.sidings[which].line.points
		for i in range(1, points.size()):
			worst = maxf(worst, absf(land.height(points[i].x, points[i].z) - points[i].y))
			steep = maxf(steep, absf(points[i].y - points[i - 1].y) / points[i].distance_to(points[i - 1]))
	var _c12 := t.check("both circles lie on the ground, and it is flat enough there", worst < 0.3 and steep < 0.45, "%.2f m off, %.2f steep" % [worst, steep])
	ball.free()
	stone.free()
	quit(t.verdict())
