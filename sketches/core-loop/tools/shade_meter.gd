extends SceneTree

# Run on a drawn renderer with --script res://tools/shade_meter.gd -- /absolute/output/directory

const Card := preload("res://tools/shade_card.gd")
var card: Card
var camera: Camera3D


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		quit(2)
		return
	root.size = Vector2i(320, 320)
	root.content_scale_size = root.size
	card = Card.new()
	root.add_child(card)
	camera = Camera3D.new()
	card.add_child(camera)
	var face := MeshInstance3D.new()
	face.mesh = QuadMesh.new()
	var matte := StandardMaterial3D.new()
	matte.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	matte.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	matte.metallic_specular = 0
	matte.albedo_color = Color(Card.GREY, Card.GREY, Card.GREY).linear_to_srgb()
	face.material_override = matte
	card.add_child(face)
	var failures := 0
	var rows := Card.looks()
	for id in rows:
		card.apply(rows[id])
		# Isolate surface response from path length, contact and neighbouring glow.
		card.env.fog_enabled = false
		card.env.volumetric_fog_enabled = false
		card.env.glow_enabled = false
		card.env.ssao_enabled = false
		card.env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		camera.look_at_from_position(card.normal * 0.6, Vector3.ZERO)
		face.basis = camera.basis
		var predicted := card.predict()
		var lit := await sample(args[0].path_join(id.replace("/", "-") + "-lit.png"))
		var energy := card.sun.light_energy
		card.sun.light_energy = 0
		var shade := await sample(args[0].path_join(id.replace("/", "-") + "-shade.png"))
		card.sun.light_energy = energy
		var measured := Card.measure(shade, lit)
		print(id, " predicted ", predicted, " measured ", measured)
		for key in ["shade_y", "sun_y", "ratio"]:
			if absf(measured[key] / maxf(predicted[key], 0.000001) - 1) > 0.10:
				failures += 1
	print("outside 10%: ", failures)
	quit(int(failures > 0))


func sample(path: String) -> Color:
	for i in 4:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.save_png(path) != OK:
		push_error("Could not write card to " + path)
		quit(2)
	var centre := image.get_region(Rect2i(image.get_size() / 2 - Vector2i(16, 16), Vector2i(32, 32)))
	centre.resize(1, 1, Image.INTERPOLATE_LANCZOS)
	return centre.get_pixel(0, 0)
