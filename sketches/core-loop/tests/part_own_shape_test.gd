extends SceneTree

# A part a player can win is its own thing: the mesh on the ball is the very one that hung on the hook,
# and no other part looks like it.

const Accretion := preload("res://src/build/accretion.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

var checks := T.new("part_own_shape_test")


# The racks only need these two signals to set up their paints.
class Events extends RefCounted:
	@warning_ignore("unused_signal")
	signal run_started(id: String)
	@warning_ignore("unused_signal")
	signal boss_defeated


class Ctx extends RefCounted:
	var events := Events.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var racks := HookRacks.new()
	root.add_child(racks)
	racks.setup(Ctx.new())
	var parts: Array = (ParkDefs.PARTS + ParkDefs.BURDEN_PARTS + ParkDefs.EARNED_PARTS + ParkDefs.RULE_PARTS).filter(ParkDefs.part_in_play)
	var unlike: Array[String] = []
	var shared: Array[String] = []
	var copied: Array[String] = []
	var meshes := {}
	var shapes := {}
	for id: String in parts:
		var piece := Accretion.piece(id)
		# The thing itself is added first, its tier mark after it.
		var mesh: Mesh = (piece.get_child(0) as MeshInstance3D).mesh
		piece.free()
		if mesh != racks.hung_mesh(id):
			unlike.append(id)
		if meshes.has(mesh):
			shared.append("%s=%s" % [id, meshes[mesh]])
			continue
		meshes[mesh] = id
		var faces := mesh.get_faces()
		var shape := var_to_bytes(faces).hex_encode().md5_text()
		if faces.is_empty() or shapes.has(shape):
			copied.append("%s=%s" % [id, shapes.get(shape, "no faces")])
		shapes[shape] = id
	racks.free()
	@warning_ignore("return_value_discarded")
	checks.check("there are parts in play", not parts.is_empty(), "%d parts" % parts.size())
	@warning_ignore("return_value_discarded")
	checks.check("the ball wears what hung on the hook", unlike.is_empty(), _named(unlike, parts))
	@warning_ignore("return_value_discarded")
	checks.check("no two parts share a mesh", shared.is_empty(), _named(shared, parts))
	@warning_ignore("return_value_discarded")
	checks.check("no two meshes are the same geometry", copied.is_empty(), _named(copied, parts))
	quit(checks.verdict())


func _named(wrong: Array[String], parts: Array) -> String:
	return "%d of %d parts: %s" % [wrong.size(), parts.size(), ", ".join(wrong.slice(0, 6))]
