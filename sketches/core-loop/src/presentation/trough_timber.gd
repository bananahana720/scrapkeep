extends RefCounted

# The timber that holds the Flume's trough up: a cradle and a pair of raking legs under every bent, cut down to the
# wall where the trough's wall is low. Models are read on the main thread, bake() runs on the course's worker, view() is
# the main thread's again. Every piece of the trestle is one mesh, so a span that falls takes its timber along.

const BEAM := preload("res://src/presentation/trough_beam.gdshader")
const CRADLE := preload("res://assets/models/world_one/trough_cradle.glb")
const BOARDS_AH := preload("res://assets/textures/surfaces/trough_staves_ah.webp")
const BOARDS_NR := preload("res://assets/textures/surfaces/trough_staves_nr.webp")
const BAND := preload("res://assets/models/world_one/trough_band.glb")
const LEGS := {
	12.0: preload("res://assets/models/world_one/trough_legs_12.glb"),
	24.0: preload("res://assets/models/world_one/trough_legs_24.glb"),
	48.0: preload("res://assets/models/world_one/trough_legs_48.glb"),
}
# The legs hang under the cradle's cap beam.
const LEGS_TOP := Vector3(0.0, -1.62, 0.0)
# The cheek posts end this far over the wall they hold, and a wall this high keeps the whole cradle.
const OVER_RIM_M := 0.2
const FULL_WALL_M := 9.0
const FAR_M := 620.0
# The trough's own inner face. What the cradle has further in would stand in the ball's way and stop nothing.
const INSIDE_M := 7.12
const INSIDE_MID := Vector2(1.0, 7.0)
# A face this square to its beam is a sawn end.
const END := 0.7
const WELD_M := 0.004

var _cradle: Array[Dictionary] = []
var _legs := {}
var _band: Array[Dictionary] = []
var _materials := {}


func _init() -> void:
	_cradle = _surfaces(CRADLE)
	for surface in _cradle:
		for i in surface.points.size():
			surface.points[i] = _outside(surface.points[i])
	_band = _surfaces(BAND)
	for tall: float in LEGS:
		_legs[tall] = _surfaces(LEGS[tall])


# `bents`: {"frame": where the trough's floor line crosses it, X to the right, "tall": metres down to the lower foot,
# "walls": how high the left and the right wall stand there}. One with "band" is only an iron hoop. Null when there are none.
func bake(bents: Array) -> ArrayMesh:
	var by_slot := {}
	for bent: Dictionary in bents:
		var walls: Vector2 = bent.walls
		if bent.has("band"):
			for surface in _band:
				_add(by_slot, _cut(surface, walls), bent.frame)
			continue
		for surface in _cradle:
			_add(by_slot, _cut(surface, walls), bent.frame)
		if bent.tall < -LEGS_TOP.y:
			continue
		for surface: Dictionary in _legs[_size(bent.tall + LEGS_TOP.y)]:
			_add(by_slot, surface, bent.frame * Transform3D(Basis.IDENTITY, LEGS_TOP))
	if by_slot.is_empty():
		return null
	var mesh := ArrayMesh.new()
	for slot: String in by_slot:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = by_slot[slot].points
		arrays[Mesh.ARRAY_NORMAL] = by_slot[slot].normals
		arrays[Mesh.ARRAY_COLOR] = by_slot[slot].colors
		arrays[Mesh.ARRAY_TEX_UV] = by_slot[slot].grains
		arrays[Mesh.ARRAY_TEX_UV2] = by_slot[slot].lucks
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, slot)
	return mesh


func view(mesh: ArrayMesh) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.name = "Timber"
	out.mesh = mesh
	out.visibility_range_end = FAR_M
	for i in mesh.get_surface_count():
		out.set_surface_override_material(i, _material(mesh.surface_get_name(i)))
	return out


func _material(slot: String) -> ShaderMaterial:
	if not _materials.has(slot):
		var out := ShaderMaterial.new()
		out.shader = BEAM
		out.set_shader_parameter("iron", slot.contains("iron"))
		dress_shell(out)
		_materials[slot] = out
	return _materials[slot]


static func _outside(p: Vector3) -> Vector3:
	var off := Vector2(maxf(absf(p.x) - INSIDE_MID.x, 0.0), p.y - INSIDE_MID.y)
	if off.length() >= INSIDE_M or off.x == 0.0:
		return p
	off = off.normalized() * INSIDE_M
	return Vector3((off.x + INSIDE_MID.x) * signf(p.x), off.y + INSIDE_MID.y, p.z)


# The boards the trough itself is made of, cut out of scans by tools/pack_staves.py.
func dress_shell(shell: ShaderMaterial) -> void:
	shell.set_shader_parameter("boards_ah", BOARDS_AH)
	shell.set_shader_parameter("boards_nr", BOARDS_NR)


static func _size(tall: float) -> float:
	for size: float in LEGS:
		if size >= tall:
			return size
	return LEGS.keys().max()


# Each surface as loose triangles, named after its material.
static func _surfaces(model: PackedScene) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var root := model.instantiate()
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = part.transform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var normals: PackedVector3Array = Transform3D(part.transform.basis) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			var loose := {"slot": part.mesh.surface_get_material(s).resource_name,
				"points": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray()}
			for i in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
				loose.points.append(points[i])
				loose.normals.append(normals[i])
				loose.colors.append(arrays[Mesh.ARRAY_COLOR][i] if arrays[Mesh.ARRAY_COLOR] != null else Color.WHITE)
			_lay_grain(loose)
			out.append(loose)
	root.free()
	return out


# Finds each beam (triangles that share corners) and lays metres along its longest edge and across it.
static func _lay_grain(loose: Dictionary) -> void:
	var points: PackedVector3Array = loose.points
	var beam_of: Array[int] = []
	var at_corner := {}
	for i in points.size():
		var key := Vector3i((points[i] / WELD_M).round())
		if i % 3 == 0:
			beam_of.append(beam_of.size())
		var other: int = at_corner.get_or_add(key, i / 3)
		var a := _root(beam_of, i / 3)
		var b := _root(beam_of, other)
		beam_of[maxi(a, b)] = mini(a, b)
	var longest := {}
	for i in points.size():
		var beam := _root(beam_of, i / 3)
		var edge := points[i - 2 if i % 3 == 2 else i + 1] - points[i]
		if edge.length_squared() > (longest.get(beam, Vector3.ZERO) as Vector3).length_squared() * 1.0001:
			longest[beam] = edge
	var grains := PackedVector2Array()
	var lucks := PackedVector2Array()
	var alongs := PackedVector3Array()
	var acrosses := PackedVector3Array()
	for i in points.size():
		var beam := _root(beam_of, i / 3)
		var along: Vector3 = (longest[beam] as Vector3).normalized()
		var normal: Vector3 = loose.normals[i - i % 3]
		var ends := absf(normal.dot(along)) > END
		var across := (normal.cross(along) if not ends else normal.cross(Vector3.UP if absf(normal.y) < 0.7 else Vector3.RIGHT)).normalized()
		if ends:
			along = across.cross(normal).normalized()
		alongs.append(along)
		acrosses.append(across)
		grains.append(Vector2(points[i].dot(along), points[i].dot(across)))
		lucks.append(Vector2(fmod(beam * 0.618034 + 0.13, 1.0), 1.0 if ends else 0.0))
	loose["grains"] = grains
	loose["lucks"] = lucks
	loose["alongs"] = alongs
	loose["acrosses"] = acrosses


static func _root(beam_of: Array[int], i: int) -> int:
	while beam_of[i] != i:
		i = beam_of[i]
	return i


# Takes off what stands above a low wall, and flattens what reaches through its top.
static func _cut(surface: Dictionary, walls: Vector2) -> Dictionary:
	var tops := [walls.x + OVER_RIM_M, walls.y + OVER_RIM_M]
	if minf(walls.x, walls.y) >= FULL_WALL_M:
		return surface
	var from: PackedVector3Array = surface.points
	var out := {"slot": surface.slot}
	out.merge(_empty())
	for i in range(0, from.size(), 3):
		var side := 0 if from[i].x + from[i + 1].x + from[i + 2].x < 0.0 else 1
		var top: float = INF if walls[side] >= FULL_WALL_M else tops[side]
		if minf(minf(from[i].y, from[i + 1].y), from[i + 2].y) >= top:
			continue
		for k in range(i, i + 3):
			var lowered := minf(top - from[k].y, 0.0)
			out.points.append(from[k] + Vector3(0.0, lowered, 0.0))
			out.grains.append(surface.grains[k] + Vector2(surface.alongs[k].y, surface.acrosses[k].y) * lowered)
			out.lucks.append(surface.lucks[k])
			out.normals.append(surface.normals[k])
			out.colors.append(surface.colors[k])
	return out


static func _empty() -> Dictionary:
	return {"points": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(),
		"grains": PackedVector2Array(), "lucks": PackedVector2Array()}


static func _add(by_slot: Dictionary, surface: Dictionary, frame: Transform3D) -> void:
	if not by_slot.has(surface.slot):
		by_slot[surface.slot] = _empty()
	var into: Dictionary = by_slot[surface.slot]
	into.points.append_array(frame * (surface.points as PackedVector3Array))
	into.normals.append_array(Transform3D(frame.basis) * (surface.normals as PackedVector3Array))
	into.colors.append_array(surface.colors)
	into.grains.append_array(surface.grains)
	into.lucks.append_array(surface.lucks)
