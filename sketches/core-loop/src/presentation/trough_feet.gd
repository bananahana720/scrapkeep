extends RefCounted

# What stands and grows under the Flume's trough and stays when a span comes down: a poured block with a bolted iron
# shoe under every leg, and mud and reeds round the legs that water runs down. bake() runs on the course's worker.

const TroughTimber := preload("res://src/presentation/trough_timber.gd")
const CONCRETE := preload("res://src/presentation/trough_footing.gdshader")
const MUD := preload("res://src/presentation/trough_mud.gdshader")
const WORKS_AH := preload("res://assets/textures/surfaces/works_ah.webp")
const WORKS_NR := preload("res://assets/textures/surfaces/works_nr.webp")
const REEDS := preload("res://assets/models/park/props/flume/reed_clump_b_lod1.glb")

# Half widths of a block at its top and at its foot, how far it stands out of the ground and how deep it goes. It lies
# in the ground, along its slope, and the ground alone carries the ball: a lip of 6 cm already threw it.
const TOP_M := Vector2(0.88, 0.82)
const FOOT_M := Vector2(1.3, 1.2)
const OVER_M := 0.06
const UNDER_M := 1.7
const BURIAL_M := 0.35
const SHOE_M := Vector3(0.62, 0.07, 0.58)
const BOLT_M := Vector3(0.05, 0.13, 0.05)
const BOLT_AT := Vector2(0.50, 0.46)
const FAR_M := 420.0
const RINGS: Array[float] = [0.17, 0.34, 0.5, 0.66, 0.82, 1.0]
const AROUND := 20
const MUD_OVER_M := 0.05
const MUD_FAR_M := 260.0
const REEDS_PER_LEAK := 7
const REED_FAR_M := 170.0
# The earth under a clump lies lower than this and is a darker brown than any blade.
const SOIL_M := 0.35
const SOIL_RED := 0.3

var _materials := {}
var _reeds: Mesh


func _init() -> void:
	var clump := REEDS.instantiate()
	_reeds = _without_soil((clump.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh)
	clump.free()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.8
	_materials["reed"] = paint


# The clump alone. Its model stands on a slab of earth, which hangs in the air as a dark disc on the slopes here.
static func _without_soil(clump: Mesh) -> ArrayMesh:
	var arrays := clump.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var from: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, from.size(), 3):
		var soil := true
		for k in 3:
			var c := colors[from[i + k]]
			soil = soil and points[from[i + k]].y < SOIL_M and c.r > c.g and c.r < SOIL_RED
		if not soil:
			kept.append_array(from.slice(i, i + 3))
	arrays[Mesh.ARRAY_INDEX] = kept
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# Depth needed below `at` so all four bottom corners stay buried below ground.
func burial_for(at: Vector3, side: Vector3, ground: Callable) -> float:
	var fwd := side.cross(Vector3.UP).normalized()
	var lowest := at.y
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var cp := at + side * (FOOT_M.x * sx) + fwd * (FOOT_M.y * sz)
			lowest = minf(lowest, float(ground.call(cp.x, cp.z)))
	return maxf(UNDER_M, at.y - lowest + BURIAL_M)


# The top of a block: along the slope of the ground, and so deep that none of its corners stands out by more than OVER_M.
func top_of(at: Vector3, side: Vector3, ground: Callable) -> Transform3D:
	var fwd := side.cross(Vector3.UP).normalized()
	var rise := func(way: Vector3) -> Vector3:
		var a := at + way
		var b := at - way
		return Vector3(a.x - b.x, float(ground.call(a.x, a.z)) - float(ground.call(b.x, b.z)), a.z - b.z)
	var up: Vector3 = (rise.call(side * TOP_M.x) as Vector3).cross(rise.call(fwd * TOP_M.y)).normalized()
	up *= signf(up.y)
	var across := (side - up * side.dot(up)).normalized()
	var top := Transform3D(Basis(across, up, across.cross(up)), at)
	var out := 0.0
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var corner := top * Vector3(TOP_M.x * x, 0.0, TOP_M.y * z)
			out = maxf(out, corner.y - float(ground.call(corner.x, corner.z)))
	top.origin.y += OVER_M - out
	return top


# `feet`: [where a leg meets the ground, the way across the trough] (with optional burial depth as element 2 and
# the block's top as element 3).
func bake(feet: Array) -> ArrayMesh:
	var stone := TroughTimber.empty()
	var iron := TroughTimber.empty()
	for foot: Array in feet:
		var side: Vector3 = foot[1]
		var under := maxf(UNDER_M, float(foot[2])) if foot.size() > 2 else UNDER_M
		var frame := Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), foot[0])
		var top: Transform3D = foot[3] if foot.size() > 3 else frame.translated_local(Vector3.UP * OVER_M)
		TroughTimber.board(stone, frame.translated_local(Vector3.DOWN * under), top, FOOT_M, TOP_M, 0.0, true)
		_block(iron, top, SHOE_M)
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				_block(iron, top.translated_local(Vector3(BOLT_AT.x * x, 0.0, BOLT_AT.y * z)), BOLT_M)
	return TroughTimber.mesh_of({"stone": stone, "sluice_iron": iron})


static func _block(into: Dictionary, on: Transform3D, size: Vector3) -> void:
	TroughTimber.board(into, on, on.translated_local(Vector3.UP * size.y), Vector2(size.x, size.z), Vector2(size.x, size.z), 0.3, true)


func view(mesh: ArrayMesh, timber: TroughTimber, label := "Footings") -> MeshInstance3D:
	var out := timber.view(mesh)
	out.name = label
	out.visibility_range_end = FAR_M
	for i in mesh.get_surface_count():
		if mesh.surface_get_name(i) == "stone":
			out.set_surface_override_material(i, _material("stone", CONCRETE))
	return out


func _material(slot: String, shader: Shader) -> Material:
	if not _materials.has(slot):
		var out := ShaderMaterial.new()
		out.shader = shader
		if slot == "stone":
			out.set_shader_parameter("works_ah", WORKS_AH)
			out.set_shader_parameter("works_nr", WORKS_NR)
		_materials[slot] = out
	return _materials[slot]


# The wet ground round the foot of a leg that water runs down, laid over the slope it is on.
func puddle(at: Vector3, wide: float, luck: float, ground: Callable) -> Node3D:
	var points := PackedVector3Array([_on(at, Vector2.ZERO, ground)])
	var uvs := PackedVector2Array([Vector2.ZERO])
	var indices := PackedInt32Array()
	for r in RINGS.size():
		for k in AROUND:
			var spot := Vector2.from_angle(TAU * k / AROUND) * RINGS[r]
			points.append(_on(at, spot * wide, ground))
			uvs.append(spot)
			var a := 1 + r * AROUND + k
			var b := 1 + r * AROUND + (k + 1) % AROUND
			if r == 0:
				indices.append_array([0, a, b])
			else:
				indices.append_array([a - AROUND, a, b, a - AROUND, b, b - AROUND])
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var out := Node3D.new()
	out.name = "Leak"
	out.position = at
	var mud := MeshInstance3D.new()
	mud.name = "Mud"
	mud.mesh = mesh
	mud.material_override = _material("mud", MUD)
	mud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mud.visibility_range_end = MUD_FAR_M
	mud.set_instance_shader_parameter("luck", luck)
	out.add_child(mud)
	var green := MultiMesh.new()
	green.transform_format = MultiMesh.TRANSFORM_3D
	green.mesh = _reeds
	green.instance_count = REEDS_PER_LEAK
	for k in REEDS_PER_LEAK:
		var turn := fmod(luck * 7.0 + k * 0.618034, 1.0) * TAU
		var spot := Vector2.from_angle(turn) * wide * lerpf(0.42, 0.78, fmod(luck * 3.0 + k * 0.38, 1.0))
		var size := lerpf(0.45, 1.0, fmod(luck * 5.0 + k * 0.71, 1.0))
		green.set_instance_transform(k, Transform3D(Basis(Vector3.UP, turn * 3.0).scaled(Vector3.ONE * size), _on(at, spot, ground) + Vector3.DOWN * (MUD_OVER_M + 0.04)))
	var reeds := MultiMeshInstance3D.new()
	reeds.name = "Reeds"
	reeds.multimesh = green
	reeds.material_override = _materials["reed"]
	reeds.visibility_range_end = REED_FAR_M
	out.add_child(reeds)
	return out


static func _on(at: Vector3, off: Vector2, ground: Callable) -> Vector3:
	return Vector3(off.x, float(ground.call(at.x + off.x, at.z + off.y)) - at.y + MUD_OVER_M, off.y)
