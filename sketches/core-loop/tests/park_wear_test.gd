extends SceneTree

# Worn haul lanes: park files carry optional wear_rows (park_schema.gd), and ParkTerrain.paint_wear
# darkens the ground tint along each polyline whatever its direction, clamped to the map. The park is the
# test fixture with lanes added in memory. The last check builds the dam's real ground, so a park file's
# own lanes are shown to reach the painter. One park's narrow roads are also told from the ground by their colour: each has
# a wear row along it, the baked colour map is worn there and not beside it, and the floor's paint reads that map.

const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const T := preload("res://tests/support/t.gd")

const FIXTURE := "res://src/world/park/park_test.json"
const DAM := "res://src/world/park/park_dam.json"
const TRACK := "park_track"
const TRACK_FLOOR := "res://assets/park/track_floor.gdshaderinc"
# A road of the park's land rows that is no wider than this to each side is a narrow one.
const NARROW_M := 9.0
const BESIDE_M := 30.0
# How much darker than white the map is where the floor's paint begins to take the ground for worn, and where it surely is.
const WEAR_BEGINS := 0.035
const WORN := 0.15
const WIDTH_M := 6.0
const WIDE_M := 12.0
const GREY := 0.6
# A shade of difference the eye can see on the 0..1 scale; the lane darkens by up to ParkTerrain.WEAR_DARKEN.
const VISIBLE_STEP := 0.02

var _t := T.new("park_wear_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = ParkSchema.load_park(FIXTURE)["data"]
	var lanes := [
		_lane("rising", [[0, 0], [0, 100]]),
		_lane("falling", [[200, 300], [200, 200], [200, 100]]),
		_lane("east_west", [[-400, 100], [-300, 100]]),
		_lane("diagonal", [[-300, -300], [-200, -200]]),
		{"id": "wide_diagonal", "points": [[200, -300], [300, -200]], "width_m": WIDE_M},
		_lane("off_edge", [[ParkTerrain.HALF - 20.0, 0], [ParkTerrain.HALF + 60.0, 0]]),
	]
	park["wear_rows"] = lanes
	_t.check("the park with wear lanes validates", ParkSchema.validate(park).is_empty(), ParkSchema.describe(ParkSchema.validate(park)))
	_paint_checks(lanes)
	_schema_checks(park)
	_road_checks()
	await _built_ground_check()
	quit(_t.verdict())


func _lane(id: String, points: Array) -> Dictionary:
	return {"id": id, "points": points, "width_m": WIDTH_M}


func _image() -> Image:
	var side := ParkTerrain.CELLS * 2 + 2 * ParkTerrain.FEATHER_MARGIN
	var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
	image.fill(Color(GREY, GREY, GREY, 0.5))
	return image


func _luma(image: Image, x: float, z: float) -> float:
	var origin := Vector2i.ONE * (int(ParkTerrain.HALF) + ParkTerrain.FEATHER_MARGIN)
	var c := image.get_pixelv(Vector2i(roundi(x), roundi(z)) + origin)
	return (c.r + c.g + c.b) / 3.0


func _paint_checks(lanes: Array) -> void:
	var image := _image()
	ParkTerrain.paint_wear(image, lanes)
	var far := WIDTH_M * 2.0
	_t.check("a pixel on the rising lane is darker than one two widths away",
		_luma(image, 0, 50) < _luma(image, far, 50) - VISIBLE_STEP, "%.3f vs %.3f" % [_luma(image, 0, 50), _luma(image, far, 50)])
	_t.check("a lane whose z falls along its points paints",
		_luma(image, 200, 200) < _luma(image, 200 + far, 200) - VISIBLE_STEP, "%.3f" % _luma(image, 200, 200))
	_t.check("an east-west lane is worn across its width, not only along x",
		_luma(image, -350, 100) < _luma(image, -350, 100 + far) - VISIBLE_STEP, "%.3f" % _luma(image, -350, 100 + far))
	var diagonal := _luma(image, -250, -250)
	_t.check("a diagonal lane paints", diagonal < _luma(image, -250 + far, -250 - far) - VISIBLE_STEP, "%.3f" % diagonal)
	# A diagonal lane keeps its width. Count worn pixels straight across the wide diagonal lane: a painter
	# that measured width along x alone would wear about half as many.
	var worn := 0
	for k in range(-10, 11):
		worn += int(_luma(image, 250 + k, -250 - k) < GREY - VISIBLE_STEP)
	var expected := int(WIDE_M / sqrt(2.0))
	_t.check("a diagonal lane is as wide across as its width says", worn >= expected - 1, "%d worn pixels across, about %d expected" % [worn, expected])
	_t.check("a lane running off the map edge paints its on-map part", _luma(image, ParkTerrain.HALF - 10.0, 0) < GREY - VISIBLE_STEP,
		"%.3f" % _luma(image, ParkTerrain.HALF - 10.0, 0))
	var long := _lane("haul", [[-400, 400], [400, 400]])
	var approach := _image()
	ParkTerrain.paint_wear(approach, [long])
	var middle := _luma(approach, 0, 400)
	for x in [-394, 394]:
		_t.check("a long lane reads one width inside either entrance %d" % x, absf(_luma(approach, x, 400) - middle) < VISIBLE_STEP)
	var fork := _image()
	ParkTerrain.paint_wear(fork, [long, _lane("cross", [[0, 300], [0, 500]])])
	_t.near("crossings keep the same paint depth", _luma(fork, 0, 400), middle)
	_t.near("a lane still feathers to bare ground", _luma(fork, 400, 400), GREY)
	var center := Vector2i.ONE * (fork.get_width() >> 1)
	_t.near("wear leaves the terrain blend intact", fork.get_pixelv(center + Vector2i(0, 400)).a, fork.get_pixelv(center).a)
	var edge := int(ParkTerrain.HALF) + ParkTerrain.FEATHER_MARGIN
	_t.check("a lane running off one edge does not come back on the opposite edge",
		is_equal_approx(_luma(image, -edge, 0), GREY) and is_equal_approx(_luma(image, 0, -edge), GREY), "%.3f, %.3f" % [_luma(image, -edge, 0), _luma(image, 0, -edge)])


func _schema_checks(park: Dictionary) -> void:
	var cases := {
		"one point": _lane("lone", [[0, 0]]),
		"a point with three numbers": _lane("tall", [[0, 0], [1, 2, 3]]),
		"a zero width": {"id": "thin", "points": [[0, 0], [5, 5]], "width_m": 0},
		"no width": {"id": "bare", "points": [[0, 0], [5, 5]]},
	}
	for label in cases:
		var bad: Dictionary = park.duplicate(true)
		bad["wear_rows"].append(cases[label])
		var errors := ParkSchema.validate(bad)
		_t.check("a wear row with %s fails validation" % label, errors.any(func(e): return e["id"] == cases[label]["id"]), ParkSchema.describe(errors))


func _road_checks() -> void:
	var park: Dictionary = ParkSchema.load_park("res://src/world/park/%s.json" % TRACK)["data"]
	var land: Array = park["land_rows"]
	var wear: Array = park["wear_rows"]
	var lanes: Array[PackedVector2Array] = []
	for row: Dictionary in wear:
		lanes.append(_flat(row["points"]))
	var maps: Array[Image] = []
	for region in ParkTerrain.REGION_COUNT:
		var file := FileAccess.open_compressed("res://assets/park/%s/region_col_%d.bin" % [TRACK, region], FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		maps.append(Image.create_from_data(ParkTerrain.REGION_SIZE, ParkTerrain.REGION_SIZE, true, Image.FORMAT_RGBA8, file.get_buffer(file.get_length())))
	var roads := 0
	var bare: Array[String] = []
	var wrong: Array[String] = []
	for row: Dictionary in land:
		var id: String = row["id"]
		var half_m: float = row.get("half_m", INF)
		if row["op"] != "road" or half_m > NARROW_M or not id.begins_with("way_"):
			continue
		roads += 1
		var line := _flat(row["points"])
		if not line in lanes:
			bare.append(id)
		var middle := _middle(line)
		var aside := middle.basis_xform(Vector2(0.0, BESIDE_M))
		var on := _wear_at(maps, middle.origin)
		var off := maxf(_wear_at(maps, middle.origin + aside), _wear_at(maps, middle.origin - aside))
		if on < WORN or off >= WEAR_BEGINS:
			wrong.append("%s at %s: %.3f, beside it %.3f" % [id, middle.origin.round(), on, off])
	var _rows: bool = _t.check("every narrow road has a wear row along it", roads > 1 and bare.is_empty(), "%d roads, without: %s" % [roads, bare])
	var _map: bool = _t.check("the baked colour map is worn in the middle of each and not %.0f m beside it" % BESIDE_M, roads > 1 and wrong.is_empty(), "wrong: %s" % [wrong])
	var paint := Array(FileAccess.get_file_as_string(TRACK_FLOOR).split("\n")).filter(func(text: String) -> bool: return not text.strip_edges().begins_with("//"))
	var _paint: bool = _t.check("the floor's paint reads the colour map", paint.any(func(text: String) -> bool: return text.contains("color_map")))


# The points of a row as seen from above. A road's points have their height as the third number.
func _flat(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point: Array in points:
		var numbers := PackedFloat32Array(point)
		var _full := out.push_back(Vector2(numbers[0], numbers[1]))
	return out


# The place half way along a line, with its x axis along the line.
func _middle(line: PackedVector2Array) -> Transform2D:
	var left := 0.0
	for i in range(1, line.size()):
		left += line[i - 1].distance_to(line[i]) * 0.5
	for i in range(1, line.size()):
		var step := line[i] - line[i - 1]
		if left <= step.length():
			return Transform2D(step.angle(), line[i - 1] + step.normalized() * left)
		left -= step.length()
	return Transform2D(0.0, line[-1])


# How much darker than white the baked map is, read as the floor's paint reads it.
func _wear_at(maps: Array[Image], at: Vector2) -> float:
	var place := Vector2i(at.round())
	var region := Vector2i((Vector2(place) / ParkTerrain.REGION_SIZE).floor())
	var c := maps[ParkTerrain.REGIONS.find(region)].get_pixelv(place - region * ParkTerrain.REGION_SIZE)
	return 1.0 - maxf(c.r, maxf(c.g, c.b))


# The dam's ground built through the real path (make_render, start), once with its map and once without.
# The map is the only difference, so a darker pixel on a lane is the park file's own row reaching the painter.
func _built_ground_check() -> void:
	var map := ParkMap.new(DAM)
	var rows: Array = map.park.get("wear_rows", [])
	if not _t.check("the dam's park file carries a wear lane", not rows.is_empty(), "%d rows" % rows.size()):
		return
	var points: Array = rows[0]["points"]
	var mid: Array = points[points.size() / 2]
	var worn := await _ground_luma(map, mid[0], mid[1])
	var bare := await _ground_luma(null, mid[0], mid[1])
	_t.check("the dam's built ground is darker on its own lane than the same ground built without the park's rows",
		worn < bare - VISIBLE_STEP, "%s at (%.1f, %.1f): %.3f with the park, %.3f without" % [rows[0]["id"], mid[0], mid[1], worn, bare])


func _ground_luma(map: RefCounted, x: float, z: float) -> float:
	var holder := Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()
	await process_frame
	var render: Node3D = ParkTerrain.make_render(holder, "Render_wear")
	var ground := ParkTerrain.new()
	holder.add_child(ground)
	ground.start("park_dam", map, false, render)
	await process_frame
	var loc := Vector2i(floori(x / ParkTerrain.REGION_SIZE), floori(z / ParkTerrain.REGION_SIZE))
	var c: Color = render.data.get_region(loc).get_color_map().get_pixel(roundi(x) - loc.x * ParkTerrain.REGION_SIZE, roundi(z) - loc.y * ParkTerrain.REGION_SIZE)
	holder.queue_free()
	await process_frame
	return (c.r + c.g + c.b) / 3.0
