extends RefCounted

# Work in plan view before the painter packs or uploads vertices. Arc,
# spoke and lane strips all use the same A B C / A C D winding. Keep a
# planar cell intact. Cut across the curved direction, not both axes.
const STEP := 2.0
var _tolerance: float
var _ground: Callable
var _heights := {}
var _built := {}


func fit(marks: Array, ground: Callable, many: Callable, lift: float) -> Array:
	_tolerance = maxf(0.04, 0.32 - lift)
	_ground = ground
	if many.is_valid():
		_prime(marks.filter(_on_floor), many)
	var result := marks.duplicate()
	for i in marks.size():
		var m: Dictionary = marks[i]
		if not _on_floor(m):
			continue
		var src: PackedVector3Array = m.tris
		if not _built.has(src):
			_built[src] = _mesh(src)
		var fitted: PackedVector3Array = _built[src]
		if fitted != src:
			var copy: Dictionary = m.duplicate()
			copy.tris = fitted
			copy.erase("batch_rad")
			copy.erase("batch_quad")
			result[i] = copy
	return result


func _on_floor(m: Dictionary) -> bool:
	return not m.abs and not m.has("height") and not m.has("c0") and not m.tris.is_empty()


# Park floors have a vectorized height query. Share probes between the
# footprint, live fill and shader-driven fill, including their diagonals.
func _prime(marks: Array, many: Callable) -> void:
	var points := {}
	for mark in marks:
		var v: PackedVector3Array = mark.tris
		for i in range(0, v.size(), 3):
			var a := v[i]
			var b := v[i + 1]
			var c := v[i + 2]
			for p in [a, b, c, (a + b) * 0.5, (b + c) * 0.5, (a + c) * 0.5, (a + b + c) / 3.0]:
				points[p] = true
	var keys := PackedVector2Array()
	for p: Vector3 in points:
		keys.append(Vector2(p.x, p.z))
	var ys: PackedFloat64Array = many.call(keys)
	if ys.size() == keys.size():
		var i := 0
		for p in points:
			_heights[p] = ys[i]
			i += 1


func _y(p: Vector3) -> float:
	if not _heights.has(p):
		_heights[p] = _ground.call(p)
	return _heights[p]


func _bent(a: Vector3, b: Vector3) -> bool:
	return absf((_y(a) + _y(b)) * 0.5 - _y((a + b) * 0.5)) > _tolerance


func _mesh(v: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var i := 0
	while i < v.size():
		var a := v[i]
		var b := v[i + 1]
		var c := v[i + 2]
		i += 3
		if i < v.size() and v[i] == a and v[i + 1] == c:
			var d := v[i + 2]
			i += 3
			var across := _bent(a, b) or _bent(d, c)
			var along := _bent(a, d) or _bent(b, c)
			if along and not across:
				_rows(out, b, c, d, a)
			elif across:
				_rows(out, a, b, c, d)
			else:
				_triangle(out, a, b, c)
				_triangle(out, a, c, d)
		else:
			_triangle(out, a, b, c)
	return out


func _rows(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := maxi(2, ceili(maxf(a.distance_to(b), d.distance_to(c)) / STEP))
	var prev := a
	var far := d
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		var q := d.lerp(c, float(i) / n)
		_triangle(out, prev, p, q)
		_triangle(out, prev, q, far)
		prev = p
		far = q


# A park ledge or the lip of the Waking's shaft can break even a
# two-metre row. Split the offending edge and stop at a vertical drop.
func _triangle(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, depth := 0) -> void:
	var ab := _bent(a, b)
	var bc := _bent(b, c)
	var ca := _bent(c, a)
	if not (ab or bc or ca) and absf((_y(a) + _y(b) + _y(c)) / 3.0 - _y((a + b + c) / 3.0)) <= _tolerance:
		out.append(a)
		out.append(b)
		out.append(c)
		return
	if depth >= 6:
		return
	var x := a.distance_squared_to(b) if ab else 0.0
	var y := b.distance_squared_to(c) if bc else 0.0
	var z := c.distance_squared_to(a) if ca else 0.0
	if y > x and y >= z:
		_halves(out, b, c, a, depth)
	elif z > x:
		_halves(out, c, a, b, depth)
	else:
		_halves(out, a, b, c, depth)


func _halves(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, depth: int) -> void:
	var mid := (a + b) * 0.5
	_triangle(out, a, mid, c, depth + 1)
	_triangle(out, mid, b, c, depth + 1)
