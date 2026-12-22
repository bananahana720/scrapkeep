extends Node3D
# One staged picture of the ending, built from a row: something near, the subject, something far,
# the ball rolling through it, and whoever this run got home. The camera looks up +Z.

const ClassDef := preload("res://src/core/class_def.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")

const FIGURE_SCALE := 1.9
const IDLE_CLIP := "idle_loop"
const CHEER_CLIP := "big_cheer"
const BELL_ENAMEL := Color(0.30, 0.43, 0.39)
const MIND_ENAMEL := Color(0.47, 0.42, 0.55)
const MODELS := "res://assets/models/"

# Each picture is keyed by the world whose line it shows; "supper" is the one the credits roll over.
# pieces: model, position, yaw, scale, and for an old machine at rest the enamel it wears. ball: where it rolls from and to, over the whole picture or
# in its first "arrives" seconds. camera: from, to, look, fov. pilot: who stands there if this run
# got them out. subject: the point the picture is of.
const ROWS := {
	1: {"subject": Vector3(0.0, 6.4, 30.0), "pilot": "runner_gunner", "freed_at": Vector3(4.6, 0.0, 10.0),
		"ball": [Vector3(-12.0, 0.0, 16.0), Vector3(9.0, 0.0, 13.0)],
		"camera": [Vector3(-2.6, 4.6, -9.0), Vector3(1.2, 4.0, -7.0), Vector3(0.0, 1.4, 26.0), 48.0],
		"light": {"top": Color("5b86c8"), "horizon": Color("ffd0a2"), "sun": Color("ffdcae"), "sun_energy": 1.35,
			"sun_rotation": Vector3(-24.0, -148.0, 0.0), "ambient": Color("9aa0d0"), "ambient_energy": 0.62, "fog": Color("e8c8a8")},
		"ground": Color(0.56, 0.49, 0.40),
		"pieces": [["world_one/overtime_sluice_wheel", Vector3(-5.0, 0.0, 6.5), 0.45, 1.0],
			["park/intake_headworks", Vector3(0.0, 0.0, 34.0), 0.0, 0.72],
			["park/landmark_dam_far", Vector3(0.0, -12.0, 230.0), 3.14159, 0.55]],
		"builders": ["head_drum", "flood_marks", "channel", "wheel_rail"]},
	2: {"subject": Vector3(4.0, 3.0, 32.0), "pilot": "demolitions_caster", "freed_at": Vector3(4.2, 0.0, 9.5),
		"ball": [Vector3(11.0, 0.0, 15.0), Vector3(-9.0, 0.0, 17.0)],
		"camera": [Vector3(1.8, 4.4, -9.0), Vector3(-0.6, 4.0, -7.2), Vector3(0.0, 1.3, 26.0), 48.0],
		"light": {"top": Color("202c4a"), "horizon": Color("b67c5a"), "sun": Color("ffc894"), "sun_energy": 0.9,
			"sun_rotation": Vector3(-30.0, -112.0, 0.0), "ambient": Color("6a78a8"), "ambient_energy": 0.55, "fog": Color("8a6a5c")},
		"ground": Color(0.25, 0.22, 0.22),
		"pieces": [["bosses/boss_waking_base", Vector3(4.0, -25.6, 32.0), 0.3, 1.3, BELL_ENAMEL],
			["park/ore_bin_row", Vector3(31.0, 0.0, 58.0), 1.2, 1.0],
			["park/landmark_headframe_far", Vector3(-52.0, 0.0, 130.0), 0.4, 0.8],
			["park/dam_pool_rock", Vector3(-15.0, -0.6, 36.0), 0.7, 0.32],
			["park/dam_pool_rock", Vector3(13.0, -0.4, 41.0), 2.1, 0.45]],
		"builders": ["lamp_rack", "drill_floor"]},
	3: {"subject": Vector3(3.5, 3.0, 34.0), "pilot": "tally", "freed_at": Vector3(5.4, 0.0, 11.0),
		"ball": [Vector3(-10.0, 0.0, 12.0), Vector3(8.0, 0.0, 15.0)],
		"camera": [Vector3(-1.4, 4.4, -9.0), Vector3(1.0, 3.9, -7.4), Vector3(-1.0, 1.4, 26.0), 48.0],
		"light": {"top": Color("22417a"), "horizon": Color("f0a074"), "sun": Color("ffc08a"), "sun_energy": 1.1,
			"sun_rotation": Vector3(-22.0, -132.0, 0.0), "ambient": Color("8c9cd8"), "ambient_energy": 0.66, "fog": Color("c49a94")},
		"ground": null,
		"pieces": [["bosses/boss_mind_base", Vector3(3.5, -13.6, 34.0), 0.0, 0.72, MIND_ENAMEL],
			["park/floating_island", Vector3(-96.0, 4.0, 210.0), 0.0, 0.32]],
		"builders": ["deck", "resting_hand", "west_cable", "washer", "cloud_floor"]},
	"supper": {"subject": Vector3(0.0, 1.5, 6.0), "arrives": 3.5,
		"ball": [Vector3(-19.0, 0.0, 4.0), Vector3(-4.6, 0.0, 6.2)],
		"camera": [Vector3(1.6, 5.4, -12.5), Vector3(2.6, 4.2, -8.0), Vector3(4.0, 1.9, 7.0), 46.0],
		"light": {"top": Color("15265e"), "horizon": Color("e88a86"), "sun": Color("9db4ff"), "sun_energy": 0.55,
			"sun_rotation": Vector3(-37.0, -145.0, 0.0), "ambient": Color("7088b4"), "ambient_energy": 0.42, "fog": Color("476693")},
		"ground": Color(0.33, 0.25, 0.19),
		"pieces": [["camp/camp_fire_pit", Vector3(-9.2, 0.0, 8.0), 0.0, 1.25],
			["camp/camp_tarp", Vector3(10.5, 0.0, 17.0), 2.7, 1.4],
			["camp/camp_lamp_post", Vector3(-8.0, 0.0, 10.5), 2.4, 1.6],
			["camp/camp_lamp_post", Vector3(8.0, 0.0, 10.5), 3.9, 1.6],
			["camp/camp_signpost", Vector3(-13.0, 0.0, 17.0), 0.5, 1.4],
			["park/landmark_dam_far", Vector3(-70.0, -8.0, 210.0), 3.14159, 0.45],
			["park/landmark_headframe_far", Vector3(80.0, -4.0, 220.0), 0.0, 0.6]],
		"builders": ["table", "lantern_string", "supper_guests", "cook_fire"]},
}

var row: Dictionary
var camera_from := Vector3.ZERO
var camera_to := Vector3.ZERO
var camera_look := Vector3.ZERO
var fov := 48.0
# Who stands in this picture, by pilot id. The sequence reads it; nothing else writes it.
var people: Array[String] = []
var _movers: Array[Callable] = []
var _ball: Node3D
var _roll: Node3D
var _radius := 1.2
var _paints := {}


# freed: the pilots this run got out. runner: the pilot the player drove. ball: the ball to roll,
# with a child named Roll that turns and whatever rides upright inside it.
func build(key, freed: Array[String], runner: String, ball: Node3D, radius: float) -> void:
	row = ROWS[key]
	name = "Picture_%s" % str(key)
	var shot: Array = row["camera"]
	camera_from = shot[0]
	camera_to = shot[1]
	camera_look = shot[2]
	fov = shot[3]
	_ball = ball
	_roll = ball.get_node_or_null("Roll") as Node3D if ball != null else null
	_radius = radius
	if row["ground"] != null:
		_slab(Vector3(700.0, 1.0, 700.0), Vector3(0.0, -0.5, 250.0), _paint(row["ground"], 0.95))
	for piece in row["pieces"]:
		_piece(piece[0], piece[1], piece[2], piece[3], piece[4] if piece.size() > 4 else null)
	for builder in row["builders"]:
		call("_build_" + String(builder), freed, runner)
	var pilot := String(row.get("pilot", ""))
	if pilot != runner and pilot in freed:
		_figure(pilot, row["freed_at"], CHEER_CLIP)


# The ball's place at p through the picture. t is seconds for whatever turns or rolls on its own.
func advance(t: float, p: float) -> void:
	for mover in _movers:
		mover.call(t, p)
	if _ball == null:
		return
	var path: Array = row["ball"]
	var from: Vector3 = path[0]
	var to: Vector3 = path[1]
	var eased := p
	if row.has("arrives"):
		# It rolls up and stops.
		eased = 1.0 - pow(1.0 - clampf(t / float(row["arrives"]), 0.0, 1.0), 2.0)
	_ball.position = from.lerp(to, eased) + Vector3.UP * _radius
	if _roll != null:
		var travel := to - from
		var axis := Vector3.UP.cross(travel.normalized())
		if axis.length() > 0.5:
			_roll.basis = Basis(axis.normalized(), travel.length() * eased / _radius)


func _piece(model: String, at: Vector3, yaw: float, size: float, enamel = null) -> Node3D:
	var packed := load(MODELS + model + ".glb") as PackedScene
	if packed == null:
		return null
	var piece := packed.instantiate() as Node3D
	add_child(piece)
	for solid in piece.find_children("*", "CollisionObject3D", true, false):
		solid.get_parent().remove_child(solid)
		solid.free()
	# Park and camp models name their surfaces by role; the role supplies the paint.
	for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or String(view.name).ends_with("-col"):
			view.visible = false
			continue
		for i in view.mesh.get_surface_count():
			var original := view.mesh.surface_get_material(i)
			var slot := String(original.resource_name) if original != null else ""
			if RecipeProps.is_slot_role(slot):
				view.set_surface_override_material(i, RecipeProps.slot_material(slot, String(view.name)))
			elif enamel != null and original is StandardMaterial3D and not "glass" in slot:
				view.set_surface_override_material(i, _rested(original, slot, enamel))
	piece.position = at
	piece.rotation.y = yaw
	piece.scale = Vector3.ONE * size
	return piece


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


# A person at at, turned to the camera, standing on the ground (or on a seat that high).
func _figure(pilot_id: String, at: Vector3, clip: String) -> Node3D:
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
	holder.position = at
	holder.rotation.y = atan2(at.x - camera_to.x, at.z - camera_to.z)
	var animator := fitted.animator as AnimationPlayer
	if animator != null:
		var wanted := clip if animator.has_animation(clip) else IDLE_CLIP
		if animator.has_animation(wanted):
			animator.get_animation(wanted).loop_mode = Animation.LOOP_LINEAR
			animator.play(wanted)
			animator.seek(0.6 * people.size(), true)
	var foot := INF
	for view: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		if view.mesh != null and view.visible:
			foot = minf(foot, (holder.global_transform.affine_inverse() * view.global_transform * view.mesh.get_aabb()).position.y)
	if foot < INF:
		pod.position.y -= foot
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
	rod.radial_segments = 12
	var view := _mesh(rod, (from + to) * 0.5, material, holder)
	var along := (to - from).normalized()
	if absf(along.y) < 0.999:
		view.basis = Basis(Quaternion(Vector3.UP, along))
	return view


# World 1: the head house drum turning with nobody at it.
func _build_head_drum(_freed: Array[String], _runner: String) -> void:
	var drum := Node3D.new()
	drum.name = "Drum"
	drum.position = Vector3(0.0, 6.4, 30.0)
	add_child(drum)
	var teal := _paint(Color(0.14, 0.42, 0.42), 0.55, 0.45)
	var rib := _paint(Color(0.72, 0.36, 0.22), 0.6, 0.35)
	_rod(3.4, Vector3(-7.0, 0.0, 0.0), Vector3(7.0, 0.0, 0.0), teal, drum)
	for k in 12:
		var a := TAU * k / 12.0
		_slab(Vector3(14.4, 0.35, 0.7), Vector3(0.0, sin(a) * 3.45, cos(a) * 3.45), rib, drum).rotation.x = -a
	for side in [-1.0, 1.0]:
		_rod(3.8, Vector3(side * 7.0, 0.0, 0.0), Vector3(side * 7.6, 0.0, 0.0), rib, drum)
		_slab(Vector3(1.8, 6.4, 3.0), Vector3(side * 9.0, 3.2, 30.0), _paint(Color(0.66, 0.60, 0.50), 0.9))
		_rod(0.6, Vector3(side * 7.4, 6.4, 30.0), Vector3(side * 9.2, 6.4, 30.0), rib)
	_movers.append(func(t: float, _p: float): drum.rotation.x = t * 0.7)


# The inside of the housing, opened toward us: the old tide lines, then this year's, one hand above
# the highest. A glove hangs on the wall with its palm across the gap.
func _build_flood_marks(_freed: Array[String], _runner: String) -> void:
	var wall := Node3D.new()
	wall.name = "FloodMarks"
	wall.position = Vector3(8.6, 0.0, 16.0)
	wall.rotation.y = 0.36
	add_child(wall)
	var iron := _paint(Color(0.14, 0.36, 0.38), 0.55, 0.45)
	_slab(Vector3(6.4, 6.4, 0.6), Vector3(0.0, 3.2, 0.0), _paint(Color(0.78, 0.70, 0.56), 0.95), wall)
	for x in [-3.3, 3.3]:
		_slab(Vector3(0.5, 6.9, 1.1), Vector3(x, 3.45, 0.0), iron, wall)
	_slab(Vector3(7.1, 0.5, 1.1), Vector3(0.0, 6.65, 0.0), iron, wall)
	_slab(Vector3(6.1, 2.0, 0.06), Vector3(0.0, 1.0, -0.31), _paint(Color(0.56, 0.45, 0.31), 0.9), wall)
	for line in [1.2, 1.65, 2.0]:
		_slab(Vector3(6.1, 0.1, 0.08), Vector3(0.0, line, -0.34), _paint(Color(0.36, 0.27, 0.18), 0.9), wall)
	_slab(Vector3(6.1, 1.15, 0.07), Vector3(0.0, 2.63, -0.33), _paint(Color(0.34, 0.36, 0.34), 0.25), wall)
	_slab(Vector3(6.1, 0.2, 0.1), Vector3(0.0, 3.26, -0.36), _paint(Color(0.07, 0.11, 0.11), 0.25), wall)
	var glove := _paint(Color(0.82, 0.44, 0.14), 0.75)
	_slab(Vector3(0.78, 0.66, 0.2), Vector3(1.2, 2.36, -0.46), glove, wall)
	for k in 4:
		_slab(Vector3(0.16, 0.62, 0.18), Vector3(0.9 + k * 0.2, 2.96, -0.46), glove, wall)
	_slab(Vector3(0.2, 0.46, 0.18), Vector3(0.64, 2.46, -0.46), glove, wall).rotation.z = 0.7
	_slab(Vector3(0.86, 0.26, 0.24), Vector3(1.2, 1.92, -0.46), _paint(Color(0.30, 0.20, 0.12), 0.8), wall)


func _build_channel(_freed: Array[String], _runner: String) -> void:
	_slab(Vector3(700.0, 0.1, 9.0), Vector3(0.0, 0.02, 24.0), _paint(Color(0.04, 0.38, 0.52), 0.3))
	for edge in [19.3, 28.7]:
		_slab(Vector3(700.0, 0.5, 0.6), Vector3(0.0, 0.25, edge), _paint(Color(0.66, 0.60, 0.50), 0.9))
	var foam: Array[MeshInstance3D] = []
	var white := _paint(Color(0.82, 0.93, 0.92, 0.75), 0.4)
	for k in 26:
		foam.append(_slab(Vector3(1.4 + fmod(k * 0.7, 1.3), 0.04, 0.16), Vector3(0.0, 0.1, 20.5 + fmod(k * 2.9, 7.0)), white))
	_movers.append(func(t: float, _p: float):
		for k in foam.size():
			foam[k].position.x = fposmod(k * 4.3 + t * 3.2, 90.0) - 45.0)


func _build_wheel_rail(_freed: Array[String], _runner: String) -> void:
	var iron := _paint(Color(0.20, 0.19, 0.18), 0.6, 0.7)
	for k in 5:
		var x := -9.0 + k * 1.7
		_rod(0.08, Vector3(x, 0.0, 8.0), Vector3(x, 1.15, 8.0), iron)
	_rod(0.09, Vector3(-9.0, 1.15, 8.0), Vector3(-2.2, 1.15, 8.0), iron)


# World 2: seven lamps hung up again, and one of them is not one we issued.
func _build_lamp_rack(_freed: Array[String], _runner: String) -> void:
	var rack := Node3D.new()
	rack.name = "LampRack"
	rack.position = Vector3(-4.2, 0.0, 7.0)
	rack.rotation.y = -0.18
	add_child(rack)
	var timber := _paint(Color(0.34, 0.22, 0.13), 0.8)
	for side in [-1.0, 1.0]:
		_rod(0.12, Vector3(side * 2.8, 0.0, 0.0), Vector3(side * 2.8, 3.5, 0.0), timber, rack)
	_rod(0.11, Vector3(-3.1, 3.3, 0.0), Vector3(3.1, 3.3, 0.0), timber, rack)
	var issued := _paint(Color(0.28, 0.30, 0.34), 0.45, 0.8)
	var old := _paint(Color(0.62, 0.42, 0.16), 0.55, 0.75)
	var light := _paint(Color(1.0, 0.78, 0.40), 0.4, 0.0, 2.2)
	var lamps: Array[Node3D] = []
	for k in 7:
		var hang := Node3D.new()
		hang.position = Vector3(-2.4 + k * 0.8, 3.25, 0.0)
		rack.add_child(hang)
		var metal := old if k == 6 else issued
		var drop := 0.75 if k == 6 else 0.55
		_rod(0.02, Vector3.ZERO, Vector3(0.0, -drop + 0.2, 0.0), metal, hang)
		_slab(Vector3(0.44, 0.1, 0.44), Vector3(0.0, -drop + 0.18, 0.0), metal, hang)
		_slab(Vector3(0.30, 0.42, 0.30), Vector3(0.0, -drop - 0.1, 0.0), light, hang)
		_slab(Vector3(0.44, 0.12, 0.44), Vector3(0.0, -drop - 0.36, 0.0), metal, hang)
		lamps.append(hang)
	_movers.append(func(t: float, _p: float):
		for k in lamps.size():
			lamps[k].rotation.z = 0.05 * sin(t * 1.3 + k * 0.9))
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.72, 0.36)
	glow.light_energy = 2.2
	glow.omni_range = 14.0
	glow.position = Vector3(0.0, 2.4, -0.6)
	rack.add_child(glow)


# Broken floor round the stilled drill, where it came up.
func _build_drill_floor(_freed: Array[String], _runner: String) -> void:
	var stone := _paint(Color(0.17, 0.15, 0.16), 0.95)
	for k in 22:
		var a := TAU * k / 22.0
		var at := Vector3(4.0 + sin(a) * (7.0 + fmod(k * 1.7, 2.0)), 0.25, 32.0 + cos(a) * (6.0 + fmod(k * 2.3, 2.0)))
		var chunk := _slab(Vector3(2.2, 0.7 + fmod(k * 0.37, 0.9), 1.4), at, stone)
		chunk.rotation = Vector3(0.3 * sin(k), a, 0.25 * cos(k * 2.0))


# World 3: planks over nothing.
func _build_deck(_freed: Array[String], _runner: String) -> void:
	for k in 34:
		var z := -8.0 + k * 1.25
		var tone := 0.30 + 0.05 * fmod(k * 0.77, 1.0)
		_slab(Vector3(27.0 + fmod(k * 1.9, 2.2), 0.35, 1.12), Vector3(0.0, -0.18, z), _paint(Color(tone + 0.08, tone - 0.03, tone - 0.11), 0.85))
	var timber := _paint(Color(0.24, 0.15, 0.09), 0.8)
	var rope := _paint(Color(0.55, 0.45, 0.30), 0.9)
	for side in [-13.2, 13.2]:
		for k in 8:
			var z := 2.0 + k * 4.6
			_rod(0.16, Vector3(side, 0.0, z), Vector3(side, 1.5, z), timber)
			if k < 7:
				_rod(0.05, Vector3(side, 1.45, z), Vector3(side, 1.45, z + 4.6), rope)
	for x in [-12.0, 12.0]:
		for z in [4.0, 30.0]:
			_rod(0.12, Vector3(x, 0.0, z), Vector3(x * 2.4, 46.0, z + 8.0), rope)


# The Mind's hand, palm down on the boards, doing nothing at all.
func _build_resting_hand(_freed: Array[String], _runner: String) -> void:
	var hand := _piece("bosses/mind_hand", Vector3(-6.2, 1.9, 21.0), 0.6, 1.9, MIND_ENAMEL)
	if hand != null:
		hand.rotation = Vector3(deg_to_rad(84.0), deg_to_rad(150.0), 0.0)


# The west cable still holding, and the island at the far end of it with no light on.
func _build_west_cable(_freed: Array[String], _runner: String) -> void:
	var from := Vector3(-12.5, 7.0, 20.0)
	var to := Vector3(-84.0, 12.0, 232.0)
	_rod(0.34, from, to, _paint(Color(0.10, 0.09, 0.12), 0.7, 0.5))
	_rod(0.3, Vector3(-12.5, 0.0, 20.0), from, _paint(Color(0.24, 0.15, 0.09), 0.8))
	var island := get_child(1) as Node3D if get_child_count() > 1 else null
	if island != null:
		var dark := _paint(Color(0.10, 0.08, 0.14), 1.0)
		for mesh: GeometryInstance3D in island.find_children("*", "GeometryInstance3D", true, false):
			mesh.material_override = dark


func _build_washer(_freed: Array[String], _runner: String) -> void:
	var washer := Node3D.new()
	washer.name = "Washer"
	add_child(washer)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.28
	torus.outer_radius = 0.62
	var ring := _mesh(torus, Vector3.ZERO, _paint(Color(0.86, 0.76, 0.52), 0.25, 0.9), washer)
	ring.rotation.x = PI * 0.5
	_movers.append(func(t: float, p: float):
		washer.position = Vector3(lerpf(5.6, -4.4, p), 0.62, 8.5 + 0.5 * sin(p * 4.0))
		washer.rotation.z = t * 2.6)


func _build_cloud_floor(_freed: Array[String], _runner: String) -> void:
	var cloud := _paint(Color(0.86, 0.72, 0.72), 1.0)
	_slab(Vector3(1600.0, 1.0, 1600.0), Vector3(0.0, -70.0, 400.0), cloud)
	var puff := SphereMesh.new()
	puff.radius = 1.0
	puff.height = 2.0
	puff.radial_segments = 12
	puff.rings = 6
	for k in 46:
		var at := Vector3(fmod(k * 97.0, 460.0) - 230.0, -66.0, 40.0 + fmod(k * 61.0, 420.0))
		_mesh(puff, at, cloud).scale = Vector3(16.0 + fmod(k * 3.0, 14.0), 5.0, 11.0)


const TABLE_TOP := 1.5
const TABLE_Z := 6.0


func _build_table(_freed: Array[String], _runner: String) -> void:
	var wood := _paint(Color(0.45, 0.29, 0.16), 0.7)
	var dark := _paint(Color(0.27, 0.17, 0.10), 0.8)
	for k in 3:
		_slab(Vector3(12.4, 0.16, 0.52), Vector3(0.0, TABLE_TOP - 0.08, TABLE_Z - 0.55 + k * 0.55), wood)
	for x in [-5.4, 0.0, 5.4]:
		for z in [-0.6, 0.6]:
			_slab(Vector3(0.24, TABLE_TOP - 0.16, 0.24), Vector3(x, (TABLE_TOP - 0.16) * 0.5, TABLE_Z + z), dark)
	# The pot in the middle of it.
	var iron := _paint(Color(0.16, 0.16, 0.18), 0.4, 0.8)
	_rod(0.62, Vector3(0.0, TABLE_TOP, TABLE_Z), Vector3(0.0, TABLE_TOP + 0.55, TABLE_Z), iron)
	_rod(0.66, Vector3(0.0, TABLE_TOP + 0.55, TABLE_Z), Vector3(0.0, TABLE_TOP + 0.64, TABLE_Z), iron)
	_rod(0.1, Vector3(0.0, TABLE_TOP + 0.64, TABLE_Z), Vector3(0.0, TABLE_TOP + 0.82, TABLE_Z), iron)


func _bowl(x: float, z: float) -> void:
	_rod(0.3, Vector3(x, TABLE_TOP, z), Vector3(x, TABLE_TOP + 0.14, z), _paint(Color(0.82, 0.74, 0.60), 0.5))
	_rod(0.24, Vector3(x, TABLE_TOP + 0.14, z), Vector3(x, TABLE_TOP + 0.155, z), _paint(Color(0.72, 0.36, 0.14), 0.3))


func _stool(x: float, z: float) -> void:
	var wood := _paint(Color(0.36, 0.23, 0.13), 0.75)
	_rod(0.55, Vector3(x, 0.72, z), Vector3(x, 0.86, z), wood)
	_rod(0.16, Vector3(x, 0.0, z), Vector3(x, 0.72, z), wood)


# The runner, everyone this run got out, the Mind at the end of the table, and one place still empty.
func _build_supper_guests(freed: Array[String], runner: String) -> void:
	var seats: Array[String] = [runner]
	for pilot in freed:
		if pilot != runner:
			seats.append(pilot)
	var places := [-0.9, 2.1, -3.2, 4.2]
	for k in mini(seats.size(), places.size()):
		var x: float = places[k]
		_stool(x, TABLE_Z + 1.55)
		_figure(seats[k], Vector3(x, 0.86, TABLE_Z + 1.55), IDLE_CLIP if k % 2 == 0 else CHEER_CLIP)
		_bowl(x, TABLE_Z + 0.35)
	# The Mind came to supper: one hand up at the end of the table, a glove by its bowl.
	var hand := _piece("bosses/mind_hand", Vector3(6.8, 2.4, TABLE_Z + 0.7), 0.0, 1.35, MIND_ENAMEL)
	if hand != null:
		hand.name = "MindAtTable"
		hand.rotation = Vector3(0.12, PI, 0.42)
		_movers.append(func(t: float, _p: float): hand.rotation.z = 0.42 + 0.03 * sin(t * 0.8))
	_bowl(5.6, TABLE_Z)
	var leather := _paint(Color(0.55, 0.33, 0.16), 0.8)
	_slab(Vector3(0.55, 0.14, 0.5), Vector3(4.9, TABLE_TOP + 0.07, TABLE_Z - 0.45), leather)
	for k in 4:
		_slab(Vector3(0.11, 0.12, 0.34), Vector3(4.71 + k * 0.13, TABLE_TOP + 0.07, TABLE_Z - 0.82), leather)
	# The one who is still out: a stool pulled back and a shut tin at the place.
	_stool(-5.3, TABLE_Z - 1.9)
	var enamel := _paint(Color(0.55, 0.13, 0.09), 0.45, 0.5)
	var bare := _paint(Color(0.62, 0.60, 0.55), 0.35, 0.8)
	_slab(Vector3(1.0, 0.44, 0.62), Vector3(-5.2, TABLE_TOP + 0.22, TABLE_Z - 0.3), enamel)
	_slab(Vector3(1.04, 0.07, 0.66), Vector3(-5.2, TABLE_TOP + 0.47, TABLE_Z - 0.3), bare)
	_slab(Vector3(0.4, 0.12, 0.08), Vector3(-5.2, TABLE_TOP + 0.56, TABLE_Z - 0.3), bare)
	_bowl(-4.2, TABLE_Z - 0.35)


func _build_lantern_string(_freed: Array[String], _runner: String) -> void:
	var timber := _paint(Color(0.24, 0.15, 0.09), 0.8)
	var rope := _paint(Color(0.18, 0.14, 0.10), 0.9)
	var light := _paint(Color(1.0, 0.70, 0.30), 0.4, 0.0, 2.6)
	for side in [-7.4, 7.4]:
		_rod(0.14, Vector3(side, 0.0, TABLE_Z + 3.2), Vector3(side, 6.2, TABLE_Z + 3.2), timber)
	var last := Vector3(-7.4, 6.1, TABLE_Z + 3.2)
	for k in range(1, 13):
		var t := k / 12.0
		var at := Vector3(lerpf(-7.4, 7.4, t), 6.1 - 1.3 * (1.0 - pow(2.0 * t - 1.0, 2.0)), TABLE_Z + 3.2)
		_rod(0.025, last, at, rope)
		if k < 12:
			_slab(Vector3(0.3, 0.42, 0.3), at + Vector3.DOWN * 0.26, light)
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
	fire.position = Vector3(-9.2, 1.8, 8.0)
	add_child(fire)
	if not FlashGuard.on:
		_movers.append(func(t: float, _p: float): fire.light_energy = 3.4 + 0.35 * sin(t * 6.1) + 0.2 * sin(t * 9.7))
