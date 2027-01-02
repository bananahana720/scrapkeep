extends RefCounted

# Coloured blocks with chamfered edges, collected into one mesh. Every face looks away from a point inside its block.

var tool := SurfaceTool.new()


func _init() -> void:
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)


func commit() -> ArrayMesh:
	tool.index()
	return tool.commit()


func tri(a: Vector3, b: Vector3, c: Vector3, inside: Vector3, color: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.0000001:
		return
	n = n.normalized()
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		var swap := b
		b = c
		c = swap
		n = -n
	tool.set_color(color)
	tool.set_normal(n)
	# Godot fronts clockwise winding (a, c, b).
	tool.add_vertex(a)
	tool.add_vertex(c)
	tool.add_vertex(b)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3, color: Color) -> void:
	tri(a, b, c, inside, color)
	tri(a, c, d, inside, color)


func box(centre: Vector3, half: Vector3, color: Color) -> void:
	chamfered(centre, half, 0.0, color)


func chamfered(centre: Vector3, half: Vector3, bevel: float, color: Color, xf: Transform3D = Transform3D.IDENTITY) -> void:
	var inside := xf * centre
	var bv := minf(bevel, minf(half.x, minf(half.y, half.z)) * 0.45)
	var strip := Color(color.r * 0.93, color.g * 0.93, color.b * 0.93, 1.0)
	var facet := Color(color.r * 0.87, color.g * 0.87, color.b * 0.87, 1.0)
	for axis in 3:
		for sign_a: float in [-1.0, 1.0]:
			var pts: Array[Vector3] = []
			for corner: Vector3 in [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1)]:
				pts.append(xf * (centre + _face_point(half, bv, axis, sign_a, _on_face(corner, axis))))
			quad(pts[0], pts[1], pts[2], pts[3], inside, color)
	if bv <= 0.0:
		return
	for c_axis in 3:
		var a_axis := (c_axis + 1) % 3
		var b_axis := (c_axis + 2) % 3
		for sa: float in [-1.0, 1.0]:
			for sb: float in [-1.0, 1.0]:
				var p: Array[Vector3] = []
				for sc: float in [-1.0, 1.0]:
					p.append(xf * (centre + _face_point(half, bv, a_axis, sa, _axis_vec(a_axis, sa, b_axis, sb, c_axis, sc))))
				for sc: float in [1.0, -1.0]:
					p.append(xf * (centre + _face_point(half, bv, b_axis, sb, _axis_vec(a_axis, sa, b_axis, sb, c_axis, sc))))
				quad(p[0], p[1], p[2], p[3], inside, strip)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var corner := Vector3(sx, sy, sz)
				tri(xf * (centre + _face_point(half, bv, 0, sx, corner)), xf * (centre + _face_point(half, bv, 1, sy, corner)),
					xf * (centre + _face_point(half, bv, 2, sz, corner)), inside, facet)


static func _on_face(corner: Vector3, axis: int) -> Vector3:
	match axis:
		0:
			return Vector3(1.0, corner.x, corner.y)
		1:
			return Vector3(corner.x, 1.0, corner.y)
	return Vector3(corner.x, corner.y, 1.0)


static func _axis_vec(a_axis: int, sa: float, b_axis: int, sb: float, c_axis: int, sc: float) -> Vector3:
	var v := Vector3.ZERO
	v[a_axis] = sa
	v[b_axis] = sb
	v[c_axis] = sc
	return v


static func _face_point(half: Vector3, bv: float, axis: int, sign_a: float, s: Vector3) -> Vector3:
	var p := Vector3.ZERO
	for k in 3:
		if k == axis:
			p[k] = sign_a * half[k]
		else:
			p[k] = s[k] * (half[k] - bv)
	return p


func tilted_box(centre: Vector3, half: Vector3, basis: Basis, color: Color) -> void:
	chamfered(Vector3.ZERO, half, 0.0, color, Transform3D(basis, centre))


func frustum(centre: Vector3, bottom: Vector2, top: Vector2, height: float, color: Color) -> void:
	var y0 := -height * 0.5
	var y1 := height * 0.5
	var pts: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		pts.append(centre + Vector3(corner.x * bottom.x, y0, corner.y * bottom.y))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		pts.append(centre + Vector3(corner.x * top.x, y1, corner.y * top.y))
	hull(pts, color)


func hull(p: Array[Vector3], color: Color) -> void:
	var inside := Vector3.ZERO
	for v: Vector3 in p:
		inside += v
	inside /= float(p.size())
	quad(p[0], p[1], p[2], p[3], inside, color)
	quad(p[4], p[5], p[6], p[7], inside, color)
	for i in 4:
		var j := (i + 1) % 4
		quad(p[i], p[j], p[j + 4], p[i + 4], inside, color)
