extends SceneTree

# Chooses the diagonal of every 2 m square of a park's solid ground and writes turned.bin beside ground.bin: 800 by 800
# bytes, zstd, 1 where the square is split from its north-west to its south-east corner instead of the other way.
# No height changes. turned.json beside it says what it was made from. The better diagonal is the one across which, and over whose four sides, the ground bends less.
#   godot --headless --path . -s res://tools/park_split_bake.gd -- --map=park_flume [--check]
# Squares that are flat enough to have no diagonal keep the way of the height map, and so does every square under a drawn
# lining: the lining was laid on that ground, and turned squares lie up to 0.4 m under or over it.

const SIDE := 801
const CELLS := 800
const STEP := 2.0
const HALF_M := 800.0
# How far apart the two diagonals pass each other in the middle of a square, in metres, before the choice counts.
const FLAT_M := 0.1
const ROUNDS := 20
const TOOL_FILES := [
	"res://tools/park_split_bake.gd",
]

var _h: PackedFloat32Array
var _turned := PackedByteArray()


func _initialize() -> void:
	var maps := []
	var check := false
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--map="):
			maps = Array(word.trim_prefix("--map=").split(","))
		check = check or word == "--check"
	var bad := maps.is_empty()
	for map: String in maps:
		bad = not _bake("res://assets/park/%s" % map, check) or bad
	quit(1 if bad else 0)


func _bake(dir: String, check: bool) -> bool:
	var file := FileAccess.open_compressed(dir + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		printerr("park_split_bake: no ground in ", dir)
		return false
	_h = file.get_buffer(SIDE * SIDE * 4).to_float32_array()
	_turned = PackedByteArray()
	_turned.resize(CELLS * CELLS)
	var lined := _lined(dir.get_file())
	var open := PackedInt32Array()
	# The outermost squares keep their way, so every square asked has four neighbours.
	for j in range(1, CELLS - 1):
		for i in range(1, CELLS - 1):
			var k := j * SIDE + i
			var apart := absf(_h[k] + _h[k + SIDE + 1] - _h[k + 1] - _h[k + SIDE]) * 0.5
			if apart > FLAT_M and lined[j * CELLS + i] == 0:
				open.append(j * CELLS + i)
	var changed := 0
	for round in ROUNDS:
		changed = 0
		for cell in open:
			var i := cell % CELLS
			var j := cell / CELLS
			var other := 1 - _turned[cell]
			if _bend(i, j, other) < _bend(i, j, _turned[cell]) - 0.0001:
				_turned[cell] = other
				changed += 1
		if changed == 0:
			break
	print("park_split_bake: %s, %d squares with a choice, %d turned, %d still changing" % [dir.get_file(), open.size(), _turned.count(1), changed])
	var path := dir + "/turned.bin"
	if check:
		var was := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		return was != null and was.get_buffer(CELLS * CELLS) == _turned
	var out := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if out == null or not out.store_buffer(_turned):
		return false
	out.close()
	return _write_note(dir)


func _write_note(dir: String) -> bool:
	var tool := HashingContext.new()
	tool.start(HashingContext.HASH_SHA256)
	for file: String in TOOL_FILES:
		tool.update(FileAccess.get_file_as_bytes(file))
	var lining := dir + "/lining_cover.bin"
	var note := FileAccess.open(dir + "/turned.json", FileAccess.WRITE)
	return note != null and note.store_string(JSON.stringify({"map": dir.get_file(), "turned": _turned.count(1),
			"bake_json_sha256": FileAccess.get_sha256(dir + "/bake.json"),
			"lining_sha256": FileAccess.get_sha256(lining) if FileAccess.file_exists(lining) else "missing",
			"tool_sha256": tool.finish().hex_encode(), "files": {"turned.bin": FileAccess.get_sha256(dir + "/turned.bin")}}, "  ") + "\n")


# 1 for every square that a drawn lining of the park touches. A new lining also writes a new lining_cover.bin, which
# turned.json names.
func _lined(map: String) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(CELLS * CELLS)
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map))
	for row: Dictionary in layout.get("park_rows", []):
		if not String(row.get("recipe", "")).begins_with("liner_"):
			continue
		var turn := Basis(Vector3.UP, deg_to_rad(float(row.get("yaw_deg", 0.0))))
		var place := Transform3D(turn, Vector3(float(row["at"][0]) + HALF_M, 0.0, float(row["at"][1]) + HALF_M))
		var scene: Node = load("res://assets/models/park/%s.glb" % row["recipe"]).instantiate()
		for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_mark(out, place * view.transform * view.mesh.get_faces())
		scene.free()
	return out


func _mark(out: PackedByteArray, faces: PackedVector3Array) -> void:
	for t in range(0, faces.size() - 2, 3):
		var flat := PackedVector2Array()
		for k in 3:
			flat.append(Vector2(faces[t + k].x, faces[t + k].z) / STEP)
		var low := flat[0].min(flat[1]).min(flat[2])
		var high := flat[0].max(flat[1]).max(flat[2])
		for j in range(maxi(0, floori(low.y)), mini(CELLS - 1, floori(high.y)) + 1):
			for i in range(maxi(0, floori(low.x)), mini(CELLS - 1, floori(high.x)) + 1):
				var square := PackedVector2Array([Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)])
				if out[j * CELLS + i] == 0 and not Geometry2D.intersect_polygons(square, flat).is_empty():
					out[j * CELLS + i] = 1


func _bend(i: int, j: int, turned: int) -> float:
	var north := _face(i, j, turned, 0)
	var south := _face(i, j, turned, 1)
	var west := south if turned == 1 else north
	var east := north if turned == 1 else south
	return _apart(north, south) + _apart(north, _face(i, j - 1, _turned[(j - 1) * CELLS + i], 1)) \
		+ _apart(south, _face(i, j + 1, _turned[(j + 1) * CELLS + i], 0)) \
		+ _apart(west, _face(i - 1, j, _turned[j * CELLS + i - 1], 1 - _turned[j * CELLS + i - 1])) \
		+ _apart(east, _face(i + 1, j, _turned[j * CELLS + i + 1], _turned[j * CELLS + i + 1]))


# The square of the angle, so that one sharp edge weighs more than two mild ones.
static func _apart(a: Vector3, b: Vector3) -> float:
	var angle := a.angle_to(b)
	return angle * angle


# half: 0 the triangle on the north side of the square, 1 the one on its south side.
func _face(i: int, j: int, turned: int, half: int) -> Vector3:
	var k := j * SIDE + i
	var a := _h[k]
	var b := _h[k + 1]
	var c := _h[k + SIDE]
	var d := _h[k + SIDE + 1]
	var dx := b - a if half == 0 else d - c
	var dz: float
	if turned == 1:
		dz = d - b if half == 0 else c - a
	else:
		dz = c - a if half == 0 else d - b
	return Vector3(-dx, STEP, -dz).normalized()
