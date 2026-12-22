extends RefCounted
## Finds where a lake's ground comes up through its water, for still_lake_edge.gdshader. Safe on a worker.

# The ground's own grid, and how many metres up the bank each row of the strip lies.
const CELL := 2.0
const ROWS: Array[float] = [-0.2, 0.0, 0.15, 0.6, 1.5]
const SPAN := 1.5


## Follows the water's edge triangle by triangle of the ground's grid and leaves in `out` the strip's `verts` and `marks`,
## three to a triangle.
static func trace(height: Callable, box: Rect2, level: float, out: Dictionary) -> void:
	var wide := int(box.size.x / CELL) + 1
	var deep := int(box.size.y / CELL) + 1
	var over := PackedFloat32Array()
	over.resize(wide * deep)
	for k in over.size():
		over[k] = float(height.call(box.position + Vector2(k % wide, k / wide) * CELL)) - level
	var verts := PackedVector3Array()
	var marks := PackedVector2Array()
	for j in deep - 1:
		for i in wide - 1:
			for three: Array in [[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)], [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]]:
				var ends := []
				for n in 3:
					var a: Vector2i = three[n] + Vector2i(i, j)
					var b: Vector2i = three[(n + 1) % 3] + Vector2i(i, j)
					var ya := over[a.y * wide + a.x]
					var yb := over[b.y * wide + b.x]
					if (ya < 0.0) != (yb < 0.0):
						ends.append(_up_the_bank(height, box.position + Vector2(a).lerp(Vector2(b), ya / (ya - yb)) * CELL, level))
				if ends.size() != 2:
					continue
				for r in ROWS.size() - 1:
					for corner: Array in [[0, r], [1, r], [1, r + 1], [0, r], [1, r + 1], [0, r + 1]]:
						verts.append(ends[corner[0]][corner[1]])
						marks.append(Vector2(ROWS[corner[1]], 0.0))
	out["verts"] = verts
	out["marks"] = marks


static func _up_the_bank(height: Callable, at: Vector2, level: float) -> Array:
	var climb := Vector2(
		float(height.call(at + Vector2(SPAN, 0.0))) - float(height.call(at - Vector2(SPAN, 0.0))),
		float(height.call(at + Vector2(0.0, SPAN))) - float(height.call(at - Vector2(0.0, SPAN)))) / (2.0 * SPAN)
	var way := climb.normalized() / sqrt(1.0 + climb.length_squared())
	return ROWS.map(func(far: float) -> Vector3:
		var to := at + way * far
		return Vector3(to.x, maxf(float(height.call(to)), level) + 0.02, to.y))
