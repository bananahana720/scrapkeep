extends Node3D
# A small piece of the Spillway for the class card: trodden sand between striped canyon walls, the Top Shelf towers at
# the far end, the park's sky and an evening sun. The card adds it to its own viewport when a pilot takes focus, so
# the whole set is a handful of meshes.
#
# The lane runs along +X at z = 0 with the ground at y = 0, clear from x -8 to 12 and 3.4 m to each side.

const Palette := preload("res://src/core/palette.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const Chaser := preload("res://src/combat/chaser.gd")

const TIME := "golden"
const AMBIENT := 0.5
# The card keeps an amber evening of its own, warmer than the parks that share its sky.
const AMBIENT_COLOR := Color("e0b58a")
const SUN_COLOR := Color("ffa35c")
const EXPOSURE := 1.25
const SUN_ENERGY := 1.7
const SUN_ANGLE := Vector3(-30.0, 34.0, 0.0)
const LANE_HALF := 3.4
const BACK_Z := -7.5
const FRONT_Z := 10.0
const TOWER_X := 19.0

# Every card stands on the same set, so its geometry is built once.
static var _set_meshes: Array[Mesh] = []

var _rng := RandomNumberGenerator.new()
var _sky: Sky


func _init() -> void:
	name = "PreviewStage"
	_rng.seed = 41
	if _set_meshes.is_empty():
		_set_meshes = [_ground(), _walls(), _towers(), _falls(), _slits()]
	_add(_set_meshes[0], Palette.ground_material(), "Sand")
	_add(_set_meshes[1], Palette.rock_material(), "Canyon")
	_add(_set_meshes[2], Palette.rock_material(), "Towers")
	_add(_set_meshes[3], _falls_material(), "Falls")
	_add(_set_meshes[4], Palette.solid(Palette.CHARCOAL), "Slits")


static func reset_for_tests() -> void:
	_set_meshes.clear()


# Turns the card's environment into the park's: its sky behind the set, a warm fill and a light haze.
func dress(env: Environment) -> void:
	var row: Dictionary = WorldLook.TIME_ROWS[TIME]
	if _sky == null:
		var material := Palette.time_sky_material(load(Palette.HDRI_SKY))
		var values: Dictionary = WorldLook.grade(row)
		for key: String in values:
			material.set_shader_parameter(key.trim_prefix("shader_parameter/"), values[key])
		_sky = Sky.new()
		_sky.sky_material = material
		_sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.background_mode = Environment.BG_SKY
	env.sky = _sky
	env.ambient_light_color = AMBIENT_COLOR
	env.ambient_light_energy = AMBIENT
	env.fog_enabled = true
	env.fog_light_color = row.fog_tint
	env.fog_density = 0.008
	env.fog_sky_affect = 0.0
	env.tonemap_exposure = EXPOSURE


# Turns the card's key light into the park's evening sun, low over the viewer's shoulder.
func light(sun: DirectionalLight3D) -> void:
	sun.rotation_degrees = SUN_ANGLE
	sun.light_color = SUN_COLOR
	sun.light_energy = SUN_ENERGY
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_blur = preload("res://src/presentation/graphics_preset.gd").SUN_BLUR
	sun.directional_shadow_max_distance = 24.0


# A standing shoulder of the same rock, for a move that needs something to hang from.
func outcrop(base: Vector3, size: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_block(st, base, Vector3(size.x, size.y * 0.45, size.z))
	_block(st, base + Vector3(-0.1, size.y * 0.45, 0.0), Vector3(size.x * 0.86, size.y * 0.35, size.z * 0.9))
	_block(st, base + Vector3(-0.18, size.y * 0.8, 0.0), Vector3(size.x * 0.72, size.y * 0.2, size.z * 0.82))
	st.generate_normals()
	_add(st.commit(), Palette.rock_material(), "Outcrop")


# A park enemy standing still to be hit: its middle on the returned node's origin, as tall as asked. It is only a
# picture of one, so it never ticks, collides or counts in a fight.
static func target(parent: Node, height: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Target"
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	parent.add_child(holder, true)
	# SceneTree listeners attach live sound and windup cues to any attack signal.
	# Only the model should ever enter the tree.
	var enemy := Chaser.new()
	enemy.setup(null, null, holder, func() -> bool: return false, 1.0, {"kind": "chaser"})
	var model := enemy.visual_root()
	model.reparent(holder, false)
	enemy.free()
	var box := AABB()
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		# The card is not in the tree yet, so walk the transforms up to the model by hand.
		var at := view.transform
		var shown := view.visible
		var parent_node := view.get_parent_node_3d()
		while parent_node != model and parent_node != null:
			at = parent_node.transform * at
			shown = shown and parent_node.visible
			parent_node = parent_node.get_parent_node_3d()
		if shown and view.mesh != null:
			var part := at * view.get_aabb()
			box = part if box.size == Vector3.ZERO else box.merge(part)
	if box.size.y > 0.001:
		var by := height / box.size.y
		model.scale = Vector3.ONE * by
		model.position = -box.get_center() * by
	return holder


func _add(mesh: Mesh, material: Material, label: String) -> void:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.material_override = material
	add_child(view)


func _ground() -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.22
	var height := func(x: float, z: float) -> float:
		var off := clampf((absf(z) - LANE_HALF) / 2.0, 0.0, 1.0)
		return off * (0.35 + 0.45 * noise.get_noise_2d(x, z)) + 0.02 * noise.get_noise_2d(x * 3.0, z * 3.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(x: float, z: float) -> void:
		st.add_vertex(Vector3(x, height.call(x, z), z))
	for i in 56:
		for j in 28:
			var x := -22.0 + i
			var z := -14.0 + j
			at.call(x, z)
			at.call(x + 1.0, z)
			at.call(x + 1.0, z + 1.0)
			at.call(x, z)
			at.call(x + 1.0, z + 1.0)
			at.call(x, z + 1.0)
	st.generate_normals()
	return st.commit()


# Two terraces of broken rock behind the lane, a low lip in front of it and loose boulders at the foot.
func _walls() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := -22.0
	while x < 30.0:
		var wide := _rng.randf_range(2.2, 4.0)
		_block(st, Vector3(x + wide * 0.5, 0.0, BACK_Z + _rng.randf_range(-0.5, 0.5)), Vector3(wide, _rng.randf_range(1.0, 2.0), 2.4))
		_block(st, Vector3(x + wide * 0.5 + 0.8, 0.0, BACK_Z - 2.6), Vector3(wide, _rng.randf_range(2.6, 4.2), 2.6))
		_block(st, Vector3(x + wide * 0.5, 0.0, FRONT_Z), Vector3(wide, _rng.randf_range(0.6, 1.8), 2.0))
		x += wide - 0.15
	for i in 9:
		var size := _rng.randf_range(0.25, 0.7)
		_block(st, Vector3(_rng.randf_range(-10.0, 16.0), -size * 0.3, _rng.randf_range(BACK_Z + 1.6, -LANE_HALF)),
			Vector3(size, size, size * 0.9), _rng.randf_range(0.0, TAU))
	st.generate_normals()
	return st.commit()


func _towers() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: float in [-9.0, -3.2, 3.2, 9.0]:
		var tall := 7.6 if absf(z) < 4.0 else 6.0
		_block(st, Vector3(TOWER_X, 0.0, z), Vector3(3.0, tall, 2.6))
		_block(st, Vector3(TOWER_X, tall, z), Vector3(3.4, 0.5, 3.0))
		_block(st, Vector3(TOWER_X, tall + 0.5, z), Vector3(1.6, 1.4, 1.4))
	_block(st, Vector3(TOWER_X + 1.0, 0.0, 0.0), Vector3(2.0, 4.6, 22.0))
	for x: float in [-9.0, 2.0, 11.0]:
		_block(st, Vector3(x, 0.0, -15.0), Vector3(2.6, 9.0, 2.6))
		_block(st, Vector3(x, 9.0, -15.0), Vector3(3.0, 0.5, 3.0))
	st.generate_normals()
	return st.commit()


func _falls() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: float in [-6.1, 0.0, 6.1]:
		_block(st, Vector3(TOWER_X - 0.05, 0.0, z), Vector3(0.1, 4.6, 1.5))
	st.generate_normals()
	return st.commit()


func _slits() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: float in [-9.0, -3.2, 3.2, 9.0]:
		for i in 3:
			_block(st, Vector3(TOWER_X - 1.52, 5.0 + 0.0, z - 0.7 + 0.7 * i), Vector3(0.08, 0.7, 0.28))
	st.generate_normals()
	return st.commit()


static func _falls_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("cfe0e6")
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = Color("8fb4c4")
	mat.emission_energy_multiplier = 0.35
	return mat


# A block of rock standing on base, its corners knocked about so no two faces line up.
func _block(st: SurfaceTool, base: Vector3, size: Vector3, yaw := 0.0) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var slop := minf(0.16, minf(size.x, size.z) * 0.18)
	var corner := []
	for i in 8:
		var p := Vector3((i & 1) - 0.5, (i >> 1) & 1, ((i >> 2) & 1) - 0.5) * size
		p += Vector3(_rng.randf_range(-slop, slop), _rng.randf_range(-slop, slop) * float((i >> 1) & 1), _rng.randf_range(-slop, slop))
		corner.append(base + turn * p)
	# Clockwise seen from outside, Godot's front face.
	for face: Array in [[0, 1, 3, 2], [5, 4, 6, 7], [4, 0, 2, 6], [1, 5, 7, 3], [2, 3, 7, 6], [4, 5, 1, 0]]:
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(corner[face[k]])
