# smoke: solo timeout=420s (15 drives of the Dam's powerhouse from the canal's lip)
extends SceneTree

const Drive := preload("res://tools/support/powerhouse_drive.gd")
const Lines := preload("res://tools/support/powerhouse_lines.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const T := preload("res://tests/support/t.gd")

# The Dam's high road (park_dam.json red_ramp's rail, high_kick, high_road): from every place across the lane and at
# every speed a ball that is lined up with the kicker gets onto it and keeps its speed round the bend. pipe_works_test
# reads one drive in the bend; a hit that comes later is seen only here.
# On the way nothing but the road's own shape may turn the ball: a fold in a plate or a loose edge pushes it in a
# direction that the road does not have there. Where the road begins to lean, at 24 m, a ball may lift a little.

## Level speed behind the bend. The slowest start is the guard: over plates in one piece it came out at 32 to 35 m/s.
const PAST_MPS := 43.0
## Against a loss in every ride. It does not catch plates in one piece, whose middle ride came out at 46.5 to 48 m/s.
const PAST_MIDDLE_MPS := 47.0
## A contact that presses on the ball stands square to the road's own line through that spot, but for this much. The
## road as it is comes to 0.9 degrees, with its plates in one piece to 5, with loose edges to 10.
const OFF_NORMAL_DEG := 1.5
const PRESSES := 0.05
## How far a ball that has rolled on the road gets off it on the stretch where the lean begins.
const OFF_FLOOR_M := 0.2
const LEAN_FROM_M := 24.0
const LEAN_TO_M := 30.0
## The road's ends, where a ball may meet an edge from outside.
const END_M := 3.0
## The start that lifts most over plates in one piece.
const PLANT_LANE := 4.0
const PLANT_SPEED := 24.0
## A ball that left by the road is this high over the west wall. The roof way leaves 7 m lower.
const ROAD_Y := 34.0
const LEVEL := {
	"high_kick": {"legs": [[17, 0, 38, 3, 0.3]]},
	"high_road": {"at": [121, 30.5, 508], "pitch_deg": 0, "legs": [[30, 0, 8, 6, 1.5, 0], [46, -85, 4, 6, 2, 0], [10, 0, 2, 6, 1, 0]]},
}
const LEVEL_LANE := 1.0
const LEVEL_SPEED := 24.0
## A ball that turned across too late: on the ramp's top, on its way over the west edge, 19 m above the yard.
const ACROSS_AT := Vector3(124.0, 20.6, 470.0)
const ACROSS := Vector3(-12.0, 0.0, 3.0)
const ON_RAMP_Y := 15.0

var _t := T.new("high_road_bend_test")
var _game: Node
var _rows: Array
var _road: Array[PipeSweep.Frame]
var _in_one_piece := false
var _rolled := false
var _off_normal := 0.0
var _off_floor := 0.0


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
	_road = PipeSweep.frames(_rows.filter(func(row: Dictionary) -> bool: return row["id"] == "high_road")[0])
	physics_frame.connect(_watch)
	var past: Array[float] = []
	for lane in Lines.OFFSETS:
		for speed in Lines.SPEEDS:
			var d: Dictionary = await _drive(lane, speed)
			var named := "high %+d v%d" % [lane, speed]
			_t.check("%s gets onto the road and leaves by it" % named, d.exit_y >= ROAD_Y, "y %.0f" % d.exit_y)
			_t.check("%s is turned by nothing but the road" % named, _rolled and _off_normal <= OFF_NORMAL_DEG, "%.1f degrees" % _off_normal)
			_t.check("%s stays by the floor where the lean begins" % named, _off_floor <= OFF_FLOOR_M, "%.2f m" % _off_floor)
			past.append(d.past_mps)
	past.sort()
	_t.check("the slowest start keeps its speed behind the bend", past[0] >= PAST_MPS, "%.1f m/s" % past[0])
	var middle := (past[past.size() / 2 - 1] + past[past.size() / 2]) * 0.5
	_t.check("the middle start keeps its speed behind the bend", middle >= PAST_MIDDLE_MPS, "%.1f m/s" % middle)
	_in_one_piece = true
	await _drive(PLANT_LANE, PLANT_SPEED)
	_in_one_piece = false
	_t.check("planted: plates in one piece turn the ball", _off_normal > OFF_NORMAL_DEG, "%.1f degrees" % _off_normal)
	_t.check("planted: plates in one piece lift it off the floor", _off_floor > OFF_FLOOR_M, "%.2f m" % _off_floor)
	physics_frame.disconnect(_watch)
	for row: Dictionary in _rows:
		row.merge(LEVEL.get(row["id"], {}), true)
	var slow: Dictionary = await _drive(LEVEL_LANE, LEVEL_SPEED)
	_t.check("planted: a level bend takes it", slow.past_mps < PAST_MPS, "%.0f m/s" % slow.past_mps)
	quit(_t.verdict())


func _drive(lane: float, speed: float) -> Dictionary:
	_rolled = false
	_off_normal = 0.0
	_off_floor = 0.0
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


## What the road does to the ball in this tick.
func _watch() -> void:
	if _in_one_piece:
		_lay_in_one_piece()
	var at: Vector3 = _game.player.ball_position()
	var i := _step_at(at)
	var near := _road[i]
	var rel := at - near.at
	var run := near.run + rel.dot(near.forward)
	if run < END_M or run > _road[-1].run - END_M:
		return
	var seen := PhysicsServer3D.body_get_direct_state(_game.player.body().get_rid())
	for k in seen.get_contact_count():
		var on := seen.get_contact_collider_object(k) as Node
		if on == null or on.name != &"high_road" or seen.get_contact_impulse(k).length() < PRESSES:
			continue
		_rolled = _rolled or run < LEAN_FROM_M
		var normal := seen.get_contact_local_normal(k)
		_off_normal = maxf(_off_normal, _off_own_normal(at - normal, normal))
	if _rolled and run >= LEAN_FROM_M and run <= LEAN_TO_M:
		var across := rel.dot(near.right)
		_off_floor = maxf(_off_floor, rel.dot(near.up) - PipeSweep.rise(near, across) - 1.0)


func _step_at(p: Vector3) -> int:
	var out := 0
	for i in _road.size():
		if _road[i].at.distance_squared_to(p) < _road[out].at.distance_squared_to(p):
			out = i
	return out


## The angle between a contact's normal and the plane square to the road's own line there, at the step nearest to the
## spot or one beside it.
func _off_own_normal(spot: Vector3, normal: Vector3) -> float:
	var here := _step_at(spot)
	var across := (spot - _road[here].at).dot(_road[here].right)
	var out := INF
	for i in range(maxi(here - 2, 0), mini(here + 2, _road.size() - 1)):
		var way := (_on_road(_road[i + 1], across) - _on_road(_road[i], across)).normalized()
		out = minf(out, absf(rad_to_deg(asin(clampf(normal.dot(way), -1.0, 1.0)))))
	return out


static func _on_road(f: PipeSweep.Frame, across: float) -> Vector3:
	return f.at + f.right * across + f.up * PipeSweep.rise(f, across)


## Every drive builds the channels anew. This gives the high road's solid one pair of triangles for each plate, as it
## was before the plates were cut to the road's twist.
func _lay_in_one_piece() -> void:
	for body: StaticBody3D in _game.world.pipe_works.find_children("high_road", "StaticBody3D", true, false):
		if body.has_meta("in_one_piece"):
			continue
		body.set_meta("in_one_piece", true)
		var faces := PackedVector3Array()
		for i in _road.size() - 1:
			var near := PipeSweep.section(_road[i])
			var far := PipeSweep.section(_road[i + 1])
			for k in near.size() - 1:
				faces.append_array([near[k], far[k], far[k + 1], near[k], far[k + 1], near[k + 1]])
		for solid: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
			(solid.shape as ConcavePolygonShape3D).set_faces(faces)
