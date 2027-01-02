extends VisualInstance3D

# Casts a machine's shadow in place of its skin, from a shape of its own. The skin is cut into hundreds of hard-edged
# pieces, so its steps of detail cannot join across an edge and stay heavy. A shadow needs no edges, paint or glass: here
# the points are joined first, and the steps come out about twice as true for the same triangles.
# It is no GeometryInstance3D on purpose: whoever gathers a machine's drawn parts, to hide, paint or break them, must not
# find a second body.

# How much sooner than for anything that is seen the engine takes the next step.
const SOONER := 0.1
# Points nearer to each other than this, on the same bone, become one.
const JOIN_M := 0.0005
const SPLIT_DEG := 60.0
const LINK := "casts_for_it"

var _mesh: Mesh


static func stand_in(skin: MeshInstance3D, mesh: Mesh) -> void:
	var body := new()
	body.name = "MachineShadow"
	body._mesh = mesh
	body.set_base(mesh.get_rid())
	var drawn := body.get_instance()
	RenderingServer.instance_geometry_set_cast_shadows_setting(drawn, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	RenderingServer.instance_geometry_set_lod_bias(drawn, SOONER)
	skin.add_child(body)
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.set_meta("no_shadow", true)
	skin.set_meta(LINK, body)


# The skin has found its bones by now: it enters the tree before its children.
func _enter_tree() -> void:
	var bones := (get_parent() as MeshInstance3D).get_skin_reference()
	if bones != null:
		RenderingServer.instance_attach_skeleton(get_instance(), bones.get_skeleton())


# Whoever turns a part's shadow on or off calls this. True when something else casts for the part.
static func turn(part: GeometryInstance3D, on: bool) -> bool:
	if not part.has_meta(LINK):
		return false
	(part.get_meta(LINK) as Node3D).visible = on
	return true


# A mesh of the same outline that only a shadow can use: points, bones and steps of detail, no normals, paint or glass.
static func welded(mesh: Mesh, surface := 0) -> ArrayMesh:
	var was := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = was[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = was[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = was[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bones.size() / points.size()
	var seen := {}
	var into := PackedInt32Array()
	var new_points := PackedVector3Array()
	var new_bones := PackedInt32Array()
	var new_weights := PackedFloat32Array()
	for i in points.size():
		var key := [points[i].snappedf(JOIN_M), bones[i * per]]
		if not seen.has(key):
			seen[key] = new_points.size()
			new_points.append(points[i])
			new_bones.append_array(bones.slice(i * per, i * per + per))
			new_weights.append_array(weights.slice(i * per, i * per + per))
		into.append(seen[key])
	var new_index := PackedInt32Array()
	var index: PackedInt32Array = was[Mesh.ARRAY_INDEX]
	for j in range(0, index.size(), 3):
		var a := into[index[j]]
		var b := into[index[j + 1]]
		var c := into[index[j + 2]]
		if a != b and b != c and a != c:
			new_index.append_array([a, b, c])
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = new_points
	made[Mesh.ARRAY_BONES] = new_bones
	made[Mesh.ARRAY_WEIGHTS] = new_weights
	made[Mesh.ARRAY_INDEX] = new_index
	var steps := ImporterMesh.new()
	steps.add_surface(Mesh.PRIMITIVE_TRIANGLES, made)
	steps.generate_lods(SPLIT_DEG, 0.0, [])
	return steps.get_mesh()
