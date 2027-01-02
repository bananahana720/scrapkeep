extends Resource

# One triangle for each kind of mesh the models bring that load before the pilots are shown: the
# same material switches and the same vertex layout, which together decide what the graphics
# driver has to compile. FirstDraws asks for them. tools/first_meshes.gd writes the file.

@export var materials: Array[Material] = []
@export var surfaces: Array[Dictionary] = []


## The same for what the arena of a boss adds to the park before it (tools/boss_meshes.gd).
static func of_boss(kind: String) -> String:
	return "res://assets/generated/boss_meshes_%s.tres" % kind


## The same for what a park and its hordes draw and no park before it did (tools/park_meshes.gd).
static func of_park(map_id: String) -> String:
	return "res://assets/generated/park_meshes_%s.tres" % map_id


## Has the shader of one of them made beside the play. A mesh waits for the shader of its paint, and the picture with it,
## so all paints are read before the first mesh is asked for.
func read_paint(at: int) -> void:
	@warning_ignore("return_value_discarded")
	materials[at].get_rid()


## Asks the driver for one of them. Whoever asks frees the mesh later, and holds this file until then.
func ask(at: int) -> RID:
	var surface := surfaces[at].duplicate()
	surface.material = materials[at].get_rid()
	return RenderingServer.mesh_create_from_surfaces([surface])
