extends SceneTree
# smoke: fixed-fps=90

# The rock between the Sinkhole's roads has no top a ball can get to: from up there the lens looks over the cave's roof into
# open sky. Twelve balls start before a wall at 48 m/s along the floor with nobody at the stick, on lines on which a ball gets up
# when the rock is 30 m high (12 of the 26 found among 464 on today's ball; on the rock as it stands none of the 464 stays up). Six seconds later each of them is down again, at 60, 90 and 120 ticks a second.
# Planted: the same rock cut off at 30 m, on which balls stay. Which of them do turns on a hair, so each line is rolled at nine places.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const ParkRock := preload("res://src/world/park/park_rock.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")

const PARK := "park_sinkhole"
const SPEED := 48.0
const WATCH_S := 6.0
# A ball this high over the floor after that time is on the rock.
const UP_M := 18.0
const CUT_M := 30.0
const AROUND_M := 110.0
const BESIDE: Array[float] = [-8.0, -6.0, -4.0, -2.0, 0.0, 2.0, 4.0, 6.0, 8.0]
# x, z and the way it rolls.
const STARTS := [
	[Vector2(176, 90), Vector2(-1, 0)], [Vector2(158, 198), Vector2(1, 0)], [Vector2(182, 130), Vector2(1, 0)],
	[Vector2(140, 220), Vector2(1, 1)], [Vector2(140, 180), Vector2(0, 1)], [Vector2(-220, -524), Vector2(-1, 0)],
	[Vector2(-258, -528), Vector2(-1, 1)], [Vector2(57, -393), Vector2(0, -1)], [Vector2(-202, -430), Vector2(0, 1)],
	[Vector2(-202, -420), Vector2(-1, 0)], [Vector2(-211, -419), Vector2(-1, -1)], [Vector2(-211, -439), Vector2(-1, 1)],
]

var _t := T.new("park_rock_top_test")
var _world: Node3D
var _terrain
var _park: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	_terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(row: Dictionary) -> bool: return row["map"] == PARK)})
	_terrain.build(_world)
	_terrain.use(1)
	_park = _terrain.map().park
	for rate: int in [60, 90, 120]:
		var up := await _roll(rate)
		_t.check("%d Hz: no ball is left on the rock" % rate, up.is_empty(), "%d of %d: %s" % [up.size(), STARTS.size(), up])
	_cut_off()
	var left := await _roll(90, BESIDE)
	_t.check("planted, on rock %d m high balls stay" % int(CUT_M), left.size() >= 2, "%d of %d: %s" % [left.size(), STARTS.size() * BESIDE.size(), left])
	Engine.physics_ticks_per_second = 90
	quit(_t.verdict())


# Where the balls are that did not come down.
func _roll(rate: int, beside: Array[float] = [0.0]) -> Array:
	Engine.physics_ticks_per_second = rate
	var balls := []
	for start: Array in STARTS:
		var way: Vector2 = start[1].normalized()
		var at: Vector2 = start[0]
		for off in beside:
			balls.append(_ball(at + way.orthogonal() * off, way))
	for tick in int(WATCH_S * rate):
		await physics_frame
	var up := []
	for pair: Array in balls:
		var at: Vector3 = pair[0].ball_position()
		if at.y - _floor(at.z) > UP_M:
			up.append(at.round())
		pair[0].queue_free()
		pair[1].queue_free()
	await physics_frame
	return up


func _ball(at: Vector2, way: Vector2) -> Array:
	var events := Events.new()
	_world.add_child(events)
	var ball := Player.new()
	_world.add_child(ball)
	var from: Vector3 = _terrain.drop_point(at.x, at.y, Tuning.RADIUS)
	ball.setup(Tuning.new(), events, from)
	ball.source = Intent.Scripted.new()
	ball.set_process(false)
	ball.reset_to(from, Vector3(way.x, 0.0, way.y) * SPEED)
	ball.body().collision_layer = 0
	return [ball, events]


func _floor(z: float) -> float:
	var bed: Array = _park["rock_rows"][0]["bed"]
	return remap(z, bed[0][0], bed[1][0], bed[0][1], bed[1][1])


# The ground round every start once more, with nothing of the rock higher than CUT_M.
func _cut_off() -> void:
	var into := []
	for rock: Dictionary in _park["rock_rows"]:
		into.append(ParkRock.deep(rock, _park["park_rows"]))
	var feel: PhysicsMaterial = null
	for body: StaticBody3D in _world.find_children("*", "StaticBody3D", true, false):
		if feel == null:
			feel = body.physics_material_override
		body.collision_layer = 0
		body.collision_mask = 0
	var cells := {}
	for start: Array in STARTS:
		var from := Vector2i(((start[0] - Vector2.ONE * AROUND_M) / ParkRock.STEP).floor())
		var last := Vector2i(((start[0] + Vector2.ONE * AROUND_M) / ParkRock.STEP).ceil())
		for z in range(from.y, last.y):
			for x in range(from.x, last.x):
				cells[Vector2i(x, z)] = true
	var heights := {}
	var corner := func(at: Vector2i) -> Vector3:
		if not heights.has(at):
			var spot := Vector2(at) * ParkRock.STEP
			var y: float = _terrain.height(spot.x, spot.y)
			for k in into.size():
				var box: Array = _park["rock_rows"][k]["box"]
				if Rect2(box[0], box[1], box[2] - box[0], box[3] - box[1]).has_point(spot) and ParkRock.read(into[k], spot) > 0.0:
					y = minf(y, _floor(spot.y) + CUT_M)
			heights[at] = Vector3(spot.x, y, spot.y)
		return heights[at]
	var faces := PackedVector3Array()
	for cell: Vector2i in cells:
		var a: Vector3 = corner.call(cell)
		var b: Vector3 = corner.call(cell + Vector2i.RIGHT)
		var c: Vector3 = corner.call(cell + Vector2i.DOWN)
		var d: Vector3 = corner.call(cell + Vector2i.ONE)
		faces.append_array([a, b, c, b, d, c])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.physics_material_override = feel
	body.add_child(holder)
	_world.add_child(body)
