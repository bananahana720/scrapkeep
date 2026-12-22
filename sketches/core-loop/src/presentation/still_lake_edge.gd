extends RefCounted
## Reads the ground round a lake: where it comes up through the water, for still_lake_edge.gdshader, and a coarse copy
## of the banks for the mirror. Safe on a worker.

# The ground's own grid, and how many metres up the bank each row of the strip lies.
const CELL := 2.0
const ROWS: Array[float] = [-0.2, 0.0, 0.15, 0.6, 1.5]
const SPAN := 1.5
# The banks' grid, how far they reach past the lake, and how high over them the wall of gloom behind and its lid rise.
const BANK_CELL := 5.0
const BANK_REACH := 200.0
const BANK_WALL := 70.0


static func read(height: Callable, box: Rect2, level: float, out: Dictionary) -> void:
	trace(height, box, level, out)
	out["banks"] = _banks(height, box.grow(BANK_REACH))


static func _banks(height: Callable, box: Rect2) -> PackedVector3Array:
	var wide := int(box.size.x / BANK_CELL) + 1
	var deep := int(box.size.y / BANK_CELL) + 1
	var at := func(i: int, j: int) -> Vector3:
		var flat := box.position + Vector2(i, j) * BANK_CELL
		# Never lower than the real ground beside it, or the mirror would look out below the shore.
		var top := float(height.call(flat))
		for step: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			top = maxf(top, float(height.call(flat + step * BANK_CELL)))
		return Vector3(flat.x, top, flat.y)
	var points := PackedVector3Array()
	for j in deep:
		for i in wide:
			points.append(at.call(i, j))
	var out := PackedVector3Array()
	for j in deep - 1:
		for i in wide - 1:
			var k := j * wide + i
			for n: int in [k, k + 1, k + wide, k + 1, k + wide + 1, k + wide]:
				out.append(points[n])
	var rim: Array[int] = []
	rim.append_array(range(0, wide))
	rim.append_array(range(2 * wide - 1, deep * wide, wide))
	rim.append_array(range(deep * wide - 2, (deep - 1) * wide - 1, -1))
	rim.append_array(range((deep - 2) * wide, -1, -wide))
	var top: float = BANK_WALL + Array(points).reduce(func(most: float, point: Vector3) -> float: return maxf(most, point.y), -INF)
	for i in range(1, rim.size()):
		var a := points[rim[i - 1]] + Vector3.DOWN * BANK_WALL * 0.5
		var b := points[rim[i]] + Vector3.DOWN * BANK_WALL * 0.5
		var over_a := Vector3(a.x, top, a.z)
		var over_b := Vector3(b.x, top, b.z)
		out.append_array(PackedVector3Array([a, over_a, b, b, over_a, over_b]))
	for k: int in [0, (deep - 1) * wide, wide - 1, wide - 1, (deep - 1) * wide, deep * wide - 1]:
		out.append(Vector3(points[k].x, top, points[k].z))
	return out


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
