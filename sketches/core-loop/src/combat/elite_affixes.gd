extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const FLASH_ALPHA_SHARE := 0.35
const FLASH_SPIKE_SHARE := 0.30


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
	for p in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.add_vertex(p)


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


static func crown_mesh(affix_id: String, tier := 1) -> ArrayMesh:
	var t := clampi(tier, 1, 3)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 16
	var r_in := 0.56
	var r_out := 0.72 + 0.06 * float(t - 1)
	var band_h := 0.14
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var i0 := Vector3(c0 * r_in, 0.0, s0 * r_in)
		var o0 := Vector3(c0 * r_out, band_h, s0 * r_out)
		var i1 := Vector3(c1 * r_in, 0.0, s1 * r_in)
		var o1 := Vector3(c1 * r_out, band_h, s1 * r_out)
		var n := (o0 - i0).cross(i1 - i0).normalized()
		for p in [i0, o0, o1, i0, o1, i1]:
			st.set_normal(n)
			st.add_vertex(p)
	var prongs := 2 + t
	match affix_id:
		"stamp":
			for i in prongs + 2:
				var a := TAU * float(i) / float(prongs + 2)
				var base := Vector3(cos(a) * r_out, band_h, sin(a) * r_out)
				add_blade(st, base, base + Vector3(cos(a) * 0.24, 0.42 + 0.12 * float(t), sin(a) * 0.24), 0.11, 0.08)
		"rail":
			for side in [-1.0, 1.0]:
				var base := Vector3(side * r_out, band_h, 0.0)
				add_blade(st, base, base + Vector3(side * 0.16, 0.36 + 0.12 * float(t), -0.52), 0.09, 0.09)
				if t >= 2:
					add_blade(st, base + Vector3(0.0, 0.0, 0.28), base + Vector3(side * 0.12, 0.28 + 0.1 * float(t), 0.62), 0.07, 0.07)
		"rearblast":
			for i in prongs + 1:
				var a := lerpf(-1.2, 1.2, float(i) / float(prongs)) + PI
				var base := Vector3(cos(a) * r_out, band_h, sin(a) * r_out)
				add_blade(st, base, base + Vector3(cos(a) * 0.48, 0.35 + 0.1 * float(t), sin(a) * 0.48), 0.12, 0.07)
		"arc_fence":
			for side in [-1.0, 1.0]:
				var base := Vector3(side * (r_out + 0.06), band_h, 0.0)
				add_blade(st, base, base + Vector3(side * 0.18, 0.68 + 0.14 * float(t), 0.0), 0.08, 0.08)
		_:
			for i in prongs + 1:
				var a := TAU * float(i) / float(prongs + 1)
				var base := Vector3(cos(a) * r_out, band_h, sin(a) * r_out)
				add_blade(st, base, base + Vector3(cos(a) * 0.20, 0.46 + 0.12 * float(t), sin(a) * 0.20), 0.10, 0.08)
	return st.commit()


static func aura_ring_mesh(radius := 2.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := maxf(0.4, radius - 0.16)
	var outer := radius + 0.16
	var segs := 28
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var i0 := Vector3(cos(a0) * inner, 0.0, sin(a0) * inner)
		var o0 := Vector3(cos(a0) * outer, 0.0, sin(a0) * outer)
		var i1 := Vector3(cos(a1) * inner, 0.0, sin(a1) * inner)
		var o1 := Vector3(cos(a1) * outer, 0.0, sin(a1) * outer)
		for p in [i0, o0, o1, i0, o1, i1]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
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
	var crown_mat := Palette.solid(col, _spike(1.0, rank_energy(t), flash_guarded), false)
	crown.material_override = crown_mat
	crown.position = Vector3(0.0, half_height + 0.92, 0.0)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(crown)
	var aura := MeshInstance3D.new()
	aura.name = "AffixAura"
	aura.mesh = aura_ring_mesh(radius + 0.65)
	var aura_mat := Palette.solid(col, _spike(0.7, rank_energy(t) * 0.8, flash_guarded), false)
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
			cmat.emission_energy_multiplier = _spike(1.0, rank_energy(tier) * (1.0 + 0.75 * u), flash_guarded)
	if aura != null:
		if not reduced:
			aura.rotate_y(-delta * lerpf(0.8, 3.0, u))
		var ascl := 1.0 + (0.08 if reduced else 0.18) * u
		aura.scale = Vector3(ascl, 1.0, ascl)
