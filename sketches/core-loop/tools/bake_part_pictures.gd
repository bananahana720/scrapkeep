extends SceneTree

# The pictures of the parts a craft turn bolts on the ball, for the cards: every part of the kit alone, on nothing.
# Run with a drawing Godot after the kit or its metal changes. Without names it draws them all:
#   godot --path sketches/core-loop --script res://tools/bake_part_pictures.gd [-- turn_s_ride turn_r_through]
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const KIT := "res://assets/models/ball_turns.glb"
const DIR := "res://assets/ui/parts/"
const SOURCES := DIR + "sources.json"
const SIZE := 512
# Drawn this many times larger, then averaged; 4 = two halvings.
const FINER := 4
# The longer side of a part fills this much of the picture.
const FILL := 0.80
const FRAMES := 10
# Craft turn: the part's node in the kit, and where the eye stands (yaw from +Z, height, in degrees). A part with a half on
# either flank shows one. Its counted pieces ("_1", "_2") belong to it; what holds it on the ball ("_brace") does not.
const PARTS := {
	"turn_s_standing": ["pole_rack", -30.0, 14.0],
	"turn_s_pass": ["coil", -35.0, 16.0],
	"turn_s_fence": ["fence_post", -25.0, 14.0],
	"turn_s_drum": ["storm_drum", 0.0, 10.0],
	"turn_s_ride": ["trolley", 60.0, 14.0],
	"turn_s_home": ["crown_rod", -35.0, 14.0],
	"turn_s_yard": ["yard_claws_r", 150.0, 14.0],
	"turn_s_storm": ["storm_fins_r", 40.0, 45.0],
	"turn_r_through": ["ram_horn_l", -30.0, 14.0],
	"turn_r_trigger": ["barrels", 0.0, 12.0],
	"turn_c_kick": ["stub_gun", -5.0, 12.0],
	"turn_c_load": ["shell_rack", -30.0, 14.0],
}


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var wanted: Array = OS.get_cmdline_user_args()
	if wanted.is_empty():
		wanted = PARTS.keys()
	var kit_scene := load(KIT) as PackedScene if ResourceLoader.exists(KIT) else null
	if DisplayServer.get_name() == "headless" or kit_scene == null or not wanted.all(func(id): return PARTS.has(id)):
		push_error("Part pictures need a rendering device, the kit %s and names out of PARTS" % KIT)
		quit(1)
		return
	var view := SubViewport.new()
	view.size = Vector2i.ONE * SIZE * FINER
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	view.add_child(_air())
	var camera := Camera3D.new()
	camera.fov = 18.0
	camera.near = 0.05
	view.add_child(camera)
	# The lamps turn with the camera: main light from the upper right as on the cards' paper, a cool one from the left.
	var lamps := Node3D.new()
	view.add_child(lamps)
	_lamp(lamps, Vector3(-52.0, 28.0, 0.0), Color("ffdcae"), 3.4).shadow_enabled = true
	_lamp(lamps, Vector3(-12.0, -62.0, 0.0), Color("a9c4d6"), 0.7)
	_lamp(lamps, Vector3(-28.0, -158.0, 0.0), Color("ffe9cc"), 0.5)
	var kit := kit_scene.instantiate() as Node3D
	view.add_child(kit)
	var metal := CraftBall.metal(false)
	for piece: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		piece.material_override = metal
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var known = JSON.parse_string(FileAccess.get_file_as_string(SOURCES)) if FileAccess.file_exists(SOURCES) else null
	var records: Dictionary = known if known is Dictionary else {}
	for id: String in wanted:
		var row: Array = PARTS[id]
		var points := _show_only(kit, row[0])
		if points.is_empty():
			push_error("The kit has no part %s" % row[0])
			quit(1)
			return
		_frame(camera, Basis.from_euler(Vector3(-deg_to_rad(row[2]), deg_to_rad(row[1]), 0.0)), points)
		lamps.basis = Basis(Vector3.UP, deg_to_rad(row[1]))
		for i in FRAMES:
			await process_frame
		await RenderingServer.frame_post_draw
		var path: String = DIR + id + ".png"
		if _cut_out(view.get_texture().get_image()).save_png(path) != OK:
			push_error("Could not write " + path)
			quit(1)
			return
		records[id] = {"part": row[0], "kit": FileAccess.get_sha256(KIT), "image": FileAccess.get_sha256(path)}
		print("Baked ", path)
	var file := FileAccess.open(SOURCES, FileAccess.WRITE)
	file.store_line(JSON.stringify(records, "\t", true))
	file.close()
	quit()


# Leaves one part in sight and says where its corners are.
func _show_only(kit: Node3D, part: String) -> PackedVector3Array:
	var points := PackedVector3Array()
	for piece: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		var called := String(piece.name)
		piece.visible = called == part or (called.begins_with(part + "_") and called.trim_prefix(part + "_").is_valid_int())
		if piece.visible:
			for corner in piece.mesh.get_faces():
				points.append(piece.global_transform * corner)
	return points


func _frame(camera: Camera3D, look: Basis, points: PackedVector3Array) -> void:
	var middle := Vector3.ZERO
	for p in points:
		middle += p / points.size()
	var away := 4.0
	var slope := tan(deg_to_rad(camera.fov * 0.5))
	for turn in 12:
		var low := Vector2(INF, INF)
		var high := -low
		var eye := middle + look.z * away
		for p in points:
			var seen: Vector3 = look.inverse() * (p - eye)
			var at := Vector2(seen.x, seen.y) / (-seen.z * slope)
			low = low.min(at)
			high = high.max(at)
		var off := (low + high) * 0.5 * slope * away
		middle += look.x * off.x + look.y * off.y
		away *= maxf(high.x - low.x, high.y - low.y) * 0.5 / FILL
	camera.global_transform = Transform3D(look, middle + look.z * away)
	camera.far = away + 20.0


# Down to its size. The half covered pixels of the outline were drawn over black, which is taken out of their colour.
func _cut_out(image: Image) -> Image:
	image.convert(Image.FORMAT_RGBA8)
	var step := FINER
	while step > 1:
		image.shrink_x2()
		step >>= 1
	var bytes := image.get_data()
	for at in range(0, bytes.size(), 4):
		var cover := bytes[at + 3]
		if cover > 0 and cover < 255:
			for channel in 3:
				bytes[at + channel] = mini(255, roundi(bytes[at + channel] * 255.0 / cover))
	return Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, bytes)


# Bright above and dark all round: metal turns dark towards its edges and stands out from pale paper, in grey too.
func _air() -> WorldEnvironment:
	var paint := ProceduralSkyMaterial.new()
	paint.sky_top_color = Color("d8cdb8")
	paint.sky_horizon_color = Color("14110e")
	paint.ground_horizon_color = Color("0c0a08")
	paint.ground_bottom_color = Color("0a0807")
	paint.sun_angle_max = 0.0
	var air := Environment.new()
	air.background_mode = Environment.BG_CLEAR_COLOR
	air.sky = Sky.new()
	air.sky.sky_material = paint
	air.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	air.ambient_light_energy = 0.8
	air.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	air.tonemap_mode = Environment.TONE_MAPPER_AGX
	air.tonemap_exposure = 1.15
	air.tonemap_agx_white = 16.29
	air.tonemap_agx_contrast = 1.25
	air.ssao_enabled = true
	air.ssao_radius = 0.08
	air.ssao_intensity = 2.5
	var node := WorldEnvironment.new()
	node.environment = air
	return node


func _lamp(parent: Node3D, turn: Vector3, colour: Color, energy: float) -> DirectionalLight3D:
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = turn
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.directional_shadow_max_distance = 12.0
	lamp.light_angular_distance = 1.5
	parent.add_child(lamp)
	return lamp
