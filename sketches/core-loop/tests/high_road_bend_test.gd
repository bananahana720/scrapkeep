# smoke: solo timeout=300s (13 drives of the Dam's powerhouse from the canal's lip)
extends SceneTree

const Drive := preload("res://tools/support/powerhouse_drive.gd")
const Lines := preload("res://tools/support/powerhouse_lines.gd")
const T := preload("res://tests/support/t.gd")

# The Dam's high road (park_dam.json red_ramp's rail, high_kick, high_road): from every place across the lane and at
# every speed a ball that is lined up with the kicker gets onto it and keeps its speed round the bend. pipe_works_test
# reads one drive in the bend; a hit that comes later is seen only here.

## Level speed behind the bend, of the middle one of all starts. One start alone differs by several from run to run.
const PAST_MPS := 43.0
## The slowest start keeps this share of the middle one's speed. Measured: 0.90 and more, and at most 0.76 with a wall
## that stands upright in the bend and takes the speed of a ball that comes down on it.
const SLOWEST_SHARE := 0.85
## A ball that left by the road is this high over the west wall. The roof way leaves 7 m lower.
const ROAD_Y := 34.0
const LEVEL := {
	"high_kick": {"legs": [[17, 0, 38, 3, 0.3]]},
	"high_road": {"at": [121, 30.5, 508], "pitch_deg": 0, "carry": 0, "legs": [[30, 0, 8, 6, 1.5, 0], [46, -85, 4, 6, 2, 0], [10, 0, 2, 6, 1, 0]]},
}
const LEVEL_LANE := -3.0
const LEVEL_SPEED := 24.0
## A ball that turned across too late: on the ramp's top, on its way over the west edge, 19 m above the yard.
const ACROSS_AT := Vector3(124.0, 20.6, 470.0)
const ACROSS := Vector3(-12.0, 0.0, 3.0)
const ON_RAMP_Y := 15.0

var _t := T.new("high_road_bend_test")
var _game: Node
var _rows: Array


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	_game = await Drive.boot(self)
	_rows = _game.ctx.terrain.map().park["pipe_rows"]
	var held: float = await _across()
	_t.check("the rail keeps a ball that turned across too late on the ramp", held >= ON_RAMP_Y, "y %.0f" % held)
	var ramp: Dictionary = _rows.filter(func(row: Dictionary) -> bool: return row["id"] == "red_ramp")[0]
	var rail: Array = ramp["rail"]
	ramp.erase("rail")
	var fell: float = await _across()
	ramp["rail"] = rail
	_t.check("planted: without the rail it drops into the yard", fell < ON_RAMP_Y, "y %.0f" % fell)
	var past := []
	for lane in Lines.OFFSETS:
		for speed in Lines.SPEEDS:
			var d: Dictionary = await _drive(lane, speed)
			var named := "high %+d v%d" % [lane, speed]
			_t.check("%s gets onto the road and leaves by it" % named, d.exit_y >= ROAD_Y, "y %.0f" % d.exit_y)
			past.append(d.past_mps)
	past.sort()
	var middle: float = past[past.size() / 2]
	_t.check("behind the bend the middle ball keeps its speed", middle >= PAST_MPS, "%.0f m/s" % middle)
	_t.check("and the bend takes no ball's speed", past[0] >= middle * SLOWEST_SHARE, "%.0f m/s, the middle one %.0f" % [past[0], middle])
	for row: Dictionary in _rows:
		row.merge(LEVEL.get(row["id"], {}), true)
	var slow: Dictionary = await _drive(LEVEL_LANE, LEVEL_SPEED)
	_t.check("planted: a level bend whose belt does not carry round takes it", slow.past_mps < middle * SLOWEST_SHARE, "%.0f m/s" % slow.past_mps)
	quit(_t.verdict())


func _drive(lane: float, speed: float) -> Dictionary:
	var d: Dictionary = await Drive.drive(self, _game, Lines.high(lane, speed))
	print(Drive.describe("high %+d v%d" % [lane, speed], d))
	return d


## The lowest that ball gets within a second and a half, with no key held.
func _across() -> float:
	_game.world.rebuild_pipe_works()
	for i in 3:
		await physics_frame
	_game.player.source.hold = {}
	_game.player.reset_to(ACROSS_AT, ACROSS)
	var lowest := INF
	for i in int(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
		lowest = minf(lowest, _game.player.ball_position().y)
	return lowest
