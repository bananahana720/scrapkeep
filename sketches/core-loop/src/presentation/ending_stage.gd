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
const EndingPlaces := preload("res://src/presentation/ending_places.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const StepList := preload("res://src/core/step_list.gd")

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
# Paint kinds that are the second world's scanned surfaces.
const W2_PAINTS := {"moab": "moab_stone", "basalt": "basalt_stone", "shoring": "timber_strut", "quarry": "quarry_iron"}
const SEAT_HIGH := 0.62
# The models the builders below stand, as MODELS names them.
const BUILT: Array[String] = ["ending/flood_marks", "bosses/mind_hand"]
const EVENING_STONE := Color(0.55, 0.46, 0.50)

# Each picture is keyed by the world whose line it shows; "supper" is the one the credits roll over.
# pieces: model, position, yaw, scale, and for an old machine at rest the enamel it wears.
# paint: the finished surface each unpainted model slot takes in this world. ball: where it rolls from
# and to over the picture, and a row without it has no ball. camera: from, to, look, fov.
# pilot: who is there if this run got them out, sitting on a crate of the "seat" surface because every
# pilot clip is seated. subject: the point the picture is of.
const ROWS := {
	1: {"place": "spillway", "subject": Vector3(0.0, 6.0, 26.0), "pilot": "runner_gunner", "freed_at": Vector3(1.9, 0.0, 4.4), "seat": "concrete",
		"ball": [Vector3(-6.2, 0.0, 5.2), Vector3(-1.4, 0.0, 3.8)],
		"camera": [Vector3(-0.9, 3.0, -8.0), Vector3(0.5, 2.8, -6.6), Vector3(0.0, 1.5, 14.0), 40.0],
		"light": {"top": Color("3f6cb4"), "horizon": Color("f6bd8c"), "sun": Color("ffcf98"), "sun_energy": 1.05,
			"sun_rotation": Vector3(-24.0, -138.0, 0.0), "ambient": Color("8a94c8"), "ambient_energy": 0.46,
			"fog": Color("d8a98c"), "haze": 0.0013},
		"paint": {"concrete": "concrete", "sluice_iron": "iron", "timber": "timber", "brick": "brick", "works_paint": "teal",
			"ot_metal": "iron", "ot_oxide": "teal", "enamel": "dam", "steel": "iron"},
		"pieces": [["world_one/overtime_sluice_wheel", Vector3(-8.6, 0.0, 11.5), 0.45, 1.0],
			["world_one/works_derrick", Vector3(-46.0, 0.0, 74.0), 1.9, 0.9],
			["park/landmark_dam", Vector3(4.0, -4.0, 168.0), 3.14159, 0.46]],
		"builders": ["spillway_ground", "head_drum", "flood_marks", "wheel_rail"]},
	2: {"place": "pit", "subject": Vector3(3.0, 3.0, 28.0), "pilot": "demolitions_caster", "freed_at": Vector3(1.9, 0.0, 4.2), "seat": "shoring",
		"ball": [Vector3(-6.2, 0.0, 5.0), Vector3(-1.4, 0.0, 3.8)],
		"camera": [Vector3(0.9, 3.0, -8.0), Vector3(-0.5, 2.8, -6.6), Vector3(0.0, 1.5, 14.0), 40.0],
		"light": {"top": Color("1d2946"), "horizon": Color("c4845c"), "sun": Color("ffc48c"), "sun_energy": 1.25,
			"sun_rotation": Vector3(-32.0, -122.0, 0.0), "ambient": Color("6674a8"), "ambient_energy": 0.6,
			"fog": Color("8e6456"), "haze": 0.0032},
		"paint": {"rock": "moab", "timber": "shoring", "ancient_enamel": "bell", "dark_joint": "quarry"},
		"pieces": [["bosses/boss_waking_base", Vector3(3.0, -25.4, 28.0), 0.3, 1.3, BELL_ENAMEL],
			["world_two/pit_ore_cart", Vector3(-7.4, 0.0, 9.0), 0.9, 1.0],
			["world_two/pit_pump_housing", Vector3(10.5, 0.0, 15.0), 2.6, 1.3],
			["world_two/pit_ore_heap", Vector3(-12.0, -0.2, 17.0), 0.4, 0.8],
			["world_two/pit_ore_bin", Vector3(-17.0, 0.0, 34.0), 0.5, 1.0],
			["park/landmark_headframe", Vector3(-26.0, 0.0, 52.0), 0.4, 0.34]],
		"builders": ["dig_ground", "lamp_rack", "drill_floor"]},
	3: {"place": "highdraft", "roles": 3, "subject": Vector3(3.0, 3.0, 30.0), "pilot": "tally", "freed_at": Vector3(1.9, 0.0, 4.4), "seat": "timber",
		"ball": [Vector3(-6.2, 0.0, 4.8), Vector3(-1.4, 0.0, 3.8)],
		"camera": [Vector3(-0.8, 3.0, -8.0), Vector3(0.6, 2.8, -6.6), Vector3(0.0, 1.5, 14.0), 40.0],
		"light": {"top": Color("1f3d78"), "horizon": Color("f2a272"), "sun": Color("ffbd86"), "sun_energy": 1.35,
			"sun_rotation": Vector3(-24.0, -134.0, 0.0), "ambient": Color("8a9ad8"), "ambient_energy": 0.66,
			"fog": Color("d39a8e"), "haze": 0.0045},
		"paint": {"lightning": "iron", "ancient_enamel": "bell"},
		"pieces": [["world_three/hd_mast", Vector3(-13.0, 0.0, 26.0), 0.0, 0.62],
			["world_three/hd_mast", Vector3(14.5, 0.0, 31.0), 1.6, 0.8],
			["world_three/hd_bullwheel", Vector3(-8.6, 0.0, 22.4), 0.7, 0.42],
			# The next island, out along the cable with no light on it.
			["highdraft/island_large", Vector3(-13.0, 7.0, 132.0), 0.4, 1.0],
			["world_three/hd_needle", Vector3(-7.0, 7.0, 128.0), 0.0, 0.9],
			["highdraft/sky_blades", Vector3(-24.0, 7.0, 136.0), 0.5, 0.3],
			["highdraft/w3_tram_tower", Vector3(-16.0, 7.0, 114.0), 0.0, 0.8],
			["highdraft/island_medium", Vector3(52.0, -6.0, 170.0), 2.4, 1.3],
			["highdraft/w3_shiprock_dike", Vector3(58.0, -40.0, 290.0), 0.3, 1.6]],
		"builders": ["deck", "sails", "island_root", "resting_hand", "west_cable", "washer"]},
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
			["park/landmark_headframe", Vector3(96.0, -4.0, 230.0), 0.0, 0.5]],
		"builders": ["camp_ground", "evening_dam", "table", "lantern_string", "supper_guests", "cook_fire"]},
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
var _all_home := false


# freed: the pilots this run got out. runner: the pilot the player drove. ball: the ball to roll,
# with a child named Roll that turns and whatever rides upright inside it.
func build(key, freed: Array[String], runner: String, ball: Node3D, radius: float, all_home := false) -> void:
	_all_home = all_home
	StepList.new(setting(key, freed, runner)).finish()
	board(ball, radius)


# Everything of the picture but the ball, in pieces.
func setting(key, freed: Array[String], runner: String) -> Array[Callable]:
	row = ROWS[key]
	name = "Picture_%s" % str(key)
	var alone := freed.all(func(pilot): return pilot == runner)
	var shot: Array = row.get("camera_alone" if alone else "camera", row["camera"])
	camera_from = shot[0]
	camera_to = shot[1]
	camera_look = shot[2]
	fov = shot[3]
	var pieces: Array[Callable] = []
	if row.has("place"):
		pieces.append(func() -> Array[Callable]:
			return EndingPlaces.dress(self, row["place"], get_viewport().find_world_3d().environment))
	for piece in row["pieces"]:
		pieces.append(_piece.bind(piece[0], piece[1], piece[2], piece[3], piece[4] if piece.size() > 4 else null))
	for builder in row["builders"]:
		pieces.append(Callable(self, "_build_" + String(builder)).bind(freed, runner))
	var pilot := String(row.get("pilot", ""))
	if pilot != runner and pilot in freed:
		pieces.append(_figure.bind(pilot, row["freed_at"]))
	return pieces


# The ball comes last, as the run left it. The picture is whole then.
func board(ball: Node3D, radius: float) -> void:
	_ball = ball if row.has("ball") else null
	_roll = _ball.get_node_or_null("Roll") as Node3D if _ball != null else null
	_radius = radius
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


# The thing the table is looking at, or "" when nobody has been told of any.
func heeding() -> String:
	return String(_heeded.name) if _heeded != null else ""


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
			elif WorldSurface.model_rock(original) != null:
				view.set_surface_override_material(i, WorldSurface.model_rock(original))
			elif CampSurfaces.has_surface(int(row.get("roles", 0)), slot):
				view.set_surface_override_material(i, CampSurfaces.resolve(int(row["roles"]), slot))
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
	if W2_PAINTS.has(kind):
		return CampSurfaces.w2_material(W2_PAINTS[kind])
	match kind:
		"concrete": return SpillwayScenery.w1_pbr_material("dam_concrete")
		"dam": return SpillwayScenery.w1_pbr_material("dam_landmark")
		"curb": return SpillwayScenery.w1_pbr_material("canyon_curb")
		"iron": return SpillwayScenery.w1_pbr_material("sluice_iron")
		"teal": return SpillwayScenery.w1_pbr_material("teal_paint")
		"brick": return SpillwayScenery.w1_pbr_material("brick_infill")
		"water": return SpillwayScenery.w1_pbr_material("spillway_water")
		"timber": return SpillwayScenery.w1_pbr_material("timber")
		"bell": return _textured("nb3_workshop_enamel_painted", BELL_ENAMEL, 2.4, 0.75, 0.35)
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


# World 1: the coping along the apron's edge, where the tailwater begins.
func _build_spillway_ground(_freed: Array[String], _runner: String) -> void:
	var stone := _surface("concrete")
	var iron := _surface("iron")
	for k in 7:
		var x := -18.0 + k * 6.0
		_slab(Vector3(5.94, 0.62, 0.8), Vector3(x, 0.14, 18.5), stone)
		_slab(Vector3(5.9, 0.1, 0.16), Vector3(x, 0.46, 18.13), iron)
		_shadow(Vector3(x, 0.07, 17.9), Vector2(6.4, 0.9))


# World 1: the head house drum turning with nobody at it.
func _build_head_drum(_freed: Array[String], _runner: String) -> void:
	var drum := Node3D.new()
	drum.name = "Drum"
	drum.position = Vector3(0.0, 6.0, 30.0)
	add_child(drum)
	var teal := _textured("w1_teal_paint", Color(1.05, 1.1, 1.1), 3.4, 0.8, 0.25)
	var iron := _textured("nb3_w1_sluice_iron", Color(1.3, 0.94, 0.72), 3.0, 0.85, 0.35)
	var wet := _textured("nb3_w1_sluice_iron", Color(0.34, 0.36, 0.36), 2.0, 0.5, 0.6)
	# An intake screen: a dark core, the bars it rakes the water through, and the wheels that carry them.
	_rod(2.5, Vector3(-6.3, 0.0, 0.0), Vector3(6.3, 0.0, 0.0), wet, drum)
	for k in 44:
		var a := TAU * k / 44.0
		var out := Vector3(0.0, sin(a) * 3.1, cos(a) * 3.1)
		_rod(0.085, out + Vector3(-6.4, 0.0, 0.0), out + Vector3(6.4, 0.0, 0.0), iron if k % 11 else teal, drum)
	for x in [-6.4, -3.2, 0.0, 3.2, 6.4]:
		var band := TorusMesh.new()
		band.inner_radius = 3.04
		band.outer_radius = 3.34
		band.rings = 72
		_mesh(band, Vector3(x, 0.0, 0.0), teal if absf(x) > 6.0 else iron, drum).rotation.z = PI * 0.5
	for x in [-6.45, 6.45]:
		for k in 6:
			var a := TAU * k / 6.0
			_rod(0.17, Vector3(x, 0.0, 0.0), Vector3(x, sin(a) * 3.1, cos(a) * 3.1), teal, drum)
		_rod(0.72, Vector3(x - 0.2, 0.0, 0.0), Vector3(x + 0.2, 0.0, 0.0), iron, drum)
	_movers.append(func(t: float, _p: float): drum.rotation.x = t * 0.32)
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
	var wall := _piece("ending/flood_marks", Vector3(8.0, 0.0, 9.6), 0.32, 1.0)
	if wall == null:
		return
	wall.name = "FloodMarks"
	SpillwayScenery.dress_w1_slots(wall)


func _build_wheel_rail(_freed: Array[String], _runner: String) -> void:
	var iron := _surface("iron")
	for k in 6:
		var x := -13.0 + k * 1.6
		_rod(0.09, Vector3(x, 0.0, 13.0), Vector3(x, 1.2, 13.0), iron)
		_shadow(Vector3(x, 0.07, 13.0), Vector2(0.7, 0.7))
	for y in [0.65, 1.2]:
		_rod(0.07, Vector3(-13.0, y, 13.0), Vector3(-5.0, y, 13.0), iron)


# World 2: the ore road out of the picture.
func _build_dig_ground(_freed: Array[String], _runner: String) -> void:
	var sleeper := _surface("shoring")
	var rail := _surface("quarry")
	for side in [-1.0, 1.0]:
		_slab(Vector3(0.14, 0.14, 60.0), Vector3(-7.4 + side * 0.8, 0.13, 8.0), rail)
	for k in 46:
		var plank := _slab(Vector3(2.3 + fmod(k * 0.37, 0.3), 0.1, 0.3), Vector3(-7.4, 0.02, -20.0 + k * 1.3), sleeper)
		plank.rotation.y = 0.06 * sin(k * 2.7)


# World 2: seven lamps hung up again, and one of them is not one we issued.
func _build_lamp_rack(_freed: Array[String], _runner: String) -> Array[Callable]:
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
	var light := _paint(Color(0.86, 0.50, 0.16), 0.25, 0.0, 0.3)
	var odd_light := _paint(Color(0.30, 0.76, 0.66), 0.25, 0.0, 0.3)
	var lamps: Array[Node3D] = []
	var pieces: Array[Callable] = []
	for k in 7:
		var hang := Node3D.new()
		hang.position = Vector3(-2.4 + k * 0.8, 3.42, 0.0)
		rack.add_child(hang)
		var odd := k == 6
		pieces.append(_lamp.bind(hang, 1.15 if odd else 0.6, old if odd else issued, odd_light if odd else light))
		lamps.append(hang)
	_movers.append(func(t: float, _p: float):
		for k in lamps.size():
			lamps[k].rotation.z = 0.05 * sin(t * 1.3 + k * 0.9))
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.68, 0.32)
	glow.light_energy = 0.9
	glow.omni_range = 12.0
	glow.position = Vector3(0.0, 2.5, -1.4)
	rack.add_child(glow)
	return pieces


# A pit lamp on its hook: a bail, a vented cap, the glass behind four guards, and the fuel can under it.
func _lamp(hang: Node3D, drop: float, metal: Material, glass: Material) -> void:
	var hook := TorusMesh.new()
	hook.inner_radius = 0.05
	hook.outer_radius = 0.075
	_mesh(hook, Vector3(0.0, -0.06, 0.0), metal, hang).rotation.x = PI * 0.5
	_rod(0.012, Vector3(0.0, -0.1, 0.0), Vector3(0.0, -drop + 0.3, 0.0), metal, hang)
	for side in [-1.0, 1.0]:
		_rod(0.012, Vector3(0.0, -drop + 0.3, 0.0), Vector3(side * 0.17, -drop + 0.1, 0.0), metal, hang)
	for part in [[0.07, 0.07, 0.24, 0.18], [0.13, 0.19, 0.18, 0.12], [0.2, 0.2, 0.12, 0.09],
			[0.21, 0.21, -0.28, -0.32], [0.16, 0.22, -0.32, -0.46], [0.22, 0.22, -0.46, -0.5]]:
		var ring := CylinderMesh.new()
		ring.top_radius = part[0]
		ring.bottom_radius = part[1]
		ring.height = part[2] - part[3]
		ring.radial_segments = 20
		_mesh(ring, Vector3(0.0, -drop + (part[2] + part[3]) * 0.5, 0.0), metal, hang)
	var chimney := CapsuleMesh.new()
	chimney.radius = 0.12
	chimney.height = 0.42
	_mesh(chimney, Vector3(0.0, -drop - 0.09, 0.0), glass, hang)
	for bar in 4:
		var around := Vector3(sin(TAU * bar / 4.0 + 0.4), 0.0, cos(TAU * bar / 4.0 + 0.4)) * 0.165
		_rod(0.016, around + Vector3(0.0, -drop + 0.1, 0.0), around + Vector3(0.0, -drop - 0.3, 0.0), metal, hang)
	var waist := TorusMesh.new()
	waist.inner_radius = 0.158
	waist.outer_radius = 0.182
	_mesh(waist, Vector3(0.0, -drop - 0.1, 0.0), metal, hang)


# Broken floor round the stilled drill, where it came up.
func _build_drill_floor(_freed: Array[String], _runner: String) -> void:
	for k in 18:
		var a := TAU * k / 18.0
		var at := Vector3(3.0 + sin(a) * (7.2 + fmod(k * 1.7, 2.0)), -0.15, 28.0 + cos(a) * (6.2 + fmod(k * 2.3, 2.0)))
		_piece("world_two/pit_ore_heap", at, a * 2.0, 0.16 + fmod(k * 0.037, 0.14))
	_slab(Vector3(16.0, 0.02, 13.0), Vector3(3.0, 0.02, 28.0), _paint(Color(0.05, 0.03, 0.03, 0.55), 1.0))


# World 3: planks over nothing, laid with staggered joints and a gap to see the drop through.
func _build_deck(_freed: Array[String], _runner: String) -> Array[Callable]:
	var boards: Array[Material] = []
	for shade in [1.0, 0.84, 0.93, 0.74]:
		var plank := CampSurfaces.resolve(3, "ash_planks").duplicate() as StandardMaterial3D
		plank.albedo_color = plank.albedo_color * Color(shade, shade, shade)
		plank.uv1_world_triplanar = true
		boards.append(plank)
	var pieces := StepList.each(range(58), _deck_row.bind(boards, _surface("iron"), {}))
	pieces.append(_deck_frame)
	return pieces


func _deck_row(k: int, boards: Array[Material], nail: Material, shapes: Dictionary) -> void:
	var z := -12.0 + k * 0.8
	var x := -13.6
	var piece := 0
	while x < 13.6:
		var length := minf(5.0 + fmod(k * 2.3 + piece * 3.1, 4.5), 13.6 - x)
		var at := Vector3(x + length * 0.5, -0.11 + 0.012 * sin(k * 3.7 + piece * 1.9), z)
		var size := Vector3(length - 0.05, 0.22, 0.75)
		var key := snappedf(size.x, 0.01)
		if not shapes.has(key):
			shapes[key] = _chamfered(size, 0.04)
		_mesh(shapes[key], at, boards[(k * 7 + piece * 3) % 4])
		for end in [-1.0, 1.0]:
			_rod(0.035, at + Vector3(end * (size.x * 0.5 - 0.18), 0.1, 0.2), at + Vector3(end * (size.x * 0.5 - 0.18), 0.125, 0.2), nail)
		x += length
		piece += 1


func _deck_frame() -> Array[Callable]:
	var timber := CampSurfaces.resolve(3, "ash_beam").duplicate() as StandardMaterial3D
	timber.albedo_color = timber.albedo_color * Color(0.56, 0.46, 0.40)
	var rope := CampSurfaces.resolve(3, "tarred_rope")
	for x in [-9.0, -3.0, 3.0, 9.0]:
		_slab(Vector3(0.5, 0.5, 46.0), Vector3(x, -0.48, 10.0), timber)
	_slab(Vector3(28.0, 1.0, 0.8), Vector3(0.0, -0.8, 34.4), timber)
	var pieces: Array[Callable] = []
	for side in [-13.2, 13.2]:
		pieces.append(_deck_rail.bind(side, timber, rope))
	pieces.append(func() -> void:
		for x in [-12.0, 12.0]:
			for z in [4.0, 31.0]:
				_rod(0.1, Vector3(x, 0.0, z), Vector3(x * 2.4, 46.0, z + 8.0), rope))
	return pieces


func _deck_rail(side: float, timber: Material, rope: Material) -> Array[Callable]:
	_slab(Vector3(0.7, 0.9, 45.0), Vector3(side, -0.75, 10.0), timber)
	return StepList.each(range(9), _deck_post.bind(side, timber, rope))


# One post and the rope to the next.
func _deck_post(k: int, side: float, timber: Material, rope: Material) -> void:
	var z := -2.6 + k * 4.4
	_slab(Vector3(0.34, 1.7, 0.34), Vector3(side, 0.85, z), timber)
	_slab(Vector3(0.44, 0.12, 0.44), Vector3(side, 1.72, z), _surface("iron"))
	_shadow(Vector3(side, 0.02, z), Vector2(1.1, 1.1))
	if k < 8:
		_rope_sag(Vector3(side, 1.6, z), Vector3(side, 1.6, z + 4.4), 0.34, 0.055, rope)


# A box with its top edges taken off, so the light catches each one.
func _chamfered(size: Vector3, bevel: float) -> ArrayMesh:
	var half := size * 0.5
	var rings := [[half.x - bevel, half.y, half.z - bevel], [half.x, half.y - bevel, half.z], [half.x, -half.y, half.z]]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var loop := func(ring: Array) -> Array:
		return [Vector3(-ring[0], ring[1], -ring[2]), Vector3(ring[0], ring[1], -ring[2]),
			Vector3(ring[0], ring[1], ring[2]), Vector3(-ring[0], ring[1], ring[2])]
	var top: Array = loop.call(rings[0])
	for i in [0, 1, 2, 0, 2, 3]:
		tool.add_vertex(top[i])
	for r in 2:
		var upper: Array = loop.call(rings[r])
		var lower: Array = loop.call(rings[r + 1])
		for i in 4:
			var j := (i + 1) % 4
			for corner in [upper[i], lower[i], upper[j], upper[j], lower[i], lower[j]]:
				tool.add_vertex(corner)
	tool.generate_normals()
	return tool.commit()


func _rope_sag(from: Vector3, to: Vector3, sag: float, radius: float, material: Material) -> void:
	var last := from
	for k in range(1, 9):
		var t := k / 8.0
		var at := from.lerp(to, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		_rod(radius, last, at, material)
		last = at


# The islands' sails, full of the wind that holds them up: a sheet laced between two spars, bellied
# toward the camera and breathing.
func _build_sails(_freed: Array[String], _runner: String) -> Array[Callable]:
	var cloth := CampSurfaces.resolve(3, "canvas").duplicate() as StandardMaterial3D
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.backlight_enabled = true
	cloth.backlight = Color(0.55, 0.36, 0.22)
	var dyed := cloth.duplicate() as StandardMaterial3D
	dyed.albedo_color = dyed.albedo_color * Color(0.86, 0.44, 0.30)
	var spar := CampSurfaces.resolve(3, "ash_spar")
	var rope := CampSurfaces.resolve(3, "tarred_rope")
	var pieces: Array[Callable] = []
	# Head corner, the other head corner, the two foot corners, and how deep the belly is.
	for sail in [[Vector3(-12.8, 14.5, 24.0), Vector3(-5.4, 14.0, 27.0), Vector3(-11.8, 5.2, 23.0), Vector3(-5.8, 5.6, 26.4), 2.0],
			[Vector3(8.2, 17.0, 31.0), Vector3(16.8, 17.6, 29.0), Vector3(8.6, 6.4, 30.4), Vector3(16.0, 6.0, 28.4), 2.4]]:
		pieces.append(_sail.bind(sail, cloth, dyed, spar, rope))
	return pieces


func _sail(sail: Array, cloth: Material, dyed: Material, spar: Material, rope: Material) -> void:
	var view := _mesh(_sail_mesh(sail[0], sail[1], sail[2], sail[3], sail[4], cloth, dyed), Vector3.ZERO, null)
	view.name = "Sail"
	_rod(0.19, sail[0] + (sail[0] - sail[1]) * 0.05, sail[1] + (sail[1] - sail[0]) * 0.05, spar)
	_rod(0.13, sail[2] + (sail[2] - sail[3]) * 0.04, sail[3] + (sail[3] - sail[2]) * 0.04, spar)
	for corner in [2, 3]:
		_rod(0.045, sail[corner], Vector3(sail[corner].x * 1.12, 0.0, sail[corner].z - 3.0), rope)


func _sail_mesh(a: Vector3, b: Vector3, c: Vector3, d: Vector3, belly: float, cloth: Material, dyed: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var down := 12
	# Five cloths sewn side by side; the middle one is dyed, and each bellies a little on its own.
	for strip in 5:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var point := func(u: float, v: float) -> Vector3:
			var flat := a.lerp(b, u).lerp(c.lerp(d, u), v)
			var seam := 0.12 * sin(PI * fposmod(u * 5.0, 1.0))
			return flat + Vector3.BACK * -(belly * sin(PI * u) * sin(PI * (0.12 + 0.8 * v)) + seam * sin(PI * v))
		for i in 4:
			var u := (strip + i / 4.0) / 5.0
			var u2 := (strip + (i + 1) / 4.0) / 5.0
			for j in down:
				var v := j / float(down)
				var v2 := (j + 1) / float(down)
				for corner in [[u, v], [u2, v], [u, v2], [u2, v], [u2, v2], [u, v2]]:
					tool.add_vertex(point.call(corner[0], corner[1]))
		tool.generate_normals()
		tool.set_material(dyed if strip == 2 else cloth)
		tool.commit(mesh)
	return mesh


# The rock the next island hangs from, so it reads as ground torn loose and not as a tray.
func _build_island_root(_freed: Array[String], _runner: String) -> void:
	var root := Node3D.new()
	root.name = "IslandRoot"
	add_child(root)
	# Across and along from the island's middle, how thick and how long: thick and long under the
	# middle, and thinning out to the rim it hides.
	for spur in [[0.0, 0.0, 4.2, 2.0], [-8.0, 3.0, 3.4, 1.4], [8.0, -2.0, 3.6, 1.6], [-3.0, -9.0, 3.0, 1.1], [4.0, -11.0, 2.8, 0.9],
			[-15.0, -3.0, 2.6, 0.8], [15.0, 2.0, 2.6, 0.75], [-2.0, 9.0, 3.0, 1.2], [-12.0, -12.0, 2.0, 0.6], [12.0, -13.0, 2.2, 0.55],
			[-19.0, 6.0, 1.6, 0.5], [19.0, -6.0, 1.6, 0.45], [8.0, -18.0, 1.5, 0.4], [-7.0, -18.0, 1.7, 0.45]]:
		var model := (load("res://assets/models/rubble/w1_spire_%s.glb" % "abc"[root.get_child_count() % 3]) as PackedScene).instantiate() as Node3D
		root.add_child(model)
		model.position = Vector3(-13.0 + spur[0], 5.4, 132.0 + spur[1])
		model.rotation = Vector3(PI, spur[0], 0.0)
		model.scale = Vector3(spur[2], spur[3], spur[2])
	WorldSurface.dress(root)


# The Mind's hand, palm down on the boards, doing nothing at all.
func _build_resting_hand(_freed: Array[String], _runner: String) -> void:
	var hand := _piece("bosses/mind_hand", Vector3(-8.4, 1.6, 18.0), 0.6, 1.6, MIND_ENAMEL)
	if hand != null:
		hand.rotation = Vector3(deg_to_rad(84.0), deg_to_rad(150.0), 0.0)
		_shadow(Vector3(-8.4, 0.05, 18.0), Vector2(9.0, 8.0))


# The west cable still holding, off the wheel that drives it, and the island at the far end of it with
# no light on.
func _build_west_cable(_freed: Array[String], _runner: String) -> void:
	var iron := _paint(Color(0.14, 0.11, 0.14), 0.6, 0.5)
	_rod(0.13, Vector3(-11.6, 3.7, 24.6), Vector3(-17.0, 14.0, 114.0), iron)
	_rod(0.13, Vector3(-7.4, 3.7, 20.4), Vector3(-15.0, 14.0, 114.0), iron)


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


# The dam down the yard, standing on its ground this side of the near ridge.
func _build_evening_dam(_freed: Array[String], _runner: String) -> void:
	# Set low behind the stall, so its painted claim stays under the roof: no words stand in this picture.
	var dam := _piece("park/landmark_dam", Vector3(-26.0, -5.0, 68.0), 3.14159, 0.125)
	if dam == null:
		return
	for view: MeshInstance3D in dam.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or not view.visible:
			continue
		for i in view.mesh.get_surface_count():
			var day := view.get_active_material(i) as BaseMaterial3D
			if day != null:
				var dusk := day.duplicate() as BaseMaterial3D
				dusk.albedo_color = day.albedo_color * EVENING_STONE
				view.set_surface_override_material(i, dusk)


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
	var places: Array[Vector2] = [Vector2(1.4, 1.55)]
	if not alone:
		places = [
			Vector2(-0.1, 1.55), Vector2(1.8, 1.55), Vector2(-1.9, 1.55), Vector2(3.5, 1.55),
			Vector2(-3.6, 1.55), Vector2(0.85, 2.55), Vector2(-1.0, 2.55),
		]
	for k in mini(seats.size(), places.size()):
		var slot: Vector2 = places[k]
		_stool(slot.x, TABLE_Z + slot.y, SUPPER_SEAT)
		_figure(seats[k], Vector3(slot.x, SUPPER_SEAT, TABLE_Z + slot.y))
		_bowl(slot.x, TABLE_Z + (0.25 if slot.y < 2.0 else 0.48))
	var leaves_from := String(row["leaves_from"])
	if leaves_from != runner and leaves_from in freed:
		_leaves(places[seats.find(leaves_from)].x)
	# Far enough from the pot that neither the tin nor the glove sinks into it.
	_empty_place(-1.5)
	_mind_at_table(-2.4)
	if _all_home:
		_build_reunion_table()


# After World 4 brings the runner home: an open mug beside the tin and a familiar singed coat on a side stool.
func _build_reunion_table() -> void:
	var reunion := Node3D.new()
	reunion.name = "SupperReunion"
	add_child(reunion)
	var mug := _paint(Color(0.84, 0.74, 0.56), 0.45)
	var tea := _paint(Color(0.56, 0.30, 0.12), 0.25)
	var _mug_cup := _rod(0.12, Vector3(-0.82, TABLE_TOP, TABLE_Z - 0.56), Vector3(-0.82, TABLE_TOP + 0.22, TABLE_Z - 0.56), mug, reunion)
	var _mug_tea := _rod(0.095, Vector3(-0.82, TABLE_TOP + 0.22, TABLE_Z - 0.56), Vector3(-0.82, TABLE_TOP + 0.23, TABLE_Z - 0.56), tea, reunion)
	_stool(5.1, TABLE_Z + 1.55, SUPPER_SEAT)
	var coat := _textured("nb3_pilot_illustrated_fabric", Color(0.24, 0.34, 0.46), 0.85)
	var lapel := _textured("nb3_pilot_illustrated_fabric", Color(0.18, 0.22, 0.28), 0.9)
	var _coat_top := _mesh(_chamfered(Vector3(0.72, 0.18, 0.64), 0.06), Vector3(5.1, SUPPER_SEAT + 0.09, TABLE_Z + 1.55), coat, reunion)
	var _coat_drape := _mesh(_chamfered(Vector3(0.64, 0.50, 0.12), 0.05), Vector3(5.1, SUPPER_SEAT - 0.22, TABLE_Z + 1.88), lapel, reunion)
	_bowl(5.1, TABLE_Z + 0.25)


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
	var enamel := _textured("nb3_workshop_enamel_painted", Color(0.55, 0.12, 0.09), 1.0, 0.7, 0.35)
	var rubbed := _textured("nb3_workshop_enamel_painted", Color(0.40, 0.11, 0.08), 0.6, 0.85, 0.35)
	var bare := _textured("nb3_riveted_gyro_metal", Color(0.56, 0.54, 0.50), 0.8, 0.6, 0.8)
	var back := TABLE_Z - 0.3
	_mesh(_chamfered(Vector3(1.0, 0.40, 0.62), 0.06), Vector3(x, TABLE_TOP + 0.20, back), enamel, left)
	# A darker slab sits under the lid's lip.
	_slab(Vector3(1.02, 0.02, 0.64), Vector3(x, TABLE_TOP + 0.405, back), rubbed, left)
	_mesh(_chamfered(Vector3(1.07, 0.13, 0.69), 0.05), Vector3(x, TABLE_TOP + 0.48, back), enamel, left)
	for side in [-0.3, 0.3]:
		_rod(0.04, Vector3(x + side - 0.09, TABLE_TOP + 0.41, back + 0.34), Vector3(x + side + 0.09, TABLE_TOP + 0.41, back + 0.34), bare, left)
	_mesh(_chamfered(Vector3(0.12, 0.17, 0.05), 0.015), Vector3(x - 0.3, TABLE_TOP + 0.41, back - 0.35), bare, left)
	# Bare metal blocks and slivers on the paint.
	for corner in [-0.47, 0.47]:
		_mesh(_chamfered(Vector3(0.1, 0.09, 0.1), 0.03), Vector3(x + corner, TABLE_TOP + 0.05, back - 0.28), bare, left)
	for mark in [[0.22, 0.17, 0.2, 0.025], [0.3, 0.13, 0.09, 0.018], [-0.08, 0.28, 0.13, 0.015]]:
		_slab(Vector3(mark[2], mark[3], 0.006), Vector3(x + mark[0], TABLE_TOP + mark[1], back - 0.312), bare, left)
	for end in [-0.2, 0.2]:
		_limb(0.03, Vector3(x + end, TABLE_TOP + 0.55, back), Vector3(x + end, TABLE_TOP + 0.62, back), bare, left)
	_limb(0.035, Vector3(x - 0.2, TABLE_TOP + 0.62, back), Vector3(x + 0.2, TABLE_TOP + 0.62, back), bare, left)
	# The glove stands upright against the front of the tin.
	var leather := _textured("nb3_pilot_illustrated_fabric", Color(0.66, 0.44, 0.22), 0.8)
	var worn := _textured("nb3_pilot_illustrated_fabric", Color(0.50, 0.32, 0.17), 0.5)
	var cuff := _textured("nb3_pilot_illustrated_fabric", Color(0.14, 0.30, 0.34), 0.8)
	var at := Vector3(x + 0.12, TABLE_TOP, TABLE_Z - 0.72)
	_mesh(_chamfered(Vector3(0.40, 0.17, 0.18), 0.06), at + Vector3(0.0, 0.085, 0.0), cuff, left)
	_mesh(_chamfered(Vector3(0.43, 0.05, 0.21), 0.02), at + Vector3(0.0, 0.17, 0.0), cuff, left)
	_mesh(_chamfered(Vector3(0.36, 0.31, 0.15), 0.07), at + Vector3(0.0, 0.33, 0.02), leather, left)
	_mesh(_chamfered(Vector3(0.22, 0.13, 0.03), 0.012), at + Vector3(-0.02, 0.31, -0.06), worn, left)
	for k in 4:
		var root := at + Vector3(-0.123 + k * 0.082, 0.46, 0.02)
		var knuckle := root + Vector3((k - 1.5) * 0.014, 0.13 if k == 1 or k == 2 else 0.10, 0.0)
		var tip := knuckle + Vector3((k - 1.5) * 0.016, 0.09 if k == 1 or k == 2 else 0.07, 0.05)
		_limb(0.042, root, knuckle, leather, left)
		_limb(0.040, knuckle, tip, leather, left)
	_limb(0.055, at + Vector3(0.14, 0.27, 0.0), at + Vector3(0.26, 0.34, -0.01), leather, left)
	_limb(0.047, at + Vector3(0.26, 0.34, -0.01), at + Vector3(0.31, 0.45, 0.0), leather, left)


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
	_movers.append(func(t: float, _p: float):
		fire.light_energy = FlashGuard.spike(3.4, 3.4 + 0.35 * sin(t * 6.1) + 0.2 * sin(t * 9.7)))
