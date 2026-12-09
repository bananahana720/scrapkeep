extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")

const FLASH_ALPHA_SHARE := 0.35
const FLASH_SPIKE_SHARE := 0.30
const IRON_VC := Color(0.18, 0.20, 0.22, 1.0)
const TRIM_VC := Color(0.56, 0.58, 0.60, 1.0)
const CREST_VC := Color(1.0, 1.0, 1.0, 1.0)


static func reset_for_tests() -> void:
	pass


static func _spike(rest: float, peak: float, flash_guarded: bool) -> float:
	return lerpf(rest, peak, FLASH_SPIKE_SHARE) if flash_guarded else peak


static func _alpha(value: float, flash_guarded: bool) -> float:
	return value * FLASH_ALPHA_SHARE if flash_guarded else value

const IDS := ["stamp", "rail", "rearblast"]
const SPATIAL_IDS := ["arc_fence", "slag_wake"]
const ALL_IDS := ["stamp", "rail", "rearblast", "arc_fence", "slag_wake"]
const PLATED := "plated"
const NORMAL_MIN_STAGE := 2
const NORMAL_MIN_TIME := 45.0
const ROWS := {
	"stamp": {"name": "Target-stamp Fast Plated Brute", "behaviour": "target_stamp", "stat": "walk_speed",
		"stats": {"walk_speed": [3.8, 4.4, 5.0]}, "cap": 5.0,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "klaxon",
		"radius": 2.8, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.HAZARD},
	"rail": {"name": "Rail-strike Quick-rest Plated Brute", "behaviour": "rail_strike", "stat": "rest_seconds",
		"stats": {"rest_seconds": [2.4, 2.1, 1.8]}, "cap": 2.4,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.7, "mechanic_tag": "build_riser",
		"length": 14.0, "width": 2.4, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.BRASS},
	"rearblast": {"name": "Rear-blast Heavy-shove Plated Brute", "behaviour": "rear_blast", "stat": "slam_shove",
		"stats": {"slam_shove": [11.0, 13.0, 15.0]}, "cap": 15.0,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.9, "mechanic_tag": "shatter",
		"radius": 4.0, "offset": 5.0, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.COPPER},
}
const SPATIAL_ROWS := {
	"arc_fence": {"name": "Arc-fence Spatial Plated Brute", "behaviour": "arc_fence", "stat": "walk_speed",
		"stats": {"walk_speed": [3.6, 4.0, 4.4]}, "cap": 4.4,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.75, "mechanic_tag": "zap_hum",
		"length": 12.0, "width": 2.6, "reach": 2.4, "damage": 10.0, "spatial": true, "cue_color": Palette.ARC},
	"slag_wake": {"name": "Slag-wake Spatial Plated Brute", "behaviour": "slag_wake", "stat": "slam_shove",
		"stats": {"slam_shove": [10.5, 12.0, 13.5]}, "cap": 13.5,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "chunk_low",
		"radius": 3.6, "offset": 3.8, "reach": 2.2, "damage": 10.0, "spatial": true, "cue_color": Palette.AMBER},
}


static func row(id: String) -> Dictionary:
	if ROWS.has(id):
		return ROWS[id]
	return SPATIAL_ROWS.get(id, {})


static func all_rows() -> Dictionary:
	var out := ROWS.duplicate()
	out.merge(SPATIAL_ROWS, true)
	return out


static func for_arrival(serial: int) -> String:
	return ALL_IDS[posmod(serial, ALL_IDS.size())]


static func is_spatial(id: String) -> bool:
	return bool(row(id).get("spatial", false))


static func cue_color(id: String) -> Color:
	return row(id).get("cue_color", Palette.HAZARD)


static func normal_eligible(stage_num: int, elapsed: float) -> bool:
	return stage_num >= NORMAL_MIN_STAGE or elapsed >= NORMAL_MIN_TIME


static func rank_energy(tier: int) -> float:
	var t := clampi(tier, 1, 3)
	return lerpf(1.4, 2.8, float(t - 1) / 2.0)


static func add_blade(st: SurfaceTool, base: Vector3, tip: Vector3, half_w: float, half_d: float) -> void:
	var axis := (tip - base).normalized()
	var up := Vector3.UP if absf(axis.y) < 0.92 else Vector3.RIGHT
	var u := axis.cross(up).normalized() * half_w
	var v := axis.cross(u).normalized() * half_d
	var ring := [base + u, base + v, base - u, base - v]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		var n := (b - a).cross(tip - a).normalized()
		for p in [a, b, tip]:
			st.set_normal(n)
			st.add_vertex(p)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	var pts := [a, b, c, a, c, d]
	var uvs := [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
	for idx in 6:
		st.set_normal(n)
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])


static func bevel_box(size: Vector3, bevel := 0.04) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.35)
	var xi := maxf(0.001, h.x - b)
	var yi := maxf(0.001, h.y - b)
	var zi := maxf(0.001, h.z - b)
	_quad(st, Vector3(-xi, -yi, h.z), Vector3(xi, -yi, h.z), Vector3(xi, yi, h.z), Vector3(-xi, yi, h.z), Vector3.BACK)
	_quad(st, Vector3(xi, -yi, -h.z), Vector3(-xi, -yi, -h.z), Vector3(-xi, yi, -h.z), Vector3(xi, yi, -h.z), Vector3.FORWARD)
	_quad(st, Vector3(h.x, -yi, zi), Vector3(h.x, -yi, -zi), Vector3(h.x, yi, -zi), Vector3(h.x, yi, zi), Vector3.RIGHT)
	_quad(st, Vector3(-h.x, -yi, -zi), Vector3(-h.x, -yi, zi), Vector3(-h.x, yi, zi), Vector3(-h.x, yi, -zi), Vector3.LEFT)
	_quad(st, Vector3(-xi, h.y, zi), Vector3(xi, h.y, zi), Vector3(xi, h.y, -zi), Vector3(-xi, h.y, -zi), Vector3.UP)
	_quad(st, Vector3(-xi, -h.y, -zi), Vector3(xi, -h.y, -zi), Vector3(xi, -h.y, zi), Vector3(-xi, -h.y, zi), Vector3.DOWN)
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var n := Vector3(0.0, sy, sz).normalized()
			_quad(st, Vector3(-xi, sy * h.y, sz * zi), Vector3(xi, sy * h.y, sz * zi),
				Vector3(xi, sy * yi, sz * h.z), Vector3(-xi, sy * yi, sz * h.z), n)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var n := Vector3(sx, sy, 0.0).normalized()
			_quad(st, Vector3(sx * xi, sy * h.y, -zi), Vector3(sx * xi, sy * h.y, zi),
				Vector3(sx * h.x, sy * yi, zi), Vector3(sx * h.x, sy * yi, -zi), n)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var n := Vector3(sx, 0.0, sz).normalized()
			_quad(st, Vector3(sx * h.x, -yi, sz * zi), Vector3(sx * h.x, yi, sz * zi),
				Vector3(sx * xi, yi, sz * h.z), Vector3(sx * xi, -yi, sz * h.z), n)
	return st.commit()


static func lathe_mesh(rings: Array, segs := 12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var mid := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		for r in rings.size() - 1:
			var y0: float = rings[r][0]
			var r0: float = rings[r][1]
			var y1: float = rings[r + 1][0]
			var r1: float = rings[r + 1][1]
			var p00 := Vector3(c0 * r0, y0, s0 * r0)
			var p10 := Vector3(c1 * r0, y0, s1 * r0)
			var p11 := Vector3(c1 * r1, y1, s1 * r1)
			var p01 := Vector3(c0 * r1, y1, s0 * r1)
			var n := (mid * (y1 - y0) + Vector3.UP * (r0 - r1)).normalized()
			if r0 > 0.0005:
				for p in [p00, p10, p11]:
					st.set_normal(n)
					st.add_vertex(p)
			if r1 > 0.0005:
				for p in [p00, p11, p01]:
					st.set_normal(n)
					st.add_vertex(p)
	return st.commit()


static func bevel_cyl(r_bot: float, r_top: float, height: float, segs := 12) -> ArrayMesh:
	var hh := height * 0.5
	var b := minf(0.03, minf(hh * 0.35, minf(r_bot, r_top) * 0.3))
	return lathe_mesh([
		[-hh, 0.0],
		[-hh, maxf(0.002, r_bot - b)],
		[-hh + b, r_bot],
		[hh - b, r_top],
		[hh, maxf(0.002, r_top - b)],
		[hh, 0.0],
	], segs)


static func bevel_ring(radius: float, height: float, thickness := 0.08, segs := 18) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in := maxf(0.04, radius - thickness * 0.5)
	var r_out := radius + thickness * 0.5
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var n_out := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		_quad(st, Vector3(c0 * r_out, -hh, s0 * r_out), Vector3(c1 * r_out, -hh, s1 * r_out),
			Vector3(c1 * r_out, hh, s1 * r_out), Vector3(c0 * r_out, hh, s0 * r_out), n_out)
		_quad(st, Vector3(c1 * r_in, -hh, s1 * r_in), Vector3(c0 * r_in, -hh, s0 * r_in),
			Vector3(c0 * r_in, hh, s0 * r_in), Vector3(c1 * r_in, hh, s1 * r_in), -n_out)
		_quad(st, Vector3(c0 * r_in, hh, s0 * r_in), Vector3(c0 * r_out, hh, s0 * r_out),
			Vector3(c1 * r_out, hh, s1 * r_out), Vector3(c1 * r_in, hh, s1 * r_in), Vector3.UP)
		_quad(st, Vector3(c0 * r_out, -hh, s0 * r_out), Vector3(c0 * r_in, -hh, s0 * r_in),
			Vector3(c1 * r_in, -hh, s1 * r_in), Vector3(c1 * r_out, -hh, s1 * r_out), Vector3.DOWN)
	return st.commit()


static func _col_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	# Godot SurfaceTool PRIMITIVE_TRIANGLES front face is CLOCKWISE viewed from +n,
	# i.e. (v1 - v0).cross(v2 - v0).dot(n) < 0. Auto-orient every quad outward!
	var ccw := (b - a).cross(c - a).dot(n) > 0.0
	var pts := [a, d, c, a, c, b] if ccw else [a, b, c, a, c, d]
	var uvs := [Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0)] if ccw \
		else [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
	for idx in 6:
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])


static func _add_blade_col(st: SurfaceTool, base: Vector3, tip: Vector3, half_w: float, half_d: float, col: Color) -> void:
	var axis := (tip - base).normalized()
	var up := Vector3.UP if absf(axis.y) < 0.92 else Vector3.RIGHT
	var u := axis.cross(up).normalized() * half_w
	var v := axis.cross(u).normalized() * half_d
	var ring := [base + u, base + v, base - u, base - v]
	var center := (base + tip) * 0.5
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		var face_mid := (a + b + tip) / 3.0
		var raw_n := (b - a).cross(tip - a)
		if raw_n.length_squared() < 1e-8:
			continue
		var n := raw_n.normalized()
		if n.dot(face_mid - center) < 0.0:
			n = -n
		var ccw := (b - a).cross(tip - a).dot(n) > 0.0
		var pts := [a, tip, b] if ccw else [a, b, tip]
		var uvs := [Vector2(0.0, 0.0), Vector2(0.5, 1.0), Vector2(1.0, 0.0)] if ccw else [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.5, 1.0)]
		for k in 3:
			st.set_color(col)
			st.set_normal(n)
			st.set_uv(uvs[k])
			st.add_vertex(pts[k])
	_col_quad(st, ring[0], ring[1], ring[2], ring[3], -axis, col)


static func _add_box_col(st: SurfaceTool, center: Vector3, size: Vector3, yaw: float, col: Color, pitch := 0.0) -> void:
	var h := size * 0.5
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var c := [
		center + rot * Vector3(-h.x, -h.y, h.z),
		center + rot * Vector3(h.x, -h.y, h.z),
		center + rot * Vector3(h.x, h.y, h.z),
		center + rot * Vector3(-h.x, h.y, h.z),
		center + rot * Vector3(-h.x, -h.y, -h.z),
		center + rot * Vector3(h.x, -h.y, -h.z),
		center + rot * Vector3(h.x, h.y, -h.z),
		center + rot * Vector3(-h.x, h.y, -h.z),
	]
	_col_quad(st, c[0], c[1], c[2], c[3], rot * Vector3.BACK, col)
	_col_quad(st, c[5], c[4], c[7], c[6], rot * Vector3.FORWARD, col)
	_col_quad(st, c[1], c[5], c[6], c[2], rot * Vector3.RIGHT, col)
	_col_quad(st, c[4], c[0], c[3], c[7], rot * Vector3.LEFT, col)
	_col_quad(st, c[3], c[2], c[6], c[7], rot * Vector3.UP, col)
	_col_quad(st, c[4], c[5], c[1], c[0], rot * Vector3.DOWN, col)


static func _add_solid_collar(st: SurfaceTool, r_in: float, r_out: float, y0: float, y1: float, segs: int, col: Color) -> void:
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var n_out := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		_col_quad(st, Vector3(c0 * r_out, y0, s0 * r_out), Vector3(c1 * r_out, y0, s1 * r_out),
			Vector3(c1 * r_out, y1, s1 * r_out), Vector3(c0 * r_out, y1, s0 * r_out), n_out, col)
		_col_quad(st, Vector3(c1 * r_in, y0, s1 * r_in), Vector3(c0 * r_in, y0, s0 * r_in),
			Vector3(c0 * r_in, y1, s0 * r_in), Vector3(c1 * r_in, y1, s1 * r_in), -n_out, col)
		_col_quad(st, Vector3(c0 * r_in, y1, s0 * r_in), Vector3(c0 * r_out, y1, s0 * r_out),
			Vector3(c1 * r_out, y1, s1 * r_out), Vector3(c1 * r_in, y1, s1 * r_in), Vector3.UP, col)
		_col_quad(st, Vector3(c0 * r_out, y0, s0 * r_out), Vector3(c0 * r_in, y0, s0 * r_in),
			Vector3(c1 * r_in, y0, s1 * r_in), Vector3(c1 * r_out, y0, s1 * r_out), Vector3.DOWN, col)


static func _add_pylon(st: SurfaceTool, base: Vector3, r_bot: float, r_top: float, height: float, segs: int, col: Color) -> void:
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var mid := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		var b0 := base + Vector3(c0 * r_bot, 0.0, s0 * r_bot)
		var b1 := base + Vector3(c1 * r_bot, 0.0, s1 * r_bot)
		var t1 := base + Vector3(c1 * r_top, height, s1 * r_top)
		var t0 := base + Vector3(c0 * r_top, height, s0 * r_top)
		var n := (mid * height + Vector3.UP * (r_bot - r_top)).normalized()
		_col_quad(st, b0, b1, t1, t0, n, col)
		var top_c := base + Vector3(0.0, height, 0.0)
		for p in [t0, t1, top_c]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(p)
		for p in [b1, b0, base]:
			st.set_color(col)
			st.set_normal(Vector3.DOWN)
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(p)


static func crown_mesh(affix_id: String, tier := 1) -> ArrayMesh:
	var t := clampi(tier, 1, 3)
	var key := "elite_crown:%s:%d" % [affix_id, t]
	return EnemyModelKit.cached_mesh(key, func() -> ArrayMesh:
		return _build_crown_mesh(affix_id, t))


static func _build_crown_mesh(affix_id: String, t: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in := 0.52
	var r_out := 0.72 + 0.05 * float(t - 1)
	var band_h := 0.16
	# Heavy closed forged-iron mounting collar (reads dark iron beneath bright affix-colored silhouette!)
	_add_solid_collar(st, r_in, r_out, 0.0, band_h, 12, IRON_VC)
	_add_solid_collar(st, r_out - 0.03, r_out + 0.04, band_h * 0.2, band_h * 0.85, 12, TRIM_VC)
	var prongs := 2 + t
	match affix_id:
		"stamp":
			# HEAVY SQUARED DROP-HAMMER ANVIL PRESS (distinct squared blocky silhouette — ZERO castle spires!)
			var rams := 4
			for i in rams:
				var a := TAU * float(i) / float(rams) + PI * 0.25
				var dir := Vector3(cos(a), 0.0, sin(a))
				var ram_h := 0.34 + 0.08 * float(t)
				var base := dir * (r_out + 0.04) + Vector3(0.0, band_h, 0.0)
				_add_box_col(st, base + Vector3(0.0, ram_h * 0.45, 0.0), Vector3(0.24, ram_h * 0.90, 0.26), -a, IRON_VC)
				_add_box_col(st, base + dir * 0.06 + Vector3(0.0, ram_h + 0.08, 0.0), Vector3(0.42, 0.18, 0.36), -a, CREST_VC)
			# Broad central squared inverted-T drop-hammer press piston + flat horizontal striker head
			_add_box_col(st, Vector3(0.0, band_h * 0.5, 0.0), Vector3(r_in * 2.05, 0.14, 0.22), 0.0, IRON_VC)
			_add_box_col(st, Vector3(0.0, band_h * 0.5, 0.0), Vector3(0.22, 0.14, r_in * 2.05), 0.0, IRON_VC)
			var core_h := 0.54 + 0.12 * float(t)
			_add_box_col(st, Vector3(0.0, band_h + core_h * 0.45, 0.0), Vector3(0.34, core_h * 0.90, 0.34), 0.0, TRIM_VC)
			_add_box_col(st, Vector3(0.0, band_h + core_h + 0.12, 0.0), Vector3(0.92 + 0.10 * float(t), 0.24, 0.42), 0.0, CREST_VC)
		"rail":
			# Twin long forward-swept parallel railgun guide rails with transverse accelerator fins
			var rail_len := 1.24 + 0.18 * float(t)
			_add_box_col(st, Vector3(0.0, band_h + 0.10, 0.06), Vector3((r_out + 0.14) * 2.0, 0.18, 0.24), 0.0, IRON_VC)
			for side: float in [-1.0, 1.0]:
				var rx: float = side * (r_out + 0.06)
				_add_box_col(st, Vector3(rx, band_h + 0.28, -rail_len * 0.32),
					Vector3(0.14, 0.20, rail_len), 0.0, CREST_VC, -0.10)
				_add_blade_col(st, Vector3(rx, band_h + 0.32, -rail_len * 0.78),
					Vector3(rx + side * 0.06, band_h + 0.48 + 0.08 * float(t), -rail_len * 1.16), 0.11, 0.11, CREST_VC)
				for fin_i in 3:
					var fz := lerpf(0.12, -rail_len * 0.68, float(fin_i) / 2.0)
					_add_box_col(st, Vector3(rx + side * 0.06, band_h + 0.30 + float(fin_i) * 0.06, fz),
						Vector3(0.24, 0.30 + 0.04 * float(t), 0.08), 0.0, TRIM_VC)
				if t >= 2:
					_add_blade_col(st, Vector3(rx, band_h + 0.20, 0.24),
						Vector3(rx + side * 0.20, band_h + 0.50 + 0.08 * float(t), 0.78), 0.09, 0.09, CREST_VC)
		"rearblast":
			# Semicircular rear blast-deflector mantle + UPWARD-SWEPT broad radial exhaust thruster vanes (zero lower clipping!)
			var vanes := prongs + 2
			for i in vanes:
				var u := float(i) / float(vanes - 1)
				var a := lerpf(-1.22, 1.22, u) + PI * 0.5
				var dir := Vector3(cos(a), 0.0, sin(a))
				var reach := 0.56 + 0.12 * float(t)
				var base := dir * (r_out + 0.02) + Vector3(0.0, band_h + 0.14, 0.0)
				_add_box_col(st, base + dir * (reach * 0.34) + Vector3(0.0, 0.24, 0.0),
					Vector3(0.16, 0.28 + 0.06 * float(t), reach * 0.72), atan2(dir.x, dir.z), IRON_VC, -0.34)
				_add_blade_col(st, base + dir * (reach * 0.30) + Vector3(0.0, 0.26, 0.0),
					base + dir * (reach * 1.12) + Vector3(0.0, 0.62 + 0.12 * float(t), 0.0), 0.15, 0.09, CREST_VC)
			_add_box_col(st, Vector3(0.0, band_h + 0.16, r_out * 0.78),
				Vector3(r_out * 1.55, 0.22, 0.18), 0.0, TRIM_VC)
		"arc_fence":
			# Heavy dipole bridge + twin tall flanking Tesla coil pylon spires with stacked insulator discs & spark horns
			_add_box_col(st, Vector3(0.0, band_h + 0.08, 0.0), Vector3((r_out + 0.20) * 2.0, 0.16, 0.20), 0.0, IRON_VC)
			var pylon_h := 0.80 + 0.16 * float(t)
			for side: float in [-1.0, 1.0]:
				var px: float = side * (r_out + 0.14)
				var base := Vector3(px, band_h, 0.0)
				_add_pylon(st, base, 0.15, 0.09, pylon_h, 8, IRON_VC)
				for ring_i in 3:
					var ry := band_h + lerpf(0.18, pylon_h - 0.12, float(ring_i) / 2.0)
					var dr := lerpf(0.24, 0.18, float(ring_i) / 2.0)
					_add_pylon(st, Vector3(px, ry, 0.0), dr, dr * 0.92, 0.075, 8, CREST_VC if ring_i == 2 else TRIM_VC)
				var top := Vector3(px, band_h + pylon_h, 0.0)
				_add_blade_col(st, top, top + Vector3(-side * 0.24, 0.30, 0.0), 0.08, 0.08, CREST_VC)
				_add_blade_col(st, top, top + Vector3(side * 0.16, 0.36, 0.0), 0.08, 0.08, CREST_VC)
		_:
			# SLAG-WAKE: flared wide-lip molten cauldron crucible + 3 sweeping curved ladle pour-spouts & wave horns (ZERO castle spires!)
			_add_solid_collar(st, r_in + 0.06, r_out + 0.14, band_h, band_h + 0.20, 12, TRIM_VC)
			for i in 3:
				var a := TAU * float(i) / 3.0 + PI / 6.0
				var dir := Vector3(cos(a), 0.0, sin(a))
				var tang := Vector3(-sin(a), 0.0, cos(a))
				# Wide outward-flaring molten ladle pour-spout trough
				_add_box_col(st, dir * (r_out + 0.34) + Vector3(0.0, band_h + 0.18, 0.0),
					Vector3(0.42, 0.14, 0.62), atan2(dir.x, dir.z), IRON_VC, -0.22)
				_add_box_col(st, dir * (r_out + 0.42) + Vector3(0.0, band_h + 0.26, 0.0),
					Vector3(0.32, 0.10, 0.56), atan2(dir.x, dir.z), CREST_VC, -0.28)
				# Swept tangential crescent slag-wave horn curling sideways around the crucible rim!
				var h_base := dir * (r_out + 0.12) + Vector3(0.0, band_h + 0.24, 0.0)
				var h_mid := dir * (r_out + 0.44) + tang * 0.38 + Vector3(0.0, band_h + 0.48 + 0.08 * float(t), 0.0)
				_add_blade_col(st, h_base, h_mid, 0.16, 0.10, CREST_VC)
				_add_blade_col(st, h_base, dir * (r_out + 0.32) - tang * 0.28 + Vector3(0.0, band_h + 0.38 + 0.06 * float(t), 0.0),
					0.12, 0.08, TRIM_VC)
	return st.commit()


static func aura_ring_mesh(radius := 2.0) -> ArrayMesh:
	var bucket := roundi(radius * 20.0)
	var key := "elite_aura:%d" % bucket
	return EnemyModelKit.cached_mesh(key, func() -> ArrayMesh:
		return _build_aura_ring_mesh(float(bucket) * 0.05))


static func _build_aura_ring_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := maxf(0.4, r - 0.16)
	var outer := r + 0.16
	var segs := 32
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var lug := 0.14 if i % 4 == 0 else 0.0
		var i0 := Vector3(cos(a0) * inner, 0.0, sin(a0) * inner)
		var o0 := Vector3(cos(a0) * (outer + lug), 0.0, sin(a0) * (outer + lug))
		var i1 := Vector3(cos(a1) * inner, 0.0, sin(a1) * inner)
		var o1 := Vector3(cos(a1) * (outer + lug), 0.0, sin(a1) * (outer + lug))
		var pts := [i0, o0, o1, i0, o1, i1]
		var uvs := [Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0), Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0)]
		for k in 6:
			st.set_normal(Vector3.UP)
			st.set_uv(uvs[k])
			st.add_vertex(pts[k])
	return st.commit()


static func attach_affix_rig(parent: Node3D, affix_id: String, tier := 1, radius := 1.8, half_height := 1.6, flash_guarded := false) -> Node3D:
	if parent == null or affix_id == "":
		return null
	var existing := parent.get_node_or_null("EliteAffixRig") as Node3D
	if existing != null:
		parent.remove_child(existing)
		existing.queue_free()
	var t := clampi(tier, 1, 3)
	var col := cue_color(affix_id)
	var rig := Node3D.new()
	rig.name = "EliteAffixRig"
	rig.set_meta("affix_id", affix_id)
	rig.set_meta("affix_tier", t)
	var crown := MeshInstance3D.new()
	crown.name = "AffixCrown"
	crown.mesh = crown_mesh(affix_id, t)
	# Cap rest emission luminance strictly below InkOutline.GLOW_LIMIT (0.30) so ALL 5 crests (including high-lum arc_fence!) receive crisp dark InkOutline!
	var rest_energy := minf(0.14 + 0.04 * float(t), 0.25 / maxf(col.get_luminance(), 0.25))
	var crown_mat := Palette.solid(col, _spike(rest_energy * 0.65, rest_energy, flash_guarded), false)
	crown_mat.vertex_color_use_as_albedo = true
	crown_mat.albedo_texture = Palette.painted_texture()
	crown_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	crown_mat.uv1_triplanar = true
	crown_mat.uv1_scale = Vector3.ONE / 1.4
	crown_mat.metallic = 0.48
	crown_mat.roughness = 0.42
	crown.material_override = crown_mat
	crown.position = Vector3(0.0, half_height + 0.96, 0.0)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(crown)
	var aura := MeshInstance3D.new()
	aura.name = "AffixAura"
	aura.mesh = aura_ring_mesh(radius + 0.65)
	var aura_mat := Palette.solid(col, _spike(0.7, rank_energy(t) * 0.8, flash_guarded), false)
	aura_mat.albedo_texture = Palette.painted_texture()
	aura_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.albedo_color = Color(col.r, col.g, col.b, _alpha(0.68, flash_guarded))
	aura.material_override = aura_mat
	aura.position = Vector3(0.0, -half_height + 0.14, 0.0)
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(aura)
	parent.add_child(rig)
	return rig


static func step_affix_rig(rig: Node3D, delta: float, warn_progress := 0.0, calm := false, flash_guarded := false) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	var reduced := calm or MotionPrefs.reduced_motion
	var crown := rig.get_node_or_null("AffixCrown") as MeshInstance3D
	var aura := rig.get_node_or_null("AffixAura") as MeshInstance3D
	var tier := int(rig.get_meta("affix_tier", 1))
	var u := clampf(warn_progress, 0.0, 1.0)
	if crown != null:
		if not reduced:
			crown.rotate_y(delta * lerpf(1.2, 4.8, u))
		var s := 1.0 + (0.14 if reduced else 0.24) * u
		crown.scale = Vector3.ONE * s
		var cmat := crown.material_override as StandardMaterial3D
		if cmat != null:
			var col := cue_color(String(rig.get_meta("affix_id", "")))
			var rest_e := minf(0.14 + 0.04 * float(tier), 0.25 / maxf(col.get_luminance(), 0.25))
			cmat.emission_energy_multiplier = _spike(rest_e * 0.65, rest_e + rank_energy(tier) * 0.65 * u, flash_guarded)
	if aura != null:
		if not reduced:
			aura.rotate_y(-delta * lerpf(0.8, 3.0, u))
		var ascl := 1.0 + (0.08 if reduced else 0.18) * u
		aura.scale = Vector3(ascl, 1.0, ascl)
