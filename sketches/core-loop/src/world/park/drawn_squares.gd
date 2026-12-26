extends RefCounted

# Terrain3D splits its 2 m squares along the two diagonals in turn, the solid ground splits each along its better one
# (ground_squares.gd). Where the two ways lie farther apart than the eye forgives, the drawn ground leaves the square
# out and a mesh with the very triangles that are solid stands there, in the same paint.

const GroundSquares := preload("res://src/world/park/ground_squares.gd")

# What the ball touches lies at most this far from what is seen, in metres.
const SEEN_M := 0.4
const SIDE := GroundSquares.SIDE
const CELLS := GroundSquares.CELLS

# The squares that this draws, one byte each.
var mask := PackedByteArray()
var corners := PackedVector3Array()
var normals := PackedVector3Array()


# Safe on a worker. `covered` is not zero at every point of the height map that lies under rock or a lining.
static func of(heights: PackedFloat32Array, squares: PackedByteArray, covered: PackedByteArray) -> RefCounted:
	var out = new()
	out.mask.resize(CELLS * CELLS)
	for j in CELLS:
		for i in CELLS:
			var at := j * CELLS + i
			var turned := squares[at] == GroundSquares.TURNED
			if squares[at] == GroundSquares.HOLE or turned == is_drawn_turned(i, j):
				continue
			var k := j * SIDE + i
			if absf(heights[k] + heights[k + SIDE + 1] - heights[k + 1] - heights[k + SIDE]) * 0.5 <= SEEN_M:
				continue
			if covered[k] != 0 and covered[k + 1] != 0 and covered[k + SIDE] != 0 and covered[k + SIDE + 1] != 0:
				continue
			out.mask[at] = 255
			for step: Vector2i in GroundSquares.corners(turned):
				out.corners.append(Vector3((i + step.x) * GroundSquares.STEP - GroundSquares.HALF, heights[k + step.y * SIDE + step.x],
						(j + step.y) * GroundSquares.STEP - GroundSquares.HALF))
				out.normals.append(_normal(heights, i + step.x, j + step.y))
	return out


# How Terrain3D splits this square close to the lens (drawn_squares_test.gd looks at its picture).
static func is_drawn_turned(i: int, j: int) -> bool:
	return (i + j) & 1 == 1


# As the ground round it is lit: by its slope at this corner.
static func _normal(heights: PackedFloat32Array, i: int, j: int) -> Vector3:
	var west := heights[j * SIDE + maxi(i - 1, 0)]
	var east := heights[j * SIDE + mini(i + 1, SIDE - 1)]
	var north := heights[maxi(j - 1, 0) * SIDE + i]
	var south := heights[mini(j + 1, SIDE - 1) * SIDE + i]
	return Vector3(west - east, 2.0 * GroundSquares.STEP, north - south).normalized()


func picture() -> Texture2D:
	return ImageTexture.create_from_image(Image.create_from_data(CELLS, CELLS, false, Image.FORMAT_R8, mask))


# Null where the drawn ground is right everywhere.
func view(look: Material) -> MeshInstance3D:
	if corners.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_NORMAL] = normals
	var out := MeshInstance3D.new()
	out.name = "DrawnSquares"
	out.mesh = ArrayMesh.new()
	out.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.material_override = look
	return out
