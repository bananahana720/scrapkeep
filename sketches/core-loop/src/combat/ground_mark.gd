extends RefCounted

# Work in plan view before the painter packs or uploads vertices. Arc,
# spoke and lane strips all use the same A B C / A C D winding. Keep a
# planar cell intact. Cut across the curved direction, not both axes.
const STEP := 2.0
const FITS := -1
const DROPPED := -2
var _tolerance: float
var _ground: Callable
var _same_ground := true
var _heights := {}
var _built := {}
# The triangles still to fit, three corners each, in the order they are drawn.
var _loose := PackedVector3Array()


# `same_ground`: `many` gives the heights that `ground` gives point by point. An owner whose two answers differ says
# no, and what is cut is then read point by point from `ground` alone.
func fit(marks: Array, ground: Callable, many: Callable, lift: float, same_ground := true) -> Array:
	_same_ground = same_ground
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


# Some whole cells of a mark. The parts of a mark, one after another, are the mark `fit` gives.
func fit_part(tris: PackedVector3Array, ground: Callable, many: Callable, lift: float) -> PackedVector3Array:
	_tolerance = maxf(0.04, 0.32 - lift)
	_ground = ground
	_same_ground = true
	return _mesh(tris, many)


# The heights of the ground at these points as it is now.
func read(at: PackedVector3Array, ground: Callable, many: Callable) -> PackedFloat64Array:
	_ground = ground
	_heights.clear()
	return _read(at, many)


func _on_floor(m: Dictionary) -> bool:
	return not m.has("fitted") and not m.abs and not m.has("height") and not m.has("c0") and not m.tris.is_empty()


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


# Most cells lie flat and go on as they are. `_heights` holds only what the bent ones need.
func _mesh(v: PackedVector3Array, many: Callable) -> PackedVector3Array:
	var at := _probes(v)
	var ys := _read(at, many)
	_loose = PackedVector3Array()
	# What is drawn as it is, and after each stretch how many of the loose triangles came before the next.
	var whole: Array[PackedVector3Array] = []
	var before := PackedInt32Array()
	# `v` up to here is in `whole` or in `_loose`.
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
			whole.append(v.slice(kept, i))
			_cut(whole, before, PackedVector3Array([a, b, c]))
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
			whole.append(v.slice(kept, i))
			kept = i + 6
			if along and not across:
				_cut(whole, before, _rows(b, c, d, a))
			elif across:
				_cut(whole, before, _rows(a, b, c, d))
			else:
				_cut(whole, before, PackedVector3Array([a, b, c, a, c, d]))
		n += 8
		i += 6
	if kept == 0:
		return v
	whole.append(v.slice(kept))
	return _fitted(whole, before, many)


# The next triangles to fit: put aside for `_fitted`, or cut at once where the ground answers one by one.
func _cut(whole: Array[PackedVector3Array], before: PackedInt32Array, tris: PackedVector3Array) -> void:
	if _same_ground:
		_loose.append_array(tris)
	else:
		for k in range(0, tris.size(), 3):
			_triangle(whole[-1], tris[k], tris[k + 1], tris[k + 2])
	@warning_ignore("integer_division")
	before.append(_loose.size() / 3)


func _bent(a: Vector3, b: Vector3) -> bool:
	return absf((_y(a) + _y(b)) * 0.5 - _y((a + b) * 0.5)) > _tolerance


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


func _rows(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := maxi(2, ceili(maxf(a.distance_to(b), d.distance_to(c)) / STEP))
	var prev := a
	var far := d
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		var q := d.lerp(c, float(i) / n)
		out.append_array([prev, p, q, prev, q, far])
		prev = p
		far = q
	return out


# A park ledge or the lip of the Waking's shaft can break even a two-metre row. Split the offending
# edge and stop at a vertical drop. All triangles of one size are read together, then all their
# halves, because the ground answers many points at once far faster than one by one. Each triangle
# keeps the heights it was given, so no point is asked for twice.
func _fitted(whole: Array[PackedVector3Array], before: PackedInt32Array, many: Callable) -> PackedVector3Array:
	var corners := _loose
	@warning_ignore("integer_division")
	var first := corners.size() / 3
	var want := PackedVector3Array()
	var asked := {}
	for k in first:
		var a := corners[k * 3]
		var b := corners[k * 3 + 1]
		var c := corners[k * 3 + 2]
		for p: Vector3 in [a, b, c, (a + b) * 0.5, (b + c) * 0.5, (c + a) * 0.5, (a + b + c) / 3.0]:
			if not _heights.has(p) and not asked.has(p):
				asked[p] = true
				want.append(p)
	var heights := _read(want, many)
	for k in want.size():
		_heights[want[k]] = heights[k]
	# Seven heights to a triangle: its corners, the middles of ab, bc and ca, and its own middle.
	var ys := PackedFloat64Array()
	ys.resize(first * 7)
	for k in first:
		var a := corners[k * 3]
		var b := corners[k * 3 + 1]
		var c := corners[k * 3 + 2]
		var o := k * 7
		ys[o] = _heights[a]
		ys[o + 1] = _heights[b]
		ys[o + 2] = _heights[c]
		ys[o + 3] = _heights[(a + b) * 0.5]
		ys[o + 4] = _heights[(b + c) * 0.5]
		ys[o + 5] = _heights[(c + a) * 0.5]
		ys[o + 6] = _heights[(a + b + c) / 3.0]
	# For every triangle the number of its first half, FITS, or DROPPED at a vertical drop.
	var split := PackedInt32Array()
	var from := 0
	for depth in 7:
		@warning_ignore("integer_division")
		var end := corners.size() / 3
		if from == end:
			break
		split.resize(end)
		want = PackedVector3Array()
		var next := end
		for k in range(from, end):
			var a := corners[k * 3]
			var b := corners[k * 3 + 1]
			var c := corners[k * 3 + 2]
			var o := k * 7
			var ya := ys[o]
			var yb := ys[o + 1]
			var yc := ys[o + 2]
			var yab := ys[o + 3]
			var ybc := ys[o + 4]
			var yca := ys[o + 5]
			var ab := absf((ya + yb) * 0.5 - yab) > _tolerance
			var bc := absf((yb + yc) * 0.5 - ybc) > _tolerance
			var ca := absf((yc + ya) * 0.5 - yca) > _tolerance
			if not (ab or bc or ca) and absf((ya + yb + yc) / 3.0 - ys[o + 6]) <= _tolerance:
				split[k] = FITS
				continue
			if depth == 6:
				split[k] = DROPPED
				continue
			var x := a.distance_squared_to(b) if ab else 0.0
			var y := b.distance_squared_to(c) if bc else 0.0
			var z := c.distance_squared_to(a) if ca else 0.0
			# Turn it so that the edge to cut is ab.
			if y > x and y >= z:
				var turned := a
				a = b
				b = c
				c = turned
				var high := ya
				ya = yb
				yb = yc
				yc = high
				high = yab
				yab = ybc
				ybc = yca
				yca = high
			elif z > x:
				var turned := c
				c = b
				b = a
				a = turned
				var high := yc
				yc = yb
				yb = ya
				ya = high
				high = yca
				yca = ybc
				ybc = yab
				yab = high
			var mid := (a + b) * 0.5
			split[k] = next
			next += 2
			corners.append_array([a, mid, c, mid, b, c])
			want.append_array([(a + mid) * 0.5, (mid + c) * 0.5, (a + mid + c) / 3.0, (mid + b) * 0.5, (mid + b + c) / 3.0])
			ys.append_array([ya, yab, yc, 0.0, 0.0, yca, 0.0, yab, yb, yc, 0.0, ybc, 0.0, 0.0])
		heights = _read(want, many)
		for k in range(end, next, 2):
			var o := k * 7
			@warning_ignore("integer_division")
			var r := (k - end) / 2 * 5
			ys[o + 3] = heights[r]
			ys[o + 4] = heights[r + 1]
			ys[o + 6] = heights[r + 2]
			ys[o + 10] = heights[r + 3]
			ys[o + 12] = heights[r + 1]
			ys[o + 13] = heights[r + 4]
		from = end
	var out := PackedVector3Array()
	var k := 0
	for part in before.size():
		out.append_array(whole[part])
		while k < before[part]:
			_put(out, corners, split, k)
			k += 1
	out.append_array(whole[-1])
	return out


func _put(out: PackedVector3Array, corners: PackedVector3Array, split: PackedInt32Array, k: int) -> void:
	var half := split[k]
	if half == FITS:
		out.append(corners[k * 3])
		out.append(corners[k * 3 + 1])
		out.append(corners[k * 3 + 2])
	elif half != DROPPED:
		_put(out, corners, split, half)
		_put(out, corners, split, half + 1)
