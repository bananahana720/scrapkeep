extends RefCounted

# What each 2 m square of a baked park's ground is, and which way it is split into two triangles. Everybody who asks how
# high the ground is, and all that lays or draws it, asks here. horde_stepper.cpp holds the lines of height() too.

const CELLS := 800
const SIDE := CELLS + 1
const STEP := 2.0
const HALF := 800.0
# In the table of read(). 0 is ground split from its north-east to its south-west corner, 2 a lowered roof, only for the
# horde (Terrain.native_floor_parts).
const HOLE := 1
# Ground split from its north-west to its south-east corner.
const TURNED := 4

# false reads every park as if it had no turned.bin.
static var turns := true


static func reset_for_tests() -> void:
	turns = true


# One byte for each square. Without turned.bin none is TURNED.
static func read(dir: String) -> PackedByteArray:
	var out := FileAccess.get_file_as_bytes(dir + "/holes.bin")
	var file := FileAccess.open_compressed(dir + "/turned.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD) if turns else null
	if not is_instance_valid(file):
		return out
	var turned := file.get_buffer(CELLS * CELLS)
	var k := turned.find(1)
	while k >= 0:
		if out[k] == 0:
			out[k] = TURNED
		k = turned.find(1, k + 1)
	return out


# Whether any square is more than plain ground, so that a reader has to look at the table at all.
static func any_special(squares: PackedByteArray) -> bool:
	return squares.has(HOLE) or squares.has(TURNED)


# The corners of a square's two triangles, as steps from its north-west one.
static func corners(turned: bool) -> Array[Vector2i]:
	if turned:
		return [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.ZERO, Vector2i.ONE, Vector2i.DOWN]
	return [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]


# At u, v between the corners a (north-west), b (north-east), c (south-west) and d, on the triangle that is solid there.
static func height(a: float, b: float, c: float, d: float, u: float, v: float, turned: bool) -> float:
	if turned:
		return a + (b - a) * u + (d - b) * v if u >= v else a + (d - c) * u + (c - a) * v
	return a + (b - a) * u + (c - a) * v if u + v <= 1.0 else d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)
