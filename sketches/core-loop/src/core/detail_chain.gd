extends RefCounted

# How much of a model is drawn at which distance, for every model in the game. One place, so no file keeps its own table.
#
# The steps lie inside the mesh, and the engine picks one by how large it is on the screen, without one more draw call and
# also for the shadow. Steps and distances are the owner's: half the triangles from 10 m, 15 % from 30 m, and from 100 m a
# stand-in of 3.5 %. They hold for a thing as large as the ball and grow with its size. Measured on the loose rocks, each of
# the three is then about one pixel out of true on a screen 1920 wide. A step that is worse waits until it is not. The low
# graphics preset allows four pixels, so there every step comes four times nearer.

const SHARES: Array[float] = [0.5, 0.15, 0.035]
const FROM_M: Array[float] = [10.0, 30.0, 100.0]
const FOR_SIZE_M := 2.0
# What one pixel covers a metre away, seen 83 degrees high at 1920 x 1080.
const PIXEL := 0.00164
# A model with fewer triangles than this needs no steps, and no step goes below the second number.
const SMALL := 200
const LEAST := 12
# A batch is drawn with one step for all, the one its nearest thing needs. Larger than this and it hardly ever drops one.
const BATCH_M := 80.0


# The engine changes to a step once this length is smaller than a pixel. `error` is how far the step is out of true.
static func edge(step: int, size: float, error := 0.0) -> float:
	return maxf(FROM_M[step] * size / FOR_SIZE_M * PIXEL, error)


# For a batch whose things are scaled by themselves: the engine knows the scale of the view only, so tell it the largest.
static func hold_for(view: GeometryInstance3D, largest: float) -> void:
	view.lod_bias = maxf(largest, 0.01)


# [triangles, edge] of every step of a mesh with its full detail first, over all its surfaces. A surface that has no
# further step stays at its last.
static func steps_of(mesh: Mesh) -> Array[Vector2]:
	var surfaces: Array[Array] = []
	var most := 0
	for surface in mesh.get_surface_count():
		var made := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
		var bytes := 4 if int(made.vertex_count) > 65535 else 2
		@warning_ignore("integer_division")
		var rows: Array = [Vector2(int(made.get("index_count", 0)) / 3, 0.0)]
		for step: Dictionary in made.get("lods", []):
			var data: PackedByteArray = step.index_data
			@warning_ignore("integer_division")
			rows.append(Vector2(data.size() / bytes / 3, step.edge_length))
		surfaces.append(rows)
		most = maxi(most, rows.size())
	var out: Array[Vector2] = []
	for i in most:
		var sum := Vector2.ZERO
		for rows in surfaces:
			var row: Vector2 = rows[mini(i, rows.size() - 1)]
			sum = Vector2(sum.x + row.x, maxf(sum.y, row.y))
		out.append(sum)
	return out
