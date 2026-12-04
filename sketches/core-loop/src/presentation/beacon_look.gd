extends RefCounted

const Beacon := preload("res://src/core/beacon.gd")
const Palette := preload("res://src/core/palette.gd")
const PaletteMaterials := preload("res://src/presentation/palette_materials.gd")
const MaterialSlots := preload("res://src/presentation/material_slots.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")

const MAST_HEIGHT := 18.0
const FRAME_PATH := "res://assets/models/lantern_beacon_frame.glb"
const LENS_PATH := "res://assets/models/lantern_beacon_lens.glb"
const LANTERN_BULB_RADIUS := 0.6

var _ring_material: StandardMaterial3D
var _core_material: StandardMaterial3D
var _ring: MeshInstance3D
var _core: MeshInstance3D
var _state_views: Array[MeshInstance3D] = []
var _lens_centre := Vector3.ZERO
var _clamp_seat: Node3D
var _last_tint := Color(-1.0, -1.0, -1.0, -1.0)
var _last_f := -1.0


func _init(host: Beacon, authored := true) -> void:
	var tint := host.tint_color()
	var lantern := authored and _lantern(host)
	if not lantern:
		var mast := MeshInstance3D.new()
		mast.mesh = _mast_mesh()
		mast.material_override = PaletteMaterials.solid(Palette.COPPER)
		mast.position = Vector3.UP * MAST_HEIGHT * 0.5
		host.add_child(mast)

	_core_material = PaletteMaterials.solid(tint, 0.5)
	_core = MeshInstance3D.new()
	_core.mesh = _bulb_mesh(lantern)
	_core.material_override = _core_material
	_core.position = _lens_centre if lantern else Vector3.UP * (MAST_HEIGHT + 1.5)
	host.add_child(_core)
	_paint_state(tint)

	_ring_material = PaletteMaterials.unshaded(Color(tint, 0.55))
	_ring = MeshInstance3D.new()
	_ring.mesh = _torus_mesh()
	_ring.material_override = _ring_material
	host.add_child(_ring)


static func _mast_mesh() -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 1.1
	mesh.height = MAST_HEIGHT
	return mesh


static func _bulb_mesh(lantern: bool) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = LANTERN_BULB_RADIUS if lantern else 2.0
	mesh.height = mesh.radius * 2.0
	return mesh


static func _torus_mesh() -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.96
	mesh.outer_radius = 1.0
	mesh.rings = 48
	return mesh


func _lantern(host: Node3D) -> bool:
	var frame := _model(FRAME_PATH)
	var lens := _model(LENS_PATH)
	var socket: Node3D = frame.find_child("socket_lens", true, false) as Node3D if frame != null else null
	var seat: Node3D = frame.find_child("socket_clamp", true, false) as Node3D if frame != null else null
	if frame == null or lens == null or socket == null or seat == null:
		for node in [frame, lens]:
			if node != null:
				node.free()
		push_warning("beacon: lantern GLB, socket_lens or socket_clamp missing, the beacon builds its mast")
		return false
	_clamp_seat = seat
	frame.name = "LanternFrame"
	lens.name = "LanternLens"
	host.add_child(frame)
	lens.transform = ModelFile.relative(socket, frame)
	host.add_child(lens)
	for root: Node3D in [frame, lens]:
		for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if view.mesh == null or view.mesh.get_surface_count() == 0:
				continue
			var source := view.mesh.surface_get_material(0)
			var slot := String(source.resource_name) if source != null else ""
			var path := String(MaterialSlots.row(slot).get("path", ""))
			if not path.is_empty() and ResourceLoader.exists(path):
				var material := load(path) as Material
				if material != null:
					view.material_override = material
			if slot == "steel":
				_state_views.append(view)
			if root == lens:
				_lens_centre = lens.transform * ModelFile.relative(view, lens) * view.mesh.get_aabb().get_center()
	for shell in RecipeProps.shells("lantern_beacon", host, Transform3D.IDENTITY):
		var view := shell as MeshInstance3D
		if view.get_surface_override_material(0) == RecipeProps.slot_material("steel"):
			_state_views.append(view)
	return true


func clamp_seat() -> Node3D:
	return _clamp_seat


static func _model(path: String) -> Node3D:
	var packed := ModelFile.kept(path)
	return packed.instantiate() as Node3D if packed != null else null


func _paint_state(tint: Color) -> void:
	for view in _state_views:
		view.set_instance_shader_parameter("state_tint", tint)


func fit(radius: float) -> void:
	_last_tint = Color(-1.0, -1.0, -1.0, -1.0)
	_last_f = -1.0
	_ring.scale = Vector3(radius, 30.0, radius)
	_ring.position = Vector3.UP * 0.6


func paint(tint: Color, f: float) -> void:
	var tint_changed := tint != _last_tint
	var f_changed := not is_equal_approx(f, _last_f)
	if not tint_changed and not f_changed:
		return
	if tint_changed:
		_last_tint = tint
		_core_material.albedo_color = tint
		_core_material.emission = tint
		_paint_state(tint)
		_ring_material.albedo_color = Color(tint, 0.35 + f * 0.6)
	if f_changed:
		_last_f = f
		_core_material.emission_energy_multiplier = 0.5 + f * 6.0
		_core.scale = Vector3.ONE * (1.0 + f * 0.6)
		_ring_material.albedo_color.a = 0.35 + f * 0.6
