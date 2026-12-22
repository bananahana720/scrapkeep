extends Node3D
# One staged picture of the ending, built from a row: the people close, the subject behind them, then
# layers of distance that fade into the haze. The camera looks up +Z, so +X is the left of the frame.

const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const SeatedPose := preload("res://src/presentation/seated_pose.gd")
const WasherMesh := preload("res://src/core/washer_mesh.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const FIGURE_SCALE := 2.4
# How far below its own origin a pilot's seat is, at unit scale: what a crate or stool meets.
const SIT_DEPTH := 0.43
# Where on a seated person a neighbour looks.
const FACE_HIGH := 1.6
const BELL_ENAMEL := Color(0.30, 0.43, 0.39)
const MIND_ENAMEL := Color(0.47, 0.42, 0.55)
const MODELS := "res://assets/models/"
const TEXTURES := "res://assets/textures/pbr/"
const SHADOW_DARK := 0.62
const SEAT_HIGH := 0.62

# Each picture is keyed by the world whose line it shows; "supper" is the one the credits roll over.
# pieces: model, position, yaw, scale, and for an old machine at rest the enamel it wears.
# paint: the finished surface each unpainted model slot takes in this world. ball: where it rolls from
# and to over the picture, and a row without it has no ball. camera: from, to, look, fov.
# pilot: who is there if this run got them out, sitting on a crate of the "seat" surface because every
# pilot clip is seated. subject: the point the picture is of.
const ROWS := {
	1: {"subject": Vector3(0.0, 6.0, 26.0), "pilot": "runner_gunner", "freed_at": Vector3(1.9, 0.0, 4.4), "seat": "concrete",
		"ball": [Vector3(-6.2, 0.0, 5.2), Vector3(-1.4, 0.0, 3.8)],
		"camera": [Vector3(-0.9, 3.0, -8.0), Vector3(0.5, 2.8, -6.6), Vector3(0.0, 1.5, 14.0), 40.0],
		"light": {"top": Color("3f6cb4"), "horizon": Color("f6bd8c"), "sun": Color("ffcf98"), "sun_energy": 1.05,
			"sun_rotation": Vector3(-24.0, -138.0, 0.0), "ambient": Color("8a94c8"), "ambient_energy": 0.46,
			"fog": Color("d8a98c"), "haze": 0.0036},
		"paint": {"concrete": "concrete", "sluice_iron": "iron", "timber": "timber", "brick": "brick", "works_paint": "teal",
			"ot_metal": "iron", "ot_oxide": "teal"},
		"pieces": [["world_one/overtime_sluice_wheel", Vector3(-8.6, 0.0, 11.5), 0.45, 1.0],
			["park/intake_headworks", Vector3(0.0, 0.0, 44.0), 0.0, 0.62],
			["world_one/works_sluice", Vector3(24.0, 0.0, 42.0), 2.6, 0.8],
			["world_one/works_derrick", Vector3(-38.0, 0.0, 66.0), 1.9, 0.9],
			["park/surge_pylon_28", Vector3(36.0, 0.0, 74.0), 1.57, 0.8],
			["park/dam_pool_rock", Vector3(-25.0, -1.2, 46.0), 0.7, 0.55],
			["park/dam_pool_rock", Vector3(52.0, -1.2, 88.0), 2.1, 1.2],
			["park/landmark_dam", Vector3(8.0, -6.0, 215.0), 3.14159, 0.5]],
		"builders": ["spillway_ground", "head_drum", "flood_marks", "wheel_rail"]},
	2: {"subject": Vector3(3.0, 3.0, 28.0), "pilot": "demolitions_caster", "freed_at": Vector3(1.9, 0.0, 4.2), "seat": "shoring",
		"ball": [Vector3(-6.2, 0.0, 5.0), Vector3(-1.4, 0.0, 3.8)],
		"camera": [Vector3(0.9, 3.0, -8.0), Vector3(-0.5, 2.8, -6.6), Vector3(0.0, 1.5, 14.0), 40.0],
		"light": {"top": Color("1d2946"), "horizon": Color("c4845c"), "sun": Color("ffc48c"), "sun_energy": 1.25,
			"sun_rotation": Vector3(-32.0, -122.0, 0.0), "ambient": Color("6674a8"), "ambient_energy": 0.6,
			"fog": Color("8e6456"), "haze": 0.0075},
		"paint": {"rock": "moab", "timber": "shoring"},
		"pieces": [["bosses/boss_waking_base", Vector3(3.0, -25.4, 28.0), 0.3, 1.3, BELL_ENAMEL],
			["world_two/pit_ore_cart", Vector3(-7.4, 0.0, 9.0), 0.9, 1.0],
			["world_two/pit_pump_housing", Vector3(10.5, 0.0, 15.0), 2.6, 1.3],
			["world_two/pit_ore_heap", Vector3(-12.0, -0.2, 17.0), 0.4, 0.8],
			["world_two/pit_ore_bin", Vector3(-17.0, 0.0, 34.0), 0.5, 1.0],
			["world_two/pit_shored_brow", Vector3(16.0, 0.0, 46.0), 2.85, 1.5],
			["world_two/pit_shored_brow", Vector3(-24.0, 0.0, 60.0), 3.4, 1.8],
			["park/landmark_headframe", Vector3(-30.0, 6.0, 120.0), 0.4, 0.55],
			["park/dam_pool_rock", Vector3(27.0, -1.4, 34.0), 0.7, 0.7],
			["park/dam_pool_rock", Vector3(-36.0, -1.4, 42.0), 2.1, 0.9]],
		"builders": ["dig_ground", "lamp_rack", "drill_floor"]},
	3: {"subject": Vector3(3.0, 3.0, 30.0), "pilot": "tally", "freed_at": Vector3(1.9, 0.0, 4.4), "seat": "timber",
		"ball": [Vector3(-6.2, 0.0, 4.8), Vector3(-1.4, 0.0, 3.8)],
		"camera": [Vector3(-0.8, 3.0, -8.0), Vector3(0.6, 2.8, -6.6), Vector3(0.0, 1.5, 14.0), 40.0],
		"light": {"top": Color("1f3d78"), "horizon": Color("f2a272"), "sun": Color("ffbd86"), "sun_energy": 1.35,
			"sun_rotation": Vector3(-24.0, -134.0, 0.0), "ambient": Color("8a9ad8"), "ambient_energy": 0.66,
			"fog": Color("d39a8e"), "haze": 0.0042},
		"paint": {},
		"pieces": [["bosses/boss_mind_base", Vector3(3.0, -13.4, 31.0), 0.0, 0.72, MIND_ENAMEL],
			["park/windward_mesa", Vector3(-46.0, -1.0, 74.0), 0.6, 0.9],
			["park/leeward_mesa", Vector3(52.0, -8.0, 104.0), 2.4, 1.2],
			["park/floating_island", Vector3(-48.0, 6.0, 108.0), 0.0, 0.2],
			["park/landmark_sky_island_far", Vector3(46.0, 4.0, 300.0), 0.0, 0.42]],
		"builders": ["deck", "resting_hand", "west_cable", "washer", "cloud_floor"]},
	"supper": {"subject": Vector3(0.0, 1.5, 6.0),
		# Whoever laid the leaves by the repair sheet, if the run got them home.
		"leaves_from": "tally",
		"camera": [Vector3(1.3, 5.2, -7.2), Vector3(1.6, 3.7, -3.2), Vector3(1.8, 2.0, 7.0), 40.0],
		# A run that brought nobody home sits closer to the table, so it reads as one runner and a place held.
		"camera_alone": [Vector3(1.5, 4.9, -6.2), Vector3(1.7, 3.5, -1.8), Vector3(1.9, 2.0, 6.0), 40.0],
		"light": {"top": Color("15265e"), "horizon": Color("e88a86"), "sun": Color("9db4ff"), "sun_energy": 0.7,
			"sun_rotation": Vector3(-37.0, -145.0, 0.0), "ambient": Color("7088b4"), "ambient_energy": 0.5,
			"fog": Color("4a5f94"), "haze": 0.0046},
		"paint": {},
		"pieces": [["camp/camp_fire_pit", Vector3(-9.6, 0.0, 9.5), 0.0, 1.25],
			["camp/camp_tarp", Vector3(11.0, 0.0, 17.0), 2.7, 1.4],
			["camp/camp_lamp_post", Vector3(-8.4, 0.0, 10.5), 2.4, 1.6],
			["camp/camp_lamp_post", Vector3(8.4, 0.0, 10.5), 3.9, 1.6],
			["camp/camp_signpost", Vector3(-14.0, 0.0, 18.0), 0.5, 1.4],
			["camp/camp_lockers", Vector3(-3.0, 0.0, 21.0), 3.14159, 1.0],
			["camp/camp_crate_stack", Vector3(9.4, 0.0, 12.0), 0.5, 1.2],
			["camp/camp_barrel", Vector3(-7.6, 0.0, 13.6), 0.0, 1.3],
			["camp/camp_barrel", Vector3(-8.8, 0.0, 14.2), 1.0, 1.3],
			["camp/camp_fence", Vector3(14.0, 0.0, 22.0), 3.0, 1.5],
			["camp/camp_fence", Vector3(-19.0, 0.0, 24.0), 3.3, 1.5],
			["park/landmark_dam", Vector3(-80.0, -8.0, 220.0), 3.14159, 0.4],
			["park/landmark_headframe", Vector3(96.0, -4.0, 230.0), 0.0, 0.5]],
		"builders": ["camp_ground", "table", "lantern_string", "supper_guests", "cook_fire"]},
}

var row: Dictionary
var camera_from := Vector3.ZERO
var camera_to := Vector3.ZERO
var camera_look := Vector3.ZERO
var fov := 40.0
# Who stands in this picture, by pilot id. The sequence reads it; nothing else writes it.
var people: Array[String] = []
var _sitters: Array = []
var _heeded: Node3D
var _seen_s := 0.0
var _movers: Array[Callable] = []
var _ball: Node3D
var _ball_shadow: Node3D
var _rider: Node3D
var _rider_body: Node3D
var _roll: Node3D
var _radius := 1.2
var _paints := {}


# freed: the pilots this run got out. runner: the pilot the player drove. ball: the ball to roll,
# with a child named Roll that turns and whatever rides upright inside it.
func build(key, freed: Array[String], runner: String, ball: Node3D, radius: float) -> void:
	row = ROWS[key]
	name = "Picture_%s" % str(key)
	var alone := freed.all(func(pilot): return pilot == runner)
	var shot: Array = row.get("camera_alone" if alone else "camera", row["camera"])
	camera_from = shot[0]
	camera_to = shot[1]
	camera_look = shot[2]
	fov = shot[3]
	_ball = ball if row.has("ball") else null
	_roll = _ball.get_node_or_null("Roll") as Node3D if _ball != null else null
	_radius = radius
	for piece in row["pieces"]:
		_piece(piece[0], piece[1], piece[2], piece[3], piece[4] if piece.size() > 4 else null)
	for builder in row["builders"]:
		call("_build_" + String(builder), freed, runner)
	var pilot := String(row.get("pilot", ""))
	if pilot != runner and pilot in freed:
		_figure(pilot, row["freed_at"])
	if _ball != null:
		_ball_shadow = _shadow(Vector3.ZERO, Vector2.ONE * radius * 2.6)
	var rider := _ball.get_node_or_null("Pod") as Node3D if _ball != null else null
	if rider != null:
		var found := rider.find_children("*", "Skeleton3D", true, false)
		_rider = rider
		_rider_body = found[0] as Node3D if not found.is_empty() else null
	advance(0.0, 0.0)


# The ball's place at p through the picture. t is seconds for whatever turns or rolls on its own.
func advance(t: float, p: float) -> void:
	for mover in _movers:
		mover.call(t, p)
	_sit(maxf(0.0, t - _seen_s))
	_seen_s = t
	if _ball == null:
		return
	var path: Array = row["ball"]
	var from: Vector3 = path[0]
	var to: Vector3 = path[1]
	var at := from.lerp(to, p)
	_ball.position = at + Vector3.UP * _radius
	_face_rider()
	_ball_shadow.position = at + Vector3.UP * 0.07
	if _roll != null:
		var travel := to - from
		var axis := Vector3.UP.cross(travel.normalized())
		if axis.length() > 0.5:
			_roll.basis = Basis(axis.normalized(), travel.length() * p / _radius)


# Everyone turns to what the words are about, by its node's name; "" lets them look ahead.
func heed(subject: String) -> void:
	_heeded = find_child(subject, true, false) as Node3D if subject != "" else null


func _sit(delta: float) -> void:
	for sitter in _sitters:
		var at = null
		# Whoever the line is about does not stare at themselves.
		if _heeded != null and not _heeded.is_ancestor_of(sitter):
			at = _heeded.global_position + Vector3.UP * FACE_HIGH if _heeded.name.begins_with("Person_") else _middle(_heeded)
		sitter.look_to(at)
		sitter.step(delta, MotionPrefs.reduced_motion)


func _middle(thing: Node3D) -> Vector3:
	var box := AABB()
	var found := false
	for view: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
		var part := view.global_transform * view.mesh.get_aabb()
		box = part if not found else box.merge(part)
		found = true
	return box.get_center() if found else thing.global_position


# The one in the ball looks out of the picture, whichever way the run left them heading.
func _face_rider() -> void:
	if _rider_body == null or not _rider_body.is_inside_tree():
		return
	var ahead := -_rider_body.global_basis.z
	var wanted := atan2(_ball.position.x - camera_to.x, _ball.position.z - camera_to.z)
	_rider.rotation.y += wrapf(wanted - atan2(-ahead.x, -ahead.z), -PI, PI)


func _piece(model: String, at: Vector3, yaw: float, size: float, enamel = null) -> Node3D:
	var packed := load(MODELS + model + ".glb") as PackedScene
	if packed == null:
		return null
	var piece := packed.instantiate() as Node3D
	add_child(piece)
	for solid in piece.find_children("*", "CollisionObject3D", true, false):
		solid.get_parent().remove_child(solid)
		solid.free()
	var paint: Dictionary = row["paint"]
	# Park and camp models name their surfaces by role; the role supplies the paint.
	for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or String(view.name).ends_with("-col"):
			view.visible = false
			continue
		for i in view.mesh.get_surface_count():
			var original := view.mesh.surface_get_material(i)
			var slot := String(original.resource_name) if original != null else ""
			if paint.has(slot):
				view.set_surface_override_material(i, _surface(paint[slot]))
			elif RecipeProps.is_slot_role(slot):
				view.set_surface_override_material(i, RecipeProps.slot_material(slot, String(view.name)))
			elif enamel != null and original is StandardMaterial3D and not "glass" in slot:
				view.set_surface_override_material(i, _rested(original, slot, enamel))
	piece.position = at
	piece.rotation.y = yaw
	piece.scale = Vector3.ONE * size
	_ground_shadow(piece)
	return piece


# A contact shadow under anything near enough the floor to be standing on it.
func _ground_shadow(piece: Node3D) -> void:
	var box := AABB()
	var found := false
	for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or not view.visible:
			continue
		var part := piece.transform * _within(piece, view) * view.mesh.get_aabb()
		box = part if not found else box.merge(part)
		found = true
	if found and absf(box.position.y) < 2.5 and box.size.x < 60.0:
		_shadow(Vector3(box.get_center().x, 0.06, box.get_center().z), Vector2(box.size.x, box.size.z) * 1.5)


func _within(holder: Node3D, node: Node3D) -> Transform3D:
	var at := Transform3D.IDENTITY
	while node != holder and node != null:
		at = node.transform * at
		node = node.get_parent() as Node3D
	return at


func _shadow(at: Vector3, size: Vector2, holder: Node3D = null) -> MeshInstance3D:
	if not _paints.has("shadow"):
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		fade.colors = PackedColorArray([Color(0, 0, 0, SHADOW_DARK), Color(0, 0, 0, SHADOW_DARK * 0.6), Color(0, 0, 0, 0)])
		var blot := GradientTexture2D.new()
		blot.gradient = fade
		blot.fill = GradientTexture2D.FILL_RADIAL
		blot.fill_from = Vector2(0.5, 0.5)
		blot.fill_to = Vector2(1.0, 0.5)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_texture = blot
		_paints["shadow"] = material
	var quad := PlaneMesh.new()
	quad.size = size
	var view := _mesh(quad, at, _paints["shadow"], holder)
	view.name = "ContactShadow"
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


# The fights paint these machines as they run; at rest they keep their texture, tinted, and no light.
func _rested(original: StandardMaterial3D, slot: String, enamel: Color) -> StandardMaterial3D:
	var material := original.duplicate() as StandardMaterial3D
	material.albedo_color = enamel
	if "signal" in slot:
		material.albedo_color = Palette.ANCIENT.darkened(0.6)
	elif "joint" in slot and not "enamel" in slot:
		material.albedo_color = Color(0.13, 0.11, 0.12)
	material.emission_enabled = false
	return material


# A person turned to the camera, sitting on a stool at at, or on a crate if at is on the ground.
func _figure(pilot_id: String, at: Vector3) -> Node3D:
	var def = ClassDef.by_id(pilot_id)
	if def == null:
		return null
	var holder := Node3D.new()
	holder.name = "Person_" + pilot_id
	var pod := Node3D.new()
	pod.scale = Vector3.ONE * FIGURE_SCALE
	holder.add_child(pod)
	var painter := HeroAssets.new()
	var fitted: Dictionary = painter.fit_pilot_into(pod, pilot_id, def.color)
	painter.free()
	if fitted.is_empty():
		holder.free()
		return null
	add_child(holder)
	var on_crate := at.y < 0.1
	holder.position = at + Vector3.UP * (SEAT_HIGH if on_crate else 0.0)
	pod.position.y = SIT_DEPTH * FIGURE_SCALE
	holder.rotation.y = atan2(at.x - camera_to.x, at.z - camera_to.z)
	var animator := fitted.animator as AnimationPlayer
	if animator != null:
		animator.stop()
		for skeleton: Skeleton3D in fitted.pilot.find_children("*", "Skeleton3D", true, false):
			skeleton.reset_bone_poses()
	var sitter = SeatedPose.seat(fitted.pilot, pilot_id, people.size())
	if sitter != null:
		_sitters.append(sitter)
	if on_crate:
		# Wider than whoever sits on it, or their legs hide it and they seem to hang in the air.
		var seat: Material = _surface(row["seat"])
		var mid := at + Vector3(0.0, 0.0, 0.05)
		var iron := _surface("iron")
		_slab(Vector3(2.7, SEAT_HIGH, 1.1), mid + Vector3.UP * SEAT_HIGH * 0.5, seat)
		for y in [0.05, SEAT_HIGH - 0.04]:
			_slab(Vector3(2.8, 0.08, 1.2), mid + Vector3.UP * y, iron)
		for x in [-1.34, -0.66, 0.66, 1.34]:
			_slab(Vector3(0.12, SEAT_HIGH, 1.16), mid + Vector3(x, SEAT_HIGH * 0.5, 0.0), iron)
		_shadow(Vector3(at.x, 0.08, at.z + 0.2), Vector2(4.4, 2.8))
	people.append(pilot_id)
	return holder


func _paint(colour: Color, roughness: float, metallic := 0.0, glow := 0.0) -> StandardMaterial3D:
	var key := [colour, roughness, metallic, glow]
	if _paints.has(key):
		return _paints[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = metallic
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = colour
		FlashGuard.set_emission(material, minf(glow, 1.0), glow)
	_paints[key] = material
	return material


# A baked texture set laid over a shape by its own coordinates, so it rides whatever turns. Some sets
# are relief only, and there the tint is the colour.
func _textured(prefix: String, tint: Color, tile: float, roughness := 1.0, metallic := 0.0) -> StandardMaterial3D:
	var key := [prefix, tint, tile]
	if _paints.has(key):
		return _paints[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.albedo_texture = _map(prefix + "_albedo.png")
	material.normal_enabled = true
	material.normal_texture = _map(prefix + "_normal.png")
	material.roughness = roughness
	material.roughness_texture = _map(prefix + "_roughness.png")
	material.metallic = metallic
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE / tile
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_paints[key] = material
	return material


func _map(file: String) -> Texture2D:
	return load(TEXTURES + file) as Texture2D if ResourceLoader.exists(TEXTURES + file) else null


# The surfaces the three worlds are built from, by the name a row or a builder asks for.
func _surface(kind: String) -> Material:
	match kind:
		"concrete": return SpillwayScenery.w1_pbr_material("dam_concrete")
		"curb": return SpillwayScenery.w1_pbr_material("canyon_curb")
		"iron": return SpillwayScenery.w1_pbr_material("sluice_iron")
		"teal": return SpillwayScenery.w1_pbr_material("teal_paint")
		"brick": return SpillwayScenery.w1_pbr_material("brick_infill")
		"water": return SpillwayScenery.w1_pbr_material("spillway_water")
		"timber": return SpillwayScenery.w1_pbr_material("timber")
		"moab": return CampSurfaces.w2_material("moab_stone")
		"basalt": return CampSurfaces.w2_material("basalt_stone")
		"shoring": return CampSurfaces.w2_material("timber_strut")
		"quarry": return CampSurfaces.w2_material("quarry_iron")
	return _textured("nb3_w1_canyon_curb", Color.WHITE, 4.0)


func _mesh(mesh: Mesh, at: Vector3, material: Material, holder: Node3D = null) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	view.position = at
	(holder if holder != null else self).add_child(view)
	return view


func _slab(size: Vector3, at: Vector3, material: Material, holder: Node3D = null) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(box, at, material, holder)


func _rod(radius: float, from: Vector3, to: Vector3, material: Material, holder: Node3D = null) -> MeshInstance3D:
	var rod := CylinderMesh.new()
	rod.top_radius = radius
	rod.bottom_radius = radius
	rod.height = from.distance_to(to)
	rod.radial_segments = 20
	var view := _mesh(rod, (from + to) * 0.5, material, holder)
	var along := (to - from).normalized()
	if absf(along.y) < 0.999:
		view.basis = Basis(Quaternion(Vector3.UP, along))
	return view


# A broken skyline across the whole frame at depth z, its mesas between low and high: a flat cap,
# a cliff under it and a slope of fallen stone, so the light finds three faces.
func _ridge(z: float, low: float, high: float, turn: float, material: Material) -> void:
	var half := z * 1.1 + 80.0
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var step := half / 12.0
	var crest: Array[Vector3] = []
	for k in 25:
		var x := -half + k * step
		var wave := 0.5 + 0.3 * sin(k * 1.83 + turn) + 0.2 * sin(k * 3.17 + turn * 3.0)
		var height := lerpf(low, high, snappedf(clampf(wave, 0.0, 1.0), 0.25))
		var back := z + 9.0 * sin(k * 1.9 + turn)
		crest.append(Vector3(x + step * 0.12 * sin(k * 2.3), height, back))
		crest.append(Vector3(x + step * 0.66, height - (high - low) * 0.07 * fmod(k * 0.7, 1.0), back + 3.0 * sin(k * 4.1)))
	for k in crest.size() - 1:
		var a := crest[k]
		var b := crest[k + 1]
		var rows := [[a, b]]
		for drop in [[0.62, 4.0], [0.42, 16.0]]:
			rows.append([Vector3(a.x, a.y * drop[0], a.z - drop[1]), Vector3(b.x, b.y * drop[0], b.z - drop[1])])
		rows.append([Vector3(a.x, -90.0, a.z - 40.0), Vector3(b.x, -90.0, b.z - 40.0)])
		for r in rows.size() - 1:
			var top: Array = rows[r]
			var under: Array = rows[r + 1]
			for corner in [top[0], under[0], top[1], top[1], under[0], under[1]]:
				tool.add_vertex(corner)
	tool.generate_normals()
	_mesh(tool.commit(), Vector3.ZERO, material)


# World 1: the dry apron, the race running behind it between its curbs, and the canyon beyond.
func _build_spillway_ground(_freed: Array[String], _runner: String) -> void:
	_slab(Vector3(700.0, 1.0, 700.0), Vector3(0.0, -0.5, 250.0), _surface("curb"))
	_slab(Vector3(34.0, 0.1, 27.0), Vector3(0.0, -0.01, 4.5), _textured("nb3_w1_dam_concrete", Color(0.72, 0.64, 0.56), 7.0))
	_slab(Vector3(700.0, 0.1, 9.0), Vector3(0.0, 0.04, 23.0), _surface("water"))
	for edge in [18.2, 27.8]:
		_slab(Vector3(700.0, 0.55, 0.7), Vector3(0.0, 0.27, edge), _surface("concrete"))
	var foam: Array[MeshInstance3D] = []
	var white := _paint(Color(0.88, 0.95, 0.93, 0.6), 0.4)
	for k in 26:
		foam.append(_slab(Vector3(1.4 + fmod(k * 0.7, 1.3), 0.03, 0.14), Vector3(0.0, 0.11, 19.4 + fmod(k * 2.9, 7.2)), white))
	_movers.append(func(t: float, _p: float):
		for k in foam.size():
			foam[k].position.x = fposmod(k * 4.3 + t * 3.2, 90.0) - 45.0)
	_ridge(130.0, 8.0, 34.0, 0.4, _textured("nb3_w1_canyon_curb", Color(0.74, 0.52, 0.42), 26.0))
	_ridge(310.0, 40.0, 92.0, 2.2, _textured("nb3_w1_canyon_curb", Color(0.60, 0.46, 0.56), 48.0))


# World 1: the head house drum turning with nobody at it.
func _build_head_drum(_freed: Array[String], _runner: String) -> void:
	var drum := Node3D.new()
	drum.name = "Drum"
	drum.position = Vector3(0.0, 6.0, 30.0)
	add_child(drum)
	var teal := _textured("w1_teal_paint", Color(1.05, 1.1, 1.1), 3.4, 0.8, 0.25)
	var iron := _textured("nb3_w1_sluice_iron", Color(1.3, 0.94, 0.72), 3.0, 0.85, 0.35)
	_rod(3.1, Vector3(-6.4, 0.0, 0.0), Vector3(6.4, 0.0, 0.0), teal, drum)
	for k in 12:
		var a := TAU * k / 12.0
		_slab(Vector3(13.2, 0.26, 0.5), Vector3(0.0, sin(a) * 3.12, cos(a) * 3.12), iron, drum).rotation.x = -a
	for x in [-6.4, -2.2, 2.2, 6.4]:
		_rod(3.34, Vector3(x - 0.18, 0.0, 0.0), Vector3(x + 0.18, 0.0, 0.0), iron, drum)
	_movers.append(func(t: float, _p: float): drum.rotation.x = t * 0.7)
	for side in [-1.0, 1.0]:
		_slab(Vector3(2.0, 7.0, 3.4), Vector3(side * 8.6, 3.5, 30.0), _surface("concrete"))
		_slab(Vector3(2.5, 0.5, 3.9), Vector3(side * 8.6, 7.15, 30.0), _surface("curb"))
		_slab(Vector3(2.5, 0.8, 3.9), Vector3(side * 8.6, 0.4, 30.0), _surface("curb"))
		_rod(0.55, Vector3(side * 6.5, 6.0, 30.0), Vector3(side * 8.0, 6.0, 30.0), _surface("iron"))
		_rod(1.2, Vector3(side * 7.5, 6.0, 30.0), Vector3(side * 7.9, 6.0, 30.0), _surface("iron"))
		_shadow(Vector3(side * 8.6, 0.06, 30.0), Vector2(4.6, 6.4))
	_shadow(Vector3(0.0, 0.14, 30.0), Vector2(16.0, 7.0))


# The inside of the housing, opened toward us: the old tide lines, then this year's, one hand above
# the highest, read against the depth staff. A glove hangs on the wall with its palm across the gap.
func _build_flood_marks(_freed: Array[String], _runner: String) -> void:
	var wall := Node3D.new()
	wall.name = "FloodMarks"
	wall.position = Vector3(8.0, 0.0, 9.6)
	wall.rotation.y = 0.32
	add_child(wall)
	var iron := _surface("iron")
	_slab(Vector3(5.6, 5.0, 0.6), Vector3(0.0, 2.5, 0.0), _surface("brick"), wall)
	for x in [-2.9, 2.9]:
		_slab(Vector3(0.45, 5.4, 0.95), Vector3(x, 2.7, 0.0), iron, wall)
	_slab(Vector3(6.3, 0.45, 0.95), Vector3(0.0, 5.2, 0.0), iron, wall)
	_slab(Vector3(6.6, 0.35, 1.4), Vector3(0.0, 0.17, 0.0), _surface("concrete"), wall)
	# Silt below, a pale crust at each old high water, and this year's wet band over them all.
	_slab(Vector3(5.35, 1.5, 0.04), Vector3(0.0, 1.05, -0.32), _paint(Color(0.34, 0.22, 0.12, 0.55), 0.95), wall)
	for line in [1.15, 1.55, 1.85]:
		_slab(Vector3(5.35, 0.07, 0.05), Vector3(0.0, line, -0.33), _paint(Color(0.93, 0.85, 0.66), 0.9), wall)
	_slab(Vector3(5.35, 0.9, 0.05), Vector3(0.0, 2.35, -0.33), _paint(Color(0.05, 0.09, 0.09, 0.62), 0.12), wall)
	_slab(Vector3(5.35, 0.12, 0.07), Vector3(0.0, 2.82, -0.35), _paint(Color(0.05, 0.08, 0.08), 0.2), wall)
	_slab(Vector3(0.5, 3.6, 0.1), Vector3(-1.9, 2.3, -0.4), _paint(Color(0.94, 0.90, 0.78), 0.6), wall)
	for k in 14:
		var long := 0.34 if k % 4 == 0 else 0.2
		_slab(Vector3(long, 0.06, 0.04), Vector3(-1.9 - 0.25 + long * 0.5, 0.75 + k * 0.23, -0.46), _paint(Color(0.10, 0.09, 0.08), 0.8), wall)
	_rod(0.05, Vector3(1.2, 3.62, -0.3), Vector3(1.2, 3.62, -0.62), iron, wall)
	var glove := _textured("nb3_pilot_illustrated_fabric", Color(0.86, 0.46, 0.14), 0.9)
	_slab(Vector3(0.6, 0.5, 0.18), Vector3(1.2, 3.0, -0.5), glove, wall)
	for k in 4:
		var tip := Vector3(0.97 + k * 0.155, 2.56 + absf(k - 1.4) * 0.05, -0.5)
		_rod(0.07, Vector3(tip.x, 2.85, -0.5), tip, glove, wall)
	_rod(0.08, Vector3(0.94, 3.05, -0.5), Vector3(0.66, 2.78, -0.5), glove, wall)
	_slab(Vector3(0.66, 0.24, 0.22), Vector3(1.2, 3.37, -0.5), _paint(Color(0.30, 0.20, 0.12), 0.8), wall)
	_shadow(Vector3(8.0, 0.06, 9.6), Vector2(8.0, 2.6))


func _build_wheel_rail(_freed: Array[String], _runner: String) -> void:
	var iron := _surface("iron")
	for k in 6:
		var x := -13.0 + k * 1.6
		_rod(0.09, Vector3(x, 0.0, 13.0), Vector3(x, 1.2, 13.0), iron)
		_shadow(Vector3(x, 0.07, 13.0), Vector2(0.7, 0.7))
	for y in [0.65, 1.2]:
		_rod(0.07, Vector3(-13.0, y, 13.0), Vector3(-5.0, y, 13.0), iron)


# World 2: the pit floor, its walls stepping back into the dust.
func _build_dig_ground(_freed: Array[String], _runner: String) -> void:
	_slab(Vector3(700.0, 1.0, 700.0), Vector3(0.0, -0.5, 250.0), _textured("nb3_w2_basalt_strata", Color(0.86, 0.72, 0.66), 7.0))
	_slab(Vector3(26.0, 0.1, 24.0), Vector3(0.0, -0.02, 2.0), _textured("nb3_w2_cinder_slag", Color(1.30, 1.00, 0.84), 6.0))
	for side in [-1.0, 1.0]:
		_slab(Vector3(0.16, 0.12, 60.0), Vector3(-7.4 + side * 0.8, 0.07, 8.0), _surface("quarry"))
	for k in 34:
		_slab(Vector3(2.4, 0.08, 0.34), Vector3(-7.4, 0.05, -20.0 + k * 1.7), _surface("shoring"))
	var rock := _textured("nb3_w2_basalt_strata", Color(0.98, 0.76, 0.62), 22.0)
	_ridge(84.0, 6.0, 24.0, 1.3, rock)
	_ridge(160.0, 18.0, 46.0, 4.1, _textured("nb3_w2_basalt_strata", Color(0.86, 0.66, 0.60), 34.0))
	_ridge(300.0, 40.0, 84.0, 2.7, _textured("nb3_w2_basalt_strata", Color(0.70, 0.56, 0.62), 52.0))


# World 2: seven lamps hung up again, and one of them is not one we issued.
func _build_lamp_rack(_freed: Array[String], _runner: String) -> void:
	var rack := Node3D.new()
	rack.name = "LampRack"
	rack.position = Vector3(7.0, 0.0, 10.0)
	rack.rotation.y = 0.3
	add_child(rack)
	var timber := _surface("shoring")
	for side in [-1.0, 1.0]:
		_slab(Vector3(0.3, 3.8, 0.3), Vector3(side * 2.8, 1.9, 0.0), timber, rack)
		_slab(Vector3(0.5, 0.16, 1.3), Vector3(side * 2.8, 0.08, 0.0), timber, rack)
		_rod(0.08, Vector3(side * 2.8, 2.7, 0.0), Vector3(side * 2.0, 3.45, 0.0), timber, rack)
		_shadow(Vector3(side * 2.8, 0.06, 0.0), Vector2(1.6, 2.2), rack)
	_slab(Vector3(6.3, 0.3, 0.34), Vector3(0.0, 3.55, 0.0), timber, rack)
	var issued := _surface("quarry")
	var old := _textured("nb3_riveted_gyro_metal", Color(0.76, 0.52, 0.20), 1.2, 0.8, 0.7)
	var light := _paint(Color(1.0, 0.68, 0.28), 0.4, 0.0, 1.3)
	var odd_light := _paint(Color(0.50, 0.94, 0.86), 0.4, 0.0, 1.3)
	var lamps: Array[Node3D] = []
	for k in 7:
		var hang := Node3D.new()
		hang.position = Vector3(-2.4 + k * 0.8, 3.42, 0.0)
		rack.add_child(hang)
		var metal := old if k == 6 else issued
		var drop := 1.15 if k == 6 else 0.6
		_rod(0.018, Vector3.ZERO, Vector3(0.0, -drop + 0.22, 0.0), issued, hang)
		_rod(0.1, Vector3(0.0, -drop + 0.22, 0.0), Vector3(0.0, -drop + 0.14, 0.0), metal, hang)
		_rod(0.25, Vector3(0.0, -drop + 0.14, 0.0), Vector3(0.0, -drop + 0.06, 0.0), metal, hang)
		_rod(0.15, Vector3(0.0, -drop + 0.06, 0.0), Vector3(0.0, -drop - 0.34, 0.0), odd_light if k == 6 else light, hang)
		for bar in 4:
			var around := Vector3(sin(TAU * bar / 4.0), 0.0, cos(TAU * bar / 4.0)) * 0.18
			_rod(0.018, around + Vector3(0.0, -drop + 0.08, 0.0), around + Vector3(0.0, -drop - 0.36, 0.0), metal, hang)
		_rod(0.23, Vector3(0.0, -drop - 0.34, 0.0), Vector3(0.0, -drop - 0.46, 0.0), metal, hang)
		lamps.append(hang)
	_movers.append(func(t: float, _p: float):
		for k in lamps.size():
			lamps[k].rotation.z = 0.05 * sin(t * 1.3 + k * 0.9))
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.68, 0.32)
	glow.light_energy = 2.6
	glow.omni_range = 12.0
	glow.position = Vector3(0.0, 2.5, -0.8)
	rack.add_child(glow)


# Broken floor round the stilled drill, where it came up.
func _build_drill_floor(_freed: Array[String], _runner: String) -> void:
	for k in 18:
		var a := TAU * k / 18.0
		var at := Vector3(3.0 + sin(a) * (7.2 + fmod(k * 1.7, 2.0)), -0.15, 28.0 + cos(a) * (6.2 + fmod(k * 2.3, 2.0)))
		_piece("world_two/pit_ore_heap", at, a * 2.0, 0.16 + fmod(k * 0.037, 0.14))
	_slab(Vector3(16.0, 0.02, 13.0), Vector3(3.0, 0.02, 28.0), _paint(Color(0.05, 0.03, 0.03, 0.55), 1.0))


# World 3: planks over nothing.
func _build_deck(_freed: Array[String], _runner: String) -> void:
	var boards := [_textured("nb3_w3_aerial_deck", Color(1.05, 0.90, 0.78), 5.0),
		_textured("nb3_w3_aerial_deck", Color(0.86, 0.72, 0.64), 4.3), _textured("nb3_w3_aerial_deck", Color(0.96, 0.80, 0.70), 5.7)]
	for k in 36:
		var z := -12.0 + k * 1.25
		_slab(Vector3(27.0 + fmod(k * 1.9, 2.2), 0.4, 1.17), Vector3(0.0, -0.2, z), boards[(k * 7) % 3])
	var timber := _surface("timber")
	var rope := _paint(Color(0.58, 0.48, 0.32), 0.9)
	_slab(Vector3(28.0, 1.0, 0.8), Vector3(0.0, -0.8, 33.0), timber)
	for side in [-13.2, 13.2]:
		_slab(Vector3(0.7, 0.9, 45.0), Vector3(side, -0.75, 10.0), timber)
		for k in 9:
			var z := -2.6 + k * 4.4
			_slab(Vector3(0.34, 1.7, 0.34), Vector3(side, 0.85, z), timber)
			_shadow(Vector3(side, 0.02, z), Vector2(1.1, 1.1))
			if k < 8:
				_rod(0.06, Vector3(side, 1.6, z), Vector3(side, 1.35, z + 2.2), rope)
				_rod(0.06, Vector3(side, 1.35, z + 2.2), Vector3(side, 1.6, z + 4.4), rope)
	for x in [-12.0, 12.0]:
		for z in [4.0, 31.0]:
			_rod(0.12, Vector3(x, 0.0, z), Vector3(x * 2.4, 46.0, z + 8.0), rope)


# The Mind's hand, palm down on the boards, doing nothing at all.
func _build_resting_hand(_freed: Array[String], _runner: String) -> void:
	var hand := _piece("bosses/mind_hand", Vector3(-8.4, 1.6, 18.0), 0.6, 1.6, MIND_ENAMEL)
	if hand != null:
		hand.rotation = Vector3(deg_to_rad(84.0), deg_to_rad(150.0), 0.0)
		_shadow(Vector3(-8.4, 0.05, 18.0), Vector2(9.0, 8.0))


# The west cable still holding, and the island at the far end of it with no light on.
func _build_west_cable(_freed: Array[String], _runner: String) -> void:
	var from := Vector3(-12.5, 7.0, 20.0)
	var to := Vector3(-46.0, 10.0, 108.0)
	var iron := _paint(Color(0.14, 0.11, 0.14), 0.6, 0.5)
	_rod(0.3, from, to, iron)
	var mast := _surface("timber")
	_slab(Vector3(0.7, 7.4, 0.7), Vector3(-12.5, 3.7, 20.0), mast)
	_rod(0.14, Vector3(-12.5, 6.6, 20.0), Vector3(-8.0, 0.0, 22.0), iron)
	_slab(Vector3(1.3, 0.5, 1.3), Vector3(-12.5, 7.1, 20.0), iron)


func _build_washer(_freed: Array[String], _runner: String) -> void:
	var washer := Node3D.new()
	washer.name = "Washer"
	add_child(washer)
	var ring := _mesh(WasherMesh.build(0.26, 0.62, 0.18), Vector3.ZERO, null, washer)
	ring.rotation.x = PI * 0.5
	var shadow := _shadow(Vector3.ZERO, Vector2(1.6, 0.8))
	_movers.append(func(t: float, p: float):
		washer.position = Vector3(lerpf(6.4, -0.4, p), 0.62, 7.5 + 0.4 * sin(p * 4.0))
		washer.rotation.z = t * 2.6
		shadow.position = Vector3(washer.position.x, 0.05, washer.position.z))


func _build_cloud_floor(_freed: Array[String], _runner: String) -> void:
	var cloud := _paint(Color(0.93, 0.78, 0.76), 1.0)
	_slab(Vector3(1600.0, 1.0, 1600.0), Vector3(0.0, -70.0, 400.0), cloud)
	var puff := SphereMesh.new()
	puff.radius = 1.0
	puff.height = 2.0
	puff.radial_segments = 20
	puff.rings = 10
	for k in 90:
		var at := Vector3(fmod(k * 97.0, 620.0) - 310.0, -60.0 + fmod(k * 7.0, 9.0), 40.0 + fmod(k * 61.0, 480.0))
		_mesh(puff, at, cloud).scale = Vector3(18.0 + fmod(k * 3.0, 16.0), 6.0 + fmod(k * 1.3, 4.0), 13.0)


const TABLE_TOP := 1.5
const TABLE_Z := 6.0
# High enough that hands and bowls show above the table.
const SUPPER_SEAT := 1.14


# Supper: beaten earth under the Camp, the plaza's inlay round the table, the hills the parks sit in.
func _build_camp_ground(_freed: Array[String], _runner: String) -> void:
	_slab(Vector3(700.0, 1.0, 700.0), Vector3(0.0, -0.5, 250.0), _textured("nb3_w1_canyon_curb", Color(0.62, 0.46, 0.38), 7.0))
	_slab(Vector3(24.0, 0.06, 16.0), Vector3(0.0, -0.005, 7.0), _textured("nb3_w1_dam_concrete", Color(0.66, 0.54, 0.46), 4.0))
	_ridge(95.0, 3.0, 17.0, 3.1, _textured("nb3_w1_canyon_curb", Color(0.50, 0.42, 0.55), 22.0))
	_ridge(300.0, 34.0, 80.0, 0.9, _textured("nb3_w1_canyon_curb", Color(0.42, 0.42, 0.68), 50.0))


func _build_table(_freed: Array[String], _runner: String) -> void:
	var wood := _surface("timber")
	var dark := _textured("w1_timber", Color(0.6, 0.5, 0.45), 2.0)
	for k in 3:
		_slab(Vector3(12.4, 0.16, 0.52), Vector3(0.0, TABLE_TOP - 0.08, TABLE_Z - 0.55 + k * 0.55), wood)
	for x in [-5.4, 0.0, 5.4]:
		for z in [-0.6, 0.6]:
			_slab(Vector3(0.24, TABLE_TOP - 0.16, 0.24), Vector3(x, (TABLE_TOP - 0.16) * 0.5, TABLE_Z + z), dark)
		_slab(Vector3(0.18, 0.14, 1.3), Vector3(x, 0.5, TABLE_Z), dark)
	_shadow(Vector3(0.0, 0.05, TABLE_Z), Vector2(16.0, 4.2))
	# The pot in the middle of it.
	var iron := _textured("nb3_w1_sluice_iron", Color(0.7, 0.68, 0.72), 1.0, 0.6, 0.7)
	_rod(0.62, Vector3(0.0, TABLE_TOP, TABLE_Z), Vector3(0.0, TABLE_TOP + 0.55, TABLE_Z), iron)
	_rod(0.66, Vector3(0.0, TABLE_TOP + 0.55, TABLE_Z), Vector3(0.0, TABLE_TOP + 0.64, TABLE_Z), iron)
	_rod(0.1, Vector3(0.0, TABLE_TOP + 0.64, TABLE_Z), Vector3(0.0, TABLE_TOP + 0.82, TABLE_Z), iron)


func _bowl(x: float, z: float) -> void:
	var clay := _paint(Color(0.82, 0.73, 0.58), 0.45)
	var cup := CylinderMesh.new()
	cup.top_radius = 0.32
	cup.bottom_radius = 0.18
	cup.height = 0.18
	_mesh(cup, Vector3(x, TABLE_TOP + 0.09, z), clay)
	_rod(0.27, Vector3(x, TABLE_TOP + 0.18, z), Vector3(x, TABLE_TOP + 0.19, z), _paint(Color(0.70, 0.34, 0.12), 0.25))


func _stool(x: float, z: float, high := 0.86) -> void:
	var wood := _surface("timber")
	_rod(0.55, Vector3(x, high - 0.14, z), Vector3(x, high, z), wood)
	for k in 3:
		var out := Vector3(sin(TAU * k / 3.0), 0.0, cos(TAU * k / 3.0))
		_rod(0.08, Vector3(x, high - 0.14, z) + out * 0.22, Vector3(x, 0.0, z) + out * 0.44, wood)
	_shadow(Vector3(x, 0.07, z), Vector2(1.7, 1.7))


# The runner, everyone this run got out, one place still empty, and the Mind serving it.
func _build_supper_guests(freed: Array[String], runner: String) -> void:
	var seats: Array[String] = [runner]
	for pilot in freed:
		if pilot != runner:
			seats.append(pilot)
	var alone := seats.size() == 1
	var places := [1.4] if alone else [-0.1, 1.8, -1.9, 3.5]
	for k in mini(seats.size(), places.size()):
		var x: float = places[k]
		_stool(x, TABLE_Z + 1.55, SUPPER_SEAT)
		_figure(seats[k], Vector3(x, SUPPER_SEAT, TABLE_Z + 1.55))
		_bowl(x, TABLE_Z + 0.25)
	var leaves_from := String(row["leaves_from"])
	if leaves_from != runner and leaves_from in freed:
		_leaves(float(places[seats.find(leaves_from)]))
	# Far enough from the pot that neither the tin nor the glove sinks into it.
	_empty_place(-1.5)
	_mind_at_table(-2.4)


# Three torn leaves laid beside the repair sheet, their edges toward each other.
func _leaves(x: float) -> void:
	var paper := _paint(Color(0.92, 0.88, 0.74), 0.85)
	var ink := _paint(Color(0.28, 0.24, 0.20), 0.9)
	_slab(Vector3(0.7, 0.012, 0.5), Vector3(x - 0.85, TABLE_TOP + 0.008, TABLE_Z - 0.4), paper).rotation.y = 0.12
	for line in 4:
		_slab(Vector3(0.5, 0.004, 0.025), Vector3(x - 0.85, TABLE_TOP + 0.017, TABLE_Z - 0.55 + line * 0.1), ink).rotation.y = 0.12
	for k in 3:
		var leaf := _slab(Vector3(0.22, 0.012, 0.36), Vector3(x - 0.24 + k * 0.25, TABLE_TOP + 0.008, TABLE_Z - 0.45), paper)
		leaf.rotation.y = -0.1 + 0.1 * k
		leaf.name = "Leaf%d" % k


# A round-ended length from one point to another.
func _limb(radius: float, from: Vector3, to: Vector3, material: Material, holder: Node3D) -> void:
	var capsule := CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = from.distance_to(to) + radius * 2.0
	var view := _mesh(capsule, (from + to) * 0.5, material, holder)
	var along := (to - from).normalized()
	if absf(along.y) < 0.999:
		view.basis = Basis(Quaternion(Vector3.UP, along))


# The Mind came to supper: its arm reaches in from the end of the table and ladles into the bowl
# at x, the empty place's.
func _mind_at_table(x: float) -> void:
	var mind := Node3D.new()
	mind.name = "MindAtTable"
	add_child(mind)
	var enamel := _textured("nb3_workshop_enamel_painted", MIND_ENAMEL, 1.6, 0.7, 0.3)
	var joint := _paint(Color(0.14, 0.12, 0.15), 0.5, 0.6)
	var signal_light := _paint(Palette.ANCIENT.darkened(0.25), 0.35, 0.0, 0.5)
	var bowl_at := Vector3(x, TABLE_TOP + 0.62, TABLE_Z - 0.35)
	var grip := bowl_at + Vector3(-0.92, 0.66, 0.0)
	var wrist := grip + Vector3(-0.55, 0.22, 0.05)
	var elbow := wrist + Vector3(-1.7, 0.75, 0.3)
	_limb(0.3, elbow, wrist + Vector3(-0.28, 0.12, 0.0), enamel, mind)
	_limb(0.42, elbow + Vector3(-2.6, 0.9, 0.4), elbow, enamel, mind)
	for at in [elbow, wrist]:
		var ball := SphereMesh.new()
		ball.radius = 0.34
		ball.height = 0.68
		_mesh(ball, at, joint, mind)
	var cuff := TorusMesh.new()
	cuff.inner_radius = 0.3
	cuff.outer_radius = 0.38
	_mesh(cuff, wrist + Vector3(-0.3, 0.13, 0.0), signal_light, mind).basis = Basis(Quaternion(Vector3.UP, Vector3(-1.0, 0.45, 0.0).normalized()))
	var palm := SphereMesh.new()
	palm.radius = 0.36
	palm.height = 0.72
	_mesh(palm, grip + Vector3(-0.24, 0.06, 0.02), enamel, mind).scale = Vector3(1.1, 0.8, 1.0)
	# Three fingers over the handle and under it, and a thumb across the front.
	for z in [-0.23, 0.0, 0.23]:
		var root := grip + Vector3(-0.14, 0.2, z)
		var knuckle := grip + Vector3(0.24, 0.17, z)
		var tip := grip + Vector3(0.22, -0.22, z)
		_limb(0.1, root, knuckle, enamel, mind)
		_limb(0.09, knuckle, tip, enamel, mind)
		var bead := SphereMesh.new()
		bead.radius = 0.115
		bead.height = 0.23
		_mesh(bead, knuckle, joint, mind)
	_limb(0.11, grip + Vector3(-0.3, -0.1, -0.3), grip + Vector3(0.06, -0.14, -0.3), enamel, mind)
	var steel := _textured("nb3_riveted_gyro_metal", Color(0.66, 0.68, 0.74), 1.0, 0.4, 0.85)
	_rod(0.085, grip + Vector3(-0.4, 0.2, -0.06), bowl_at + Vector3(-0.3, 0.04, 0.0), steel, mind)
	var cup := SphereMesh.new()
	cup.radius = 0.42
	cup.height = 0.42
	cup.is_hemisphere = true
	_mesh(cup, bowl_at, steel, mind).rotation = Vector3(PI, 0.0, -0.2)
	var soup := _paint(Color(0.78, 0.40, 0.14), 0.25)
	_rod(0.36, bowl_at + Vector3.DOWN * 0.02, bowl_at, soup, mind)
	_rod(0.03, bowl_at + Vector3(0.26, -0.06, 0.0), Vector3(x + 0.04, TABLE_TOP + 0.2, TABLE_Z - 0.35), soup, mind)
	_bowl(x, TABLE_Z - 0.35)
	_movers.append(func(t: float, _p: float): mind.position.y = 0.035 * sin(t * 0.8))


# The one who is still out: a stool pulled back, a shut tin at the place, and a glove set by it.
func _empty_place(x: float) -> void:
	_stool(x, TABLE_Z - 1.9)
	var left := Node3D.new()
	left.name = "EmptyPlace"
	add_child(left)
	var enamel := _textured("nb3_workshop_enamel_painted", Color(0.60, 0.13, 0.09), 1.0, 0.6, 0.4)
	var bare := _textured("nb3_riveted_gyro_metal", Color(0.70, 0.68, 0.62), 0.8, 0.5, 0.8)
	_slab(Vector3(1.0, 0.44, 0.62), Vector3(x, TABLE_TOP + 0.22, TABLE_Z - 0.3), enamel, left)
	_slab(Vector3(1.04, 0.07, 0.66), Vector3(x, TABLE_TOP + 0.47, TABLE_Z - 0.3), bare, left)
	_rod(0.035, Vector3(x - 0.2, TABLE_TOP + 0.58, TABLE_Z - 0.3), Vector3(x + 0.2, TABLE_TOP + 0.58, TABLE_Z - 0.3), bare, left)
	for end in [-0.2, 0.2]:
		_rod(0.03, Vector3(x + end, TABLE_TOP + 0.48, TABLE_Z - 0.3), Vector3(x + end, TABLE_TOP + 0.58, TABLE_Z - 0.3), bare, left)
	# The glove leans against the front of the tin, upright, where its five fingers read.
	var leather := _textured("nb3_pilot_illustrated_fabric", Color(0.86, 0.62, 0.30), 0.8)
	var cuff := _textured("nb3_pilot_illustrated_fabric", Color(0.14, 0.30, 0.34), 0.8)
	var at := Vector3(x + 0.12, TABLE_TOP, TABLE_Z - 0.72)
	_slab(Vector3(0.4, 0.16, 0.14), at + Vector3(0.0, 0.08, 0.0), cuff, left)
	_slab(Vector3(0.36, 0.3, 0.1), at + Vector3(0.0, 0.31, 0.02), leather, left)
	for k in 4:
		var root := at + Vector3(-0.132 + k * 0.088, 0.44, 0.03)
		var tip := root + Vector3((k - 1.5) * 0.025, 0.24 if k == 1 or k == 2 else 0.19, 0.04)
		_rod(0.04, root, tip, leather, left)
	_rod(0.052, at + Vector3(0.15, 0.24, 0.0), at + Vector3(0.34, 0.45, 0.0), leather, left)


func _build_lantern_string(_freed: Array[String], _runner: String) -> void:
	var timber := _surface("timber")
	var rope := _paint(Color(0.18, 0.14, 0.10), 0.9)
	var light := _paint(Color(1.0, 0.70, 0.30), 0.4, 0.0, 2.6)
	var cap := _surface("iron")
	for side in [-7.4, 7.4]:
		_rod(0.16, Vector3(side, 0.0, TABLE_Z + 3.2), Vector3(side, 6.2, TABLE_Z + 3.2), timber)
		_shadow(Vector3(side, 0.07, TABLE_Z + 3.2), Vector2(1.4, 1.4))
	var last := Vector3(-7.4, 6.1, TABLE_Z + 3.2)
	for k in range(1, 13):
		var t := k / 12.0
		var at := Vector3(lerpf(-7.4, 7.4, t), 6.1 - 1.3 * (1.0 - pow(2.0 * t - 1.0, 2.0)), TABLE_Z + 3.2)
		_rod(0.025, last, at, rope)
		if k < 12:
			_rod(0.16, at + Vector3.DOWN * 0.08, at + Vector3.DOWN * 0.46, light)
			for y in [0.06, 0.48]:
				_rod(0.2, at + Vector3.DOWN * y, at + Vector3.DOWN * (y + 0.05), cap)
		last = at
	for x in [-3.6, 3.6]:
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.66, 0.32)
		glow.light_energy = 3.2
		glow.omni_range = 13.0
		glow.position = Vector3(x, 4.2, TABLE_Z - 0.6)
		add_child(glow)


func _build_cook_fire(_freed: Array[String], _runner: String) -> void:
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.52, 0.20)
	fire.light_energy = 3.4
	fire.omni_range = 16.0
	fire.position = Vector3(-9.6, 1.8, 9.5)
	add_child(fire)
	if not FlashGuard.on:
		_movers.append(func(t: float, _p: float): fire.light_energy = 3.4 + 0.35 * sin(t * 6.1) + 0.2 * sin(t * 9.7))
