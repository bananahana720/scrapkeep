extends RefCounted

const FlashGuard := preload("res://src/core/flash_guard.gd")

const SAND := Color("d2c5a5")
const SANDSTONE := Color("c6a274")
const RUST := Color("9b513a")
const COPPER := Color("b77843")
const CHARCOAL := Color("242a28")
const VERDIGRIS := Color("365754")
const AMBER := Color("e5a044")
const ARC := Color("8bf0d3")
const COBALT := Color("3d8bff")
const ANCIENT := Color("9dff3c")
const CABLE := Color("2a3231")
const HAZARD := Color("ff3420")
# Painted red, for what is broken. It never glows: the red light is HAZARD.
const BRICK := Color("c4583f")
const BRASS := Color("d9b44a")
const LEDGER := Color("e6d9b8")
const SLATE := Color("6f7f8f")
const SLATE_INK := Color("a3b3c3")
const STEEL := Color("9aa0a0")
const MAST_STEEL := Color("b7b6a3")
const ICE := Color("c8f0ff")
const REDJAW_ASH := Color("5e5a54")
const LEDGER_CREAM := Color("f7f1e3")
# The dark steel plate behind what the screen says, its rim, and quiet lettering on it.
const STEEL_PLATE := Color("1d2224")
const STEEL_RIM := Color("697272")
const STEEL_QUIET := Color("b3ac9c")
const OLD_VERDIGRIS := Color("4f7f7a")
const KINDNESS := Color("d936b0")
const SODIUM := Color("ffc070")
const DAWN_VIOLET := Color("a8a4de")
const APRICOT := Color("ffac74")
# The light of the player's cutter: white hot, and pale gold as it cools. Never the red or orange of danger.
const CUT_HOT := Color("fffaf0")
const CUT_GOLD := Color("ffe3a3")
const TURQUOISE := Color("a4d6d0")
const BRASS_FINISH := {"roughness": 0.5, "metallic": 0.35, "specular": 0.5}


static func live(_class_def = null) -> Color:
	return ARC


# The warm tones that mean danger or the goal lie in this stretch of the colour circle, and this strong.
const WARM_HUE := Vector2(0.94, 0.14)
const WARM_LEAST := 0.4


# The tone of a shot, blow or aim mark of the player's own. Red is danger and amber is the goal, so a pilot painted in
# either strikes in `own` all the same. HAZARD itself passes: whoever asks for it means danger.
static func mine(color: Color, own := ARC) -> Color:
	if color.s < WARM_LEAST or (color.h > WARM_HUE.y and color.h < WARM_HUE.x) or Color(color, 1.0) == HAZARD:
		return color
	return Color(own, color.a)


static var _checkers := {}


static func drop_checkers() -> void:
	_checkers.clear()


static func checker_texture(a: Color, b: Color, cells := 8, size := 128) -> ImageTexture:
	var key := [a, b, cells, size]
	if _checkers.has(key):
		return _checkers[key]
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var cell := size / cells
	for y in size:
		for x in size:
			var on := ((x / cell) + (y / cell)) % 2 == 0
			image.set_pixel(x, y, a if on else b)
	image.generate_mipmaps()
	_checkers[key] = ImageTexture.create_from_image(image)
	return _checkers[key]


static var _painted_textures := {}


static func painted_texture(size := 256, ground := false) -> ImageTexture:
	var key := str(size) + ":" + str(ground)
	if _painted_textures.has(key):
		return _painted_textures[key]
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 270927
	noise.frequency = 0.014 if ground else 0.027
	noise.fractal_octaves = 1 if ground else 3
	for y in size:
		for x in size:
			var broad := noise.get_noise_2d(x, y)
			var value := 0.93 + broad * 0.10 + noise.get_noise_2d(x * 4.0, y * 13.0) * 0.025
			if not ground:
				var brush := noise.get_noise_2d(x * 1.8 + 73.0, y * 7.0)
				var grain := noise.get_noise_2d(x * 9.0, y * 9.0)
				value = 0.87 + broad * 0.16 + brush * 0.055 + grain * 0.025
			value = clampf(value, 0.66, 1.0)
			image.set_pixel(x, y, Color(value, value, value))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_painted_textures[key] = texture
	return texture


static var _look_textures := {}
static var _look_normals := {}
static var _look_roughness := {}


static func look_normal(id: String) -> Texture2D:
	if _look_normals.has(id):
		return _look_normals[id]
	var path := "res://assets/textures/pbr/nb3_%s_normal.png" % id.replace("-", "_")
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_look_normals[id] = tex
	return tex


static func look_roughness(id: String) -> Texture2D:
	if _look_roughness.has(id):
		return _look_roughness[id]
	var path := "res://assets/textures/pbr/nb3_%s_roughness.png" % id.replace("-", "_")
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_look_roughness[id] = tex
	return tex


static func apply_look_pbr(mat: StandardMaterial3D, id: String, metres := 1.5, normal_scale := 0.72, neutral := true) -> void:
	mat.albedo_texture = look_texture(id, neutral)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / metres
	var n_tex := look_normal(id)
	if n_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = n_tex
		mat.normal_scale = normal_scale
	var r_tex := look_roughness(id)
	if r_tex != null:
		mat.roughness_texture = r_tex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED

static func look_texture(id: String, neutral := false) -> Texture2D:
	var key := id + (":neutral" if neutral else "")
	if _look_textures.has(key):
		return _look_textures[key]
	var source := load("res://assets/textures/%s.webp" % id) as Texture2D
	if not is_instance_valid(source):
		push_warning("palette: missing look texture " + id)
		return painted_texture(128)
	if not neutral:
		_look_textures[key] = source
		return source
	var raw := source.get_image()
	if not is_instance_valid(raw):
		push_warning("palette: unreadable look texture " + id)
		return painted_texture(128)
	# The headless renderer can return the source texture's backing image.
	var image := raw.duplicate() as Image
	image.clear_mipmaps()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGB8)
	var probe := image.duplicate() as Image
	probe.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	var gain := 0.85 / maxf(probe.get_pixel(0, 0).get_luminance(), 0.05)
	# Keep 35% of each colour and 65% of its Rec. 709 luminance. One native
	# transform applies the mix and exposure to every RGB triple in the image.
	var grey := Vector3.ONE * 0.65
	var tint := Basis(
		(grey * 0.2126 + Vector3.RIGHT * 0.35) * gain,
		(grey * 0.7152 + Vector3.UP * 0.35) * gain,
		(grey * 0.0722 + Vector3.BACK * 0.35) * gain)
	image.convert(Image.FORMAT_RGBF)
	var pixels := Transform3D(tint, Vector3.ZERO) * image.get_data().to_vector3_array()
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBF, pixels.to_byte_array())
	image.convert(Image.FORMAT_RGBA8)
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_look_textures[key] = texture
	return texture


const SLOT_TABLE := preload("res://src/presentation/material_slots.gd")
static var _slot_materials := {}
static var _color_constants := {}


# A colour by its name here. The engine builds its list of names anew each time it is asked, so it is asked once.
static func named(colour: String, otherwise: Color) -> Color:
	if _color_constants.is_empty():
		var one := new()
		var own: GDScript = one.get_script()
		_color_constants = own.get_script_constant_map()
	return _color_constants[colour] if _color_constants.get(colour) is Color else otherwise


static func _slot_value(value) -> Variant:
	if value is String:
		if _color_constants.is_empty():
			_color_constants = (new().get_script() as GDScript).get_script_constant_map()
		if _color_constants.get(value) is Color:
			return _color_constants[value]
	return value


static func slot_material(role: String) -> Material:
	if _slot_materials.has(role):
		return _slot_materials[role]
	var row: Dictionary = SLOT_TABLE.row(role)
	if row.is_empty():
		push_warning("palette: unknown material slot " + role)
		return null
	var mat: Material
	match String(row.kind):
		"resource":
			mat = load(row.path) as Material
		"standard":
			mat = _standard_slot(row)
		_:
			var shader_mat := ShaderMaterial.new()
			shader_mat.shader = load(row.shader) as Shader
			for key in row.params:
				shader_mat.set_shader_parameter(key, _slot_value(row.params[key]))
			if float(row.triplanar_scale) > 0.0:
				shader_mat.set_shader_parameter("strata_metres", row.triplanar_scale)
			for key in row.textures:
				shader_mat.set_shader_parameter(key, look_texture(row.textures[key]))
			mat = shader_mat
	if is_instance_valid(mat):
		mat.resource_name = role
	_slot_materials[role] = mat
	return mat


static func _standard_slot(row: Dictionary) -> StandardMaterial3D:
	var params: Dictionary = row.params
	var mat := StandardMaterial3D.new()
	mat.roughness = params.get("roughness", 0.8)
	mat.metallic = params.get("metallic", 0.0)
	if params.has("stripe_a"):
		if params.get("checker_meta", false):
			mat.set_meta("greybox_checker", true)
		mat.albedo_texture = stripe_texture(_slot_value(params.stripe_a), _slot_value(params.stripe_b))
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE / float(row.triplanar_scale)
	else:
		mat.albedo_color = _slot_value(params.albedo)
	return mat


static func ground_material() -> ShaderMaterial:
	return slot_material("ground") as ShaderMaterial


static func nosing_material() -> StandardMaterial3D:
	return slot_material("nosing") as StandardMaterial3D


static func rock_material() -> ShaderMaterial:
	return slot_material("rock") as ShaderMaterial


static func ball_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = checker_texture(AMBER, CHARCOAL, 6, 96)
	mat.roughness = 0.5
	mat.metallic = 0.2
	return mat


static func override_surface(view: MeshInstance3D, surface: int, mat: Material) -> void:
	# Keep the material through the renderer’s final update, until the instance is destroyed.
	view.set_surface_override_material(surface, mat)
	var held: Dictionary = view.get_meta("surface_overrides", {})
	held[surface] = mat
	view.set_meta("surface_overrides", held)


static func solid(color: Color, emit := 0.0, grain := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	mat.set_meta("palette_solid", true)
	if color == BRASS:
		brass_finish(mat)
	if grain:
		surface_grain(mat)
	if emit > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = FlashGuard.emit(emit)
	return mat


static func brass_finish(mat: StandardMaterial3D) -> void:
	mat.roughness = BRASS_FINISH.roughness
	mat.metallic = BRASS_FINISH.metallic
	mat.metallic_specular = BRASS_FINISH.specular
	mat.set_meta("brass_finish", true)


static func striped(a: Color, b: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.set_meta("greybox_checker", true)
	mat.albedo_texture = checker_texture(a, b, 4, 64)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.25, 0.25, 0.25)
	mat.roughness = 0.75
	return mat


static func stripe_texture(a: Color, b: Color, size := 64) -> ImageTexture:
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var band := size >> 2
	for y in size:
		for x in size:
			image.set_pixel(x, y, a if (floori(float(x + y) / band) & 1) == 0 else b)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func hazard_stripe() -> StandardMaterial3D:
	return slot_material("hazard_stripe") as StandardMaterial3D


static func water_tone() -> Color:
	return VERDIGRIS.lerp(ARC, 0.35)


static func fade_scenery(mat: BaseMaterial3D) -> void:
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	mat.distance_fade_min_distance = 3.0
	mat.distance_fade_max_distance = 5.5


static func water(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.62)
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 1.4
	mat.distance_fade_max_distance = 4.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.12
	mat.metallic = 0.3
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.25
	return mat


static func unshaded(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


static var _sky_texture: ImageTexture
static var _sky_task := -1
static var _sky_out := {}
static var _sky_waiting: Array[PanoramaSkyMaterial] = []

static func workshop_sky() -> PanoramaSkyMaterial:
	if _sky_texture == null:
		if _sky_task >= 0:
			WorkerThreadPool.wait_for_task_completion(_sky_task)
			_sky_task = -1
			_sky_texture = ImageTexture.create_from_image(_sky_out["image"])
		else:
			_sky_texture = ImageTexture.create_from_image(_paint_workshop_sky())
	return _sky_material(_sky_texture)


static func workshop_sky_later() -> PanoramaSkyMaterial:
	if _sky_texture != null:
		return workshop_sky()
	var horizon := Image.create_empty(1, 1, false, Image.FORMAT_RGB8)
	horizon.fill(Color("e6c898"))
	var material := _sky_material(ImageTexture.create_from_image(horizon))
	_sky_waiting.append(material)
	if _sky_task < 0:
		var out := {}
		_sky_out = out
		_sky_task = WorkerThreadPool.add_task(func():
			out["image"] = _paint_workshop_sky()
			_fill_waiting_skies.call_deferred(), true, "workshop sky")
	return material


# Unwaited WorkerThreadPool tasks abort Godot on process exit.
static func settle_sky_on_exit(owner: Node) -> void:
	owner.tree_exiting.connect(func():
		if _sky_task >= 0:
			workshop_sky(), CONNECT_ONE_SHOT)


static func _fill_waiting_skies() -> void:
	if _sky_waiting.is_empty():
		return
	var texture := workshop_sky().panorama
	for material in _sky_waiting:
		material.panorama = texture
	_sky_waiting.clear()


static func reset_for_tests(drop_textures := false) -> void:
	if _sky_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_sky_task)
		_sky_task = -1
	_sky_out.clear()
	_sky_waiting.clear()
	_sky_texture = null
	_hdri_sky = null
	_slot_materials.clear()
	_color_constants.clear()
	_checkers.clear()
	_target_surfaces.clear()
	_target_clutter.clear()
	if drop_textures:
		_painted_textures.clear()
		_look_textures.clear()
		_look_normals.clear()
		_look_roughness.clear()
		_wear = null
		_oxide = null
		_grain_normal = null
		_grain_rough = null
		_grime = null


static func _sky_material(texture: Texture2D) -> PanoramaSkyMaterial:
	var material := PanoramaSkyMaterial.new()
	material.panorama = texture
	material.energy_multiplier = 1.0
	return material


static func _paint_workshop_sky() -> Image:
	var image := Image.create_empty(1024, 512, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 280928
	noise.frequency = 1.0
	noise.fractal_octaves = 3
	for y in 512:
		var elevation := (0.5 - float(y) / 511.0) * PI
		for x in 1024:
			var angle := float(x) / 1024.0 * TAU
			var direction := Vector3(cos(angle) * cos(elevation), sin(elevation), sin(angle) * cos(elevation))
			var color := Color("e6c898").lerp(Color("4a78a8"), clampf(elevation * 1.6, 0.0, 1.0))
			var ridge := 0.035 + 0.065 * noise.get_noise_2d(cos(angle) * 4.0, sin(angle) * 4.0)
			var far_ridge := ridge + 0.045 + 0.035 * noise.get_noise_2d(cos(angle) * 11.0, sin(angle) * 11.0)
			if elevation < far_ridge:
				color = Color("93aecb")
			if elevation < ridge:
				color = Color("7d9dc0")
			if elevation > 0.12:
				var cloud := noise.get_noise_3d(direction.x * 7.0, direction.y * 16.0, direction.z * 7.0)
				var coverage := smoothstep(0.22, 0.5, cloud) * smoothstep(0.14, 0.34, elevation)
				color = color.lerp(Color("ebe1cb"), coverage * 0.8)
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return image


const HDRI_SKY := "res://assets/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr"
const TIME_SKY := preload("res://src/presentation/time_sky.gdshader")
static var _hdri_sky: Sky

static func hdri_sky() -> Sky:
	if _hdri_sky == null:
		_hdri_sky = Sky.new()
		_hdri_sky.sky_material = time_sky_material(load(HDRI_SKY))
	return _hdri_sky


static func time_sky_material(panorama: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TIME_SKY
	material.set_shader_parameter("bank_strata", load("res://assets/textures/pbr/nb3_w2_basalt_strata_albedo.png"))
	material.set_shader_parameter("panorama", panorama)
	return material


static var _wear: ImageTexture
static var _oxide: ImageTexture
static var _grain_normal: ImageTexture
static var _grain_rough: ImageTexture
static var _grime: ImageTexture

const GRAIN_METRES := 0.5
const GRIME_METRES := 3.5
const COAT_TINT := preload("res://assets/textures/wear/coat_tint.png")
const COAT_RELIEF := preload("res://assets/textures/wear/coat_relief.png")
const COAT_METRES := 1.7

static func surface_grain(mat: StandardMaterial3D) -> void:
	if _grain_normal == null:
		var noise := FastNoiseLite.new()
		noise.seed = 4127
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.045
		noise.fractal_octaves = 3
		var bump := noise.get_seamless_image(128, 128, false, false, 0.1, false)
		var rough := bump.duplicate() as Image
		bump.bump_map_to_normal_map(8.0)
		bump.generate_mipmaps(true)
		_grain_normal = ImageTexture.create_from_image(bump)
		rough.convert(Image.FORMAT_L8)
		for y in rough.get_height():
			for x in rough.get_width():
				var v := rough.get_pixel(x, y).r
				rough.set_pixel(x, y, Color.from_hsv(0.0, 0.0, lerpf(0.72, 1.0, v)))
		rough.generate_mipmaps()
		_grain_rough = ImageTexture.create_from_image(rough)
		var blotch := FastNoiseLite.new()
		blotch.seed = 911
		blotch.frequency = 0.02
		blotch.fractal_octaves = 4
		var grime := blotch.get_seamless_image(128, 128, false, false, 0.1, false)
		grime.convert(Image.FORMAT_L8)
		for y in grime.get_height():
			for x in grime.get_width():
				var v := grime.get_pixel(x, y).r
				grime.set_pixel(x, y, Color.from_hsv(0.0, 0.0, lerpf(0.8, 1.0, smoothstep(0.25, 0.7, v))))
		grime.generate_mipmaps()
		_grime = ImageTexture.create_from_image(grime)
	# The coat of a machine lies in its own size and would smear under this one.
	if mat.albedo_texture == COAT_TINT:
		mat.albedo_texture = null
	mat.normal_enabled = true
	mat.normal_texture = _grain_normal
	mat.normal_scale = 0.6
	mat.roughness_texture = _grain_rough
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE / GRAIN_METRES
	mat.detail_enabled = true
	mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	mat.detail_albedo = _grime
	mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	mat.uv2_triplanar = true
	mat.uv2_world_triplanar = true
	mat.uv2_scale = Vector3.ONE / GRIME_METRES


# The same for what moves: old paint with its chips, its rain and its own shine, from two small tiles that all machines
# share (tools/wear_maps.py). It lies on the model and not in the world, or it would slide over a machine that rolls.
# The colour goes where a picture would go, because the baked shade of a model takes the detail layer. One read fewer
# than surface_grain. It only ever darkens, and little, so a warning or a hit stands out from it at least as before.
static func machine_grain(mat: StandardMaterial3D, metres := COAT_METRES) -> void:
	mat.albedo_texture = COAT_TINT
	mat.normal_enabled = true
	mat.normal_texture = COAT_RELIEF
	mat.normal_scale = 1.0
	mat.roughness_texture = COAT_RELIEF
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3.ONE / metres
	mat.detail_enabled = false
	mat.detail_albedo = null
	mat.uv2_triplanar = false
	mat.uv2_world_triplanar = false
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


static func smooth(mat: StandardMaterial3D) -> void:
	if mat.normal_texture != _grain_normal or _grain_normal == null:
		return
	mat.normal_enabled = false
	mat.normal_texture = null
	mat.roughness_texture = null
	mat.uv1_triplanar = false
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3.ONE
	mat.detail_enabled = false
	mat.detail_albedo = null
	mat.uv2_triplanar = false
	mat.uv2_world_triplanar = false
	mat.uv2_scale = Vector3.ONE


static func enamel_wear(mat: StandardMaterial3D) -> void:
	if _wear == null:
		var mask := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
		var oxide := Image.create_empty(8, 8, false, Image.FORMAT_RGB8)
		oxide.fill(COPPER.lerp(RUST, 0.35).lerp(VERDIGRIS, 0.25))
		var noise := FastNoiseLite.new()
		noise.seed = 81
		noise.frequency = 0.13
		for y in 128:
			for x in 128:
				var amount := smoothstep(0.24, 0.42, noise.get_noise_2d(x, y)) * 0.42
				mask.set_pixel(x, y, Color(amount, amount, amount))
		mask.generate_mipmaps()
		oxide.generate_mipmaps()
		_wear = ImageTexture.create_from_image(mask)
		_oxide = ImageTexture.create_from_image(oxide)
	mat.detail_enabled = true
	mat.detail_albedo = _oxide
	mat.detail_mask = _wear
	mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX


static var _target_surfaces := {}
static var _target_clutter := {}

static func target_clutter_material(original: Material) -> ShaderMaterial:
	var key := original.get_instance_id()
	if _target_clutter.has(key):
		return _target_clutter[key]
	var mat := ShaderMaterial.new()
	mat.shader = load(SLOT_TABLE.row("clutter").shader) as Shader
	mat.set_shader_parameter("albedo", (original as StandardMaterial3D).albedo_color if original is StandardMaterial3D else Color.WHITE)
	mat.resource_name = original.resource_name
	_target_clutter[key] = mat
	return mat

static func target_surface_material(role: String, original: Material) -> ShaderMaterial:
	if is_slot_resource(original):
		return original as ShaderMaterial
	if role in SLOT_TABLE.SHIPPED_AS_SLOT:
		return slot_material(role) as ShaderMaterial
	var key := role + ":" + str(original.get_instance_id())
	if _target_surfaces.has(key):
		return _target_surfaces[key]
	var mat := ShaderMaterial.new()
	mat.shader = load(SLOT_TABLE.row(role).shader) as Shader
	if original is StandardMaterial3D:
		mat.set_shader_parameter("base_color", original.albedo_color)
		mat.set_shader_parameter("base_roughness", original.roughness)
		mat.set_shader_parameter("has_base_map", original.albedo_texture != null)
		if original.albedo_texture != null:
			mat.set_shader_parameter("base_map", original.albedo_texture)
	mat.resource_name = "target_" + role
	_target_surfaces[key] = mat
	return mat


static func is_slot_resource(original: Material) -> bool:
	for role in SLOT_TABLE.SLOTS:
		var row: Dictionary = SLOT_TABLE.SLOTS[role]
		if row.kind == "resource" and original.resource_path == row.path:
			return true
	return false
