extends "res://src/combat/enemy.gd"

const CraftGeo := preload("res://src/combat/elite_affixes.gd")

const HALF_HEIGHT := 1.3
const RADIUS := 1.7
const SIZE := Vector3(3.2, 2.6, 3.2)
static var _shared: Array = []
static var _asset_warned := false
var _lamp_material: StandardMaterial3D
var _hatches: Array[Node3D] = []
var _hatch_model: MeshInstance3D
var _opened := false


static func reset_for_tests() -> void:
	_shared.clear()
	_asset_warned = false


static func _beacon_mesh() -> ArrayMesh:
	return CraftGeo.lathe_mesh([
		[-0.58, 0.0], [-0.50, 0.36], [-0.22, 0.58], [0.18, 0.62],
		[0.46, 0.42], [0.60, 0.0],
	], 10)


static func _hatch_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in := 0.42
	var r_out := 0.54
	var hh := 0.06
	var segs := 8
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var n_out := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		for p in [Vector3(c0 * r_out, -hh, s0 * r_out), Vector3(c1 * r_out, -hh, s1 * r_out), Vector3(c1 * r_out, hh, s1 * r_out),
				Vector3(c0 * r_out, -hh, s0 * r_out), Vector3(c1 * r_out, hh, s1 * r_out), Vector3(c0 * r_out, hh, s0 * r_out)]:
			st.set_normal(n_out)
			st.add_vertex(p)
		for p in [Vector3(c0 * r_in, hh, s0 * r_in), Vector3(c0 * r_out, hh, s0 * r_out), Vector3(c1 * r_out, hh, s1 * r_out),
				Vector3(c0 * r_in, hh, s0 * r_in), Vector3(c1 * r_out, hh, s1 * r_out), Vector3(c1 * r_in, hh, s1 * r_in)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	st.index()
	return st.commit()


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, _threat: float, spec_ref := {}) -> void:
	_setup_common(target_ref, terrain_ref, root_ref, live_ref, spec_ref)
	kind = "vault"
	var stage: int = spec.get("stage", 1)
	plating = spec.get("plating", 60.0)
	_set_health(spec.get("hp", 400.0 * stage))
	scrap_value = 10 * stage
	weight = 1000.0
	radius = RADIUS
	half_height = HALF_HEIGHT
	global_position = Vector3(global_position.x, terrain.height(global_position.x, global_position.z) + HALF_HEIGHT, global_position.z)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = SIZE
	shape.shape = box
	add_child(shape)
	_base_color = Palette.COPPER
	_material = Palette.solid(_base_color, 0.2)
	_build_visual()


func _build_visual() -> void:
	var parts := _parts()
	if not parts.is_empty():
		_base_color = Color.WHITE
		_material.albedo_color = _base_color
		_material.emission_enabled = false
		_material.vertex_color_use_as_albedo = true
		var band_mat := _plate_material()
		for part in parts:
			var mi := MeshInstance3D.new()
			mi.name = part.name
			mi.mesh = part.mesh
			mi.transform = part.xform
			if part.name == "VaultBody":
				mi.set_surface_override_material(0, _material)
			elif part.name == "VaultPlating":
				mi.material_override = band_mat
			elif part.name == "VaultLamp":
				_lamp_material = Palette.solid(Palette.AMBER, 1.4)
				mi.material_override = _lamp_material
			_visual_parent().add_child(mi)
		_add_hatches()
		return
	var body := MeshInstance3D.new()
	body.mesh = CraftGeo.bevel_box(SIZE * 0.9, 0.12)
	body.material_override = _material
	_visual_parent().add_child(body)
	var band_mat := _plate_material()
	for y in [-0.6, 0.6]:
		var band := MeshInstance3D.new()
		band.mesh = CraftGeo.bevel_box(Vector3(SIZE.x, 0.35, SIZE.z), 0.06)
		band.material_override = band_mat
		band.position = Vector3.UP * y
		_visual_parent().add_child(band)
	_accent(CraftGeo.bevel_cyl(0.16, 0.12, 1.8), Palette.CHARCOAL, 0.0, Vector3.UP * (HALF_HEIGHT + 0.9))
	var lamp_view := _accent(_beacon_mesh(), Palette.AMBER, 1.4, Vector3.UP * (HALF_HEIGHT + 2.0))
	_lamp_material = lamp_view.material_override as StandardMaterial3D
	_add_hatches()


func _add_hatches() -> void:
	var hatch_band := _hatch_mesh()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 4:
		var ring := Node3D.new()
		ring.name = "VaultHatch%d" % side
		match side:
			0:
				ring.position = Vector3(0.0, 0.0, -SIZE.z * 0.46)
				ring.rotation.x = PI * 0.5
			1:
				ring.position = Vector3(0.0, 0.0, SIZE.z * 0.46)
				ring.rotation.x = PI * 0.5
			2:
				ring.position = Vector3(-SIZE.x * 0.46, 0.0, 0.0)
				ring.rotation.z = PI * 0.5
			3:
				ring.position = Vector3(SIZE.x * 0.46, 0.0, 0.0)
				ring.rotation.z = PI * 0.5
		surface.append_from(hatch_band, 0, Transform3D(ring.basis, ring.position))
		_visual_parent().add_child(ring)
		_hatches.append(ring)
	_hatch_model = MeshInstance3D.new()
	_hatch_model.name = "VaultHatches"
	_hatch_model.mesh = surface.commit()
	_hatch_model.material_override = Palette.solid(Palette.CHARCOAL)
	_visual_parent().add_child(_hatch_model)


func _die() -> void:
	_opened = true
	if _lamp_material != null:
		_lamp_material.emission_energy_multiplier = 0.0
	for hatch in _hatches:
		hatch.position.y -= 0.55
	if _hatch_model != null:
		_hatch_model.position.y -= 0.55
	super._die()


static func _parts() -> Array:
	if not _shared.is_empty():
		return _shared
	var path := "res://assets/models/world_one/enemy_vault.glb"
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null:
		_asset_warning()
		return []
	var scene := packed.instantiate()
	var parts: Array = []
	var names := []
	var valid := scene != null
	var expected := {"VaultBody": "fleet_paint", "VaultPlating": "part_state", "VaultLamp": "working_tool"}
	if scene != null:
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null or mi.mesh.get_surface_count() != 1:
				valid = false
				continue
			var source := mi.mesh.surface_get_material(0)
			if source == null or source.resource_name != expected.get(String(mi.name), ""):
				valid = false
				continue
			var mesh: Mesh = mi.mesh.duplicate()
			var mat := Palette.solid(Palette.SAND, 0.35) if mi.name == "VaultLamp" else Palette.solid(Color.WHITE)
			mat.vertex_color_use_as_albedo = mi.name == "VaultBody"
			mesh.surface_set_material(0, mat)
			var xform := mi.transform
			var ancestor := mi.get_parent()
			while ancestor != scene and ancestor is Node3D:
				xform = ancestor.transform * xform
				ancestor = ancestor.get_parent()
			names.append(String(mi.name))
			parts.append({"name": mi.name, "mesh": mesh, "xform": xform})
		scene.free()
	names.sort()
	if not valid or names != ["VaultBody", "VaultLamp", "VaultPlating"]:
		_asset_warning()
		return []
	_shared = parts
	return _shared


static func _asset_warning() -> void:
	if not _asset_warned:
		_asset_warned = true
		push_warning("vault: missing or malformed model; using cache fallback")


# A cache stays on its marker even when the crowd steers or separates.
func _move(_delta: float, _desired: Vector3) -> void:
	pass


func knock(_direction: Vector3, _force: float) -> void:
	pass


func _physics_process(delta: float) -> void:
	_update_flash(delta)
