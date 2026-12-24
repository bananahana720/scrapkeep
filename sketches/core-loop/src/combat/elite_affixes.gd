extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const WordBudget := preload("res://src/core/word_budget.gd")

const FLASH_ALPHA_SHARE := 0.35
const FLASH_SPIKE_SHARE := 0.30
const RIGS := "affix_rig"
const NAME := ^"ShapeCarrier"
# The machine that says its name keeps it until another warning one is this much nearer to the ball.
const NAME_KEEP_M := 3.0


static func reset_for_tests() -> void:
	pass


static func _spike(rest: float, peak: float, flash_guarded: bool) -> float:
	return lerpf(rest, peak, FLASH_SPIKE_SHARE) if flash_guarded else peak


static func _alpha(value: float, flash_guarded: bool) -> float:
	return value * FLASH_ALPHA_SHARE if flash_guarded else value

const IDS := ["stamp", "rail", "rearblast"]
const BIOME_AFFIXES := {
	1: ["slag_wake", "arc_fence", "pressure_surge"],
	2: ["cave_tremor", "burrow_ambush", "rubble_shell"],
	3: ["verb_brace", "wind_shear", "line_snare"],
}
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
	"pressure_surge": {"name": "Pressure-surge Spillway Elite", "behaviour": "pressure_surge", "stat": "walk_speed",
		"stats": {"walk_speed": [3.9, 4.5, 5.1]}, "cap": 5.1,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "boiler_burst",
		"radius": 4.4, "reach": 2.4, "damage": 11.0, "spatial": true, "cue_color": Palette.APRICOT,
		"biome": 1, "shape_carrier": "valve_ring", "glyph": "ring", "caption": "Surge", "caption_px": WordBudget.CAPTION_MIN_PX},
	"cave_tremor": {"name": "Cave-tremor Dig Elite", "behaviour": "cave_tremor", "stat": "slam_shove",
		"stats": {"slam_shove": [11.5, 13.5, 15.5]}, "cap": 15.5,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.85, "mechanic_tag": "rockfall_boom",
		"radius": 4.8, "reach": 2.6, "damage": 12.0, "spatial": true, "cue_color": Palette.DAWN_VIOLET,
		"biome": 2, "shape_carrier": "seismic_chevron", "glyph": "chevron", "caption": "Tremor", "caption_px": WordBudget.CAPTION_MIN_PX},
	"burrow_ambush": {"name": "Burrow-ambush Dig Elite", "behaviour": "burrow_ambush", "stat": "walk_speed",
		"stats": {"walk_speed": [4.0, 4.6, 5.2]}, "cap": 5.2,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.75, "mechanic_tag": "warn_burrow",
		"radius": 3.4, "reach": 2.4, "damage": 11.0, "spatial": true, "cue_color": Palette.BRASS,
		"biome": 2, "shape_carrier": "auger_spiral", "glyph": "diamond", "caption": "Ambush", "caption_px": WordBudget.CAPTION_MIN_PX},
	"rubble_shell": {"name": "Rubble-shell Dig Elite", "behaviour": "rubble_shell", "stat": "rest_seconds",
		"stats": {"rest_seconds": [2.2, 1.9, 1.6]}, "cap": 2.2,
		"telegraph": Threat.Type.INSTANT, "warn_seconds": 0.8, "mechanic_tag": "armor_crack",
		"radius": 3.8, "reach": 2.5, "damage": 12.0, "spatial": true, "cue_color": Palette.APRICOT,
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
	return ROWS.get(id, {})


static func biome_ids(world_num: int) -> Array:
	return BIOME_AFFIXES.get(clampi(world_num, 1, 3), BIOME_AFFIXES[1])


static func for_world(world_num: int, serial: int) -> String:
	var pool := biome_ids(world_num)
	return String(pool[posmod(serial, pool.size())])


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


static func crown_mesh(affix_id: String) -> ArrayMesh:
	var parts := EnemyModelKit.parts("res://assets/models/elite_crests/%s.glb" % affix_id, affix_id)
	return parts[0].mesh as ArrayMesh if not parts.is_empty() else null


static func _crown_scale(tier: int) -> float:
	return 1.0 + 0.10 * float(tier - 1)


static func _rest_energy(tier: int, col: Color) -> float:
	return minf(0.14 + 0.04 * float(tier), 0.25 / maxf(col.get_luminance(), 0.25))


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
	if parent == null or row(affix_id).is_empty():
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
	rig.set_meta("warns", false)
	rig.add_to_group(RIGS)
	var crown := MeshInstance3D.new()
	crown.name = "AffixCrown"
	crown.mesh = crown_mesh(affix_id)
	crown.position.y = half_height
	crown.scale = Vector3.ONE * _crown_scale(t)
	var energy := _rest_energy(t, col)
	var paint := Palette.solid(Color.WHITE, _spike(energy * 0.65, energy, flash_guarded), false)
	paint.emission = col
	paint.vertex_color_use_as_albedo = true
	paint.metallic = 0.31
	paint.roughness = 0.49
	crown.material_override = EnemyModelKit.dress_painted(paint, 1.4, false)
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
	aura.position = Vector3(0.0, -half_height + 0.055, 0.0)
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(aura)
	var carrier_id := shape_carrier(affix_id)
	var badge := Label3D.new()
	badge.name = "ShapeCarrier"
	badge.text = String(row(affix_id).caption)
	badge.visible = false
	badge.font_size = 2 * caption_px(affix_id)
	badge.fixed_size = true
	badge.pixel_size = 0.0019
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.modulate = Palette.LEDGER_CREAM
	badge.outline_modulate = Palette.CHARCOAL
	badge.outline_size = 14
	# With its outline, in the letters' own pixels: name_rect() asks for it in every frame.
	badge.set_meta(&"name_size", ThemeDB.fallback_font.get_string_size(badge.text, HORIZONTAL_ALIGNMENT_LEFT, -1, badge.font_size) + Vector2.ONE * badge.outline_size)
	badge.no_depth_test = true
	badge.render_priority = 5
	badge.outline_render_priority = 4
	badge.position.y = half_height + crown.mesh.get_aabb().end.y * crown.scale.y * 1.24 + 0.91
	badge.visibility_range_end = 25.0
	badge.visibility_range_end_margin = 4.0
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
			enemy.apply_elite_cue(affix_id, step + 1)
		else:
			attach_affix_rig(enemy, affix_id, step + 1)
	enemy.set_meta("affix_world", step + 1)
	enemy.set_meta("affix_biome", int(r.get("biome", step + 1)))
	enemy.set_meta("affix_shape_carrier", shape_carrier(affix_id))
	enemy.set_meta("affix_caption_px", caption_px(affix_id))
	return true


# One name at a time: of all the machines that warn, the one nearest to the ball says what it is.
static func _says_name(rig: Node3D, ball: Vector3) -> bool:
	if not ball.is_finite() or not rig.is_inside_tree():
		return true
	var mine := _name_gap(rig, ball)
	for other: Node3D in rig.get_tree().get_nodes_in_group(RIGS):
		if other == rig or not other.get_meta("warns") or not other.is_visible_in_tree():
			continue
		var gap := _name_gap(other, ball)
		if gap < mine or gap == mine and other.get_instance_id() < rig.get_instance_id():
			return false
	return true


static func _name_gap(rig: Node3D, ball: Vector3) -> float:
	var says := (rig.get_node("ShapeCarrier") as Label3D).visible
	return rig.global_position.distance_to(ball) - (NAME_KEEP_M if says else 0.0)


# Where a machine's name stands on the screen over the machine itself, empty while it says none.
# `metre_px`: metre_px_of() this camera, for one who asks for many names in a frame.
static func name_rect(rig: Node3D, cam: Camera3D, metre_px := 0.0) -> Rect2:
	var badge: Label3D = rig.get_node(NAME)
	if not badge.is_visible_in_tree():
		return Rect2()
	var at := badge.global_position
	if cam.is_position_behind(at):
		return Rect2()
	var size: Vector2 = badge.get_meta(&"name_size") * (badge.pixel_size * (metre_px if metre_px > 0.0 else metre_px_of(cam)))
	return Rect2(cam.unproject_position(at) - size * 0.5, size)


# How far to the right of that place it is drawn now, in screen pixels.
static func name_shift(rig: Node3D, cam: Camera3D) -> float:
	var badge: Label3D = rig.get_node(NAME)
	return badge.offset.x * (badge.pixel_size * metre_px_of(cam))


# The side it went to: -1, 1, or 0 while it stands over its machine.
static func name_side(rig: Node3D) -> float:
	return signf((rig.get_node(NAME) as Label3D).offset.x)


static func shift_name(rig: Node3D, pixels: float, cam: Camera3D) -> void:
	var badge: Label3D = rig.get_node(NAME)
	var offset := pixels / (badge.pixel_size * metre_px_of(cam)) if pixels != 0.0 else 0.0
	# A new place draws the letters anew.
	if absf(offset - badge.offset.x) > 0.25 or offset == 0.0 and badge.offset.x != 0.0:
		badge.offset.x = offset


# Screen pixels for each metre of the letters: the name is as large on the screen however far its machine is.
static func metre_px_of(cam: Camera3D) -> float:
	return cam.get_viewport().get_visible_rect().size.y * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)


static func step_affix_rig(rig: Node3D, delta: float, warn_progress := 0.0, calm := false, flash_guarded := false, ball := Vector3.INF) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	var reduced := calm or MotionPrefs.reduced_motion
	var crown := rig.get_node("AffixCrown") as MeshInstance3D
	var aura := rig.get_node("AffixAura") as MeshInstance3D
	var badge := rig.get_node("ShapeCarrier") as Label3D
	var tier := int(rig.get_meta("affix_tier", 1))
	var u := clampf(warn_progress, 0.0, 1.0)
	rig.set_meta("warns", u > 0.0)
	badge.visible = u > 0.0 and _says_name(rig, ball)
	if not reduced:
		aura.rotate_y(-delta * lerpf(0.8, 3.0, u))
		# Keep the working end aligned with the attack even while idling.
		crown.rotation.y = -0.12 * sin(3.0 * aura.rotation.y)
	crown.rotation.x = 0.0 if reduced else -0.29 * smoothstep(0.1, 1.0, u)
	crown.rotation.z = 0.0 if reduced else 0.085 * sin(2.0 * aura.rotation.y) * (1.0 - u)
	var scale := _crown_scale(tier) * (1.0 + (0.14 if reduced else 0.24) * u)
	crown.scale = Vector3.ONE * scale
	var paint := crown.material_override as StandardMaterial3D
	var energy := _rest_energy(tier, paint.emission)
	var peak := energy + rank_energy(tier) * 0.30 * u
	paint.emission_energy_multiplier = _spike(energy * 0.65, peak, true) if flash_guarded else FlashGuard.spike(energy * 0.65, peak)
	var ring_scale := 1.0 + (0.08 if reduced else 0.18) * u
	aura.scale = Vector3(ring_scale, 1.0, ring_scale)
