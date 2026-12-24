extends RefCounted

const Reach := preload("res://src/combat/reach.gd")

# Work in plan view before the painter packs or uploads vertices. Arc,
# spoke and lane strips all use the same A B C / A C D winding. Keep a
# planar cell intact. Cut across the curved direction, not both axes.
# Faces steeper than CLIFF_Y (~74 deg) get no paint above FOOT_M (0.2 m) at the foot;
# gentler walls (including 70 deg) keep their paint with finer cuts instead of holes.
const STEP := 2.0
# Matches Reach.CLIFF_Y on t3/marks-off-cliff (10f3b2f034), which joins 25 Dec.
const CLIFF_Y := 0.28
const CLIFF_SQ := CLIFF_Y * CLIFF_Y
const FOOT_M := Reach.FILL_M
const REFINE_M := 0.25
const REFINE_SQ := REFINE_M * REFINE_M
const SLOPE_STEP_M := 0.125
const FOOT_EPS := 0.02
const MAX_DEPTH := 10
const BENT_DEPTH := 6
const BISECT_STEPS := 6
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


# True when the world-space normal of (a, b, c) is steeper than CLIFF_Y (~74 deg from level).
static func _is_cliff(a: Vector3, ya: float, b: Vector3, yb: float, c: Vector3, yc: float) -> bool:
	var ux := b.x - a.x
	var uy := yb - ya
	var uz := b.z - a.z
	var vx := c.x - a.x
	var vy := yc - ya
	var vz := c.z - a.z
	var nx := uy * vz - uz * vy
	var ny := uz * vx - ux * vz
	var nz := ux * vy - uy * vx
	var ny_sq := ny * ny
	return ny_sq < CLIFF_SQ * (nx * nx + ny_sq + nz * nz)


# True if the ground at p is gentler than CLIFF_Y (~74 deg). Uses the gentler one-sided slope
# along each axis so a floor vertex sitting right against a cliff foot still reads as floor.
func _on_floor_slope(p: Vector3, py: float) -> bool:
	var dx_p := _y(p + Vector3(SLOPE_STEP_M, 0.0, 0.0)) - py
	var dx_m := py - _y(p - Vector3(SLOPE_STEP_M, 0.0, 0.0))
	var dz_p := _y(p + Vector3(0.0, 0.0, SLOPE_STEP_M)) - py
	var dz_m := py - _y(p - Vector3(0.0, 0.0, SLOPE_STEP_M))
	var gx := dx_p if absf(dx_p) < absf(dx_m) else dx_m
	var gz := dz_p if absf(dz_p) < absf(dz_m) else dz_m
	var g_sq := (gx * gx + gz * gz) / (SLOPE_STEP_M * SLOPE_STEP_M)
	return 1.0 >= CLIFF_SQ * (1.0 + g_sq)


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
		var d := v[i + 5]
		var across := absf((ya + yb) * 0.5 - yab) > _tolerance or absf((yd + yc) * 0.5 - ydc) > _tolerance
		var along := absf((ya + yd) * 0.5 - yad) > _tolerance or absf((yb + yc) * 0.5 - ybc) > _tolerance
		var cliff := _is_cliff(a, ya, b, yb, c, yc) or _is_cliff(a, ya, c, yc, d, yd)
		if cliff or across or along or absf((ya + yc) * 0.5 - yac) > _tolerance \
				or absf((ya + yb + yc) / 3.0 - yabc) > _tolerance or absf((ya + yc + yd) / 3.0 - yacd) > _tolerance:
			_heights[a] = ya
			_heights[b] = yb
			_heights[(a + b) * 0.5] = yab
			for k in 8:
				_heights[at[n + k]] = ys[n + k]
			out.append_array(v.slice(kept, i))
			kept = i + 6
			if along and not across:
				_rows(out, b, c, d, a)
			elif across or (cliff and maxf(a.distance_to(b), d.distance_to(c)) > STEP):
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


# A park ledge or wall can break even a two-metre row. Faces gentler than CLIFF_Y (including 70 deg)
# subdivide while bent up to BENT_DEPTH and emit whole instead of tearing. Faces steeper than CLIFF_Y
# refine to REFINE_M (0.25 m) and keep only the FOOT_M (0.2 m) band beside a lower foot or upper edge;
# low ledges (step <= FOOT_M) stay painted whole, and pure cliff faces draw nothing.
func _triangle(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, depth := 0) -> void:
	var ya := _y(a)
	var yb := _y(b)
	var yc := _y(c)
	var ab := _bent(a, b)
	var bc := _bent(b, c)
	var ca := _bent(c, a)
	var mid_ok := absf((ya + yb + yc) / 3.0 - _y((a + b + c) / 3.0)) <= _tolerance
	var cliff := _is_cliff(a, ya, b, yb, c, yc)
	if not cliff:
		if (not (ab or bc or ca) and mid_ok) or depth >= BENT_DEPTH:
			out.append(a)
			out.append(b)
			out.append(c)
			return
		var dab := a.distance_squared_to(b)
		var dbc := b.distance_squared_to(c)
		var dca := c.distance_squared_to(a)
		var x := dab if ab else 0.0
		var y := dbc if bc else 0.0
		var z := dca if ca else 0.0
		if y > x and y >= z:
			_halves(out, b, c, a, depth)
		elif z > x:
			_halves(out, c, a, b, depth)
		else:
			_halves(out, a, b, c, depth)
		return
	var min_y := minf(ya, minf(yb, yc))
	var max_y := maxf(ya, maxf(yb, yc))
	if max_y - min_y <= FOOT_M:
		out.append(a)
		out.append(b)
		out.append(c)
		return
	var fa := _on_floor_slope(a, ya)
	var fb := _on_floor_slope(b, yb)
	var fc := _on_floor_slope(c, yc)
	if not (fa or fb or fc) and not (ab or bc or ca) and mid_ok:
		return
	var cdab := a.distance_squared_to(b)
	var cdbc := b.distance_squared_to(c)
	var cdca := c.distance_squared_to(a)
	if depth < MAX_DEPTH and maxf(cdab, maxf(cdbc, cdca)) > REFINE_SQ:
		if cdbc > cdab and cdbc >= cdca:
			_halves(out, b, c, a, depth)
		elif cdca > cdab:
			_halves(out, c, a, b, depth)
		else:
			_halves(out, a, b, c, depth)
		return
	if not (fa or fb or fc):
		return
	var low_y := INF
	var high_y := -INF
	if fa:
		low_y = minf(low_y, ya)
		high_y = maxf(high_y, ya)
	if fb:
		low_y = minf(low_y, yb)
		high_y = maxf(high_y, yb)
	if fc:
		low_y = minf(low_y, yc)
		high_y = maxf(high_y, yc)
	# A floor vertex counts as a foot only when nothing in the triangle lies clearly below it.
	var has_low := low_y <= min_y + FOOT_EPS
	# A floor vertex at the upper lip cuts downward at FOOT_M when something lies clearly below it.
	var has_high := high_y >= max_y - FOOT_EPS and min_y < high_y - FOOT_EPS
	if has_low and has_high:
		var low_cut := low_y + FOOT_M
		var high_cut := high_y - FOOT_M
		if low_cut >= high_cut:
			out.append(a)
			out.append(b)
			out.append(c)
			return
		_clip_half(out, a, ya, b, yb, c, yc, low_cut, true)
		_clip_half(out, a, ya, b, yb, c, yc, high_cut, false)
	elif has_low:
		_clip_half(out, a, ya, b, yb, c, yc, low_y + FOOT_M, true)
	elif has_high:
		_clip_half(out, a, ya, b, yb, c, yc, high_y - FOOT_M, false)


func _clip_half(out: PackedVector3Array, a: Vector3, ya: float, b: Vector3, yb: float, c: Vector3, yc: float,
		cut_y: float, keep_low: bool) -> void:
	var la := (ya <= cut_y) if keep_low else (ya >= cut_y)
	var lb := (yb <= cut_y) if keep_low else (yb >= cut_y)
	var lc := (yc <= cut_y) if keep_low else (yc >= cut_y)
	var count := int(la) + int(lb) + int(lc)
	if count == 3:
		out.append(a)
		out.append(b)
		out.append(c)
		return
	if count == 0:
		return
	if count == 1:
		if la:
			out.append(a)
			out.append(_bisect_edge(a, b, cut_y, keep_low))
			out.append(_bisect_edge(a, c, cut_y, keep_low))
		elif lb:
			out.append(b)
			out.append(_bisect_edge(b, c, cut_y, keep_low))
			out.append(_bisect_edge(b, a, cut_y, keep_low))
		else:
			out.append(c)
			out.append(_bisect_edge(c, a, cut_y, keep_low))
			out.append(_bisect_edge(c, b, cut_y, keep_low))
		return
	# count == 2: emit quad preserving original (a, b, c) winding.
	if not lc:
		var p1 := _bisect_edge(b, c, cut_y, keep_low)
		var p2 := _bisect_edge(a, c, cut_y, keep_low)
		out.append(a)
		out.append(b)
		out.append(p1)
		out.append(a)
		out.append(p1)
		out.append(p2)
	elif not la:
		var p1 := _bisect_edge(c, a, cut_y, keep_low)
		var p2 := _bisect_edge(b, a, cut_y, keep_low)
		out.append(b)
		out.append(c)
		out.append(p1)
		out.append(b)
		out.append(p1)
		out.append(p2)
	else:
		var p1 := _bisect_edge(a, b, cut_y, keep_low)
		var p2 := _bisect_edge(c, b, cut_y, keep_low)
		out.append(c)
		out.append(a)
		out.append(p1)
		out.append(c)
		out.append(p1)
		out.append(p2)


# Bisects edge (inside -> outside) along the real ground height, returning the kept side so a
# vertical step never spikes past cut_y.
func _bisect_edge(inside: Vector3, outside: Vector3, cut_y: float, keep_low: bool) -> Vector3:
	var a := inside
	var b := outside
	for _s in BISECT_STEPS:
		var mid := (a + b) * 0.5
		var ym := _y(mid)
		var in_side := (ym <= cut_y) if keep_low else (ym >= cut_y)
		if in_side:
			a = mid
		else:
			b = mid
	return a


func _halves(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, depth: int) -> void:
	var mid := (a + b) * 0.5
	_triangle(out, a, mid, c, depth + 1)
	_triangle(out, mid, b, c, depth + 1)
