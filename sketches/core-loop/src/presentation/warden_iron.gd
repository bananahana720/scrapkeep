extends RefCounted

# Riveted iron for the body of the Wardens that hang at MOUNTINGS. The shape is the model's own:
# its vertex paint says what is a cell's rim and what is plate, and this lays iron, bare steel, rust and rivets by it.
# Only the rims can light, by a mask on the second UV, so an open Warden shows thin lines and not a lit lump.
# The Lamp Warden wears the same plates in zinc. He hangs under the open sky and is met from below, where nothing lights
# him but the floor: dark paint is a flat hole there. His hits and his guard light his whole coat, not the rims.

const PictureLayers := preload("res://src/core/picture_layers.gd")
const Palette := preload("res://src/core/palette.gd")

const MOUNTINGS := ["headframe"]
const SLOT := "ancient_enamel"
const LIGHT_SLOT := "ancient_light"
const LOOK := "w2_quarry_iron"
const TILE_M := 3.2
const WRAP_M := 3.0
# Linear light. The plate picture they multiply is about half white.
const PLATE := Color(0.19, 0.17, 0.155)
const STEEL := Color(0.62, 0.57, 0.52)
const RUST := Color(0.36, 0.12, 0.045)
const STRUCK := Color(4.2, 3.7, 3.0)
const ZINC := "brood"
# The daylight down there is brown, and so are the walls behind him. Zinc has to be this blue to look like bare zinc there.
const ZINC_PLATE := Color(0.40, 0.52, 0.66)
const ZINC_STEEL := Color(0.60, 0.72, 0.84)
const ZINC_RUST := Color(0.30, 0.20, 0.14)
# Over his plates while he can be hit: the cold goes out of them, so that the cream of his light is cream.
const ZINC_OPEN := Color(1.5, 1.0, 0.5)
# How much of the light of a hit or an opening his zinc takes: at most, on what faces down, and on the sides of his cells.
const FORM_FULL := 0.33
const FORM_UNDER := 0.32
const FORM_SIDE := 0.5
# A cold light behind him, on the far side from the lens, draws his edge against the brown wall. It lights nothing else.
const EDGE_LAYER := 1 << 16
const EDGE_LIGHT := Color("bfe0ff")
const EDGE_OPEN := Color("ffe0a6")
const EDGE_ENERGY := 20.0
const EDGE_REACH_M := 14.0
const EDGE_OFF_M := Vector2(6.5, 3.5)
# Over his plates once he is beaten: sooted, and still pale enough to lie there as a wreck and not as a hole.
const ZINC_BURNT := Color("ccd8e2")
# The lights in his cells: cold and pale while he is shut. They turn cream while a blow opens him up.
const ZINC_LAMP := Color("b4c6d2")
const ZINC_STRUCK := Color(2.0, 1.85, 1.6)
# What flies off him when he is struck.
const SHED := Color("6b4a38")
const RIVET_M := 0.055
const STUD_M := 0.3
const RIVET_SIDES := 6
const PLAIN := Vector2(0.3, 0.45)
const FACE := 0.6
const MASK := 64
# How the mask runs along the second UV: nothing at DARK, GLOW_NEAR of the light at SOFT, all of it at FULL. The faces
# of the rims lie at SOFT and their sides at DARK. Slid by the way between them, the sides light too and the faces burn
# at full strength, so from far off the lines are broader and brighter and stay lines.
const DARK := 0.35
const SOFT := 0.55
const FULL := 0.75
const GLOW_NEAR := 0.45
const FAR_M := Vector2(18.0, 45.0)
# The mask is laid in half its height, so sliding it by the other half never wraps.
const LOW := 0.02
const HIGH := 0.48

static var _mask: ImageTexture
static var _ramp: ImageTexture
static var _made := {}


static func reset_for_tests() -> void:
	_mask = null
	_ramp = null
	_made.clear()


# Whether this enemy is one of the iron Wardens.
static func worn_by(enemy: Object) -> bool:
	return is_instance_valid(enemy) and enemy.get("mounting") in MOUNTINGS


static func in_zinc(enemy: Object) -> bool:
	return is_instance_valid(enemy) and enemy.get("variant") == ZINC and not worn_by(enemy)


# Sets up the one light that hero_assets.gd keeps for this, and `body` as the only thing it lights.
static func edge_light(light: OmniLight3D, body: Node3D) -> void:
	light.light_color = EDGE_LIGHT
	light.light_energy = EDGE_ENERGY
	light.light_specular = 0.2
	light.omni_range = EDGE_REACH_M
	light.light_cull_mask = EDGE_LAYER
	light.visible = true
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		PictureLayers.put(part, part.layers | EDGE_LAYER)


# Behind `middle` as the lens sees it, and over it.
static func edge_place(middle: Vector3, lens: Vector3) -> Vector3:
	var away := (middle - lens).slide(Vector3.UP).normalized()
	return middle + away * EDGE_OFF_M.x + Vector3.UP * EDGE_OFF_M.y


static func lamp_of_zinc(open: bool) -> Color:
	return Palette.LEDGER_CREAM if open else ZINC_LAMP


static func paint_zinc(mat: StandardMaterial3D) -> void:
	_plates(mat)
	mat.roughness = 0.9
	mat.metallic = 0.12
	mat.emission_enabled = true
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	mat.emission_on_uv2 = true
	mat.emission_texture = _form_ramp()


static func _plates(mat: StandardMaterial3D) -> void:
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = load("res://assets/textures/pbr/nb3_%s_albedo.png" % LOOK)
	mat.normal_enabled = true
	mat.normal_texture = Palette.look_normal(LOOK)
	mat.normal_scale = 1.0
	mat.roughness = 0.85
	mat.roughness_texture = Palette.look_roughness(LOOK)
	mat.metallic = 0.45
	mat.detail_enabled = false
	mat.uv1_triplanar = false
	mat.uv1_scale = Vector3.ONE


static func paint(mat: StandardMaterial3D) -> void:
	_plates(mat)
	mat.emission_enabled = true
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	mat.emission_on_uv2 = true
	# The engine moves the second UV only for a material whose detail lies on it, also with the detail off.
	mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	mat.emission_texture = _rim_mask()
	mat.emission_energy_multiplier = 0.0
	light_to(mat, 1.0)


# The rims burn from the crown down to `share` of the body's height, seen from `metres` away.
static func light_to(mat: StandardMaterial3D, share: float, metres := 0.0) -> void:
	mat.uv2_offset.x = (SOFT - DARK) * smoothstep(FAR_M.x, FAR_M.y, metres)
	mat.uv2_offset.y = (HIGH - LOW) * clampf(share, 0.0, 1.0) + 0.5 - HIGH


# The iron copy of a body mesh, made once. `lit` is whether its rims may light.
static func mesh_of(source: Mesh, lit: bool, zinc := false) -> Mesh:
	if not source is ArrayMesh:
		return source
	if not is_made(source, lit, zinc):
		var surfaces := read(source)
		lay(surfaces, lit, zinc)
		keep(source, lit, surfaces, zinc)
	return _made[_key(source, lit, zinc)]


static func _key(source: Mesh, lit: bool, zinc: bool) -> String:
	var key := "%s:%d:%s:%s" % [source.resource_path, source.get_instance_id(), lit, zinc]
	return key


static func is_made(source: Mesh, lit: bool, zinc := false) -> bool:
	return _made.has(_key(source, lit, zinc))


# Nothing at the left, FORM_FULL at the right. _iron() lays each point of his zinc on it by the way it faces.
static func _form_ramp() -> ImageTexture:
	if _ramp == null:
		var image := Image.create_empty(MASK, 4, false, Image.FORMAT_RGB8)
		for x in MASK:
			var light := FORM_FULL * x / (MASK - 1.0)
			image.fill_rect(Rect2i(x, 0, 1, 4), Color(light, light, light).linear_to_srgb())
		_ramp = ImageTexture.create_from_image(image)
	return _ramp


# The light of his coat as from a lamp over him: tops bright, what faces down or lies in a crease dim. So his cells
# stay cells when he lights up, where one light all over made him a flat patch.
static func _form(n: Vector3, outward: float, tone: float) -> float:
	var from_above := lerpf(FORM_UNDER, 1.0, smoothstep(-0.7, 0.8, n.y))
	return from_above * lerpf(FORM_SIDE, 1.0, smoothstep(0.1, FACE + 0.2, outward)) * lerpf(0.6, 1.0, smoothstep(0.45, 1.0, tone))


static func _rim_mask() -> ImageTexture:
	if _mask == null:
		var image := Image.create_empty(MASK, MASK, false, Image.FORMAT_RGB8)
		for y in MASK:
			for x in MASK:
				var u := (x + 0.5) / MASK
				var light := remap(clampf(u, DARK, SOFT), DARK, SOFT, 0.0, GLOW_NEAR) + remap(clampf(u, SOFT, FULL), SOFT, FULL, 0.0, 1.0 - GLOW_NEAR)
				image.set_pixel(x, y, Color(light, light, light).linear_to_srgb() if y >= MASK / 2 else Color.BLACK)
		_mask = ImageTexture.create_from_image(image)
	return _mask


# The iron copy in three steps, so that the long one, lay(), can run on a worker: it touches nothing but these arrays.
static func read(source: ArrayMesh) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in source.get_surface_count():
		var mat := source.surface_get_material(i)
		var arrays := source.surface_get_arrays(i)
		out.append({"arrays": arrays, "iron": mat != null and mat.resource_name == SLOT and arrays[Mesh.ARRAY_COLOR] != null,
			"light": mat != null and mat.resource_name == LIGHT_SLOT})
	return out


static func lay(surfaces: Array[Dictionary], lit: bool, zinc := false) -> void:
	for surface in surfaces:
		if surface.iron:
			_iron(surface.arrays, lit, zinc)
		elif zinc and surface.light:
			_drop_studs(surface.arrays)


static func keep(source: ArrayMesh, lit: bool, surfaces: Array[Dictionary], zinc := false) -> void:
	var out := ArrayMesh.new()
	out.resource_name = source.resource_name
	for i in surfaces.size():
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfaces[i].arrays, [], {}, source.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_name(i, source.surface_get_name(i))
		out.surface_set_material(i, source.surface_get_material(i))
	out.custom_aabb = source.custom_aabb
	_made[_key(source, lit, zinc)] = out


static func _iron(arrays: Array, lit: bool, zinc: bool) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var rims := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var tangents := PackedFloat32Array()
	var low := INF
	var high := -INF
	for at in points:
		low = minf(low, at.y)
		high = maxf(high, at.y)
	var middle := Vector3(0.0, (low + high) * 0.5, 0.0)
	var plate_paint := ZINC_PLATE if zinc else PLATE
	var steel_paint := ZINC_STEEL if zinc else STEEL
	var rust_paint := ZINC_RUST if zinc else RUST
	var patches := FastNoiseLite.new()
	patches.seed = 7
	patches.frequency = 0.55
	patches.fractal_octaves = 3
	for v in points.size():
		var at := points[v]
		var n := normals[v].normalized()
		var was := colours[v]
		var rim := smoothstep(0.55, 0.7, was.r / maxf(was.g, 0.001)) * smoothstep(0.07, 0.12, was.g)
		rims.append(rim)
		var share := (at.y - low) / maxf(high - low, 0.01)
		var outward := n.dot((at - middle).normalized())
		var tone := clampf(was.g / 0.09, 0.45, 1.5)
		if zinc:
			uv2.append(Vector2(clampf(_form(n, outward, tone), 0.5 / MASK, 1.0 - 0.5 / MASK), 0.5))
		else:
			uv2.append(Vector2(0.05 if not lit or rim <= 0.5 else SOFT if outward > FACE else DARK, lerpf(HIGH, LOW, 1.0 - share)))
		var side := Vector3.UP.cross(n)
		if side.length() > 0.35:
			side = side.normalized()
			uv.append(Vector2(-atan2(at.z, at.x) * WRAP_M, -at.y) / TILE_M)
		else:
			side = Vector3.RIGHT
			uv.append(Vector2(at.x, at.z) / TILE_M)
		tangents.append_array([side.x, side.y, side.z, 1.0])
		# The old paint keeps its depth: what lay in a crease stays dark.
		var rusty := smoothstep(0.0, 0.35, patches.get_noise_3dv(at)) * lerpf(0.85, 0.35, clampf(n.y * 0.5 + 0.5, 0.0, 1.0))
		var plate := (plate_paint * tone).lerp(rust_paint * minf(tone, 1.0), rusty)
		var steel := steel_paint.lerp(rust_paint, smoothstep(0.05, 0.4, patches.get_noise_3dv(at * 1.7 + Vector3.ONE * 40.0)) * 0.8)
		var here := plate.lerp(steel, rim)
		here.a = was.a
		colours[v] = here
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_TANGENT] = tangents
	# On pale zinc a rivet head is a white dot from far off, too.
	if not zinc:
		_rivets(arrays, rims, plate_paint * 2.2)


# The model has a small light on each corner of his cells. On pale zinc each is one white dot from far off, and breaks the
# ink line round its cell. The lamps in his cells and his mouth are larger and stay.
static func _drop_studs(arrays: Array) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var part := {}
	var root := func(at: Vector3) -> Vector3:
		while part[at] != at:
			at = part[at]
		return at
	for v in index:
		part[points[v].snappedf(0.001)] = points[v].snappedf(0.001)
	for t in range(0, index.size(), 3):
		var one: Vector3 = root.call(points[index[t]].snappedf(0.001))
		for k in [1, 2]:
			part[root.call(points[index[t + k]].snappedf(0.001))] = one
	var boxes := {}
	for at: Vector3 in part:
		var whose: Vector3 = root.call(at)
		boxes[whose] = boxes[whose].expand(at) if boxes.has(whose) else AABB(at, Vector3.ZERO)
	var kept := PackedInt32Array()
	for t in range(0, index.size(), 3):
		if boxes[root.call(points[index[t]].snappedf(0.001))].size.length() > STUD_M:
			kept.append_array(index.slice(t, t + 3))
	arrays[Mesh.ARRAY_INDEX] = kept


# One rivet head in the middle of every flat of a cell's rim. A flat is two triangles, and its middle is the middle
# of the edge they share, their longest.
static func _rivets(arrays: Array, rims: PackedFloat32Array, head: Color) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var each := 0 if typeof(bones) == TYPE_NIL else floori(float(bones.size()) / points.size())
	var known := {}
	for t in range(0, index.size(), 3):
		var corner := [index[t], index[t + 1], index[t + 2]]
		if corner.any(func(v: int) -> bool: return rims[v] < 0.5):
			continue
		var from: int = corner[0]
		var to: int = corner[1]
		for pair: Array in [[1, 2], [2, 0]]:
			if points[corner[pair[0]]].distance_squared_to(points[corner[pair[1]]]) > points[from].distance_squared_to(points[to]):
				from = corner[pair[0]]
				to = corner[pair[1]]
		var middle := (points[from] + points[to]) * 0.5
		var spot := middle.snappedf(0.01)
		if known.has(spot):
			continue
		known[spot] = true
		var n := (points[corner[2]] - points[corner[0]]).cross(points[corner[1]] - points[corner[0]]).normalized()
		var across := (points[to] - points[from]).normalized()
		var first := points.size()
		for k in RIVET_SIDES + 1:
			var way := across.rotated(n, TAU * k / RIVET_SIDES) if k < RIVET_SIDES else Vector3.ZERO
			points.append(middle + way * RIVET_M + n * (RIVET_M * 0.8 if k == RIVET_SIDES else -0.01))
			normals.append((n + way).normalized())
			colours.append(head)
			uv.append(PLAIN)
			uv2.append(Vector2(0.05, 0.1))
			tangents.append_array([across.x, across.y, across.z, 1.0])
			for b in each:
				bones.append(bones[from * each + b])
				weights.append(weights[from * each + b])
		for k in RIVET_SIDES:
			index.append_array([first + RIVET_SIDES, first + posmod(k + 1, RIVET_SIDES), first + k])
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_INDEX] = index
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	for custom in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		arrays[custom] = null
