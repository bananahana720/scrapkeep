# smoke: solo fixed-fps=90 timeout=600s (13 drives of the Dam's powerhouse from the canal's lip)
extends SceneTree

const Drive := preload("res://tools/support/powerhouse_drive.gd")
const Lines := preload("res://tools/support/powerhouse_lines.gd")
const T := preload("res://tests/support/t.gd")

# The Dam's high road (park_dam.json red_ramp's rail, high_kick, high_road): from every place across the lane and at
# every speed a ball that is lined up with the kicker gets onto it and keeps its speed round the bend. pipe_works_test
# reads one drive in the bend; a hit that comes later is seen only here.
# Machines let the ball pass here: a heavy one that happens to stand in the lane takes nearly half of the ball's speed,
# and that says nothing about the road. `--hz=120` drives at another tick rate, with the same --fixed-fps. At 60 Hz every
# ball gets onto the road too, but the bend takes more of its speed there: the game runs at 90.

## Level speed behind the bend. The slowest start measured has 51, a level bend leaves 42.
const PAST_MPS := 48.0
## The slowest start keeps this share of the middle one's speed: a wall that stands upright in the bend takes the speed of
## a ball that comes down on it.
const SLOWEST_SHARE := 0.9
## A ball that left by the road is this high over the west wall. The roof way leaves 7 m lower.
const ROAD_Y := 34.0
const LEVEL := {
	"high_kick": {"legs": [[17, 0, 38, 3, 0.3]]},
	"high_road": {"at": [121, 30.5, 508], "pitch_deg": 0, "carry": 0, "grip": 0.9, "flow_mps": 30, "legs": [[30, 0, 8, 6, 1.5, 0], [46, -85, 4, 6, 2, 0], [10, 0, 2, 6, 1, 0]]},
}
const LEVEL_LANE := -3.0
const LEVEL_SPEED := 24.0
## A ball that turned across too late: on the ramp's top, on its way over the west edge, 19 m above the yard.
const ACROSS_AT := Vector3(124.0, 20.6, 470.0)
const ACROSS := Vector3(-12.0, 0.0, 3.0)
const ON_RAMP_Y := 15.0
## A ball that has just boosted and comes across right before the kicker, and where the rail ended when it slipped past.
const LATE_AT := Vector3(123.4, 21.05, 478.4)
const LATE := Vector3(-27.0, 0.0, 26.0)
const SHORT_RAIL_M := 84
## The ramp's west edge.
const EDGE_X := 119.5
## A heavy machine in the lane, and a ball on its way to it. A light one is knocked aside and the ball rolls on.
const MACHINE := "plated_brute"
const MACHINE_AT := Vector2(122.0, 250.0)
const MACHINE_AHEAD_M := 6.0
const MACHINE_MPS := 22.0
const MACHINE_TAKES_MPS := MACHINE_MPS * 0.65
const PASSES_MPS := MACHINE_MPS * 0.95

var _t := T.new("high_road_bend_test")
var _game: Node
var _rows: Array


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(word.trim_prefix("--hz="))
	_game = await Drive.boot(self)
	_rows = _game.ctx.terrain.map().park["pipe_rows"]
	var slowed: float = await _past_a_machine()
	_t.check("planted: a heavy machine in the lane takes the ball's speed", slowed < MACHINE_TAKES_MPS, "%.1f of %.0f m/s" % [slowed, MACHINE_MPS])
	Drive.let_ball_pass_machines(self)
	var passed: float = await _past_a_machine()
	_t.check("and here it lets the ball pass", passed >= PASSES_MPS, "%.1f of %.0f m/s" % [passed, MACHINE_MPS])
	var held: float = await _across()
	_t.check("the rail keeps a ball that turned across too late on the ramp", held >= ON_RAMP_Y, "y %.0f" % held)
	var ramp: Dictionary = _rows.filter(func(row: Dictionary) -> bool: return row["id"] == "red_ramp")[0]
	var rail: Array = ramp["rail"]
	ramp.erase("rail")
	var fell: float = await _across()
	ramp["rail"] = rail
	_t.check("planted: without the rail it drops into the yard", fell < ON_RAMP_Y, "y %.0f" % fell)
	var west: float = await _late()
	_t.check("the rail keeps a ball that comes across right before the kicker", west > EDGE_X, "x %.1f" % west)
	ramp["rail"] = [rail[0], rail[1], SHORT_RAIL_M]
	west = await _late()
	ramp["rail"] = rail
	_t.check("planted: past the end of a shorter rail it leaves the ramp", west < EDGE_X, "x %.1f" % west)
	var past := []
	for lane in Lines.OFFSETS:
		for speed in Lines.SPEEDS:
			var d: Dictionary = await _drive(lane, speed)
			var named := "high %+d v%d" % [lane, speed]
			_t.check("%s gets onto the road and leaves by it" % named, d.exit_y >= ROAD_Y, "y %.0f" % d.exit_y)
			past.append(d.past_mps)
	past.sort()
	@warning_ignore("integer_division")
	var middle: float = past[past.size() / 2]
	_t.check("behind the bend every ball keeps its speed", past[0] >= PAST_MPS, "%.0f m/s, the middle one %.0f" % [past[0], middle])
	_t.check("and the bend takes no ball's speed", past[0] >= middle * SLOWEST_SHARE, "%.0f m/s, the middle one %.0f" % [past[0], middle])
	for row: Dictionary in _rows:
		row.merge(LEVEL.get(row["id"], {}), true)
	var slow: Dictionary = await _drive(LEVEL_LANE, LEVEL_SPEED)
	_t.check("planted: a level bend whose water neither carries round nor makes up for it takes it", slow.past_mps < middle * SLOWEST_SHARE, "%.0f m/s" % slow.past_mps)
	quit(_t.verdict())


func _drive(lane: float, speed: float) -> Dictionary:
	var line: Dictionary = Lines.high(lane, speed)
	line["until_past"] = true
	var d: Dictionary = await Drive.drive(self, _game, line)
	print(Drive.describe("high %+.0f v%.1f" % [lane, speed], d))
	return d


func _let_go(at: Vector3, velocity: Vector3) -> void:
	_game.world.rebuild_pipe_works()
	for i in 3:
		await physics_frame
	_game.player.source.hold = {}
	_game.player.reset_to(at, velocity)


## The furthest west that ball gets within a quarter of a second, before it is up the kicker.
func _late() -> float:
	await _let_go(LATE_AT, LATE)
	var west := INF
	@warning_ignore("integer_division")
	for i in Engine.physics_ticks_per_second / 4:
		await physics_frame
		west = minf(west, _game.player.ball_position().x)
	return west


## The lowest that ball gets within a second and a half, with no key held.
func _across() -> float:
	await _let_go(ACROSS_AT, ACROSS)
	var lowest := INF
	for i in int(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
		lowest = minf(lowest, _game.player.ball_position().y)
	return lowest


## The slowest that ball gets within half a second, with no key held.
func _past_a_machine() -> float:
	var ground: Callable = _game.ctx.terrain.height
	var from := Vector2(MACHINE_AT.x, MACHINE_AT.y - MACHINE_AHEAD_M)
	var machine: Node3D = _game.combat.spawn_enemy(MACHINE, _game.ctx.terrain.drop_point(MACHINE_AT.x, MACHINE_AT.y, 1.0))
	for i in 3:
		await physics_frame
	_game.player.source.hold = {}
	var down := Vector3(0.0, ground.call(MACHINE_AT.x, MACHINE_AT.y) - ground.call(from.x, from.y), MACHINE_AHEAD_M).normalized()
	_game.player.reset_to(Vector3(from.x, ground.call(from.x, from.y) + 1.15, from.y), down * MACHINE_MPS)
	var slowest := INF
	@warning_ignore("integer_division")
	for i in Engine.physics_ticks_per_second / 2:
		await physics_frame
		slowest = minf(slowest, _game.player.state.velocity.length())
	if is_instance_valid(machine):
		machine.queue_free()
	return slowest
