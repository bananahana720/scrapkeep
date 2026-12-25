extends SceneTree

# Chooses the diagonal of every 2 m square of a park's solid ground and writes turned.bin beside ground.bin: 800 by 800
# bytes, zstd, 1 where the square is split from its north-west to its south-east corner instead of the other way.
# No height changes. The better diagonal is the one across which, and over whose four sides, the ground bends less.
#   godot --headless --path . -s res://tools/park_split_bake.gd -- --map=park_flume [--check]
# Squares that are flat enough to have no diagonal keep the way of the height map.

const SIDE := 801
const CELLS := 800
const STEP := 2.0
# How far apart the two diagonals pass each other in the middle of a square, in metres, before the choice counts.
const FLAT_M := 0.1
const ROUNDS := 20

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
	var open := PackedInt32Array()
	# The outermost squares keep their way, so every square asked has four neighbours.
	for j in range(1, CELLS - 1):
		for i in range(1, CELLS - 1):
			var k := j * SIDE + i
			if absf(_h[k] + _h[k + SIDE + 1] - _h[k + 1] - _h[k + SIDE]) * 0.5 > FLAT_M:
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
	return out != null and out.store_buffer(_turned)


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
