extends Node3D

# A matte 18% reflector turned towards the key, tipped up 20 degrees to catch
# high noon too. Compare the same face with and without direct sunlight.
const Look := preload("res://src/presentation/world_look.gd")
const Preset := preload("res://src/presentation/graphics_preset.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Parks := preload("res://src/core/park_defs.gd")
const GREY := 0.18
const INSET := Basis(Vector3(0.544815, 0.140417, 0.088810), Vector3(0.373787, 0.754138, 0.178872),
	Vector3(0.081398, 0.105445, 0.732318))
const OUTSET := Basis(Vector3(1.964887, -0.299313, -0.164353), Vector3(-0.855988, 1.326398, -0.238184),
	Vector3(-0.108899, -0.027085, 1.402537))

var env := Environment.new()
var sun := DirectionalLight3D.new()
var normal: Vector3


func _ready() -> void:
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	add_child(sun)
	Preset.bind(env, sun, get_viewport())


static func looks() -> Dictionary:
	var rows := {"camp": Look.CAMP}
	for world in Look.ROWS:
		rows[Look.row(world).name] = Look.row(world)
	for stage in Look.STAGE_TIME:
		var def := Parks.of(stage)
		var park := Look.stage_look(stage, def.world, def.map)
		rows[def.map] = park
		rows["legacy/" + park.time] = Look.stage_look(stage, def.world)
		add_districts(rows, park)
		if Worlds.park_proto_variants(def.world):
			for proto in Look.W2_PROTO_VARIANTS:
				rows[proto + "/" + def.map] = Look.stage_look_proto(stage, def.world, def.map, {}, proto)
	for time in Look.NIGHT_ROWS:
		rows[time] = Look.stage_look(0, 4, "", {"time_of_day": time})
	for id in Look.LOOK_ROWS:
		rows[id] = Look.stage_look(1, 1, Parks.of(1).map, {}, id)
		add_districts(rows, rows[id], id + "/")
	for id in Look.ARENAS.keys() + Look.DAYLIT_ARENAS.keys():
		rows[id] = Look.arena_look(id)
	rows["title"] = Look.TITLE
	return rows


static func add_districts(rows: Dictionary, base: Dictionary, prefix := "") -> void:
	for district in Look.DISTRICT_GRADES:
		if Look.DISTRICT_GRADES[district].time == base.time:
			rows[prefix + district] = Look.district_look(base, district)


func apply(look: Dictionary) -> void:
	if look.has("fill_rotation"):
		# The title has a separate viewport, with its own key and fill.
		Preset.clear_lighting(env, "world")
		env.ambient_light_color = look.ambient
		env.ambient_light_energy = look.energy
		env.tonemap_exposure = look.exposure
		env.tonemap_agx_contrast = look.contrast
		env.adjustment_contrast = 1.0
		env.adjustment_saturation = look.get("saturation", 1.38) # Earlier title stages set this directly.
		sun.rotation_degrees = look.sun_rotation
		sun.light_color = look.sun_color
		sun.light_energy = look.sun_energy
		$SkyFill.rotation_degrees = look.fill_rotation
		$SkyFill.light_color = look.fill_color
		$SkyFill.light_energy = look.fill
		for light in sun.get_children():
			light.visible = false
	else:
		Preset.enter_world(self, env, look)
	normal = Basis.from_euler(Vector3(deg_to_rad(-20), sun.rotation.y, 0)).z


# SDR AgX, Godot 4.7 renderer_rd/shaders/effects/tonemap.glsl and
# storage/environment_storage.cpp. The toe and shoulder meet at middle grey.
func curve(x: float) -> float:
	var contrast := env.tonemap_agx_contrast
	if x < GREY:
		var t := pow(x / GREY, contrast)
		return t / (t + 1.0 / GREY - 1.0)
	var s := x - GREY
	var w := pow(env.tonemap_agx_white - GREY, 2.0) * contrast
	return minf(1.0, GREY + contrast * (1 - GREY) * s * (1 + s / w) / (1 + contrast * s))


func display(irradiance: Color) -> Color:
	var x := INSET * Vector3(irradiance.r, irradiance.g, irradiance.b) * GREY * env.tonemap_exposure
	var y := OUTSET * Vector3(curve(x.x), curve(x.y), curve(x.z))
	var c := Color(y.x, y.y, y.z)
	if not env.adjustment_enabled:
		return c.linear_to_srgb().clamp()
	c = (c * env.adjustment_brightness).linear_to_srgb()
	c = Color(0.5, 0.5, 0.5).lerp(c, env.adjustment_contrast)
	var grey := (c.r + c.g + c.b) / 3
	return Color(grey, grey, grey).lerp(c, env.adjustment_saturation).clamp()


func predict(facing := Vector3.ZERO) -> Dictionary:
	var n := normal if facing == Vector3.ZERO else facing
	var shade := env.ambient_light_color.srgb_to_linear() * env.ambient_light_energy
	var key := Color.BLACK
	for light: DirectionalLight3D in find_children("*", "DirectionalLight3D", true, false):
		if not light.is_visible_in_tree():
			continue
		var incident := light.light_color.srgb_to_linear() * light.light_energy * maxf(n.dot(light.global_basis.z), 0)
		if light == sun:
			key = incident
		else:
			shade += incident
	return measure(display(shade), display(shade + key))


static func measure(shade: Color, lit: Color) -> Dictionary:
	var y := shade.srgb_to_linear().get_luminance()
	return {"shade": Color(y, y, y).linear_to_srgb().r * 255, "shade_y": y,
		"sun_y": lit.srgb_to_linear().get_luminance(), "ratio": lit.srgb_to_linear().get_luminance() / maxf(0.000001, y)}
