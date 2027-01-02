class_name HeroKitbashSculptor
extends RefCounted

const FOOT_GRIME_HEIGHT_M := 0.52
const FOOT_GRIME_STRENGTH := 0.86



class KitbashCanvas extends RefCounted:
	var _tools: Dictionary = {}
	var _order: Array[String] = []
	var ground_foot_grime := true

	func _tool_for(slot: String) -> SurfaceTool:
		if not _tools.has(slot):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[slot] = st
			_order.append(slot)
		return _tools[slot]

	func _apply_foot_grime(pos: Vector3, color: Color) -> Color:
		if not ground_foot_grime or color.b > 0.5:
			return color
		if pos.y < FOOT_GRIME_HEIGHT_M:
			var t := clampf(1.0 - maxf(pos.y, 0.0) / FOOT_GRIME_HEIGHT_M, 0.0, 1.0)
			var grime := maxf(color.g, t * t * FOOT_GRIME_STRENGTH)
			return Color(color.r, grime, color.b, color.a)
		return color

	func add_tri(
		slot: String,
		p0: Vector3,
		p1: Vector3,
		p2: Vector3,
		expected_normal: Vector3,
		uv0: Vector2,
		uv1: Vector2,
		uv2: Vector2,
		c0: Color,
		c1: Color,
		c2: Color,
		n0: Vector3 = Vector3.ZERO,
		n1: Vector3 = Vector3.ZERO,
		n2: Vector3 = Vector3.ZERO
	) -> void:
		var geo := (p2 - p0).cross(p1 - p0)
		if geo.length_squared() < 1e-12:
			return
		var target := expected_normal.normalized() if expected_normal.length_squared() > 1e-12 else geo.normalized()
		var a := p0
		var b := p1
		var c := p2
		var uva := uv0
		var uvb := uv1
		var uvc := uv2
		var ca := _apply_foot_grime(a, c0)
		var cb := _apply_foot_grime(b, c1)
		var cc := _apply_foot_grime(c, c2)
		var na := n0.normalized() if n0.length_squared() > 1e-12 else target
		var nb := n1.normalized() if n1.length_squared() > 1e-12 else target
		var nc := n2.normalized() if n2.length_squared() > 1e-12 else target
		if geo.dot(target) < 0.0:
			var tp := b
			b = c
			c = tp
			var tuv := uvb
			uvb = uvc
			uvc = tuv
			var tc := cb
			cb = cc
			cc = tc
			var tn := nb
			nb = nc
			nc = tn
		var st := _tool_for(slot)
		st.set_normal(na)
		st.set_uv(uva)
		st.set_color(ca)
		st.add_vertex(a)
		st.set_normal(nb)
		st.set_uv(uvb)
		st.set_color(cb)
		st.add_vertex(b)
		st.set_normal(nc)
		st.set_uv(uvc)
		st.set_color(cc)
		st.add_vertex(c)

	func add_quad(
		slot: String,
		p0: Vector3,
		p1: Vector3,
		p2: Vector3,
		p3: Vector3,
		outward: Vector3,
		c0: Color,
		c1: Color,
		c2: Color,
		c3: Color,
		n0: Vector3 = Vector3.ZERO,
		n1: Vector3 = Vector3.ZERO,
		n2: Vector3 = Vector3.ZERO,
		n3: Vector3 = Vector3.ZERO
	) -> void:
		var u_axis := (p1 - p0)
		var u_len := u_axis.length()
		if u_len < 1e-6:
			u_axis = Vector3.RIGHT
		else:
			u_axis /= u_len
		var n := outward.normalized() if outward.length_squared() > 1e-12 else (p3 - p0).cross(p1 - p0).normalized()
		var v_axis := n.cross(u_axis)
		if v_axis.length_squared() < 1e-12:
			v_axis = Vector3.UP
		else:
			v_axis = v_axis.normalized()
		var uv0 := Vector2(p0.dot(u_axis), p0.dot(v_axis))
		var uv1 := Vector2(p1.dot(u_axis), p1.dot(v_axis))
		var uv2 := Vector2(p2.dot(u_axis), p2.dot(v_axis))
		var uv3 := Vector2(p3.dot(u_axis), p3.dot(v_axis))
		add_tri(slot, p0, p1, p2, n, uv0, uv1, uv2, c0, c1, c2, n0, n1, n2)
		add_tri(slot, p0, p2, p3, n, uv0, uv2, uv3, c0, c2, c3, n0, n2, n3)

	func commit(hero_meta: Dictionary = {}) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for slot in _order:
			var st: SurfaceTool = _tools[slot]
			st.index()
			st.generate_tangents()
			var idx := mesh.get_surface_count()
			st.commit(mesh)
			mesh.surface_set_name(idx, slot)
		for key in hero_meta:
			mesh.set_meta(key, hero_meta[key])
		return mesh


static func create_canvas() -> KitbashCanvas:
	return KitbashCanvas.new()



static func _vc(wear: float, grime: float, emissive: float = 0.0) -> Color:
	return Color(clampf(wear, 0.0, 1.0), clampf(grime, 0.0, 1.0), clampf(emissive, 0.0, 1.0), 1.0)


static func _frame_from_dir(dir: Vector3) -> Basis:
	var y_axis := dir.normalized()
	var ref := Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis := ref.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)


static func add_chamfered_plate(
	canvas: KitbashCanvas,
	slot: String,
	xform: Transform3D,
	size: Vector3,
	bevel: float = 0.04,
	base_wear: float = 0.09,
	base_grime: float = 0.10,
	emissive: float = 0.0,
	edge_wear: float = 0.88
) -> void:
	var hx := maxf(size.x * 0.5, 0.004)
	var hy := maxf(size.y * 0.5, 0.004)
	var hz := maxf(size.z * 0.5, 0.004)
	var b := clampf(bevel, 0.002, minf(minf(hx, hy), hz) * 0.42)
	var ix := hx - b
	var iy := hy - b
	var iz := hz - b
	var c_flat := _vc(base_wear, base_grime, emissive)
	var edge_g := base_grime * 0.88 if base_grime > 0.5 else minf(base_grime * 0.65, 0.12)
	var c_edge := _vc(edge_wear if emissive < 0.5 else 0.35, edge_g, emissive)
	var c_bot := _vc(base_wear, maxf(base_grime, 0.62), emissive)

	var px0 := xform * Vector3(hx, iy, iz)
	var px1 := xform * Vector3(hx, iy, -iz)
	var px2 := xform * Vector3(hx, -iy, -iz)
	var px3 := xform * Vector3(hx, -iy, iz)

	var nx0 := xform * Vector3(-hx, iy, -iz)
	var nx1 := xform * Vector3(-hx, iy, iz)
	var nx2 := xform * Vector3(-hx, -iy, iz)
	var nx3 := xform * Vector3(-hx, -iy, -iz)

	var py0 := xform * Vector3(-ix, hy, -iz)
	var py1 := xform * Vector3(ix, hy, -iz)
	var py2 := xform * Vector3(ix, hy, iz)
	var py3 := xform * Vector3(-ix, hy, iz)

	var ny0 := xform * Vector3(-ix, -hy, iz)
	var ny1 := xform * Vector3(ix, -hy, iz)
	var ny2 := xform * Vector3(ix, -hy, -iz)
	var ny3 := xform * Vector3(-ix, -hy, -iz)

	var pz0 := xform * Vector3(-ix, iy, hz)
	var pz1 := xform * Vector3(ix, iy, hz)
	var pz2 := xform * Vector3(ix, -iy, hz)
	var pz3 := xform * Vector3(-ix, -iy, hz)

	var nz0 := xform * Vector3(ix, iy, -hz)
	var nz1 := xform * Vector3(-ix, iy, -hz)
	var nz2 := xform * Vector3(-ix, -iy, -hz)
	var nz3 := xform * Vector3(ix, -iy, -hz)

	var rx := (xform.basis * Vector3.RIGHT).normalized()
	var ry := (xform.basis * Vector3.UP).normalized()
	var rz := (xform.basis * Vector3.BACK).normalized()

	canvas.add_quad(slot, px0, px1, px2, px3, rx, c_flat, c_flat, c_flat, c_flat)
	canvas.add_quad(slot, nx0, nx1, nx2, nx3, -rx, c_flat, c_flat, c_flat, c_flat)
	canvas.add_quad(slot, py0, py1, py2, py3, ry, c_flat, c_flat, c_flat, c_flat)
	canvas.add_quad(slot, ny0, ny1, ny2, ny3, -ry, c_bot, c_bot, c_bot, c_bot)
	canvas.add_quad(slot, pz0, pz1, pz2, pz3, rz, c_flat, c_flat, c_flat, c_flat)
	canvas.add_quad(slot, nz0, nz1, nz2, nz3, -rz, c_flat, c_flat, c_flat, c_flat)

	canvas.add_quad(slot, py1, py2, px0, px1, (ry + rx).normalized(), c_edge, c_edge, c_edge, c_edge)
	canvas.add_quad(slot, py3, py0, nx0, nx1, (ry - rx).normalized(), c_edge, c_edge, c_edge, c_edge)
	canvas.add_quad(slot, py2, py3, pz0, pz1, (ry + rz).normalized(), c_edge, c_edge, c_edge, c_edge)
	canvas.add_quad(slot, py0, py1, nz0, nz1, (ry - rz).normalized(), c_edge, c_edge, c_edge, c_edge)

	canvas.add_quad(slot, px2, px3, ny1, ny2, (rx - ry).normalized(), c_edge, c_edge, c_edge, c_edge)
	canvas.add_quad(slot, nx2, nx3, ny3, ny0, (-rx - ry).normalized(), c_edge, c_edge, c_edge, c_edge)
	canvas.add_quad(slot, pz3, pz2, ny1, ny0, (rz - ry).normalized(), c_edge, c_edge, c_edge, c_edge)
	canvas.add_quad(slot, nz3, nz2, ny3, ny2, (-rz - ry).normalized(), c_edge, c_edge, c_edge, c_edge)

	canvas.add_quad(slot, pz1, px0, px3, pz2, (rx + rz).normalized(), c_edge, c_edge, c_edge, c_edge)
	canvas.add_quad(slot, nx1, pz0, pz3, nx2, (-rx + rz).normalized(), c_edge, c_edge, c_edge, c_edge)
	canvas.add_quad(slot, px1, nz0, nz3, px2, (rx - rz).normalized(), c_edge, c_edge, c_edge, c_edge)
	canvas.add_quad(slot, nz1, nx0, nx3, nz2, (-rx - rz).normalized(), c_edge, c_edge, c_edge, c_edge)

	var c_cnr := _vc(minf(edge_wear + 0.07, 1.0) if emissive < 0.5 else 0.35, edge_g, emissive)
	var corners := [
		[py2, px0, pz1, rx + ry + rz],
		[py3, pz0, nx1, -rx + ry + rz],
		[py1, nz0, px1, rx + ry - rz],
		[py0, nx0, nz1, -rx + ry - rz],
		[ny1, pz2, px3, rx - ry + rz],
		[ny0, nx2, pz3, -rx - ry + rz],
		[ny2, px2, nz3, rx - ry - rz],
		[ny3, nz2, nx3, -rx - ry - rz],
	]
	for item in corners:
		var a: Vector3 = item[0]
		var bv: Vector3 = item[1]
		var cv: Vector3 = item[2]
		var n: Vector3 = (item[3] as Vector3).normalized()
		canvas.add_tri(slot, a, bv, cv, n, Vector2(0, 0), Vector2(0.1, 0), Vector2(0.05, 0.1), c_cnr, c_cnr, c_cnr)


static func add_chamfered_prism(
	canvas: KitbashCanvas,
	slot: String,
	xform: Transform3D,
	sides: int,
	r_bot: float,
	r_top: float,
	height: float,
	bevel_h: float = 0.05,
	bevel_r: float = 0.05,
	base_wear: float = 0.10,
	base_grime: float = 0.11,
	emissive: float = 0.0,
	phase_angle: float = 0.0,
	edge_wear: float = 0.88
) -> void:
	var n_sides := maxi(sides, 3)
	var hy := maxf(height * 0.5, 0.005)
	var bh := clampf(bevel_h, 0.002, hy * 0.45)
	var rb := maxf(r_bot, 0.006)
	var rt := maxf(r_top, 0.006)
	var br_bot := clampf(bevel_r, 0.002, rb * 0.42)
	var br_top := clampf(bevel_r, 0.002, rt * 0.42)

	var rings := [
		{"y": -hy, "r": rb - br_bot, "c": _vc(base_wear, maxf(base_grime, 0.72), emissive)},
		{"y": -hy + bh, "r": rb, "c": _vc(edge_wear if emissive < 0.5 else 0.35, maxf(base_grime, 0.45), emissive)},
		{"y": hy - bh, "r": rt, "c": _vc(edge_wear if emissive < 0.5 else 0.35, minf(base_grime, 0.14), emissive)},
		{"y": hy, "r": rt - br_top, "c": _vc(base_wear, minf(base_grime, 0.12), emissive)},
	]

	var pts: Array = []
	for ring in rings:
		var row: Array[Vector3] = []
		for i in n_sides:
			var ang := phase_angle + TAU * float(i) / float(n_sides)
			row.append(xform * Vector3(cos(ang) * float(ring.r), float(ring.y), sin(ang) * float(ring.r)))
		pts.append(row)

	var center := xform * Vector3.ZERO
	var up := (xform.basis * Vector3.UP).normalized()
	var top_center := xform * Vector3(0.0, hy, 0.0)
	var bot_center := xform * Vector3(0.0, -hy, 0.0)
	var c_flat_top := _vc(base_wear, minf(base_grime, 0.12), emissive)
	var c_flat_bot := _vc(base_wear, maxf(base_grime, 0.76), emissive)
	var c_side_mid := _vc(base_wear, base_grime, emissive)

	for i in n_sides:
		var ni := (i + 1) % n_sides
		var mid_ang := phase_angle + TAU * (float(i) + 0.5) / float(n_sides)
		var local_radial := Vector3(cos(mid_ang), 0.0, sin(mid_ang))
		var world_radial := (xform.basis * local_radial).normalized()

		var n_bot_bev := (world_radial - up * 0.65).normalized()
		canvas.add_quad(
			slot, pts[0][i], pts[0][ni], pts[1][ni], pts[1][i], n_bot_bev,
			rings[0].c, rings[0].c, rings[1].c, rings[1].c
		)
		var slope_y := (rb - rt) / maxf(height - 2.0 * bh, 0.01)
		var n_wall := (xform.basis * Vector3(local_radial.x, slope_y, local_radial.z)).normalized()
		canvas.add_quad(
			slot, pts[1][i], pts[1][ni], pts[2][ni], pts[2][i], n_wall,
			c_side_mid, c_side_mid, c_side_mid, c_side_mid
		)
		var n_top_bev := (world_radial + up * 0.65).normalized()
		var c_bev := _vc(edge_wear if emissive < 0.5 else 0.35, minf(base_grime * 0.6, 0.12), emissive)
		canvas.add_quad(
			slot, pts[2][i], pts[2][ni], pts[3][ni], pts[3][i], n_top_bev,
			c_bev, c_bev, c_bev, c_bev
		)
		canvas.add_tri(
			slot, top_center, pts[3][i], pts[3][ni], up,
			Vector2(0.5, 0.5),
			Vector2(0.5 + 0.5 * cos(mid_ang), 0.5 + 0.5 * sin(mid_ang)),
			Vector2(0.5 + 0.5 * cos(mid_ang + TAU / float(n_sides)), 0.5 + 0.5 * sin(mid_ang + TAU / float(n_sides))),
			c_flat_top, c_flat_top, c_flat_top
		)
		var bot_out := (bot_center - center).normalized()
		if bot_out.length_squared() < 1e-6:
			bot_out = -up
		canvas.add_tri(
			slot, bot_center, pts[0][ni], pts[0][i], bot_out,
			Vector2(0.5, 0.5),
			Vector2(0.5 + 0.5 * cos(mid_ang), 0.5 + 0.5 * sin(mid_ang)),
			Vector2(0.5 + 0.5 * cos(mid_ang + TAU / float(n_sides)), 0.5 + 0.5 * sin(mid_ang + TAU / float(n_sides))),
			c_flat_bot, c_flat_bot, c_flat_bot
		)


static func add_rivet_strip(
	canvas: KitbashCanvas,
	slot: String,
	p_start: Vector3,
	p_end: Vector3,
	outward_normal: Vector3,
	count: int,
	rivet_radius: float = 0.04,
	rivet_height: float = 0.032
) -> void:
	var n := maxi(count, 1)
	var out_n := outward_normal.normalized()
	var basis := _frame_from_dir(out_n)
	for i in n:
		var t := 0.5 if n == 1 else float(i) / float(n - 1)
		var pos := p_start.lerp(p_end, t)
		var washer_xf := Transform3D(basis, pos + out_n * (rivet_height * 0.18))
		add_chamfered_prism(
			canvas, slot, washer_xf, 6,
			rivet_radius * 1.28, rivet_radius * 1.22, rivet_height * 0.36,
			rivet_height * 0.1, rivet_radius * 0.12,
			0.14, 0.86, 0.0, 0.0, 0.52
		)
		var head_xf := Transform3D(basis, pos + out_n * (rivet_height * 0.62))
		add_chamfered_prism(
			canvas, slot, head_xf, 6,
			rivet_radius, rivet_radius * 0.88, rivet_height * 0.75,
			rivet_height * 0.22, rivet_radius * 0.22,
			0.45, 0.22, 0.0, 0.0, 0.94
		)
