extends SceneTree

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "integer_division")

# Rule: what the engine leaves out behind a park's rock (rock_cover.gd) is really behind it. The cover's own triangles lie
# below the drawn ground, also where a park sinks it, and are open over every hole and
# where the ground lies under the open sky's net, or a thing the player can see would vanish. They still have to
# reach the rock, or they hide nothing. A cover 1.5 m higher, and one that was not told of the holes, the sunk ground or
# the net, must be caught.
# guards: src/world/park/rock_cover.gd shape

const T := preload("res://tests/support/t.gd")
const RockCover := preload("res://src/world/park/rock_cover.gd")
const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const ParkBake := preload("res://tools/park_region_bake.gd")
const SIDE := RockCover.SIDE
const PARKS := "res://src/world/park/"
const DEEP_M := 12.0
# Every third point each way is looked at, a ninth of them. The cover's own are four apart, so these still meet every place
# within its squares. Holes are looked at whole.
const EVERY := 3

var t := T.new("rock_cover_test")


func _initialize() -> void:
	var controls := {"lift": 0, "holes": 0, "sunk": 0, "net": 0}
	var maps := Array(DirAccess.get_files_at(PARKS)).filter(func(file: String) -> bool: return file.begins_with("park_") and file.ends_with(".json")).map(func(file: String) -> String: return file.get_basename())
	t.check("every park is looked at", ParkBake.ALL_MAPS.all(func(id: String) -> bool: return maps.has(id)), ", ".join(maps))
	for map_id: String in maps:
		var dir := "res://assets/park/" + map_id
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARKS + map_id + ".json"))
		var heights := FileAccess.open_compressed(dir + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD).get_buffer(SIDE * SIDE * 4).to_float32_array()
		var squares := GroundSquares.read(dir)
		var net := float(park.get("air", {}).get("net_y", -INF))
		var sunk: Array = park.get("sunk_rows", [])
		var ground := _drawn(heights, sunk)
		var cover := _laid(RockCover.shape(heights, squares, sunk, net))
		var found := _compare(cover, ground, squares, net)
		t.check("%s: the cover lies under the ground" % map_id, found.over == 0, "%d points over it" % found.over)
		t.check("%s: no cover over a hole" % map_id, found.holes == 0, "%d of %d squares" % [found.holes, squares.count(GroundSquares.HOLE)])
		t.check("%s: no cover under the open sky" % map_id, found.sky == 0, "%d points" % found.sky)
		t.check("%s: most of it is near the ground" % map_id, found.near > 0.6 * found.land, "%d of %d points" % [found.near, found.land])
		if controls.lift == 0:
			controls.lift = _compare(cover, ground, squares, net, 1.5).over
		if controls.holes == 0 and squares.has(GroundSquares.HOLE):
			var whole := PackedByteArray()
			whole.resize(squares.size())
			controls.holes = _compare(_laid(RockCover.shape(heights, whole, sunk, net)), ground, squares, net).holes
		if controls.sunk == 0 and not sunk.is_empty():
			controls.sunk = _compare(_laid(RockCover.shape(heights, squares, [], net)), ground, squares, net).over
		if controls.net == 0 and net > -INF:
			controls.net = _compare(_laid(RockCover.shape(heights, squares, sunk, -INF)), ground, squares, net).sky
	for fault: String in controls:
		t.check("a cover with the wrong %s is caught" % fault, controls[fault] > 0, "%d places" % controls[fault])
	quit(t.verdict())


# The ground as it is drawn: the game's own code lets a park's sunk rows down.
func _drawn(heights: PackedFloat32Array, sunk: Array) -> PackedFloat32Array:
	var out := heights.duplicate()
	if sunk.is_empty():
		return out
	var rows := sunk.map(func(row: Dictionary) -> Array:
		return [Rect2i(int(row.rect[0]), int(row.rect[1]), int(row.rect[2]) + 1, int(row.rect[3]) + 1), row.drop_m])
	const WIDE := ParkTerrain.REGION_SIZE
	for corner: Vector2i in [Vector2i(-WIDE, -WIDE), Vector2i(0, -WIDE), Vector2i(-WIDE, 0), Vector2i.ZERO]:
		var drops := PackedFloat32Array()
		drops.resize(WIDE * WIDE)
		ParkTerrain.sink_drawn(drops, corner.x, corner.y, rows)
		for z in SIDE:
			for x in SIDE:
				var spot := Vector2i(x, z) * int(RockCover.STEP_M) - Vector2i.ONE * int(RockCover.HALF_M) - corner
				if mini(spot.x, spot.y) >= 0 and maxi(spot.x, spot.y) < WIDE:
					out[z * SIDE + x] += drops[spot.y * WIDE + spot.x]
	return out


# The cover as the engine gets it: how high its triangles are at the points looked at, -INF where there is none, and the
# highest corner over each square of its own.
func _laid(made: Dictionary) -> Dictionary:
	var points: PackedVector3Array = made.points
	var corners: PackedInt32Array = made.corners
	var at := PackedFloat32Array()
	at.resize(SIDE * SIDE)
	at.fill(-INF)
	var tops := {}
	for n in range(0, corners.size(), 3):
		var a := points[corners[n]]
		var b := points[corners[n + 1]]
		var c := points[corners[n + 2]]
		var middle := (a + b + c) / 3.0
		var square := Vector2i(_at(middle.x - RockCover.STEP_M * 0.5), _at(middle.z - RockCover.STEP_M * 0.5)) / RockCover.COARSE
		tops[square] = maxf(tops.get(square, -INF), maxf(a.y, maxf(b.y, c.y)))
		var plane := Plane(a, b, c)
		var low := a.min(b).min(c)
		var high := a.max(b).max(c)
		var flat: Array[Vector2] = [Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)]
		for z in range(ceili(_at(low.z) / float(EVERY)) * EVERY, _at(high.z) + 1, EVERY):
			for x in range(ceili(_at(low.x) / float(EVERY)) * EVERY, _at(high.x) + 1, EVERY):
				var spot := Vector2(x, z) * RockCover.STEP_M - Vector2.ONE * RockCover.HALF_M
				var side := (flat[1] - flat[0]).cross(spot - flat[0])
				var next := (flat[2] - flat[1]).cross(spot - flat[1])
				var last := (flat[0] - flat[2]).cross(spot - flat[2])
				if minf(side, minf(next, last)) < 0.0 and maxf(side, maxf(next, last)) > 0.0:
					continue
				var k := z * SIDE + x
				at[k] = maxf(at[k], (plane.d - plane.normal.x * spot.x - plane.normal.z * spot.y) / plane.normal.y)
	return {"at": at, "tops": tops}


func _at(metres: float) -> int:
	return roundi((metres + RockCover.HALF_M) / RockCover.STEP_M)


func _compare(cover: Dictionary, ground: PackedFloat32Array, squares: PackedByteArray, net: float, lift := 0.0) -> Dictionary:
	var out := {"over": 0, "holes": 0, "sky": 0, "near": 0, "land": 0}
	# Lower than this nothing is drawn.
	var open := RockCover.OPEN_Y + 0.5
	for z in range(0, SIDE, EVERY):
		for x in range(0, SIDE, EVERY):
			var k := z * SIDE + x
			var y: float = cover.at[k] + lift
			if ground[k] < net:
				out.sky += int(y > open)
				continue
			out.over += int(y > ground[k] - RockCover.BELOW_M + 0.01)
			if y > open:
				out.land += 1
				out.near += int(y > ground[k] - DEEP_M)
	var hole := squares.find(GroundSquares.HOLE)
	while hole >= 0:
		var spot := Vector2i(hole % GroundSquares.CELLS, hole / GroundSquares.CELLS)
		out.holes += int(float(cover.tops.get(spot / RockCover.COARSE, -INF)) > open)
		hole = squares.find(GroundSquares.HOLE, hole + 1)
	return out
