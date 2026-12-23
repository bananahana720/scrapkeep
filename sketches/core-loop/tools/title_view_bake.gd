extends SceneTree

# Renders the corner of Camp that the title shows, from the real Camp, into assets/ui/title/: its light
# in three sheets (everything, the lamp over the ball, the fire), how far off each point is, and
# title_view.tscn with the lens, the lights, the fire and the places for the balls.
# Run it with a drawing Godot after changing Camp, then import, then run it again with --card, which
# photographs the finished title for the boot card.

const TitleCamp := preload("res://tools/title_camp.gd")
const DIR := "res://assets/ui/title/"
const SIZE := Vector2i(3440, 1440)
const FINER := 2
# The picture reaches this much past what the title shows, for a lens that sways.
const SPARE := 1.04
const LIVE := ["Flames", "Steam"]
const SHEET := """shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D light : filter_nearest;
uniform sampler2D without : filter_nearest;
uniform bool less = false;
void fragment() {
	vec3 x = texture(light, UV).rgb;
	if (less) { x -= texture(without, UV).rgb; }
	x = max(x, vec3(0.0));
	x = x / (1.0 + x);
	x = mix(x * 12.92, 1.055 * pow(x, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), x));
	COLOR = vec4(x, 1.0);
}
"""
const REACH := """shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_test_disabled, depth_draw_never;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0); }
void fragment() {
	float z = texture(depth_texture, SCREEN_UV).r;
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(z, 0.0000001), 1.0);
	float d = min(log2(1.0 + length(p.xyz / p.w)) / 13.0, 0.9999) * 255.0;
	ALBEDO = vec3(floor(d) / 255.0, fract(d), 0.0);
}
"""

var _dir := DIR
var _view: SubViewport
var _camp: TitleCamp


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			_dir = word.trim_prefix("--out=").trim_suffix("/") + "/"
	if DisplayServer.get_name() == "headless":
		push_error("The title's view needs a rendering device")
		quit(1)
		return
	if "--card" in OS.get_cmdline_user_args():
		await _card()
	else:
		await _sheets()
	quit()


func _sheets() -> void:
	_view = SubViewport.new()
	_view.size = SIZE * FINER
	_view.own_world_3d = true
	_view.use_hdr_2d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_camp = TitleCamp.new()
	_camp.position = Vector3(3000.0, 0.0, 3000.0)
	_view.add_child(_camp)
	_camp.build()
	var lens := Camera3D.new()
	lens.name = "Lens"
	lens.far = 6000.0
	lens.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(TitleCamp.FOV) * 0.5) * SPARE))
	_camp.add_child(lens)
	lens.position = _camp.over_ground(TitleCamp.LENS)
	lens.look_at(_camp.to_global(_camp.over_ground(TitleCamp.LOOK)))
	lens.current = true
	_save_scene(lens)
	# The light as it reaches the lens. The title grades it.
	var raw := _camp.environment.duplicate() as Environment
	raw.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	raw.tonemap_exposure = 1.0
	raw.tonemap_white = 1.0
	raw.adjustment_enabled = false
	raw.glow_enabled = false
	lens.environment = raw
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_view.use_taa = false
	for kind: String in LIVE:
		for node in _camp.find_children(kind + "*", "MeshInstance3D", true, false):
			node.hide()
	var lamp := _light("cradle")
	var fire := _light("fire")
	lamp.hide()
	fire.hide()
	# Leaves and smoke must not stir between the sheets.
	await _frames(40)
	Engine.time_scale = 0.0
	var base := await _shot()
	print("TITLE brightest %.2f" % _brightest(base))
	lamp.show()
	var with_lamp := await _shot()
	lamp.hide()
	fire.show()
	var with_fire := await _shot()
	await _write(base, null, "base")
	await _write(with_lamp, base, "lamp")
	await _write(with_fire, base, "fire")
	var gauge := MeshInstance3D.new()
	gauge.mesh = QuadMesh.new()
	gauge.extra_cull_margin = 16000.0
	var ink := ShaderMaterial.new()
	ink.shader = Shader.new()
	ink.shader.code = REACH
	ink.render_priority = 127
	gauge.material_override = ink
	lens.add_child(gauge)
	gauge.position.z = -1.0
	var reach := await _shot()
	reach.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_NEAREST)
	reach.convert(Image.FORMAT_RGB8)
	reach.save_png(_dir + "reach.png")
	_nearness(reach).save_png(_dir + "near.png")
	Engine.time_scale = 1.0


# One value for every 8 by 8 points, the nearest thing in it and around it, then smoothed.
func _nearness(reach: Image) -> Image:
	const CELL := 8
	var wide := SIZE.x / CELL
	var tall := SIZE.y / CELL
	var bytes := reach.get_data()
	var cells := PackedFloat32Array()
	cells.resize(wide * tall)
	for y in tall * CELL:
		for x in wide * CELL:
			var i := (y * SIZE.x + x) * 3
			var far := pow(2.0, (bytes[i] + bytes[i + 1] / 255.0) / 255.0 * 13.0) - 1.0
			var cell := (y / CELL) * wide + x / CELL
			cells[cell] = maxf(cells[cell], minf(1.0, 3.0 / maxf(far, 0.1)))
	for pass_no in 4:
		var next := PackedFloat32Array()
		next.resize(cells.size())
		for y in tall:
			for x in wide:
				var most := 0.0
				var sum := 0.0
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var one := cells[clampi(y + dy, 0, tall - 1) * wide + clampi(x + dx, 0, wide - 1)]
						most = maxf(most, one)
						sum += one / 9.0
				next[y * wide + x] = most if pass_no < 2 else sum
		cells = next
	var out := Image.create_empty(wide, tall, false, Image.FORMAT_L8)
	for y in tall:
		for x in wide:
			var value := cells[y * wide + x]
			out.set_pixel(x, y, Color(value, value, value))
	return out


func _light(place: String) -> Light3D:
	return (_camp.yard.places[place] as Node3D).find_children("Light_*", "Light3D", false, false)[0]


func _frames(count: int) -> void:
	for i in count:
		await process_frame
	await RenderingServer.frame_post_draw


func _shot() -> Image:
	await _frames(8)
	return _view.get_texture().get_image()


func _brightest(image: Image) -> float:
	var small := image.duplicate() as Image
	small.resize(SIZE.x / 8, SIZE.y / 8, Image.INTERPOLATE_NEAREST)
	var top := 0.0
	for y in small.get_height():
		for x in small.get_width():
			top = maxf(top, small.get_pixel(x, y).r)
	return top


# Squeezes light without a ceiling into a picture: x / (1 + x), as sRGB.
func _write(light: Image, without: Image, label: String) -> void:
	var press := SubViewport.new()
	press.size = light.get_size()
	press.disable_3d = true
	press.use_hdr_2d = true
	press.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(press)
	var sheet := ColorRect.new()
	sheet.size = light.get_size()
	var ink := ShaderMaterial.new()
	ink.shader = Shader.new()
	ink.shader.code = SHEET
	ink.set_shader_parameter("light", ImageTexture.create_from_image(light))
	if without != null:
		ink.set_shader_parameter("without", ImageTexture.create_from_image(without))
		ink.set_shader_parameter("less", true)
	sheet.material = ink
	press.add_child(sheet)
	await _frames(4)
	var out := press.get_texture().get_image()
	press.free()
	out.shrink_x2()
	out.convert(Image.FORMAT_RGB8)
	out.save_webp(_dir + label + ".webp", true, 0.98)


# What stays alive: copies of Camp's own fire, smoke and lamps, and where the balls stand.
func _save_scene(lens: Camera3D) -> void:
	var view := Node3D.new()
	view.name = "TitleView"
	var into := _camp.global_transform.affine_inverse()
	var add := func(node: Node3D, label: String, at: Transform3D) -> void:
		node.name = label
		view.add_child(node)
		node.transform = into * at
		node.owner = view
	var eye := Camera3D.new()
	eye.fov = lens.fov
	eye.far = lens.far
	eye.set_meta("spare", SPARE)
	add.call(eye, "Lens", lens.global_transform)
	for place: String in ["cradle", "fire", "table"]:
		var light := _light(place)
		var copy := light.duplicate() as Light3D
		copy.shadow_enabled = place == "cradle"
		add.call(copy, place.capitalize() + "Lamp", light.global_transform)
	var k := 0
	for kind: String in LIVE:
		for node in (_camp.yard.places["fire"] as Node3D).find_children(kind + "*", "MeshInstance3D", true, false):
			add.call(node.duplicate(), "%s%d" % [kind, k], node.global_transform)
			k += 1
	var cradle := Marker3D.new()
	add.call(cradle, "Cradle", _camp.yard.places["cradle"].global_transform)
	# The ground under the ball's way home, one height per metre, over the cradle's foot.
	var heights := PackedFloat32Array()
	for metre in 19:
		var at := cradle.transform * Vector3(0.0, 0.0, metre)
		heights.append(_camp.over_ground(at * Vector3(1.0, 0.0, 1.0)).y - cradle.position.y)
	cradle.set_meta("way", heights)
	for i in TitleCamp.PARKED.size():
		add.call(Marker3D.new(), "Parked%d" % i, _camp.global_transform * Transform3D(Basis.IDENTITY, _camp.parked(i)))
	var packed := PackedScene.new()
	packed.pack(view)
	ResourceSaver.save(packed, _dir + "title_view.tscn")
	view.free()


# The finished view without a guest in it, for the card that stands before the game is loaded.
func _card() -> void:
	var view: Node3D = load("res://src/presentation/title_view.gd").new()
	_view = SubViewport.new()
	_view.size = SIZE
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_view.add_child(view)
	view.setup()
	var lens := Camera3D.new()
	lens.environment = view.environment
	view.add_child(lens)
	lens.transform = view.lens
	lens.fov = view.fov
	lens.far = 6000.0
	lens.current = true
	await _frames(40)
	var out := _view.get_texture().get_image()
	out.convert(Image.FORMAT_RGB8)
	out.save_webp(_dir + "card.webp", true, 0.98)
