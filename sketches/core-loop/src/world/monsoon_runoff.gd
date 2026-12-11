extends MeshInstance3D

const Flood := preload("res://src/world/flood.gd")

const START := -6.0
const LENGTH := 24.0
const COLUMNS := 20
const ROWS := 60
const DEPTH := 0.055

var _field: Node
var _terrain: RefCounted
var _owner := ""


func setup(ctx) -> void:
	name = "MonsoonRunoff"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_terrain = ctx.terrain
	_field = ctx.build.field
	mesh = _sheet()
	material_override = Flood.water_material(true)
	_register.call_deferred()


func _register() -> void:
	if not is_inside_tree() or get_parent().is_queued_for_deletion() or not is_instance_valid(_field):
		return
	_owner = _field.next_owner_key("runoff")
	_field.register_dynamic_material("water", _owner, _sample)


func _exit_tree() -> void:
	if _owner != "" and is_instance_valid(_field):
		_field.unregister_material("water", _owner)
	_owner = ""


static func _centre(t: float) -> float:
	return sin(t * TAU * 1.25) * 0.74 - sin(t * TAU * 2.5) * 0.18


static func _half_width(t: float) -> float:
	return (3.85 + 0.55 * sin(12.0 * t) + 0.27 * sin(25.0 * t)) * sqrt(maxf(0.0, 4.0 * t * (1.0 - t)))


func _sample(at: Vector3) -> Dictionary:
	var p := to_local(at)
	var t := (p.z - START) / LENGTH
	if t <= 0.0 or t >= 1.0 or absf(p.x - _centre(t)) > _half_width(t):
		return {}
	var level: float = _terrain.height(at.x, at.z) + DEPTH
	return {"surface_y": level} if at.y >= level - 0.5 else {}


func _sheet() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var points := PackedVector2Array()
	var indices := PackedInt32Array()
	var stride := COLUMNS + 1
	for row in ROWS + 1:
		var t := float(row) / ROWS
		var width := _half_width(t)
		for column in COLUMNS + 1:
			var u := float(column) / COLUMNS
			var pos := Vector3(_centre(t) + (u * 2.0 - 1.0) * width, 0.0, START + t * LENGTH)
			var world := to_global(pos)
			vertices.append(pos)
			uvs.append(Vector2(u, t))
			points.append(Vector2(world.x, world.z))
			if column > 0 and row > 0:
				var i := row * stride + column
				if row > 1:
					indices.append_array(PackedInt32Array([i - stride - 1, i - stride, i]))
				if row < ROWS:
					indices.append_array(PackedInt32Array([i - stride - 1, i, i - 1]))
	var heights: PackedFloat64Array = _terrain.heights(points)
	for i in vertices.size():
		vertices[i].y = heights[i] - global_position.y + DEPTH
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return surface
