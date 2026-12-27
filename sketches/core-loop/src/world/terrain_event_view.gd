extends Node3D

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")


const FLASH_SECONDS := 0.12
const TRACE_DOTS := 14
const TRACE_FROM := Vector3(-70.0, 140.0, -90.0)
const GRIT := 6

var _entries: Array[Dictionary] = []
var _height: Callable
var _stripe: StandardMaterial3D


static func reset_for_tests() -> void:
	CraftPropMeshes.reset_for_tests()


func setup(height: Callable) -> void:
	_height = height
	_stripe = _stripe_material()


func rebuild(director) -> void:
	clear()
	if director == null:
		return
	for t in director.terrain:
		_entries.append(_build(t))


func clear() -> void:
	for e in _entries:
		var entry_root := e.get("root") as Node3D
		if is_instance_valid(entry_root):
			entry_root.queue_free()
		for dot in e.get("dots", []):
			if is_instance_valid(dot):
				(dot as Node3D).queue_free()
		var chunk = e.get("chunk")
		if is_instance_valid(chunk):
			(chunk as Node3D).queue_free()
	_entries.clear()


func _build(model) -> Dictionary:
	var root := Node3D.new()
	root.name = "Telegraph_" + model.id
	add_child(root)
	var c: Vector2 = model.centre()
	var r: float = model.footprint[0]["radius"]
	var at := Vector3(c.x, float(_height.call(c.x, c.y)) + 0.15, c.y)
	root.position = at
	var keyline := _flat_ring(root, r + 0.25, 0.5, Palette.solid(Palette.CHARCOAL), 0.02)
	var edge := _flat_ring(root, r, 0.25, Palette.unshaded(Palette.HAZARD), 0.06)
	var fill := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.outer_radius = r
	tm.inner_radius = r - 0.01
	tm.rings = 48
	fill.mesh = tm
	fill.material_override = _stripe
	fill.scale = Vector3(1.0, 0.03, 1.0)
	root.add_child(fill)
	var entry := {"model": model, "root": root, "fill": fill, "torus": tm, "edge": edge, "keyline": keyline, "radius": r,
		"at": at, "flash": 0.0, "was": model.phase, "brackets": [], "dots": [], "chunk": null, "grit": []}
	if model.id == "impact":
		for k in 4:
			entry["brackets"].append(_bracket(root))
		var dot_mesh := _trace_dart_mesh()
		for k in TRACE_DOTS:
			var dot := MeshInstance3D.new()
			dot.name = "TraceDart_%d" % k
			dot.mesh = dot_mesh
			dot.material_override = Palette.unshaded(Palette.HAZARD)
			add_child(dot)
			entry["dots"].append(dot)
		var chunk := _build_impact_chunk()
		add_child(chunk)
		entry["chunk"] = chunk
	else:
		for k in GRIT:
			var grit := MeshInstance3D.new()
			grit.name = "CaveGrit_%d" % k
			grit.mesh = _grit_shard_mesh(k)
			grit.material_override = CraftPropMeshes.weathered_material(Palette.SANDSTONE.darkened(0.15 + 0.04 * (k % 3)), 0.88, 0.08, 0.0, "terrain_grit")
			root.add_child(grit)
			entry["grit"].append(grit)
	_show(entry, false)
	return entry


func _process(delta: float) -> void:
	for e in _entries:
		_draw(e, delta)


func _draw(e: Dictionary, delta: float) -> void:
	var model = e["model"]
	if model.phase != e["was"]:
		if e["was"] != model.CHANGED and model.phase == model.CHANGED:
			e["flash"] = FLASH_SECONDS
		e["was"] = model.phase
	var live: bool = model.phase == model.ANNOUNCED or model.phase == model.HOLDING
	e["flash"] = maxf(0.0, e["flash"] - delta)
	var flashing: bool = e["flash"] > 0.0
	_show(e, live or flashing)
	if not (live or flashing):
		return
	var r: float = e["radius"]
	var f: float = 1.0 if flashing else model.fill()
	var tm: TorusMesh = e["torus"]
	tm.inner_radius = clampf(r * (1.0 - f), 0.05, r - 0.05)
	(e["fill"] as MeshInstance3D).material_override = Palette.unshaded(Color(Palette.HAZARD, FlashGuard.info(1.0))) if flashing else _stripe
	if model.id == "impact":
		_draw_impact(e, f)
	else:
		var now_s := Time.get_ticks_msec() / 1000.0
		var tumble := 0.0 if MotionPrefs.reduced_motion else 1.0
		for k in (e["grit"] as Array).size():
			var g: MeshInstance3D = e["grit"][k]
			var a := TAU * k / GRIT
			var fall := fposmod(now_s * 1.6 + k * 0.37, 1.0)
			g.position = Vector3(cos(a) * r * 0.6, 9.0 * (1.0 - fall), sin(a) * r * 0.6)
			g.rotation = Vector3(k * 0.6 + now_s * 2.4 * tumble, k * 1.1 + now_s * 1.7 * tumble, k * 0.4)


func _draw_impact(e: Dictionary, f: float) -> void:
	var r: float = e["radius"]
	var reach := r * (1.0 + 1.2 * (1.0 - f))
	for k in 4:
		var b: Node3D = e["brackets"][k]
		var a := PI * 0.25 + k * PI * 0.5
		b.position = Vector3(cos(a), 0.0, sin(a)) * reach
		b.rotation.y = -a
	var at: Vector3 = e["at"]
	var from := at + TRACE_FROM
	var dots: Array = e["dots"]
	for k in dots.size():
		var s := float(k + 1) / (dots.size() + 1)
		var dot: MeshInstance3D = dots[k]
		var p := _trace(from, at, s)
		var p_next := _trace(from, at, minf(1.0, s + 0.03))
		dot.position = p
		var dir := (p_next - p).normalized()
		if dir.length_squared() > 0.01:
			dot.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		dot.visible = s <= f + 0.1
	var chunk: Node3D = e["chunk"]
	chunk.visible = f >= 0.75
	var frac := clampf((f - 0.75) / 0.25, 0.0, 0.97)
	chunk.position = _trace(from, at, frac)
	if not MotionPrefs.reduced_motion:
		chunk.rotation = Vector3(frac * 5.2, frac * 3.8, frac * 2.7)


static func _trace(from: Vector3, to: Vector3, s: float) -> Vector3:
	var p := from.lerp(to, s)
	p.y += sin(s * PI) * 20.0
	return p


func _show(e: Dictionary, on: bool) -> void:
	for key in ["fill", "edge", "keyline"]:
		(e[key] as Node3D).visible = on
	for b in e["brackets"]:
		b.visible = on
	for d in e["dots"]:
		d.visible = on and d.visible
	if e["chunk"] != null:
		e["chunk"].visible = on and e["chunk"].visible
	for g in e["grit"]:
		g.visible = on


static func _flat_ring(parent: Node3D, radius: float, width: float, mat: Material, lift: float) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.outer_radius = radius + width * 0.5
	t.inner_radius = radius - width * 0.5
	t.rings = 48
	ring.mesh = t
	ring.material_override = mat
	ring.scale = Vector3(1.0, 0.05, 1.0)
	ring.position = Vector3.UP * lift
	parent.add_child(ring)
	return ring


static func _bracket(parent: Node3D) -> Node3D:
	var node := Node3D.new()
	node.name = "ImpactBracket"
	var under := MeshInstance3D.new()
	under.mesh = _bracket_mesh(0.5, 0.1, 2.0)
	under.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL, 0.74, 0.35, 0.0, "impact_bracket_base")
	node.add_child(under)
	var bar := MeshInstance3D.new()
	bar.mesh = _bracket_mesh(0.3, 0.14, 2.0)
	bar.material_override = Palette.unshaded(Palette.HAZARD)
	bar.position = Vector3.UP * 0.04
	node.add_child(bar)
	node.rotation.y = 0.0
	parent.add_child(node)
	return node


static func _build_impact_chunk() -> Node3D:
	var chunk := Node3D.new()
	chunk.name = "ImpactMeteorChunk"
	var rock := MeshInstance3D.new()
	rock.name = "MeteorRock"
	rock.mesh = _faceted_chunk_mesh(Vector3(2.2, 1.65, 1.75), 11)
	rock.material_override = CraftPropMeshes.weathered_material(Palette.VERDIGRIS.lerp(Palette.CHARCOAL, 0.25), 0.84, 0.22, 0.0, "meteor_rock")
	chunk.add_child(rock)

	var core := MeshInstance3D.new()
	core.name = "MeteorEmberCore"
	core.mesh = _faceted_chunk_mesh(Vector3(1.55, 1.1, 1.25), 29)
	core.material_override = Palette.solid(Palette.HAZARD.lerp(Palette.AMBER, 0.4), 1.6)
	core.rotation = Vector3(0.4, 0.9, -0.3)
	chunk.add_child(core)
	return chunk


static func _build_mesh(builder: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	return st.commit()


static func _bracket_mesh(thickness: float, height: float, arm: float) -> ArrayMesh:
	return _build_mesh(func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_box(st, Vector3(arm * 0.5, 0.0, 0.0), Vector3(arm + thickness, height, thickness), 0.03, 0.5)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 0.0, arm * 0.5), Vector3(thickness, height, arm + thickness), 0.03, 0.5)
		var gusset_xf := Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0.42, 0.0, 0.42))
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.55, height * 0.9, 0.24), 0.02, 0.5, gusset_xf)
	)


static func _trace_dart_mesh() -> ArrayMesh:
	return _build_mesh(func(st: SurfaceTool) -> void:
		var tip := Vector3(0.0, 0.0, -0.82)
		var tail := Vector3(0.0, 0.0, 0.58)
		var ring := [
			Vector3(0.0, 0.36, 0.08),
			Vector3(0.36, 0.0, 0.08),
			Vector3(0.0, -0.36, 0.08),
			Vector3(-0.36, 0.0, 0.08),
		]
		for k in 4:
			var a: Vector3 = ring[k]
			var b: Vector3 = ring[(k + 1) % 4]
			_add_faceted_tri(st, tip, b, a)
			_add_faceted_tri(st, tail, a, b)
	)


static func _grit_shard_mesh(variant: int) -> ArrayMesh:
	var v := variant % 3
	var radii_list: Array[Vector3] = [Vector3(0.34, 0.26, 0.28), Vector3(0.28, 0.36, 0.24), Vector3(0.38, 0.22, 0.32)]
	return _faceted_chunk_mesh(radii_list[v], 41 + v * 17)


static func _faceted_chunk_mesh(radii: Vector3, seed_val: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var base_verts: Array[Vector3] = [
		Vector3(-1, phi, 0), Vector3(1, phi, 0), Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi), Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1), Vector3(-phi, 0, -1), Vector3(-phi, 0, 1),
	]
	var verts: Array[Vector3] = []
	for i in base_verts.size():
		var dir := base_verts[i].normalized()
		var jitter := 0.78 + 0.38 * (0.5 + 0.5 * sin(float(i * 13 + seed_val) * 1.73))
		verts.append(Vector3(dir.x * radii.x * jitter, dir.y * radii.y * jitter, dir.z * radii.z * jitter))
	var faces := [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	for f in faces:
		_add_faceted_tri(st, verts[f[0]], verts[f[1]], verts[f[2]])
	st.generate_tangents()
	return st.commit()


static func _add_faceted_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.length_squared() < 0.0001:
		return
	if n.dot(a + b + c) < 0.0:
		n = -n
	var p1 := b
	var p2 := c
	if (p1 - a).cross(p2 - a).dot(n) > 0.0:
		var tmp := p1
		p1 = p2
		p2 = tmp
	for v in [a, p1, p2]:
		st.set_normal(n)
		st.set_uv(Vector2(v.x + v.z, v.y) * 0.4)
		st.add_vertex(v)


static func _stripe_material() -> StandardMaterial3D:
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var on := int((x + y) / 16) % 2 == 0
			var c := Palette.HAZARD if on else Palette.CHARCOAL
			image.set_pixel(x, y, Color(c, 0.35 if on else 0.3))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(1.0, 1.0, 1.0)
	return mat
