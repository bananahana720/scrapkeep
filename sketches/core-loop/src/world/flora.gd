extends Node3D

# The plants of a park: one batch per species and step of detail, plus one mesh
# of litter and contact shade draped over the ground under all of them.

const Rows := preload("res://src/world/flora_rows.gd")
const LEAF := preload("res://assets/shaders/flora_leaf.gdshader")
const BARK := preload("res://assets/shaders/flora_bark.gdshader")
const LITTER := preload("res://assets/shaders/flora_litter.gdshader")
const DIR := "res://assets/plants/"
const FADE_M := 4.0
const PATCH_CELLS := 14
const LITTER_TILE := Rect2(0.5, 0.5, 0.25, 0.25)

var _materials: Array[ShaderMaterial] = []


static func build(parent: Node3D, map, ground: Callable) -> Node3D:
	var stands: Array = Rows.STANDS.get(map.get("title"), [])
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


func _plant(stands: Array, ground: Callable) -> void:
	var placed := {}
	var patches := SurfaceTool.new()
	patches.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stand: Array in stands:
		var species: String = stand[0]
		var at: Vector3 = ground.call(float(stand[1]), float(stand[2]), 0.0)
		var size: float = stand[4]
		if not placed.has(species):
			placed[species] = [] as Array[Transform3D]
		placed[species].append(Transform3D(Basis(Vector3.UP, deg_to_rad(stand[3])).scaled(Vector3.ONE * size), at))
		_patch(patches, ground, at, float(Rows.SPECIES[species].litter) * size, deg_to_rad(stand[3]))
	for species: String in placed:
		_batch(species, placed[species])
	var litter := ShaderMaterial.new()
	litter.shader = LITTER
	litter.set_shader_parameter("albedo_tex", load(DIR + "w1_leaf.png"))
	patches.generate_normals()
	var view := MeshInstance3D.new()
	view.name = "Litter"
	view.mesh = patches.commit()
	view.material_override = litter
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


func _batch(species: String, xfs: Array) -> void:
	var row: Dictionary = Rows.SPECIES[species]
	var scene := (load(row.model) as PackedScene).instantiate()
	var reach: Array = row.reach
	for step in reach.size():
		var source := scene.find_child("lod%d" % step, true, false) as MeshInstance3D
		var mesh := source.mesh.duplicate() as ArrayMesh
		for i in mesh.get_surface_count():
			var bark: bool = mesh.surface_get_material(i).resource_name == "bark"
			var material := ShaderMaterial.new()
			material.shader = BARK if bark else LEAF
			material.set_shader_parameter("albedo_tex", load(DIR + ("w1_bark.png" if bark else "w1_leaf.png")))
			material.set_shader_parameter("normal_tex", load(DIR + ("w1_bark_n.png" if bark else "w1_leaf_n.png")))
			for key in ["sway", "flutter", "bend"]:
				material.set_shader_parameter(key, row[key])
			if step > 0:
				material.set_shader_parameter("near_fade", Vector2(reach[step - 1] - FADE_M, reach[step - 1]))
			material.set_shader_parameter("far_fade", Vector2(reach[step] - FADE_M, reach[step]))
			if not bark:
				var tint: Color = row.tint
				material.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
			mesh.surface_set_material(i, material)
			_materials.append(material)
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
	scene.free()


# A square of ground-hugging mesh. COLOR.r is the distance from the foot, 0..1.
func _patch(st: SurfaceTool, ground: Callable, at: Vector3, radius: float, turn: float) -> void:
	var points: Array[Vector3] = []
	var reach: Array[float] = []
	var uvs: Array[Vector2] = []
	for j in PATCH_CELLS + 1:
		for i in PATCH_CELLS + 1:
			var u := float(i) / PATCH_CELLS
			var v := float(j) / PATCH_CELLS
			var off := Vector2(u - 0.5, v - 0.5) * 2.0
			var world := off.rotated(turn) * radius + Vector2(at.x, at.z)
			var y: float = (ground.call(world.x, world.y, 0.0) as Vector3).y
			# A low mound where the roots have held the soil.
			points.append(Vector3(world.x, y + 0.02 + 0.07 * radius * exp(-off.length_squared() * 9.0), world.y))
			reach.append(minf(1.0, off.length()))
			uvs.append(LITTER_TILE.position + Vector2(u, v) * LITTER_TILE.size)
	for j in PATCH_CELLS:
		for i in PATCH_CELLS:
			var a := j * (PATCH_CELLS + 1) + i
			var b := a + PATCH_CELLS + 1
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.set_color(Color(reach[k], 0, 0, 1))
				st.set_uv(uvs[k])
				st.add_vertex(points[k])
