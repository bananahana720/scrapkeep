extends RefCounted

const Indicator := preload("res://src/movement/indicator.gd")
const TerrainFaces := preload("res://src/combat/terrain_faces.gd")

const BOX_MARGIN := 0.01
const REST_DEPTH := 0.05
const FRUSTUM_MARGIN := 0.001
const SLACK := 0.0002
const CLEAR_MARGIN := 0.01
const MIN_DET := 0.001

static var _convex_cache := {}
static var _convex_lock := Mutex.new()
static var _convex_searching := {}
static var _box_faces := {}
static var _cyl_faces := {}
static var _sphere_faces := {}
static var convex_searches := 0
static var convex_searches_on_main := 0

var shade_work := 0


static func reset_for_tests() -> void:
	_convex_lock.lock()
	_convex_cache.clear()
	_convex_searching.clear()
	_box_faces.clear()
	_cyl_faces.clear()
	_sphere_faces.clear()
	convex_searches = 0
	convex_searches_on_main = 0
	_convex_lock.unlock()
	_convex_lock = Mutex.new()


static func cell_boxes(shape: Dictionary) -> Array:
	var boxes: Array = []
	for cell in shape.get("cells", []):
		var box := AABB()
		var first := true
		for face in cell["faces"]:
			for v: Vector3 in face:
				box = AABB(v, Vector3.ZERO) if first else box.expand(v)
				first = false
		boxes.append(box.grow(BOX_MARGIN))
	return boxes


static func in_shape(shape: Dictionary, point: Vector3, hull: float, boxes: Array = []) -> bool:
	var to: Vector3 = point - (shape["origin"] as Vector3)
	if not shape.get("hull_forgiveness", true):
		hull = 0.0
	if shape.get("strict_angle", false):
		var up: Vector3 = shape["up"]
		var planar := to - up * to.dot(up)
		if planar.length() > float(shape["inner"]) and planar.normalized().dot(shape["direction"]) < cos(float(shape["half_angle"])):
			return false
	if shape["kind"] == "line":
		var dir: Vector3 = shape["direction"]
		var along := to.dot(dir)
		var side := (to - dir * along).length()
		if shape.has("cover") and (point - (shape["cover"][0] as Vector3)).dot(shape["cover"][1]) < -0.0001:
			return false
		return along >= -hull and along - hull <= (shape["endpoint"] as Vector3).distance_to(shape["origin"]) and side - hull <= float(shape["width"]) * 0.5
	for c in (shape["cells"] as Array).size():
		var cell: Dictionary = shape["cells"][c]
		if not boxes.is_empty() and not (boxes[c] as AABB).grow(hull).has_point(point):
			continue
		if cell_intersects(cell, point, 0.0):
			return true
		if hull <= 0.0 or not cell_intersects(cell, point, hull):
			continue
		var parts: Array = [cell]
		for shadow in shape.get("shadows", []):
			var contact: Dictionary = shadow.back()
			if (point - (contact["at"] as Vector3)).dot(contact["normal"]) >= -0.0001:
				continue
			var exposed: Array = []
			for part in parts:
				exposed.append_array(subtract_shadow(part, shadow, true))
			parts = exposed
			if parts.is_empty():
				break
		if parts.any(func(part): return cell_intersects(part, point, hull)):
			return true
	return false


static func cell_intersects(cell: Dictionary, point: Vector3, hull: float) -> bool:
	if (cell["faces"] as Array).is_empty():
		return false
	var inside := true
	for plane in cell["planes"]:
		if (point - (plane["at"] as Vector3)).dot(plane["normal"]) > 0.0001:
			if plane.get("solid", false):
				return false
			inside = false
	if inside:
		return true
	for face in cell["faces"]:
		for i in range(1, face.size() - 1):
			if point.distance_squared_to(closest_triangle(point, face[0], face[i], face[i + 1])) <= hull * hull:
				return true
	return false


static func closest_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * d1 / (d1 - d3)
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * d2 / (d2 - d6)
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and d4 - d3 >= 0.0 and d5 - d6 >= 0.0:
		return b + (c - b) * (d4 - d3) / ((d4 - d3) + (d5 - d6))
	var denominator := va + vb + vc
	if absf(denominator) < 0.000001:
		return Geometry3D.get_closest_point_to_segment(p, a, b)
	return a + ab * vb / denominator + ac * vc / denominator


static func _clip_faces(faces: Array, at: Vector3, normal: Vector3) -> Array:
	var clipped: Array = []
	var rim: Array = []
	for face: Array in faces:
		var n := face.size()
		var polygon: Array = []
		var a: Vector3 = face[0]
		var da := (a - at).dot(normal)
		if absf(da) <= 0.0001:
			da = 0.0
		for i in n:
			var b: Vector3 = face[i + 1 if i + 1 < n else 0]
			var db := (b - at).dot(normal)
			if absf(db) <= 0.0001:
				db = 0.0
			if da <= 0.0:
				polygon.append(a)
			if (da <= 0.0) != (db <= 0.0):
				var cross := a.lerp(b, da / (da - db))
				polygon.append(cross)
				var seen := false
				for rv: Vector3 in rim:
					if rv.is_equal_approx(cross):
						seen = true
						break
				if not seen:
					rim.append(cross)
			a = b
			da = db
		var boundary: Array = []
		for vertex: Vector3 in polygon:
			if boundary.is_empty() or not (boundary.back() as Vector3).is_equal_approx(vertex):
				boundary.append(vertex)
		if boundary.size() > 1 and (boundary[0] as Vector3).is_equal_approx(boundary.back()):
			boundary.pop_back()
		if boundary.size() >= 3:
			clipped.append(boundary)
	var rn := rim.size()
	if rn >= 3:
		var centre := Vector3.ZERO
		for rv: Vector3 in rim:
			centre += rv
		centre /= rn
		var u: Vector3 = ((rim[0] as Vector3) - centre).normalized()
		var v := normal.cross(u)
		var angs := PackedFloat64Array()
		angs.resize(rn)
		for i in rn:
			var rel: Vector3 = (rim[i] as Vector3) - centre
			angs[i] = atan2(rel.dot(v), rel.dot(u))
		for i in range(1, rn):
			var kv: Vector3 = rim[i]
			var ka := angs[i]
			var j := i - 1
			while j >= 0 and ka < angs[j]:
				rim[j + 1] = rim[j]
				angs[j + 1] = angs[j]
				j -= 1
			rim[j + 1] = kv
			angs[j + 1] = ka
		clipped.append(rim)
	return clipped


static func commit_cell(polygon: Array, up: Vector3, half_height: float) -> Dictionary:
	var n := polygon.size()
	var shift := up * half_height
	var top: Array = []
	var bottom: Array = []
	top.resize(n)
	bottom.resize(n)
	var centre := Vector3.ZERO
	for i in n:
		var v: Vector3 = polygon[i]
		top[i] = v + shift
		bottom[i] = v - shift
		centre += v
	centre /= n
	var faces: Array = [top, bottom]
	for i in n:
		var j: int = i + 1 if i + 1 < n else 0
		faces.append([top[i], top[j], bottom[j], bottom[i]])
	var planes: Array = []
	for face: Array in faces:
		var f0: Vector3 = face[0]
		var normal: Vector3 = ((face[1] as Vector3) - f0).cross((face[2] as Vector3) - f0).normalized()
		if normal.dot(centre - f0) > 0.0:
			normal = -normal
		planes.append({"at": f0, "normal": normal, "terrain": false})
	return _pack_cell(faces, planes)


static func sector_cells(spec: Dictionary) -> Dictionary:
	var origin: Vector3 = spec["origin"]
	var dir: Vector3 = spec["dir"]
	var reach: float = spec["reach"]
	var half: float = spec["half"]
	var width: float = spec["width"]
	var inner: float = spec.get("inner", 0.0)
	var segments: int = spec.get("segments", Indicator.SEGMENTS)
	var side := dir.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	var up := side.cross(dir).normalized()
	var cells: Array = []
	for i in segments:
		var a := dir.rotated(up, lerpf(-half, half, float(i) / segments))
		var b := dir.rotated(up, lerpf(-half, half, float(i + 1) / segments))
		var sa := a.cross(up) * width * 0.5
		var sb := b.cross(up) * width * 0.5
		var polygon: Array = [origin + sa, origin + a * reach + sa, origin + b * reach - sb, origin - sb] if width > 0.0 else [origin, origin + a * reach, origin + b * reach]
		cells.append(commit_cell(polygon, up, maxf(width * 0.5, inner)))
	if inner > 0.0:
		for i in segments:
			var a := dir.rotated(up, TAU * float(i) / segments)
			var b := dir.rotated(up, TAU * float(i + 1) / segments)
			cells.append(commit_cell([origin, origin + a * inner, origin + b * inner], up, inner))
	var slab := maxf(width * 0.5, inner)
	return {"origin": origin, "direction": dir, "length": reach, "half_angle": half, "width": width, "inner": inner, "up": up, "cells": cells,
		"hull": [{"at": origin + up * slab, "normal": up}, {"at": origin - up * slab, "normal": -up}]}


static func _pack_cell(faces: Array, planes: Array) -> Dictionary:
	var unique := {}
	var bounds := AABB()
	var first := true
	for face: Array in faces:
		for vertex: Vector3 in face:
			if not unique.has(vertex):
				unique[vertex] = true
				bounds = AABB(vertex, Vector3.ZERO) if first else bounds.expand(vertex)
				first = false
	return {"faces": faces, "planes": planes, "vertices": unique.keys(), "bounds": bounds}


static func _bounds_distance(bounds: AABB, plane: Dictionary) -> Vector2:
	var normal: Vector3 = plane["normal"]
	var centre: float = (bounds.get_center() - (plane["at"] as Vector3)).dot(normal)
	var extent := bounds.size * 0.5
	var radius := absf(normal.x) * extent.x + absf(normal.y) * extent.y + absf(normal.z) * extent.z
	return Vector2(centre - radius, centre + radius)


static func _extent(cell: Dictionary, plane: Dictionary) -> Vector2:
	var interval := _bounds_distance(cell["bounds"], plane)
	if interval.x >= -0.0001 or interval.y <= 0.0001:
		return interval
	var low := INF
	var high := -INF
	var at: Vector3 = plane["at"]
	var normal: Vector3 = plane["normal"]
	for vertex: Vector3 in cell["vertices"]:
		var distance := (vertex - at).dot(normal)
		if distance < low:
			low = distance
		if distance > high:
			high = distance
	return Vector2(low, high)


static func _clip_cell(cell: Dictionary, plane: Dictionary) -> Dictionary:
	var interval := _extent(cell, plane)
	var low := interval.x
	var high := interval.y
	if low >= -0.0001:
		return _pack_cell([], [])
	if high <= 0.0001:
		if plane.get("solid", false):
			var constrained := cell.duplicate()
			constrained["planes"] = (cell["planes"] as Array) + [plane]
			return constrained
		return cell
	return _pack_cell(_clip_faces(cell["faces"], plane["at"], plane["normal"]), (cell["planes"] as Array) + [plane])


static func subtract_shadow(cell: Dictionary, shadow: Array, hull_boundary := false) -> Array:
	var planes: Array = shadow if hull_boundary else [shadow.back()] + shadow.slice(0, shadow.size() - 1)
	for plane: Dictionary in planes:
		if (not hull_boundary or not bool(plane.get("solid", false))) and (_bounds_distance(cell["bounds"], plane).x >= -0.0001 or _all_outside(cell["vertices"], plane)):
			return [cell]
	var lit: Array = []
	var remaining := cell
	var pcount := planes.size()
	for index in pcount:
		var plane: Dictionary = planes[index]
		var solid: bool = hull_boundary and bool(plane.get("solid", false))
		if not solid:
			var side := _extent(remaining, plane)
			if side.x >= -0.0001 and not hull_boundary:
				return [cell]
			if side.x < -0.0001 and side.y <= 0.0001:
				continue
		var outside := _clip_cell(remaining, {"at": plane["at"], "normal": -(plane["normal"] as Vector3), "terrain": true, "solid": solid})
		if not (outside["faces"] as Array).is_empty():
			lit.append(outside)
		if not hull_boundary and _rest_inside(remaining, plane, planes, index + 1):
			return lit
		remaining = _clip_cell(remaining, {"at": plane["at"], "normal": plane["normal"], "terrain": true, "solid": solid})
		if (remaining["faces"] as Array).is_empty():
			if not hull_boundary:
				return [cell]
			break
	return lit


static func _all_outside(vertices: Array, plane: Dictionary) -> bool:
	var at: Vector3 = plane["at"]
	var normal: Vector3 = plane["normal"]
	for v: Vector3 in vertices:
		if (v - at).dot(normal) < -0.0001:
			return false
	return true


static func _rest_inside(cell: Dictionary, plane: Dictionary, later: Array, start_idx := 0) -> bool:
	var at: Vector3 = plane["at"]
	var normal: Vector3 = plane["normal"]
	var corners: Array = []
	var deep: Array = []
	for face: Array in cell["faces"]:
		var count: int = face.size()
		var a: Vector3 = face[0]
		var da := (a - at).dot(normal)
		if absf(da) <= 0.0001:
			da = 0.0
		for i in count:
			var b: Vector3 = face[i + 1 if i + 1 < count else 0]
			var db := (b - at).dot(normal)
			if absf(db) <= 0.0001:
				db = 0.0
			if da <= 0.0:
				corners.append(a)
				if da < -REST_DEPTH:
					deep.append(a)
			if (da <= 0.0) != (db <= 0.0):
				corners.append(a.lerp(b, da / (da - db)))
			a = b
			da = db
	if deep.is_empty():
		return false
	for idx in range(start_idx, later.size()):
		var next: Dictionary = later[idx]
		var next_at: Vector3 = next["at"]
		var next_normal: Vector3 = next["normal"]
		for v: Vector3 in corners:
			if (v - next_at).dot(next_normal) > 0.0001:
				return false
		var held := false
		for v: Vector3 in deep:
			if (v - next_at).dot(next_normal) < -0.0001:
				held = true
				break
		if not held:
			return false
	return true


static func face_shadow(origin: Vector3, face: Array) -> Array:
	var centre := Vector3.ZERO
	for v: Vector3 in face:
		centre += v
	centre /= face.size()
	var normal: Vector3 = ((face[1] as Vector3) - (face[0] as Vector3)).cross((face[2] as Vector3) - (face[0] as Vector3)).normalized()
	var facing := normal.dot(origin - (face[0] as Vector3))
	if absf(facing) <= 0.0001:
		return []
	if facing < 0.0:
		normal = -normal
	var contact := {"at": face[0], "normal": normal, "terrain": true, "solid": true}
	var planes: Array = []
	for i in face.size():
		normal = ((face[i] as Vector3) - origin).cross((face[posmod(i + 1, face.size())] as Vector3) - origin).normalized()
		if normal.dot(centre - origin) > 0.0:
			normal = -normal
		planes.append({"at": origin, "normal": normal, "terrain": true})
	planes.append(contact)
	return planes


# `given_up` is asked while the search runs. Once it says yes the answer is empty and is not kept: whoever asks next
# searches anew.
static func convex_faces(points: PackedVector3Array, given_up := Callable()) -> Array:
	_convex_lock.lock()
	var faces = _convex_cache.get(points)
	var key_lock: Mutex = null
	if typeof(faces) == TYPE_NIL:
		key_lock = _convex_searching.get(points)
		if not is_instance_valid(key_lock):
			key_lock = Mutex.new()
			_convex_searching[points] = key_lock
	_convex_lock.unlock()
	if typeof(faces) != TYPE_NIL:
		return faces
	key_lock.lock()
	_convex_lock.lock()
	faces = _convex_cache.get(points)
	_convex_lock.unlock()
	if typeof(faces) == TYPE_NIL:
		faces = convex_faces_uncached(points, given_up)
		if given_up.is_valid() and given_up.call():
			key_lock.unlock()
			return []
		_convex_lock.lock()
		_convex_cache[points] = faces
		convex_searches += 1
		if OS.get_thread_caller_id() == OS.get_main_thread_id():
			convex_searches_on_main += 1
		_convex_searching.erase(points)
		_convex_lock.unlock()
	key_lock.unlock()
	return faces


static func convex_kept(points: PackedVector3Array) -> bool:
	_convex_lock.lock()
	var kept := _convex_cache.has(points)
	_convex_lock.unlock()
	return kept


static func convex_faces_uncached(points: PackedVector3Array, given_up := Callable()) -> Array:
	# A list read off a mesh repeats each corner once a triangle, and the search below grows with the
	# fourth power of the count. Repeats add no face: keep each corner once, in first-seen order.
	var once := {}
	for point in points:
		once[point] = true
	points = PackedVector3Array(once.keys())
	var faces: Array = []
	var normals: Array = []
	var offsets: Array = []
	for a in points.size():
		for b in range(a + 1, points.size()):
			if given_up.is_valid() and given_up.call():
				return []
			for c in range(b + 1, points.size()):
				var normal := (points[b] - points[a]).cross(points[c] - points[a]).normalized()
				if normal.length_squared() < 0.001:
					continue
				var low := INF
				var high := -INF
				for v in points:
					var distance := normal.dot(v - points[a])
					low = minf(low, distance)
					high = maxf(high, distance)
					if low < -0.0001 and high > 0.0001:
						break
				if low < -0.0001 and high > 0.0001:
					continue
				if high > 0.0001:
					normal = -normal
				var offset := normal.dot(points[a])
				var duplicate := false
				for i in normals.size():
					if normal.is_equal_approx(normals[i]) and absf(offset - float(offsets[i])) < 0.0001:
						duplicate = true
				if duplicate:
					continue
				normals.append(normal)
				offsets.append(offset)
				var u := (points[b] - points[a]).normalized()
				var v := normal.cross(u)
				var projected := PackedVector2Array()
				for point in points:
					if absf(normal.dot(point) - offset) < 0.0001:
						projected.append(Vector2(u.dot(point - points[a]), v.dot(point - points[a])))
				var boundary := Geometry2D.convex_hull(projected)
				var face: Array = []
				for i in boundary.size() - 1:
					face.append(points[a] + u * boundary[i].x + v * boundary[i].y)
				faces.append(face)
	return faces


static func collider_faces(shape: Shape3D) -> Array:
	if shape is ConvexPolygonShape3D:
		return convex_faces(shape.points)
	if shape is BoxShape3D:
		var key: Vector3 = shape.size
		if _box_faces.has(key):
			return _box_faces[key]
		var h: Vector3 = key * 0.5
		var v000 := Vector3(-h.x, -h.y, -h.z)
		var v001 := Vector3(-h.x, -h.y, h.z)
		var v010 := Vector3(-h.x, h.y, -h.z)
		var v011 := Vector3(-h.x, h.y, h.z)
		var v100 := Vector3(h.x, -h.y, -h.z)
		var v101 := Vector3(h.x, -h.y, h.z)
		var v110 := Vector3(h.x, h.y, -h.z)
		var v111 := Vector3(h.x, h.y, h.z)
		var out: Array = [
			[v001, v111, v101], [v001, v011, v111],
			[v100, v010, v000], [v100, v110, v010],
			[v101, v110, v100], [v101, v111, v110],
			[v000, v011, v001], [v000, v010, v011],
			[v011, v110, v111], [v011, v010, v110],
			[v000, v101, v100], [v000, v001, v101],
		]
		_box_faces[key] = out
		return out
	# A capsule reads as the cylinder around it. The poles that use one have their round ends out of reach.
	if shape is CylinderShape3D or shape is CapsuleShape3D:
		var key := Vector2(shape.radius, shape.height)
		if _cyl_faces.has(key):
			return _cyl_faces[key]
		var r: float = shape.radius
		var hh: float = shape.height * 0.5
		var segs: int = maxi(3, Indicator.SEGMENTS)
		var rim_t: Array = []
		var rim_b: Array = []
		for i in segs:
			var a := TAU * float(i) / float(segs)
			var x := cos(a) * r
			var z := sin(a) * r
			rim_t.append(Vector3(x, hh, z))
			rim_b.append(Vector3(x, -hh, z))
		var out: Array = []
		for i in segs:
			var j: int = (i + 1) % segs
			out.append([rim_b[i], rim_b[j], rim_t[j]])
			out.append([rim_b[i], rim_t[j], rim_t[i]])
		for i in range(1, segs - 1):
			out.append([rim_t[0], rim_t[i], rim_t[i + 1]])
			out.append([rim_b[0], rim_b[i + 1], rim_b[i]])
		_cyl_faces[key] = out
		return out
	if shape is HeightMapShape3D:
		return _heightmap_local_faces(shape as HeightMapShape3D)
	var triangles := PackedVector3Array()
	if shape is SphereShape3D:
		if _sphere_faces.has(shape.radius):
			return _sphere_faces[shape.radius]
		triangles = preload("res://src/movement/rolling_shell.gd").triangles(shape.radius, 2)
	elif shape is ConcavePolygonShape3D:
		triangles = shape.get_faces()
	else:
		push_error("Rivet terrain commitment requires faces for %s" % shape.get_class())
	var faces: Array = []
	for i in range(0, triangles.size(), 3):
		faces.append([triangles[i], triangles[i + 1], triangles[i + 2]])
	if shape is SphereShape3D:
		_sphere_faces[shape.radius] = faces
	return faces


static func _heightmap_local_faces(shape: HeightMapShape3D) -> Array:
	var w: int = shape.map_width
	var d: int = shape.map_depth
	if w < 2 or d < 2:
		return []
	var data: PackedFloat32Array = shape.map_data
	if data.size() < w * d:
		return []
	var ox := -0.5 * float(w - 1)
	var oz := -0.5 * float(d - 1)
	var faces: Array = []
	for j in d - 1:
		var z0 := oz + float(j)
		var z1 := z0 + 1.0
		var row0 := j * w
		var row1 := row0 + w
		for i in w - 1:
			var ha := data[row0 + i]
			var hb := data[row0 + i + 1]
			var hc := data[row1 + i]
			var hd := data[row1 + i + 1]
			if is_nan(ha) or is_nan(hb) or is_nan(hc) or is_nan(hd):
				continue
			var x0 := ox + float(i)
			var x1 := x0 + 1.0
			var va := Vector3(x0, ha, z0)
			var vb := Vector3(x1, hb, z0)
			var vc := Vector3(x0, hc, z1)
			var vd := Vector3(x1, hd, z1)
			faces.append([va, vb, vc])
			faces.append([vb, vd, vc])
	return faces


static func heightmap_faces_in(shape: HeightMapShape3D, xf: Transform3D, query: AABB) -> Array:
	var w: int = shape.map_width
	var d: int = shape.map_depth
	if w < 2 or d < 2 or absf(xf.basis.determinant()) < 1e-12:
		return []
	var data: PackedFloat32Array = shape.map_data
	if data.size() < w * d:
		return []
	var local_box: AABB = xf.affine_inverse() * query
	var ox := -0.5 * float(w - 1)
	var oz := -0.5 * float(d - 1)
	var i0 := maxi(0, floori(local_box.position.x - ox))
	var i1 := mini(w - 2, floori(local_box.end.x - ox))
	var j0 := maxi(0, floori(local_box.position.z - oz))
	var j1 := mini(d - 2, floori(local_box.end.z - oz))
	if i0 > i1 or j0 > j1:
		return []
	var ly0 := local_box.position.y
	var ly1 := local_box.end.y
	var qx0 := query.position.x
	var qy0 := query.position.y
	var qz0 := query.position.z
	var qx1 := query.end.x
	var qy1 := query.end.y
	var qz1 := query.end.z
	var cols := i1 - i0 + 2
	var rows := j1 - j0 + 2
	var verts := PackedVector3Array()
	verts.resize(cols * rows)
	var ok := PackedByteArray()
	ok.resize(cols * rows)
	var lo_h := INF
	var hi_h := -INF
	for r in rows:
		var gj := j0 + r
		var lz := oz + float(gj)
		var src := gj * w + i0
		var dst := r * cols
		for c in cols:
			var h := data[src + c]
			if is_nan(h):
				continue
			ok[dst + c] = 1
			if h < lo_h:
				lo_h = h
			if h > hi_h:
				hi_h = h
			verts[dst + c] = xf * Vector3(ox + float(i0 + c), h, lz)
	if lo_h > ly1 or hi_h < ly0:
		return []
	var faces: Array = []
	for r in rows - 1:
		var row0 := r * cols
		var row1 := row0 + cols
		for c in cols - 1:
			var a := row0 + c
			var b := a + 1
			var cc := row1 + c
			var dd := cc + 1
			if ok[a] == 0 or ok[b] == 0 or ok[cc] == 0 or ok[dd] == 0:
				continue
			var va := verts[a]
			var vb := verts[b]
			var vc := verts[cc]
			var vd := verts[dd]
			if maxf(maxf(va.x, vb.x), vc.x) > qx0 and minf(minf(va.x, vb.x), vc.x) < qx1 \
					and maxf(maxf(va.y, vb.y), vc.y) > qy0 and minf(minf(va.y, vb.y), vc.y) < qy1 \
					and maxf(maxf(va.z, vb.z), vc.z) > qz0 and minf(minf(va.z, vb.z), vc.z) < qz1:
				faces.append([va, vb, vc])
			if maxf(maxf(vb.x, vd.x), vc.x) > qx0 and minf(minf(vb.x, vd.x), vc.x) < qx1 \
					and maxf(maxf(vb.y, vd.y), vc.y) > qy0 and minf(minf(vb.y, vd.y), vc.y) < qy1 \
					and maxf(maxf(vb.z, vd.z), vc.z) > qz0 and minf(minf(vb.z, vd.z), vc.z) < qz1:
				faces.append([vb, vd, vc])
	return faces


func carve(origin: Vector3, cells: Array, shadows: Array, hull: Array, found: Dictionary) -> Array:
	var src: Array = found.get("merged", found["faces"])
	if found.has("unreadable"):
		shade(origin, TerrainFaces.merge(src), cells, shadows, hull)
		return []
	return shade(origin, TerrainFaces.merge(src), cells, shadows, hull)


func shade(origin: Vector3, faces: Array, cells: Array, shadows: Array, hull: Array) -> Array:
	var cut_list := cuts(origin, faces, cells, shadows, hull)
	if cut_list.is_empty():
		return cells
	var lit: Array = []
	for cell in cells:
		lit.append_array(shade_cell(origin, cell_cuts(cut_list, cell), [cell]))
	return lit


static func cuts(origin: Vector3, faces: Array, cells: Array, shadows: Array, hull: Array) -> Array:
	var reach := AABB()
	for i in cells.size():
		reach = cells[i]["bounds"] if i == 0 else reach.merge(cells[i]["bounds"])
	var far := 0.0
	for k in 8:
		far = maxf(far, reach.get_endpoint(k).distance_to(origin))
	var cut_list: Array = []
	for face in faces:
		var shadow := face_shadow(origin, face)
		if shadow.is_empty():
			continue
		shadows.append(shadow)
		var clearance := _clearance(face, shadow)
		var extent := AABB(face[0], Vector3.ZERO)
		for v in face:
			extent = extent.expand(v)
		if clearance < INF and (_box_clears(reach, extent, origin, clearance) or _planes_clear(hull, origin, face, clearance)):
			continue
		var frustum := _frustum(origin, face, far)
		var span := AABB(frustum[0], Vector3.ZERO)
		for point in frustum:
			span = span.expand(point)
		span = span.grow(FRUSTUM_MARGIN)
		if not span.intersects(reach):
			continue
		cut_list.append([face, shadow, clearance, extent, frustum, span])
	return cut_list


static func cell_cuts(cut_list: Array, cell: Dictionary) -> Array:
	var bounds: AABB = cell["bounds"]
	var out: Array = []
	for cut: Array in cut_list:
		if (cut[5] as AABB).intersects(bounds):
			out.append(cut)
	return out


func shade_cell(origin: Vector3, cut_list: Array, parts: Array) -> Array:
	for cut in cut_list:
		shade_work += parts.size()
		var face: Array = cut[0]
		var clearance: float = cut[2]
		var lit: Array = []
		for part in parts:
			if clearance < INF and (_box_clears(part["bounds"], cut[3], origin, clearance) or _planes_clear(part["planes"], origin, face, clearance)):
				lit.append(part)
			elif not (cut[5] as AABB).intersects(part["bounds"]) or _frustum_outside(part["planes"], cut[4]):
				lit.append(part)
			else:
				lit.append_array(subtract_shadow(part, cut[1]))
		parts = lit
	return parts


static func _frustum(origin: Vector3, face: Array, far: float) -> Array:
	var near := INF
	for i in range(1, face.size() - 1):
		near = minf(near, origin.distance_to(closest_triangle(origin, face[0], face[i], face[i + 1])))
	var push := far / maxf(near, 0.000001) * 1.05 + 1.0
	var points: Array = []
	for v in face:
		points.append(v)
		points.append(origin + ((v as Vector3) - origin) * push)
	return points


static func _frustum_outside(planes: Array, frustum: Array) -> bool:
	for plane in planes:
		var at: Vector3 = plane["at"]
		var normal: Vector3 = plane["normal"]
		var outside := true
		for point: Vector3 in frustum:
			if (point - at).dot(normal) < FRUSTUM_MARGIN:
				outside = false
				break
		if outside:
			return true
	return false


static func _clearance(face: Array, shadow: Array) -> float:
	var contact: Vector3 = shadow.back()["normal"]
	var count := face.size()
	var det := INF
	for i in count:
		var before: Vector3 = shadow[posmod(i + count - 1, count)]["normal"]
		var after: Vector3 = shadow[i]["normal"]
		det = minf(det, absf(contact.dot(before.cross(after))))
	return CLEAR_MARGIN + 3.0 * SLACK / det if det >= MIN_DET else INF


static func _plane_clears(at: Vector3, normal: Vector3, origin: Vector3, face: Array, clearance: float) -> bool:
	for v: Vector3 in face:
		if (v - at).dot(normal) < clearance or (v - origin).dot(normal) < 0.0:
			return false
	return true


static func _planes_clear(planes: Array, origin: Vector3, face: Array, clearance: float) -> bool:
	for plane in planes:
		if _plane_clears(plane["at"], plane["normal"], origin, face, clearance):
			return true
	return false


static func _box_clears(box: AABB, extent: AABB, origin: Vector3, clearance: float) -> bool:
	var low := box.position
	var high := box.end
	var near := extent.position
	var far := extent.end
	return near.x >= maxf(high.x + clearance, origin.x) or far.x <= minf(low.x - clearance, origin.x) \
		or near.y >= maxf(high.y + clearance, origin.y) or far.y <= minf(low.y - clearance, origin.y) \
		or near.z >= maxf(high.z + clearance, origin.z) or far.z <= minf(low.z - clearance, origin.z)
