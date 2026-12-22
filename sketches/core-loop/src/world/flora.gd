extends Node3D

# The plants of a park: one batch per species and step of detail, plus one mesh
# of litter and contact shade draped over the ground under all of them.

const Rows := preload("res://src/world/flora_rows.gd")
const LEAF := preload("res://assets/shaders/flora_leaf.gdshader")
const BARK := preload("res://assets/shaders/flora_bark.gdshader")
const LITTER := preload("res://assets/shaders/flora_litter.gdshader")
const DRIFT := preload("res://assets/shaders/flora_drift.gdshader")
const LEAF_M := 0.065		# a real leaf
const LEAF_SEEN_M := 45.0
# The wind of flora.gdshaderinc and flora_drift.gdshader.
const WIND := Vector2(0.82, 0.57)
const DIR := "res://assets/plants/"
const FADE_M := 4.0
const PATCH_CELLS := 14
const LITTER_TILE := Rect2(0.5, 0.5, 0.25, 0.25)

var _materials: Array[ShaderMaterial] = []


static func stands_for(map) -> Array:
	return Rows.STANDS.get(map.get("title"), [])


# `stands` are [species, x, z, turn in degrees, size] with an optional height over the ground;
# `ground` is (x, z, lift) -> Vector3.
static func build(parent: Node3D, stands: Array, ground: Callable) -> Node3D:
	if stands.is_empty():
		return null
	var holder := new()
	holder.name = "Flora"
	parent.add_child(holder)
	holder._plant(stands, ground)
	return holder


# The plants give way to the ball; a radius of 0 means there is none.
func push_from(centre: Vector3, radius: float) -> void:
	for material in _materials:
		material.set_shader_parameter("ball", Vector4(centre.x, centre.y, centre.z, radius))


# Another light than the one the plants were matched to: the leaves' colour, and the bark's, times these.
func shade(by: Vector3, bark := Vector3.ONE) -> void:
	for material in _materials:
		if material.shader == BARK:
			material.set_shader_parameter("shade", bark)
		var tint = material.get_shader_parameter("tint")
		if tint is Vector3:
			material.set_shader_parameter("tint", tint * by)


# Each step of detail holds this many times as far: for a small place with few plants, seen from standing still.
func hold_detail(by: float) -> void:
	for material in _materials:
		for fade in ["near_fade", "far_fade"]:
			var across = material.get_shader_parameter(fade)
			if across is Vector2:
				material.set_shader_parameter(fade, Vector2(across.y * by - FADE_M, across.y * by))


func _plant(stands: Array, ground: Callable) -> void:
	var placed := {}
	for stand: Array in stands:
		var species: String = stand[0]
		var at: Vector3 = ground.call(float(stand[1]), float(stand[2]), 0.0)
		if stand.size() > 5:
			at.y += float(stand[5])
		if not placed.has(species):
			placed[species] = [] as Array[Transform3D]
		var basis := Basis(Vector3.UP, deg_to_rad(stand[3]))
		if Rows.SPECIES[species].get("lies", false):
			basis = Basis(Quaternion(Vector3.UP, _slope(ground, at))) * basis
		placed[species].append(Transform3D(basis.scaled(Vector3.ONE * float(stand[4])), at))
	for species: String in placed:
		_batch(species, placed[species])
	_shed(stands, ground)
	litter(self, stands, ground)


# The litter and contact shade at the feet of `stands`, one mesh draped on the ground.
static func litter(parent: Node3D, stands: Array, ground: Callable) -> void:
	var patches := SurfaceTool.new()
	patches.begin(Mesh.PRIMITIVE_TRIANGLES)
	var patched := 0
	for stand: Array in stands:
		var radius := float(Rows.SPECIES[stand[0]].litter) * float(stand[4])
		if radius <= 0.0:
			continue
		var at: Vector3 = ground.call(float(stand[1]), float(stand[2]), 0.0)
		_patch(patches, ground, at, radius, deg_to_rad(stand[3]))
		patched += 1
	if patched == 0:
		return
	var material := ShaderMaterial.new()
	material.shader = LITTER
	material.set_shader_parameter("albedo_tex", load(DIR + "w1_leaf.png"))
	patches.generate_normals()
	var view := MeshInstance3D.new()
	view.name = "Litter"
	view.mesh = patches.commit()
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)


# Metres the nearest step of a species reaches, for whoever places it itself.
static func near_reach(species: String) -> float:
	return Rows.SPECIES[species].reach[0]


# One step of detail of a species with its materials on, for whoever places it.
static func plant_mesh(species: String, step: int) -> ArrayMesh:
	var row: Dictionary = Rows.SPECIES[species]
	var scene := (load(row.model) as PackedScene).instantiate()
	var source := scene.find_child("lod%d" % step, true, false) as MeshInstance3D
	var mesh := source.mesh.duplicate() as ArrayMesh
	scene.free()
	var reach: Array = row.reach
	for i in mesh.get_surface_count():
		var bark: bool = mesh.surface_get_material(i).resource_name == "bark"
		var sheet: String = row.get("bark", "w1_bark") if bark else row.get("atlas", "w1_leaf")
		var material := ShaderMaterial.new()
		material.shader = BARK if bark else LEAF
		material.set_shader_parameter("albedo_tex", load(DIR + sheet + ".png"))
		material.set_shader_parameter("normal_tex", load(DIR + sheet + "_n.png"))
		for key in ["sway", "flutter", "bend"]:
			material.set_shader_parameter(key, row[key])
		if step > 0:
			material.set_shader_parameter("near_fade", Vector2(reach[step - 1] - FADE_M, reach[step - 1]))
		material.set_shader_parameter("far_fade", Vector2(reach[step] - FADE_M, reach[step]))
		if not bark:
			var tint: Color = row.tint
			material.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		mesh.surface_set_material(i, material)
	return mesh


func _batch(species: String, xfs: Array) -> void:
	for step in (Rows.SPECIES[species].reach as Array).size():
		var mesh := plant_mesh(species, step)
		for i in mesh.get_surface_count():
			_materials.append(mesh.surface_get_material(i) as ShaderMaterial)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = xfs.size()
		for i in xfs.size():
			multi.set_instance_transform(i, xfs[i])
		var view := MultiMeshInstance3D.new()
		view.name = "%s_%d" % [species, step]
		view.multimesh = multi
		add_child(view)


# Leaves in the air under the trees that shed, all of a park's in one batch.
func _shed(stands: Array, ground: Callable) -> void:
	var at: Array[Vector3] = []
	var falls: Array[Color] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for stand: Array in stands:
		var row: Dictionary = Rows.SPECIES[stand[0]]
		var size: float = stand[4]
		var foot: Vector3 = ground.call(float(stand[1]), float(stand[2]), 0.0)
		for i in int(row.get("drop", 0)):
			var crown: Array = row.crown
			var off := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * float(crown[0]) * size
			var start := foot + Vector3(off.x, rng.randf_range(crown[1], crown[2]) * size, off.y)
			var lands := Vector2(start.x, start.z) + WIND * 1.8
			var floor_y: float = (ground.call(lands.x, lands.y, 0.0) as Vector3).y
			at.append(start)
			falls.append(Color(rng.randf(), start.y - floor_y, float(row.get("fallen", 0.0)), rng.randf()))
	if at.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(LEAF_M, LEAF_M)
	var material := ShaderMaterial.new()
	material.shader = DRIFT
	material.set_shader_parameter("albedo_tex", load(DIR + "w1_leaf.png"))
	quad.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = quad
	multi.instance_count = at.size()
	var box := AABB(at[0], Vector3.ZERO)
	for i in at.size():
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i]))
		multi.set_instance_custom_data(i, falls[i])
		box = box.expand(at[i]).expand(at[i] - Vector3.UP * falls[i].g)
	var view := MultiMeshInstance3D.new()
	view.name = "Drift"
	view.multimesh = multi
	view.custom_aabb = box.grow(3.0)
	view.visibility_range_end = box.size.length() * 0.5 + LEAF_SEEN_M
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


static func _slope(ground: Callable, at: Vector3) -> Vector3:
	var dx: float = (ground.call(at.x + 0.6, at.z, 0.0) as Vector3).y - (ground.call(at.x - 0.6, at.z, 0.0) as Vector3).y
	var dz: float = (ground.call(at.x, at.z + 0.6, 0.0) as Vector3).y - (ground.call(at.x, at.z - 0.6, 0.0) as Vector3).y
	return Vector3(-dx, 1.2, -dz).normalized()


# A square of ground-hugging mesh. COLOR.r is the distance from the foot, 0..1.
static func _patch(st: SurfaceTool, ground: Callable, at: Vector3, radius: float, turn: float) -> void:
	# A tuft needs no finer net than a tree.
	var cells := clampi(ceili(radius * 6.0), 4, PATCH_CELLS)
	var points: Array[Vector3] = []
	var reach: Array[float] = []
	var uvs: Array[Vector2] = []
	for j in cells + 1:
		for i in cells + 1:
			var u := float(i) / cells
			var v := float(j) / cells
			var off := Vector2(u - 0.5, v - 0.5) * 2.0
			var world := off.rotated(turn) * radius + Vector2(at.x, at.z)
			var y: float = (ground.call(world.x, world.y, 0.0) as Vector3).y
			# A low mound where the roots have held the soil.
			points.append(Vector3(world.x, y + 0.02 + minf(0.12, 0.07 * radius) * exp(-off.length_squared() * 9.0), world.y))
			reach.append(minf(1.0, off.length()))
			uvs.append(LITTER_TILE.position + Vector2(u, v) * LITTER_TILE.size)
	for j in cells:
		for i in cells:
			var a := j * (cells + 1) + i
			var b := a + cells + 1
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.set_color(Color(reach[k], 0, 0, 1))
				st.set_uv(uvs[k])
				st.add_vertex(points[k])
