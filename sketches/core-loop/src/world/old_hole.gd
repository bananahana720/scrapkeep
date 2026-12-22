extends Node3D
# The very old hole the ending lands in: the bowl, what was left beside the vent, the six parks on
# the horizon, and the way home that lights once the player has been thrown high enough to see them.
# Nothing here is a machine, and nothing but the ground can be touched.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Shape := preload("res://src/world/old_hole_shape.gd")
const FarParks := preload("res://src/world/far_parks.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const STONE := "res://assets/materials/dig_stone/stone.tres"
const CAMP := "res://assets/models/camp/"

const PLAIN_R := 900.0

const LINE_FROM := 26.0
const LINE_TO := 92.0
const HOME_AT := Vector2(0.0, Shape.RIM_R - 2.0)
const CAMP_AT := Vector2(0.0, Shape.RIM_R + 22.0)
const LAMPS := 7
const LAMP_FROM := 46.0
const LAMP_GAP := 6.5
const LAMP_LIGHT_SECONDS := 0.28
const SMOKE_PUFFS := 16
const SMOKE_HEIGHT := 72.0
const SMOKE_SECONDS := 14.0

const TIN_AT := Shape.VENT_AT + Vector2(-13.0, 3.0)
const TRACK_FROM := Vector2(-96.0, -30.0)
const TIN_SCALE := 1.7
const TRACK_WIDTH := 1.7
const TRACK_PRINTS := 96
const WASHER_AT := Vector2(30.0, -14.0)
const WASHER_ORBIT := 13.0
const WASHER_SPEED := 4.0
const WASHER_R := 0.8

var body: StaticBody3D
var _way_home: Node3D
var _lamps: Array[StandardMaterial3D] = []
var _puffs: Array[MeshInstance3D] = []
var _washer: Node3D
var _washer_turn := 0.0
var _open_for := -1.0
var _clock := 0.0
var _stone: Material


func build() -> bool:
	name = "OldHole"
	_stone = _make_stone()
	_build_ground()
	_build_plain()
	var far := FarParks.new()
	add_child(far)
	far.build(Shape.PLAIN_Y)
	_build_lines()
	_build_vent_stones()
	_build_track()
	_build_tin()
	_build_washer()
	_build_way_home()
	return body != null


func home_point() -> Vector3:
	return Shape.floor_point(HOME_AT.x, HOME_AT.y) + Vector3.UP


func open_way_home() -> void:
	if _open_for >= 0.0:
		return
	_open_for = 0.0
	_way_home.visible = true


func animate(delta: float) -> void:
	_clock += delta
	_roll_washer(delta)
	if _open_for < 0.0:
		return
	_open_for += delta
	var still: bool = MotionPrefs.reduced_motion
	# The lamps come on one pair after another up the slope, which is the direction to go.
	for k in _lamps.size():
		var lit := 1.0 if still else clampf(_open_for / LAMP_LIGHT_SECONDS - float(k / 2), 0.0, 1.0)
		FlashGuard.set_emission(_lamps[k], minf(2.2 * lit, 1.0), 2.2 * lit)
	for k in _puffs.size():
		var age := fposmod(float(k) / SMOKE_PUFFS + (0.0 if still else _clock / SMOKE_SECONDS), 1.0)
		var puff := _puffs[k]
		puff.position = Vector3(sin(age * 7.0 + k) * 2.4 * age, 3.0 + SMOKE_HEIGHT * age, age * 9.0)
		puff.scale = Vector3.ONE * lerpf(1.6, 9.0, age)
		var material := puff.material_override as StandardMaterial3D
		material.albedo_color.a = 0.75 * smoothstep(0.0, 0.08, age) * (1.0 - age)


func _make_stone() -> Material:
	var source := load(STONE) as ShaderMaterial
	if source == null:
		var plain := _paint(Color(0.5, 0.42, 0.33), 0.95)
		plain.vertex_color_use_as_albedo = true
		return plain
	var stone := source.duplicate() as ShaderMaterial
	stone.set_shader_parameter("flat_color", Color(0.60, 0.46, 0.33))
	stone.set_shader_parameter("bed_orange", Color(0.55, 0.36, 0.24))
	stone.set_shader_parameter("bed_tan", Color(0.47, 0.38, 0.30))
	stone.set_shader_parameter("bed_cream", Color(0.66, 0.56, 0.43))
	stone.set_shader_parameter("bed_rust", Color(0.36, 0.22, 0.18))
	stone.set_shader_parameter("normal_strength", 0.5)
	# This rock is all ground: opened along the chase view, a slope would show sky through it.
	stone.set_shader_parameter("chase_opens", false)
	return stone


func _build_ground() -> void:
	var side := int(Shape.HALF * 2.0 / Shape.STEP) + 1
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	for j in side:
		var z := -Shape.HALF + j * Shape.STEP
		for i in side:
			var x := -Shape.HALF + i * Shape.STEP
			var y := Shape.height(x, z)
			heights[j * side + i] = y
			vertices.append(Vector3(x, y, z))
			normals.append(Shape.normal(x, z))
			colours.append(_ground_colour(x, y, z))
	var indices := PackedInt32Array()
	for j in side - 1:
		for i in side - 1:
			var a := j * side + i
			indices.append_array(PackedInt32Array([a, a + 1, a + side, a + 1, a + side + 1, a + side]))
	_add_surface("Ground", vertices, normals, colours, indices, _stone)

	body = StaticBody3D.new()
	body.name = "Collider"
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(ParkRecipes.WORLD_LAYER, true)
	add_child(body)
	var shape := HeightMapShape3D.new()
	shape.map_width = side
	shape.map_depth = side
	shape.map_data = heights
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.scale = Vector3(Shape.STEP, 1.0, Shape.STEP)
	body.add_child(collider)


# The shader lays the rock; this only says where it is worn, bedded and scorched.
func _ground_colour(x: float, y: float, z: float) -> Color:
	var r := Vector2(x, z).length()
	var shade := 1.0 + 0.11 * signf(sin(y * 0.62)) * smoothstep(20.0, 40.0, r)
	shade *= lerpf(1.3, 1.0, smoothstep(6.0, 44.0, r))
	shade *= 1.0 + 0.16 * (1.0 - smoothstep(1.0, 4.0, absf(r - Shape.RIM_R)))
	var from_vent := Vector2(x, z).distance_to(Shape.VENT_AT)
	shade *= lerpf(0.42, 1.0, smoothstep(Shape.VENT_R - 3.0, Shape.VENT_R + 3.0, from_vent))
	# Past the rim the ground turns into the plain, so its square edge never shows from the air.
	var out := smoothstep(Shape.RIM_R + Shape.BERM_W, Shape.HALF - 14.0, r)
	return Color(shade, shade, shade).lerp(_plain_colour(x, z), out)


func _add_surface(label: String, vertices: PackedVector3Array, normals: PackedVector3Array,
		colours: PackedColorArray, indices: PackedInt32Array, material: Material) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.material_override = material
	add_child(view)


# The lines worth finding: each ridge rolled pale by everyone before, its gullies left in shadow,
# and a lamp where the ridge line runs out under the rim.
func _build_lines() -> void:
	var post := _paint(Color(0.24, 0.15, 0.09), 0.8)
	var glass := _glow(Color(1.0, 0.72, 0.34), 2.0)
	for k in 4:
		var ridge := TAU * (k + 0.5) / 4.0
		_build_ribbon("RidgeTrack%d" % k, ridge, LINE_FROM, LINE_TO, 1.8, Color(1.0, 0.84, 0.58, 0.45))
		_build_ribbon("GullyShade%d" % k, TAU * k / 4.0, LINE_FROM - 6.0, LINE_TO + 6.0, 9.0, Color(0.12, 0.06, 0.07, 0.42))
		var at := Shape.floor_point(sin(ridge) * (LINE_TO + 3.0), cos(ridge) * (LINE_TO + 3.0))
		_box(self, Vector3(0.45, 3.4, 0.45), post).position = at + Vector3.UP * 1.7
		_box(self, Vector3(1.3, 1.5, 1.3), glass).position = at + Vector3.UP * 4.1


# A soft stripe laid on the ground out from the low point: full in the middle, gone at its edges.
func _build_ribbon(label: String, bearing: float, from: float, to: float, half: float, colour: Color) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var steps := int((to - from) / 1.5)
	var out := Vector2(sin(bearing), cos(bearing))
	var across := out.orthogonal()
	for k in steps + 1:
		var r := lerpf(from, to, float(k) / steps)
		var ends := smoothstep(0.0, 0.12, float(k) / steps) * smoothstep(0.0, 0.12, 1.0 - float(k) / steps)
		for edge in [-1.0, -0.2, 0.2, 1.0]:
			var p: Vector2 = out * r + across * edge * half
			vertices.append(Vector3(p.x, Shape.height(p.x, p.y) + 0.22, p.y))
			normals.append(Shape.normal(p.x, p.y))
			colours.append(Color(colour, colour.a * ends if absf(edge) < 1.0 else 0.0))
		if k == steps:
			break
		for lane in 3:
			var a := k * 4 + lane
			indices.append_array(PackedInt32Array([a, a + 4, a + 1, a + 1, a + 4, a + 5]))
	var material := _paint(Color(1.3, 1.22, 1.08), 0.95)
	# The same rock as the floor, so a track reads as wear on it and not as a stripe over it.
	material.albedo_texture = preload("res://assets/textures/pbr/nb3_w1_canyon_curb_albedo.png")
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / 2.5
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_surface(label, vertices, normals, colours, indices, material)


# The land the parks stand on, under and beyond the bowl's own ground.
func _build_plain() -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var steps := 144
	var radii: Array[float] = [Shape.HALF - 14.0]
	while radii.back() < 520.0:
		radii.append(radii.back() + 16.0)
	radii.append(PLAIN_R)
	for ring in radii.size():
		for k in steps + 1:
			var a := TAU * k / steps
			var at := Vector3(sin(a) * radii[ring], Shape.PLAIN_Y - 0.4, cos(a) * radii[ring])
			vertices.append(at)
			normals.append(Vector3.UP)
			colours.append(_plain_colour(at.x, at.z))
	for ring in radii.size() - 1:
		for k in steps:
			var a: int = ring * (steps + 1) + k
			var b: int = a + steps + 1
			indices.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
	_add_surface("Plain", vertices, normals, colours, indices, _stone)


# Seen from the top of a throw: broad stains and the dry washes that run across the land.
func _plain_colour(x: float, z: float) -> Color:
	var stain := sin(x * 0.019 + z * 0.011) * sin(z * 0.023 - x * 0.009)
	var wash := 1.0 - smoothstep(0.06, 0.2, absf(sin(x * 0.008 + 1.9 * sin(z * 0.011))))
	var shade := 0.9 + 0.2 * stain - 0.22 * wash
	return Color(shade, shade * (1.0 - 0.04 * stain), shade * (1.0 - 0.09 * stain))


# A model used as scenery: nothing in it collides or throws a shadow.
func _place(holder: Node3D, path: String) -> Node3D:
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var piece := packed.instantiate() as Node3D
	holder.add_child(piece)
	for solid: CollisionObject3D in piece.find_children("*", "CollisionObject3D", true, false):
		solid.collision_layer = 0
		solid.collision_mask = 0
	for mesh: GeometryInstance3D in piece.find_children("*", "GeometryInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Camp models name their surfaces by role; unpainted they are white.
	for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or String(view.name).ends_with("-col"):
			view.visible = false
			continue
		for i in view.mesh.get_surface_count():
			var original := view.mesh.surface_get_material(i)
			var slot := String(original.resource_name) if original != null else ""
			if RecipeProps.is_slot_role(slot):
				view.set_surface_override_material(i, RecipeProps.slot_material(slot, String(view.name)))
	return piece


func _build_vent_stones() -> void:
	var stones := Node3D.new()
	stones.name = "VentStones"
	add_child(stones)
	var material := _paint(Color(0.16, 0.13, 0.12), 0.95)
	for k in 17:
		var a := TAU * k / 17.0 + 0.11 * sin(k * 5.0)
		var at := Shape.VENT_AT + Vector2(sin(a), cos(a)) * (Shape.VENT_R - 1.2 + 0.7 * sin(k * 3.0))
		var stone := _box(stones, Vector3(1.5 + 0.6 * absf(sin(k)), 0.5 + 0.3 * absf(cos(k * 2.0)), 1.1), material)
		stone.position = Shape.floor_point(at.x, at.y) + Vector3.UP * 0.15
		stone.rotation = Vector3(0.12 * sin(k), a, 0.14 * cos(k * 3.0))


func _track_at(t: float) -> Vector2:
	return TRACK_FROM.bezier_interpolate(Vector2(-66.0, 26.0), Vector2(-42.0, 40.0), TIN_AT, clampf(t, 0.0, 1.0))


# One line of tread prints, from high on the far wall down to the tin, and no line leaving it.
func _build_track() -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for k in TRACK_PRINTS:
		for step in 2:
			var t := (k + step * 0.62) / TRACK_PRINTS
			var at := _track_at(t)
			var across := (_track_at(t + 0.01) - _track_at(t - 0.01)).normalized().orthogonal() * TRACK_WIDTH * 0.5
			for edge in [-1.0, 1.0]:
				var p: Vector2 = at + across * edge
				vertices.append(Vector3(p.x, Shape.height(p.x, p.y) + 0.12, p.y))
				normals.append(Shape.normal(p.x, p.y))
				colours.append(Color(0.13, 0.085, 0.06))
		var a := k * 4
		indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	var material := _paint(Color.WHITE, 0.9)
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_surface("BallTrack", vertices, normals, colours, indices, material)


func _build_tin() -> void:
	var tin := Node3D.new()
	tin.name = "LunchTin"
	add_child(tin)
	tin.position = Shape.floor_point(TIN_AT.x, TIN_AT.y) + Vector3.UP * 0.1
	tin.basis = Basis(Quaternion(Vector3.UP, Shape.normal(TIN_AT.x, TIN_AT.y))) * Basis(Vector3.UP, deg_to_rad(38.0))
	# Sized to be read from a rolling ball, not from a hand.
	tin.basis = tin.basis.scaled_local(Vector3.ONE * TIN_SCALE)
	var enamel := _paint(Color(0.55, 0.13, 0.09), 0.45, 0.5)
	var bare := _paint(Color(0.62, 0.60, 0.55), 0.35, 0.8)
	var wide := 2.4
	var deep := 1.4
	var tall := 1.0
	_box(tin, Vector3(wide, 0.08, deep), bare).position = Vector3(0.0, 0.04, 0.0)
	for side in [-1.0, 1.0]:
		_box(tin, Vector3(wide, tall, 0.09), enamel).position = Vector3(0.0, tall * 0.5, side * deep * 0.5)
		_box(tin, Vector3(0.09, tall, deep), enamel).position = Vector3(side * wide * 0.5, tall * 0.5, 0.0)
		_box(tin, Vector3(wide, 0.07, 0.14), bare).position = Vector3(0.0, tall, side * deep * 0.5)
	var lid := Node3D.new()
	lid.position = Vector3(0.0, tall, -deep * 0.5)
	lid.rotation.x = deg_to_rad(-112.0)
	tin.add_child(lid)
	_box(lid, Vector3(wide, 0.12, deep), enamel).position = Vector3(0.0, 0.0, deep * 0.5)
	_box(lid, Vector3(wide * 0.82, 0.04, deep * 0.72), bare).position = Vector3(0.0, -0.08, deep * 0.5)


func _build_washer() -> void:
	_washer = Node3D.new()
	_washer.name = "Washer"
	add_child(_washer)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = WASHER_R * 0.48
	torus.outer_radius = WASHER_R
	ring.mesh = torus
	ring.material_override = _paint(Color(0.72, 0.66, 0.52), 0.28, 0.9)
	# A torus lies flat; stood on its edge it rolls about the holder's X.
	ring.rotation.z = PI * 0.5
	_washer.add_child(ring)
	_roll_washer(0.0)


func _roll_washer(delta: float) -> void:
	_washer_turn = fposmod(_washer_turn + delta * WASHER_SPEED / WASHER_ORBIT, TAU)
	var at := WASHER_AT + Vector2(sin(_washer_turn), cos(_washer_turn)) * WASHER_ORBIT
	_washer.position = Shape.floor_point(at.x, at.y) + Vector3.UP * WASHER_R
	var spin := Basis(Vector3.RIGHT, _clock * WASHER_SPEED / WASHER_R)
	_washer.basis = Basis(Vector3.UP, _washer_turn + PI * 0.5) * spin


# Lamps up the slope, a lit gate on the rim, and past it the fire with the kettle on.
func _build_way_home() -> void:
	_way_home = Node3D.new()
	_way_home.name = "WayHome"
	_way_home.visible = false
	add_child(_way_home)
	var post_paint := _paint(Color(0.24, 0.15, 0.09), 0.8)
	var cap_paint := _paint(Color(0.32, 0.2, 0.1), 0.6, 0.6)
	for k in LAMPS * 2:
		var side := -1.0 if k % 2 == 0 else 1.0
		var z := LAMP_FROM + (k / 2) * (HOME_AT.y - LAMP_FROM) / LAMPS
		var at := Shape.floor_point(side * LAMP_GAP, z)
		_box(_way_home, Vector3(0.28, 2.0, 0.28), post_paint).position = at + Vector3.UP * 1.0
		var glass := _glow(Color(1.0, 0.66, 0.26), 0.0)
		_lamps.append(glass)
		_box(_way_home, Vector3(0.7, 0.8, 0.7), glass).position = at + Vector3.UP * 2.35
		_box(_way_home, Vector3(0.95, 0.18, 0.95), cap_paint).position = at + Vector3.UP * 2.85
	_build_gate()
	_build_camp()


func _build_gate() -> void:
	var gate := Node3D.new()
	gate.name = "Gate"
	_way_home.add_child(gate)
	gate.position = Shape.floor_point(0.0, Shape.RIM_R)
	var timber := _paint(Color(0.34, 0.22, 0.13), 0.75)
	var lamp := _glow(Color(1.0, 0.70, 0.30), 2.4)
	for side in [-1.0, 1.0]:
		_box(gate, Vector3(1.0, 13.0, 1.0), timber).position = Vector3(side * 8.0, 6.0, 0.0)
		_box(gate, Vector3(1.6, 1.8, 1.6), lamp).position = Vector3(side * 8.0, 13.4, 0.0)
	_box(gate, Vector3(17.0, 0.7, 0.7), timber).position = Vector3(0.0, 11.6, 0.0)
	# A sagging string of lanterns, the kind hung over a supper.
	for k in 9:
		var t := (k + 1) / 10.0
		var sag := 11.0 - 2.4 * (1.0 - pow(2.0 * t - 1.0, 2.0))
		_box(gate, Vector3(0.6, 0.75, 0.6), lamp).position = Vector3(lerpf(-8.0, 8.0, t), sag, 0.0)


func _build_camp() -> void:
	var camp := Node3D.new()
	camp.name = "Camp"
	_way_home.add_child(camp)
	camp.position = Shape.floor_point(CAMP_AT.x, CAMP_AT.y)
	for row in [["camp_fire_pit", Vector3.ZERO, 0.0, 2.2], ["camp_tarp", Vector3(-11.0, 0.0, 3.0), 2.6, 1.8],
			["camp_bench", Vector3(7.0, 0.0, 1.0), -1.4, 2.0], ["camp_lamp_post", Vector3(11.0, 0.0, -4.0), 3.6, 2.0],
			["camp_lamp_post", Vector3(-6.0, 0.0, -6.0), 0.6, 1.8]]:
		var piece := _place(camp, CAMP + String(row[0]) + ".glb")
		if piece == null:
			continue
		piece.position = row[1]
		piece.rotation.y = row[2]
		piece.scale = Vector3.ONE * float(row[3])
	var smoke := SphereMesh.new()
	smoke.radius = 0.5
	smoke.height = 1.0
	smoke.radial_segments = 8
	smoke.rings = 4
	for k in SMOKE_PUFFS:
		var puff := MeshInstance3D.new()
		puff.mesh = smoke
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(0.96, 0.86, 0.74, 0.0)
		puff.material_override = material
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		camp.add_child(puff)
		_puffs.append(puff)


func _box(holder: Node3D, size: Vector3, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	view.mesh = box
	view.material_override = material
	holder.add_child(view)
	return view


func _paint(colour: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = metallic
	return material


func _glow(colour: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.emission_enabled = true
	material.emission = Color(colour.r, colour.g, colour.b)
	FlashGuard.set_emission(material, minf(energy, 1.0), energy)
	return material
