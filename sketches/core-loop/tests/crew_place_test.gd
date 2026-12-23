extends SceneTree

# Where parks have the workers on their pipe (ambient.json), over the park's own ground: whoever rolls down the usual line
# can read what they hold up, the pipe lies on level ground, and when it is hit it leaves the ball's line and its own room
# never.

const T := preload("res://tests/support/t.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const PipeCrew := preload("res://src/presentation/pipe_crew.gd")
const PipeCrewShow := preload("res://src/presentation/pipe_crew_show.gd")

const SIDE := 801
const GRID_M := 2.0
# The lines the ball comes by on, and how far to the side the pipe may ever get.
const PLACES := {
	"park_pit": {"lanes": [-4.0, 0.0, 6.0], "side": 34.0},
	"park_sinkhole": {"lanes": [0.0, 6.0, 12.0], "side": 24.0},
}
# Solid things that are not in the ground: where their foot stands beside the pipe, (x, z), measured in the running park.
# In the Sinkhole it is the wall that leads wide balls into the tube, "mouth_wing_east".
const FEET := {
	"park_sinkhole": [Vector2(33.4, -341.0), Vector2(31.9, -338.0), Vector2(30.3, -335.0), Vector2(28.6, -332.0),
		Vector2(27.3, -329.0), Vector2(26.1, -326.0), Vector2(25.0, -323.0), Vector2(24.6, -320.0)],
}
const READ_PX := 45.0
const READ_S := 0.6
const FLAT_M := 0.35

var _t := T.new("crew_place_test")
var _heights := PackedFloat32Array()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for map_id: String in PLACES:
		var file := FileAccess.open_compressed("res://assets/park/%s/ground.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		_heights = file.get_buffer(SIDE * SIDE * 4).to_float32_array()
		_lies_flat(map_id)
		for pace: float in [12.0, 22.0, 30.0]:
			for lane: float in PLACES[map_id]["lanes"]:
				_reads(map_id, pace, lane)
			for off: float in [-1.8, -0.5, 0.0, 0.9, 1.8]:
				for hz: int in [60, 90, 120]:
					_rammed(map_id, pace, off, hz)
	quit(_t.verdict())


func _lies_flat(map_id: String) -> void:
	var row := AmbientKinds.pipe_crew(map_id)
	var at := Vector2(row["at"][0], row["at"][1])
	var room := Rect2(row["room"][0], row["room"][1], row["room"][2], row["room"][3])
	_t.check(map_id + ": it lies in its room", room.has_point(at))
	_t.check(map_id + ": which ends short of what stands beside it", room.end.x <= PLACES[map_id]["side"], str(room))
	var worst := 0.0
	for x in range(int(room.position.x), int(room.end.x) + 1):
		for z in range(int(room.position.y), int(room.end.y) + 1):
			for end: float in [-PipeCrew.HALF_M, PipeCrew.HALF_M]:
				worst = maxf(worst, absf(_height(x, z + end) - _height(x, z)))
	_t.check(map_id + ": on level ground wherever it rolls", worst < FLAT_M, "%.2f m over half its length" % worst)


func _reads(map_id: String, pace: float, lane: float) -> void:
	var row := AmbientKinds.pipe_crew(map_id)
	var show := _show(row)
	var z: float = row["at"][1]
	var ball := Vector3(lane, 0.0, z - 60.0)
	var read := 0.0
	while ball.z < z + 10.0:
		ball.z += pace / 60.0
		ball.y = _height(ball.x, ball.z) + 1.0
		show.step(1.0 / 60.0, ball, Vector3.BACK * pace)
		var eye := Transform3D(Basis.from_euler(Vector3(-0.3, PI, 0.0)), ball + Vector3(0.0, 4.0, -7.7))
		var good := show.plates().filter(func(plate: Node3D) -> bool:
			var from := eye.affine_inverse() * plate.global_position
			var on := Vector2(from.x, from.y) / -from.z / tan(deg_to_rad(40.0))
			var px := PipeCrewShow.PLATE.y / -from.z / tan(deg_to_rad(40.0)) * 540.0
			var facing := (-plate.global_basis.z).normalized().dot((eye.origin - plate.global_position).normalized())
			return plate.visible and from.z < -1.0 and absf(on.x) < 16.0 / 9.0 and absf(on.y) < 1.0 and px >= READ_PX and facing > 0.4 and show.crew.out >= 1.0)
		read += 1.0 / 60.0 if good.size() == 3 else 0.0
	_t.check("%s, %d m/s at x %.0f: all three numbers can be read" % [map_id, pace, lane], read >= READ_S, "%.2f s, marks %s" % [read, show.crew.marks])
	show.free()


func _rammed(map_id: String, pace: float, off: float, hz: int) -> void:
	var row := AmbientKinds.pipe_crew(map_id)
	var crew := PipeCrew.new()
	crew.setup(row, 4, _height)
	var ball := Vector3(row["at"][0] + off, 0.0, row["at"][1] - 45.0)
	var room := Rect2(row["room"][0], row["room"][1], row["room"][2], row["room"][3]).grow(0.01)
	var outside := 0
	var deep := 0.0
	var free := INF
	var told := []
	for i in hz * 6:
		ball.z += pace / hz
		ball.y = _height(ball.x, ball.z) + 1.0
		crew.step(1.0 / hz, ball, Vector3.BACK * pace)
		told += crew.happened.map(func(one: Array) -> String: return one[0])
		crew.happened.clear()
		outside += 0 if room.has_point(Vector2(crew.pos.x, crew.pos.z)) else 1
		for part: float in [-1.0, 0.0, 1.0]:
			free = minf(free, _to_a_foot(map_id, crew.pos + crew.along() * PipeCrew.HALF_M * part) - PipeCrew.RADIUS_M)
		if crew.state == PipeCrew.DIZZY or crew.state == PipeCrew.ROLL and crew.t > 0.5:
			var from := Vector3(ball.x - crew.pos.x, 0.0, ball.z - crew.pos.z)
			var beside := from - crew.along() * clampf(from.dot(crew.along()), -PipeCrew.HALF_M, PipeCrew.HALF_M)
			deep = maxf(deep, PipeCrew.RADIUS_M + 1.0 - beside.length())
	var what := "%s, hit at %d m/s %.1f m off its middle, %d Hz" % [map_id, pace, off, hz]
	_t.check(what + ": it rolls off and comes to rest", told.has("rammed") and told.has("dizzy"), str(told))
	_t.eq(what + ": inside its room", outside, 0)
	_t.check(what + ": and never in a wall", free > 0.0, "%.2f m to it" % free)
	_t.check(what + ": and out of the ball's way within half a second", deep <= 0.0, "%.2f m" % deep)


func _to_a_foot(map_id: String, at: Vector3) -> float:
	var feet: Array = FEET.get(map_id, [])
	for i in range(1, feet.size()):
		var a: Vector2 = feet[i - 1]
		var b: Vector2 = feet[i]
		if at.z <= b.y or i == feet.size() - 1:
			return lerpf(a.x, b.x, inverse_lerp(a.y, b.y, at.z)) - at.x
	return INF


func _show(row: Dictionary) -> PipeCrewShow:
	var bodies := []
	for i in PipeCrewShow.PEOPLE:
		var body := Node3D.new()
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		body.add_child(mesh)
		bodies.append([body, null])
	var show := PipeCrewShow.new()
	root.add_child(show)
	show.setup(bodies, row, 4, _height)
	return show


func _height(x: float, z: float) -> float:
	var fx := (x + 800.0) / GRID_M
	var fz := (z + 800.0) / GRID_M
	var i := int(fx)
	var k := int(fz)
	var row := func(at: int) -> float: return lerpf(_heights[at * SIDE + i], _heights[at * SIDE + i + 1], fx - i)
	return lerpf(row.call(k), row.call(k + 1), fz - k)
