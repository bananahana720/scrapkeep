extends Node3D

const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")
const Self := preload("res://src/world/wave_cross.gd")

const KIND := "arena_wave"
const ARM_M := 1.6
const INNER_M := 0.66
const ARM_WIDTH_M := 0.34
const MAX_HEIGHT_SHARE := 0.08
const SPAN_M := (2.0 * ARM_M + ARM_WIDTH_M) * 0.70710678
const START_SCALE := 2.2
const TIPS_OPEN_SHARE := 0.04
const TIPS_KEEP_SHARE := 0.036

static var _cached_tips: ArrayMesh
static var _cached_distant_cross: ArrayMesh
static var _cached_materials := {}

var _tips: ArrayMesh
var _distant_cross: ArrayMesh
var shape := ""
var _lead_s := 0.0
var _hold_s := 0.0
var _age := 0.0


static func _shared_material(color: Color) -> StandardMaterial3D:
	if not _cached_materials.has(color):
		var mat := Palette.unshaded(color)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		_cached_materials[color] = mat
	return _cached_materials[color]


static func warm_views() -> Array[Node3D]:
	if _cached_tips == null:
		_cached_tips = _mesh(INNER_M, ARM_WIDTH_M)
	if _cached_distant_cross == null:
		_cached_distant_cross = _mesh(0.0, 0.5)
	var color: Color = EventKinds.world_row(KIND).get("color", Palette.HAZARD)
	var mat := _shared_material(color)
	var out: Array[Node3D] = []
	for mesh in [_cached_tips, _cached_distant_cross]:
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.material_override = mat
		out.append(view)
	return out


static func reset_for_tests() -> void:
	_cached_tips = null
	_cached_distant_cross = null
	_cached_materials.clear()


static func mark(parent: Node, spots: Array, lead_s: float, hold_s := 0.0) -> Node3D:
	var cross := Self.new()
	cross.name = "ArenaWaveMarks"
	cross.process_priority = 100
	cross._lead_s = maxf(lead_s, 0.001)
	cross._hold_s = hold_s
	cross.shape = String(EventKinds.world_row(KIND).get("shape", ""))
	parent.add_child(cross)
	if _cached_tips == null:
		_cached_tips = _mesh(INNER_M, ARM_WIDTH_M)
	if _cached_distant_cross == null:
		_cached_distant_cross = _mesh(0.0, 0.5)
	cross._tips = _cached_tips
	cross._distant_cross = _cached_distant_cross
	var color: Color = EventKinds.world_row(KIND).get("color", Palette.HAZARD)
	var material := _shared_material(color)
	for spot in spots:
		var arms := MeshInstance3D.new()
		arms.mesh = cross._distant_cross
		arms.material_override = material
		cross.add_child(arms)
		arms.global_position = spot
	cross._close()
	return cross


func _physics_process(delta: float) -> void:
	_age += delta
	if _hold_s > 0.0 and _age >= _lead_s + _hold_s:
		queue_free()


func _process(_delta: float) -> void:
	_close()


func _close() -> void:
	if get_child_count() == 0:
		return
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport != null else null
	var screen_h := viewport.get_visible_rect().size.y if viewport != null else 0.0
	var left := clampf(1.0 - _age / _lead_s, 0.0, 1.0)
	for arms in get_children():
		var unit := 1.0
		var tips := false
		if camera != null and not camera.is_position_behind(arms.global_position):
			var centre: Vector2 = camera.unproject_position(arms.global_position)
			var top: Vector2 = camera.unproject_position(arms.global_position + camera.global_basis.y)
			var full_span := centre.distance_to(top) * SPAN_M * START_SCALE
			tips = full_span >= screen_h * (TIPS_KEEP_SHARE if arms.mesh == _tips else TIPS_OPEN_SHARE)
			if full_span > 0.0:
				unit = minf(1.0, MAX_HEIGHT_SHARE * screen_h / full_span)
		var mesh := _tips if tips else _distant_cross
		if arms.mesh != mesh:
			arms.mesh = mesh
		arms.scale = Vector3.ONE * unit * lerpf(1.0, START_SCALE, left)


static func _mesh(inner: float, stroke: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in 4:
		var turn := PI * (0.25 + i * 0.5)
		var along := Vector3(cos(turn), sin(turn), 0.0)
		var across := Vector3(-sin(turn), cos(turn), 0.0)
		var base := verts.size()
		for corner in [Vector2(inner, -0.5), Vector2(ARM_M, -0.5), Vector2(ARM_M, 0.5), Vector2(inner, 0.5)]:
			verts.append(along * corner.x + across * stroke * corner.y)
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
