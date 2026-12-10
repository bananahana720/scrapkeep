extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const WordBudget := preload("res://src/core/word_budget.gd")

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
const BIOME_IDS := ["pressure_surge", "cave_tremor", "burrow_ambush", "rubble_shell", "verb_brace", "wind_shear", "line_snare"]
const BIOME_AFFIXES := {
	1: ["slag_wake", "arc_fence", "pressure_surge"],
	2: ["cave_tremor", "burrow_ambush", "rubble_shell"],
	3: ["verb_brace", "wind_shear", "line_snare"],
}
const ALL_IDS := ["stamp", "rail", "rearblast", "arc_fence", "slag_wake", "pressure_surge",
	"cave_tremor", "burrow_ambush", "rubble_shell", "verb_brace", "wind_shear", "line_snare"]
const PLATED := "plated"
const NORMAL_MIN_STAGE := 2
const NORMAL_MIN_TIME := 45.0
const ROWS := {
	"stamp": {"name": "Target-stamp Fast Plated Brute", "behaviour": "target_stamp", "stat": "walk_speed",
		"stats": {"walk_speed": [3.8, 4.4, 5.0]}, "cap": 5.0,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "klaxon",
		"radius": 2.8, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.HAZARD,
		"biome": 1, "shape_carrier": "anvil_bar", "glyph": "square", "caption": "Stamp", "caption_px": WordBudget.CAPTION_MIN_PX},
	"rail": {"name": "Rail-strike Quick-rest Plated Brute", "behaviour": "rail_strike", "stat": "rest_seconds",
		"stats": {"rest_seconds": [2.4, 2.1, 1.8]}, "cap": 2.4,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.7, "mechanic_tag": "build_riser",
		"length": 14.0, "width": 2.4, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.BRASS,
		"biome": 1, "shape_carrier": "twin_rail", "glyph": "arrow", "caption": "Rail", "caption_px": WordBudget.CAPTION_MIN_PX},
	"rearblast": {"name": "Rear-blast Heavy-shove Plated Brute", "behaviour": "rear_blast", "stat": "slam_shove",
		"stats": {"slam_shove": [11.0, 13.0, 15.0]}, "cap": 15.0,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.9, "mechanic_tag": "shatter",
		"radius": 4.0, "offset": 5.0, "reach": 2.2, "damage": 10.0, "spatial": false, "cue_color": Palette.COPPER,
		"biome": 1, "shape_carrier": "blast_fan", "glyph": "wedge", "caption": "Blast", "caption_px": WordBudget.CAPTION_MIN_PX},
}
const SPATIAL_ROWS := {
	"arc_fence": {"name": "Arc-fence Spillway Elite", "behaviour": "arc_fence", "stat": "walk_speed",
		"stats": {"walk_speed": [3.6, 4.0, 4.4]}, "cap": 4.4,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.75, "mechanic_tag": "zap_hum",
		"length": 12.0, "width": 2.6, "reach": 2.4, "damage": 10.0, "spatial": true, "cue_color": Palette.ARC,
		"biome": 1, "shape_carrier": "dipole_pylon", "glyph": "bolt", "caption": "Arc Fence", "caption_px": WordBudget.CAPTION_MIN_PX},
	"slag_wake": {"name": "Slag-wake Spillway Elite", "behaviour": "slag_wake", "stat": "slam_shove",
		"stats": {"slam_shove": [10.5, 12.0, 13.5]}, "cap": 13.5,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "chunk_low",
		"radius": 3.6, "offset": 3.8, "reach": 2.2, "damage": 10.0, "spatial": true, "cue_color": Palette.AMBER,
		"biome": 1, "shape_carrier": "spout_crescent", "glyph": "crescent", "caption": "Slag Wake", "caption_px": WordBudget.CAPTION_MIN_PX},
}
const BIOME_ROWS := {
	"pressure_surge": {"name": "Pressure-surge Spillway Elite", "behaviour": "pressure_surge", "stat": "walk_speed",
		"stats": {"walk_speed": [3.9, 4.5, 5.1]}, "cap": 5.1,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "boiler_burst",
		"radius": 4.4, "reach": 2.4, "damage": 11.0, "spatial": true, "cue_color": Palette.APRICOT,
		"biome": 1, "shape_carrier": "valve_ring", "glyph": "ring", "caption": "Surge", "caption_px": WordBudget.CAPTION_MIN_PX},
	"cave_tremor": {"name": "Cave-tremor Dig Elite", "behaviour": "cave_tremor", "stat": "slam_shove",
		"stats": {"slam_shove": [11.5, 13.5, 15.5]}, "cap": 15.5,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.85, "mechanic_tag": "rockfall_boom",
		"radius": 4.8, "reach": 2.6, "damage": 12.0, "spatial": true, "cue_color": Palette.SODIUM,
		"biome": 2, "shape_carrier": "seismic_chevron", "glyph": "chevron", "caption": "Tremor", "caption_px": WordBudget.CAPTION_MIN_PX},
	"burrow_ambush": {"name": "Burrow-ambush Dig Elite", "behaviour": "burrow_ambush", "stat": "walk_speed",
		"stats": {"walk_speed": [4.0, 4.6, 5.2]}, "cap": 5.2,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.75, "mechanic_tag": "warn_burrow",
		"radius": 3.4, "reach": 2.4, "damage": 11.0, "spatial": true, "cue_color": Palette.RUST,
		"biome": 2, "shape_carrier": "auger_spiral", "glyph": "diamond", "caption": "Ambush", "caption_px": WordBudget.CAPTION_MIN_PX},
	"rubble_shell": {"name": "Rubble-shell Dig Elite", "behaviour": "rubble_shell", "stat": "rest_seconds",
		"stats": {"rest_seconds": [2.2, 1.9, 1.6]}, "cap": 2.2,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "armor_crack",
		"radius": 3.8, "reach": 2.5, "damage": 12.0, "spatial": true, "cue_color": Palette.SANDSTONE,
		"biome": 2, "shape_carrier": "hex_bastion", "glyph": "hex", "caption": "Shell", "caption_px": WordBudget.CAPTION_MIN_PX},
	"verb_brace": {"name": "Verb-brace Highdraft Elite", "behaviour": "verb_brace", "stat": "rest_seconds",
		"stats": {"rest_seconds": [2.0, 1.75, 1.5]}, "cap": 2.0,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.75, "mechanic_tag": "hold_riser",
		"length": 13.0, "width": 2.8, "reach": 2.5, "damage": 12.0, "spatial": true, "cue_color": Palette.COBALT,
		"biome": 3, "shape_carrier": "cross_brace", "glyph": "cross", "caption": "Brace", "caption_px": WordBudget.CAPTION_MIN_PX},
	"wind_shear": {"name": "Wind-shear Highdraft Elite", "behaviour": "wind_shear", "stat": "walk_speed",
		"stats": {"walk_speed": [4.2, 4.8, 5.4]}, "cap": 5.4,
		"telegraph": Threat.Type.LANE, "warn_seconds": 0.7, "mechanic_tag": "near_whoosh",
		"length": 15.0, "width": 2.6, "reach": 2.6, "damage": 11.0, "spatial": true, "cue_color": Palette.ICE,
		"biome": 3, "shape_carrier": "shear_wing", "glyph": "wing", "caption": "Shear", "caption_px": WordBudget.CAPTION_MIN_PX},
	"line_snare": {"name": "Line-snare Highdraft Elite", "behaviour": "line_snare", "stat": "slam_shove",
		"stats": {"slam_shove": [10.0, 12.0, 14.0]}, "cap": 14.0,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "warn_cut",
		"radius": 4.2, "reach": 2.4, "damage": 11.0, "spatial": true, "cue_color": Palette.TURQUOISE,
		"biome": 3, "shape_carrier": "snare_hook", "glyph": "triangle", "caption": "Snare", "caption_px": WordBudget.CAPTION_MIN_PX},
}


static func row(id: String) -> Dictionary:
	if ROWS.has(id):
		return ROWS[id]
	if SPATIAL_ROWS.has(id):
		return SPATIAL_ROWS[id]
	return BIOME_ROWS.get(id, {})


static func all_rows() -> Dictionary:
	var out := ROWS.duplicate()
	out.merge(SPATIAL_ROWS, true)
	out.merge(BIOME_ROWS, true)
	return out


static func biome_ids(world_num: int) -> Array:
	return BIOME_AFFIXES.get(clampi(world_num, 1, 3), BIOME_AFFIXES[1])


static func for_world(world_num: int, serial: int) -> String:
	var pool := biome_ids(world_num)
	return String(pool[posmod(serial, pool.size())])


static func for_arrival(serial: int, world_num := 0) -> String:
	if world_num >= 1:
		return for_world(world_num, serial)
	return ALL_IDS[posmod(serial, ALL_IDS.size())]


static func shape_carrier(id: String) -> String:
	return String(row(id).get("shape_carrier", ""))


static func caption_px(id: String) -> int:
	return maxi(WordBudget.CAPTION_MIN_PX, int(row(id).get("caption_px", WordBudget.CAPTION_MIN_PX)))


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
		"pressure_surge":
			# Twin pressurized steam manifolds + ringed relief valve wheel
			_add_solid_collar(st, r_in + 0.04, r_out + 0.18, band_h, band_h + 0.22, 12, TRIM_VC)
			for i in 4:
				var a := TAU * float(i) / 4.0
				var dir := Vector3(cos(a), 0.0, sin(a))
				_add_pylon(st, dir * (r_out + 0.12) + Vector3(0.0, band_h, 0.0), 0.14, 0.18, 0.44 + 0.08 * float(t), 8, CREST_VC)
			_add_box_col(st, Vector3(0.0, band_h + 0.56, 0.0), Vector3(r_out * 1.9, 0.12, 0.20), 0.0, IRON_VC)
			_add_box_col(st, Vector3(0.0, band_h + 0.56, 0.0), Vector3(0.20, 0.12, r_out * 1.9), 0.0, IRON_VC)
		"cave_tremor":
			# Heavy jagged seismic chevrons pointing outward & downward pick teeth
			for i in 4:
				var a := TAU * float(i) / 4.0 + PI * 0.25
				var dir := Vector3(cos(a), 0.0, sin(a))
				var base := dir * (r_out + 0.04) + Vector3(0.0, band_h + 0.10, 0.0)
				_add_blade_col(st, base, base + dir * (0.48 + 0.08 * float(t)) + Vector3(0.0, 0.46, 0.0), 0.16, 0.10, CREST_VC)
				_add_box_col(st, base + dir * 0.22, Vector3(0.28, 0.24, 0.28), -a, IRON_VC)
		"burrow_ambush":
			# Stepped conical corkscrew auger drill bit + flared earth-cutter fins
			_add_pylon(st, Vector3(0.0, band_h, 0.0), r_out * 0.72, 0.10, 0.74 + 0.12 * float(t), 8, CREST_VC)
			for i in 3:
				var a := TAU * float(i) / 3.0
				var dir := Vector3(cos(a), 0.0, sin(a))
				_add_blade_col(st, dir * (r_in + 0.06) + Vector3(0.0, band_h + 0.18, 0.0),
					dir * (r_out + 0.40) + Vector3(0.0, band_h + 0.52, 0.0), 0.12, 0.08, TRIM_VC)
		"rubble_shell":
			# Thick hexagonal stone bastion plates ringed around a heavy quarry keystone
			for i in 6:
				var a := TAU * float(i) / 6.0
				var dir := Vector3(cos(a), 0.0, sin(a))
				_add_box_col(st, dir * (r_out + 0.08) + Vector3(0.0, band_h + 0.26, 0.0),
					Vector3(0.36, 0.46 + 0.06 * float(t), 0.20), -a, CREST_VC if i % 2 == 0 else TRIM_VC)
			_add_pylon(st, Vector3(0.0, band_h + 0.12, 0.0), r_in * 0.9, r_in * 0.75, 0.36, 6, IRON_VC)
		"verb_brace":
			# Tall orthogonal X-girder lock frame & twin vertical stabilizer struts
			_add_box_col(st, Vector3(0.0, band_h + 0.36, 0.0), Vector3(r_out * 2.1, 0.16, 0.16), PI * 0.25, CREST_VC)
			_add_box_col(st, Vector3(0.0, band_h + 0.36, 0.0), Vector3(r_out * 2.1, 0.16, 0.16), -PI * 0.25, CREST_VC)
			for side: float in [-1.0, 1.0]:
				_add_box_col(st, Vector3(side * (r_out + 0.12), band_h + 0.34, 0.0), Vector3(0.18, 0.68 + 0.08 * float(t), 0.24), 0.0, TRIM_VC)
		"wind_shear":
			# Swept high-aspect airfoil glider wings angled sharply into slipstream
			for side: float in [-1.0, 1.0]:
				_add_blade_col(st, Vector3(side * r_in, band_h + 0.20, -0.08),
					Vector3(side * (r_out + 0.68 + 0.10 * float(t)), band_h + 0.56, 0.34), 0.18, 0.07, CREST_VC)
				_add_blade_col(st, Vector3(side * r_in, band_h + 0.18, 0.12),
					Vector3(side * (r_out + 0.42), band_h + 0.34, 0.48), 0.11, 0.06, TRIM_VC)
		"line_snare":
			# Tri-hook grapnel barbs sweeping outward + tensioned cable ring
			_add_solid_collar(st, r_out - 0.04, r_out + 0.14, band_h + 0.18, band_h + 0.30, 12, IRON_VC)
			for i in 3:
				var a := TAU * float(i) / 3.0
				var dir := Vector3(cos(a), 0.0, sin(a))
				var tip := dir * (r_out + 0.52) + Vector3(0.0, band_h + 0.44 + 0.08 * float(t), 0.0)
				_add_blade_col(st, dir * r_in + Vector3(0.0, band_h + 0.16, 0.0), tip, 0.11, 0.08, CREST_VC)
				_add_blade_col(st, tip, tip - dir * 0.24 + Vector3(0.0, 0.18, 0.0), 0.08, 0.07, TRIM_VC)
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
	var carrier_id := shape_carrier(affix_id)
	var badge := Label3D.new()
	badge.name = "ShapeCarrier"
	badge.text = "[%s] %s" % [String(row(affix_id).get("glyph", "ring")).to_upper(), String(row(affix_id).get("caption", affix_id))]
	badge.font_size = caption_px(affix_id)
	badge.pixel_size = 0.025
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.modulate = col
	badge.outline_modulate = Palette.CHARCOAL
	badge.outline_size = 6
	badge.position = Vector3(0.0, half_height + 1.85, 0.0)
	badge.set_meta("shape_carrier", carrier_id)
	badge.set_meta("caption_px", caption_px(affix_id))
	rig.add_child(badge)
	rig.set_meta("shape_carrier", carrier_id)
	rig.set_meta("caption_px", caption_px(affix_id))
	parent.add_child(rig)
	return rig


static func apply_to_enemy(enemy: Node3D, affix_id: String, affix_world := 1) -> bool:
	var r := row(affix_id)
	if enemy == null or r.is_empty():
		return false
	var step := clampi(affix_world, 1, 3) - 1
	if enemy.has_method("apply_elite_affix"):
		enemy.apply_elite_affix(affix_id, affix_world)
	else:
		enemy.set_meta("enemy_name", r.get("name", affix_id))
		enemy.set_meta("elite_affix", affix_id)
		var stat_name := String(r.get("stat", ""))
		var stats: Array = r.get("stats", {}).get(stat_name, [])
		var stat_val: float = float(stats[step]) if step < stats.size() else 1.0
		enemy.set_meta("elite_stat", {"id": stat_name, "value": stat_val, "world": step + 1})
		if stat_name == "walk_speed":
			if "walk_speed" in enemy:
				enemy.set("walk_speed", maxf(float(enemy.get("walk_speed")), stat_val))
			elif "run_speed" in enemy:
				enemy.set("run_speed", minf(12.0, maxf(float(enemy.get("run_speed")) * maxf(1.0, stat_val / 3.8), stat_val)))
		elif stat_name == "rest_seconds" and "rest_seconds" in enemy:
			enemy.set("rest_seconds", minf(float(enemy.get("rest_seconds")), stat_val))
		elif stat_name == "slam_shove":
			if "slam_shove" in enemy:
				enemy.set("slam_shove", stat_val)
			enemy.set_meta("elite_shove", stat_val)
		if enemy.has_method("apply_elite_cue"):
			enemy.apply_elite_cue(affix_id, cue_color(affix_id))
		var radius_v: float = float(enemy.get("radius")) if enemy.get("radius") != null else 1.8
		var half_h_v: float = float(enemy.get("half_height")) if enemy.get("half_height") != null else 1.6
		var rig_parent: Node3D = enemy.visual_root() if enemy.has_method("visual_root") else enemy
		var rig := attach_affix_rig(rig_parent, affix_id, step + 1, radius_v, half_h_v, false)
		enemy.set_meta("affix_rig", rig)
	enemy.set_meta("affix_world", step + 1)
	enemy.set_meta("affix_biome", int(r.get("biome", step + 1)))
	enemy.set_meta("affix_shape_carrier", shape_carrier(affix_id))
	enemy.set_meta("affix_caption_px", caption_px(affix_id))
	return true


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
