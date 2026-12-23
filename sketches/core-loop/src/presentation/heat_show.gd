extends Node3D
# What heat looks like: the fires, pools and hot things of a HeatWorks, the ball that glows from them, and its steam.
# Fires, embers and a hot ball burn as they burn and never follow the run's lamps.

const GRAIN := preload("res://assets/textures/pbr/nb3_w1_dam_concrete_normal.png")
const BallLamp := preload("res://src/presentation/ball_lamp.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")

const GREY := Color(0.42, 0.42, 0.44)
const FIRE := Color(1.0, 0.52, 0.16)
const BLUE := Color(0.25, 0.5, 1.0)
const GLAZE := Color(0.45, 0.72, 0.62, 0.55)
const WATER := Color(0.35, 0.55, 0.8, 0.85)
const WAX := Color(0.78, 0.66, 0.40)
const CLAY := Color(0.55, 0.32, 0.22)
# How long a thrown ball draws steam behind it.
const TRAIL_S := 0.67

var ball
var works: HeatWorks
var _views := {}
var _lamp: BallLamp
var _shell: MeshInstance3D
var _shell_look: ShaderMaterial
var _sparks: GPUParticles3D
var _trail: GPUParticles3D
var _trail_s := 0.0


func setup(ball_ref, works_ref: HeatWorks) -> void:
	ball = ball_ref
	works = works_ref
	for r in works.rows:
		_views[r] = _view(r)
	_dress_ball()


# The water threw the ball at `at`.
func steam(at: Vector3, heat: float) -> void:
	_trail_s = TRAIL_S
	_puff(at, heat)


func _process(delta: float) -> void:
	if works == null:
		return
	var at: Vector3 = ball.shown_position()
	var heat := works.glow.value
	var colour := heat_colour(heat)
	_lamp.show_at(at, heat, colour)
	_shell.global_position = at
	_shell_look.set_shader_parameter("hot", Color(colour, minf(1.0, heat)))
	_sparks.global_position = at
	_trail.global_position = at
	_trail_s = maxf(0.0, _trail_s - delta)
	_trail.emitting = _trail_s > 0.0
	_sparks.emitting = heat > HeatWorks.BallGlow.HOT
	for r in _views:
		_show(r, _views[r])


func _show(r: Dictionary, view: Node3D) -> void:
	match r.kind:
		"melt", "gate":
			view.visible = not r.open
		"lamp":
			view.get_node("Spark").visible = r.open
		"fuse":
			var spark := HeatWorks.spark(r)
			var light: Node3D = view.get_node("Spark")
			light.visible = spark.is_finite()
			if light.visible:
				light.global_position = spark


func _view(r: Dictionary) -> Node3D:
	if r.kind == "fuse":
		var holder := Node3D.new()
		for i in range(1, r.line.size()):
			var bit := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.35, 0.35, r.line[i - 1].distance_to(r.line[i]))
			bit.mesh = box
			bit.material_override = paint(WAX, 0.3)
			holder.add_child(bit)
			bit.top_level = true
			bit.look_at_from_position((r.line[i - 1] + r.line[i]) * 0.5, r.line[i])
		add_child(holder)
		var light := OmniLight3D.new()
		light.light_color = FIRE
		light.omni_range = 18.0
		light.light_energy = 6.0
		light.name = "Spark"
		light.top_level = true
		light.visible = false
		holder.add_child(light)
		return holder
	var view := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = r.size
	if r.kind == "draught":
		view.visible = false
	var paint := GREY
	var glow := 0.0
	match r.kind:
		"fire":
			mesh.size.y = 0.12
			paint = BLUE if r.row.has("top") else FIRE
			glow = 1.6
		"pool":
			mesh.size.y = 0.1
			paint = WATER
			glow = 0.25
		"melt":
			paint = GLAZE if r.row.get("form", "") == "glass" else WAX
			glow = 0.12
		"gate":
			paint = CLAY
		"lamp":
			mesh.size = Vector3(1.2, 3.5, 1.2)
			paint = CLAY
	view.mesh = mesh
	view.material_override = paint(paint, glow)
	view.top_level = true
	add_child(view)
	view.global_transform = r.frame
	if r.kind == "fire":
		view.global_position.y -= 0.95
		view.add_child(_flames(r.size, r.row.has("top")))
		var light := OmniLight3D.new()
		light.light_color = paint
		light.light_energy = 3.0
		light.omni_range = 34.0
		light.position.y = 5.0
		view.add_child(light)
	elif r.kind == "pool":
		view.global_position.y += 0.08
	elif r.kind == "lamp":
		var light := OmniLight3D.new()
		light.name = "Spark"
		light.light_color = FIRE
		light.light_energy = 5.0
		light.omni_range = 26.0
		light.position.y = 3.5
		light.visible = false
		view.add_child(light)
	return view


func _dress_ball() -> void:
	_lamp = BallLamp.new()
	add_child(_lamp)
	_shell = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 1.07
	ball.height = 2.14
	_shell.mesh = ball
	# Bright at the rim, clear in the middle: the pilot stays in sight.
	_shell_look = ShaderMaterial.new()
	_shell_look.shader = Shader.new()
	_shell_look.shader.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never;\nuniform vec4 hot : source_color;\nvoid fragment() {\n\tfloat rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);\n\tALBEDO = hot.rgb * hot.a * (0.10 + 0.90 * rim);\n}"
	_shell.material_override = _shell_look
	add_child(_shell)
	_shell.top_level = true
	_sparks = cloud(90, 0.8, Vector2(0.35, 0.35), Color(1.0, 0.8, 0.4, 1.0), Color(1.0, 0.25, 0.05, 0.0))
	var way: ParticleProcessMaterial = _sparks.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	way.emission_sphere_radius = 0.9
	way.spread = 180.0
	way.initial_velocity_max = 3.0
	way.gravity = Vector3(0, -6, 0)
	_sparks.local_coords = false
	add_child(_sparks)
	_sparks.top_level = true
	_trail = cloud(80, 1.1, Vector2(2.6, 2.6), Color(0.95, 0.97, 1.0, 0.4), Color(0.8, 0.86, 0.95, 0.0))
	_trail.local_coords = false
	_trail.emitting = false
	add_child(_trail)
	_trail.top_level = true


func _puff(at: Vector3, heat: float) -> void:
	var out := cloud(70, 1.6, Vector2(5, 5), Color(0.95, 0.97, 1.0, 0.55), Color(0.8, 0.86, 0.95, 0.0))
	out.one_shot = true
	out.explosiveness = 0.94
	var way: ParticleProcessMaterial = out.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	way.emission_sphere_radius = 1.5
	way.direction = Vector3.UP
	way.spread = 62.0
	way.initial_velocity_min = 5.0 + 6.0 * heat
	way.initial_velocity_max = 10.0 + 18.0 * heat
	way.damping_min = 8.0
	way.damping_max = 14.0
	way.gravity = Vector3(0, 2, 0)
	add_child(out)
	out.top_level = true
	out.global_position = at
	out.emitting = true
	out.finished.connect(out.queue_free)


# The colours a smith reads: dull red, orange, straw, white.
static func heat_colour(value: float) -> Color:
	var steps := [Color(0.35, 0.02, 0.0), Color(0.9, 0.18, 0.03), Color(1.0, 0.5, 0.12), Color(1.0, 0.86, 0.55)]
	var at := clampf(value, 0.0, 1.0) * (steps.size() - 1)
	var i := mini(int(at), steps.size() - 2)
	return steps[i].lerp(steps[i + 1], at - i).lerp(Color(0.55, 0.78, 1.0), clampf((value - 1.0) / 0.4, 0.0, 1.0))


static func _flames(size: Vector3, blue: bool) -> GPUParticles3D:
	var out := cloud(int(size.x * size.z * 0.5), 0.7, Vector2(1.6, 2.4), Color(0.35, 0.65, 1.0, 0.55) if blue else Color(1.0, 0.72, 0.3, 0.55), Color(0.2, 0.1, 0.9, 0.0) if blue else Color(0.9, 0.2, 0.05, 0.0))
	var way: ParticleProcessMaterial = out.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	way.emission_box_extents = Vector3(size.x * 0.5, 0.1, size.z * 0.5)
	way.direction = Vector3.UP
	way.spread = 12.0
	way.initial_velocity_min = 2.5
	way.initial_velocity_max = 6.0
	way.gravity = Vector3.ZERO
	return out


static func paint(color: Color, glow: float) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	look.roughness = 0.5
	look.normal_enabled = true
	look.normal_texture = GRAIN
	look.uv1_triplanar = true
	look.uv1_scale = Vector3.ONE * 0.25
	if color.a < 1.0:
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow > 0.0:
		look.emission_enabled = true
		look.emission = Color(color, 1.0) * glow
	return look


static func cloud(count: int, life: float, size: Vector2, color: Color, fade: Color) -> GPUParticles3D:
	var out := GPUParticles3D.new()
	out.amount = count
	out.lifetime = life
	var quad := QuadMesh.new()
	quad.size = size
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	soft.gradient = ramp
	look.albedo_texture = soft
	# Thin close to the eye, so that no cloud ever covers the picture.
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = 5.0
	look.distance_fade_max_distance = 26.0
	quad.material = look
	out.draw_pass_1 = quad
	var way := ParticleProcessMaterial.new()
	var tint := Gradient.new()
	tint.colors = PackedColorArray([color, fade])
	var texture := GradientTexture1D.new()
	texture.gradient = tint
	way.color_ramp = texture
	out.process_material = way
	return out
