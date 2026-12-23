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
	var result := marks.duplicate()
	for i in marks.size():
		var m: Dictionary = marks[i]
		if not _on_floor(m):
			continue
		var src: PackedVector3Array = m.tris
		if not _built.has(src):
			_built[src] = _mesh(src, many)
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


# Where the ground is read: for a cell A B C / A C D its corners, the middles of its sides and of its
# diagonal, and the middles of both triangles; for a lone triangle its corners and middles. A cell
# that goes on from the one before shares a side with it, and that side is read once.
func _probes(v: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(v.size() / 3 * 7)
	var n := 0
	var i := 0
	var goes_on := false
	while i < v.size():
		var a := v[i]
		var b := v[i + 1]
		var c := v[i + 2]
		if not (i + 5 < v.size() and v[i + 3] == a and v[i + 4] == c):
			for p: Vector3 in [a, b, c, (a + b) * 0.5, (b + c) * 0.5, (a + c) * 0.5, (a + b + c) / 3.0]:
				out[n] = p
				n += 1
			i += 3
			goes_on = false
			continue
		var d := v[i + 5]
		if not (goes_on and a == v[i - 1] and b == v[i - 2]):
			out[n] = a
			out[n + 1] = b
			out[n + 2] = (a + b) * 0.5
			n += 3
		out[n] = c
		out[n + 1] = d
		out[n + 2] = (d + c) * 0.5
		out[n + 3] = (a + d) * 0.5
		out[n + 4] = (b + c) * 0.5
		out[n + 5] = (a + c) * 0.5
		out[n + 6] = (a + b + c) / 3.0
		out[n + 7] = (a + c + d) / 3.0
		n += 8
		i += 6
		goes_on = true
	out.resize(n)
	return out


# Park floors answer many points in one call, an arena's floor one by one.
func _read(at: PackedVector3Array, many: Callable) -> PackedFloat64Array:
	if many.is_valid():
		var keys := PackedVector2Array()
		keys.resize(at.size())
		for i in at.size():
			var p := at[i]
			keys[i] = Vector2(p.x, p.z)
		var ys: PackedFloat64Array = many.call(keys)
		if ys.size() == keys.size():
			return ys
	var out := PackedFloat64Array()
	out.resize(at.size())
	for i in at.size():
		out[i] = _y(at[i])
	return out


func _y(p: Vector3) -> float:
	if not _heights.has(p):
		_heights[p] = _ground.call(p)
	return _heights[p]


func _bent(a: Vector3, b: Vector3) -> bool:
	return absf((_y(a) + _y(b)) * 0.5 - _y((a + b) * 0.5)) > _tolerance


# Most cells lie flat and go on as they are. `_heights` holds only what the bent ones need.
func _mesh(v: PackedVector3Array, many: Callable) -> PackedVector3Array:
	var at := _probes(v)
	var ys := _read(at, many)
	var out := PackedVector3Array()
	# `v` up to here is in `out`.
	var kept := 0
	var n := 0
	var i := 0
	var goes_on := false
	var yc := 0.0
	var yd := 0.0
	var ydc := 0.0
	while i < v.size():
		var a := v[i]
		var b := v[i + 1]
		var c := v[i + 2]
		if not (i + 5 < v.size() and v[i + 3] == a and v[i + 4] == c):
			for k in 7:
				_heights[at[n + k]] = ys[n + k]
			n += 7
			out.append_array(v.slice(kept, i))
			_triangle(out, a, b, c)
			i += 3
			kept = i
			goes_on = false
			continue
		var ya := yd
		var yb := yc
		var yab := ydc
		if not (goes_on and a == v[i - 1] and b == v[i - 2]):
			ya = ys[n]
			yb = ys[n + 1]
			yab = ys[n + 2]
			n += 3
		yc = ys[n]
		yd = ys[n + 1]
		ydc = ys[n + 2]
		var yad := ys[n + 3]
		var ybc := ys[n + 4]
		var yac := ys[n + 5]
		var yabc := ys[n + 6]
		var yacd := ys[n + 7]
		goes_on = true
		var across := absf((ya + yb) * 0.5 - yab) > _tolerance or absf((yd + yc) * 0.5 - ydc) > _tolerance
		var along := absf((ya + yd) * 0.5 - yad) > _tolerance or absf((yb + yc) * 0.5 - ybc) > _tolerance
		if across or along or absf((ya + yc) * 0.5 - yac) > _tolerance \
				or absf((ya + yb + yc) / 3.0 - yabc) > _tolerance or absf((ya + yc + yd) / 3.0 - yacd) > _tolerance:
			var d := v[i + 5]
			_heights[a] = ya
			_heights[b] = yb
			_heights[(a + b) * 0.5] = yab
			for k in 8:
				_heights[at[n + k]] = ys[n + k]
			out.append_array(v.slice(kept, i))
			kept = i + 6
			if along and not across:
				_rows(out, b, c, d, a)
			elif across:
				_rows(out, a, b, c, d)
			else:
				_triangle(out, a, b, c)
				_triangle(out, a, c, d)
		n += 8
		i += 6
	if kept == 0:
		return v
	out.append_array(v.slice(kept))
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
