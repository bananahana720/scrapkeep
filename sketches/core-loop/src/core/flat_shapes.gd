extends RefCounted

# Boxes, cylinders and rings with flat faces, for machine parts made in code. Bevelled ones: craft_prop_meshes.gd.


static func mesh(cache: Dictionary, key: String, builder: Callable) -> ArrayMesh:
	if cache.has(key):
		return cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_normals()
	st.generate_tangents()
	var made := st.commit()
	cache[key] = made
	return made


static func box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	_quad(st, center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z))
	_quad(st, center + Vector3(h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, h.y, -h.z), center + Vector3(h.x, h.y, -h.z))
	_quad(st, center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(h.x, h.y, h.z))
	_quad(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, h.z), center + Vector3(-h.x, h.y, h.z), center + Vector3(-h.x, h.y, -h.z))
	_quad(st, center + Vector3(-h.x, h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z))
	_quad(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(-h.x, -h.y, h.z))


static func cylinder(st: SurfaceTool, center: Vector3, r_bot: float, r_top: float, height: float, segs: int) -> void:
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := center + Vector3(cos(a0) * r_bot, -hh, sin(a0) * r_bot)
		var b1 := center + Vector3(cos(a1) * r_bot, -hh, sin(a1) * r_bot)
		var t1 := center + Vector3(cos(a1) * r_top, hh, sin(a1) * r_top)
		var t0 := center + Vector3(cos(a0) * r_top, hh, sin(a0) * r_top)
		_quad(st, b0, b1, t1, t0)
		_tri(st, center + Vector3(0.0, hh, 0.0), t0, t1)
		_tri(st, center + Vector3(0.0, -hh, 0.0), b1, b0)


static func ring(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, height: float, segs: int) -> void:
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var ti0 := center + Vector3(c0 * r_in, hh, s0 * r_in)
		var to0 := center + Vector3(c0 * r_out, hh, s0 * r_out)
		var ti1 := center + Vector3(c1 * r_in, hh, s1 * r_in)
		var to1 := center + Vector3(c1 * r_out, hh, s1 * r_out)
		var bi0 := center + Vector3(c0 * r_in, -hh, s0 * r_in)
		var bo0 := center + Vector3(c0 * r_out, -hh, s0 * r_out)
		var bi1 := center + Vector3(c1 * r_in, -hh, s1 * r_in)
		var bo1 := center + Vector3(c1 * r_out, -hh, s1 * r_out)
		_quad(st, ti0, to0, to1, ti1)
		_quad(st, bo0, bi0, bi1, bo1)
		_quad(st, to0, bo0, bo1, to1)
		_quad(st, bi0, ti0, ti1, bi1)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(st, a, b, c)
	_tri(st, a, c, d)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for v: Vector3 in [a, b, c]:
		st.set_uv(Vector2(v.x, v.y))
		st.add_vertex(v)
