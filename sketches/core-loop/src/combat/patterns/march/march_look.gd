extends RefCounted

# What the marchers wear: the far figure of each world's own small machine as one mesh, all of one height, so that a rank
# of them reads the same in every world.

const WornPaint := preload("res://src/core/worn_paint.gd")
const FIGURE := "res://assets/models/machines/%s_far.glb"
const KINDS: Array[String] = ["chaser", "burrower", "lamp_swarm", "ramp_flipper"]
# Longest side across or up, and a limit for the way it looks.
const SIZE_M := 1.9

var _made: Dictionary[int, ArrayMesh] = {}


func of_world(world: int) -> ArrayMesh:
	var n := clampi(world, 1, KINDS.size()) - 1
	if not _made.has(n):
		_made[n] = _make(KINDS[n])
	return _made[n]


static func loose() -> ShaderMaterial:
	return WornPaint.material()


static func _make(kind: String) -> ArrayMesh:
	var scene: Node = (load(FIGURE % kind) as PackedScene).instantiate()
	var parts: Array[MeshInstance3D] = []
	var all := AABB()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		all = part.mesh.get_aabb() if parts.is_empty() else all.merge(part.mesh.get_aabb())
		parts.append(part)
	var size := SIZE_M / maxf(all.size.x, maxf(all.size.y, all.size.z))
	# They look along +z here, and stand on 0.
	var turned := Basis(Vector3.UP, PI).scaled(Vector3.ONE * size)
	var tool := SurfaceTool.new()
	for part in parts:
		for i in part.mesh.get_surface_count():
			tool.append_from(part.mesh, i, Transform3D(turned, Vector3(0.0, -all.position.y * size, 0.0)))
	scene.free()
	return tool.commit()
