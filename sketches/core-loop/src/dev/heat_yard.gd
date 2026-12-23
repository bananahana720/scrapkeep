extends Node3D
# A grey yard high above the first park to try heat in the real game: `agent-play.mjs start --ground heat`.
# Key 0 puts the ball back at the start of the lane it is in, 9 changes the lane, 8 the ground where a yard has several.
# Nothing here ships in a park.

const GRAIN := preload("res://assets/textures/pbr/nb3_w1_dam_concrete_normal.png")
const BallLamp := preload("res://src/presentation/ball_lamp.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")

const UP_M := 420.0
const GREY := Color(0.42, 0.42, 0.44)
const FIRE := Color(1.0, 0.52, 0.16)
const BLUE := Color(0.25, 0.5, 1.0)
const GLAZE := Color(0.45, 0.72, 0.62, 0.55)
const WATER := Color(0.35, 0.55, 0.8, 0.85)
const WAX := Color(0.78, 0.66, 0.40)
const CLAY := Color(0.55, 0.32, 0.22)

# Lanes run along +z. A deck is a smooth strip through [z, y] points at x, `wide` across.
# Lane 0 is the lesson, lane 1 the rhythm: fire, water, flight, five times. Lane 2 is blue fire and two ledges 21 m up.
const STARTS := [[Vector3(0, 23, 4), Vector3.BACK], [Vector3(200, 13, 4), Vector3.BACK], [Vector3(400, 13, 4), Vector3.BACK]]
const DECKS := [
	{"x": 0.0, "wide": 26.0, "line": [[0, 20], [22, 17], [44, 3], [62, 0], [122, 0]]},
	{"x": 0.0, "wide": 40.0, "line": [[122, -14], [170, -14], [196, -11], [226, 2], [240, 6]]},
	{"x": 0.0, "wide": 70.0, "line": [[150, 8], [262, 8]]},
	{"x": -26.0, "wide": 18.0, "line": [[306, 16], [372, 16]]},
	{"x": 0.0, "wide": 14.0, "line": [[318, 24], [372, 24]]},
	{"x": 0.0, "wide": 100.0, "line": [[262, -6], [380, -6], [420, 0], [440, 0]]},
	{"x": 0.0, "wide": 100.0, "line": [[440, 0], [470, 0]]},
	{"x": 0.0, "wide": 40.0, "line": [[440, -9], [600, -9]]},
	{"x": 0.0, "wide": 24.0, "line": [[494, 0], [640, 0]]},
	{"x": 200.0, "wide": 30.0, "line": [[0, 10], [20, 8], [40, 1], [56, 0], [640, 0]]},
	{"x": 400.0, "wide": 30.0, "line": [[0, 10], [20, 8], [40, 1], [56, 0], [126, 0]]},
	{"x": 400.0, "wide": 44.0, "line": [[126, 21], [232, 21]]},
	{"x": 400.0, "wide": 60.0, "line": [[232, 42], [330, 42]]},
]
const ROWS := [
	{"kind": "fire", "at": [0, 1, 78], "size": [22, 4, 16]},
	{"kind": "pool", "at": [0, 0, 112], "size": [26, 1.0, 12]},
	{"kind": "fire", "at": [0, 9, 192], "size": [60, 4, 14]},
	{"kind": "pool", "at": [-24, 8, 236], "size": [16, 1.0, 12]},
	{"kind": "pool", "at": [0, 8, 250], "size": [14, 1.0, 10]},
	{"kind": "pool", "at": [24, 8, 236], "size": [16, 1.0, 12]},
	{"kind": "melt", "at": [0, 11, 256], "size": [70, 6, 1.0], "back_s": 6.0, "form": "wax"},
	{"kind": "fire", "at": [0, -5, 400], "size": [100, 5, 14]},
	{"kind": "lamp", "at": [-14, 2, 430]}, {"kind": "lamp", "at": [14, 2, 430]},
	{"kind": "lamp", "at": [-14, 2, 460]}, {"kind": "lamp", "at": [14, 2, 460]},
	{"kind": "melt", "at": [0, -0.5, 476], "size": [24, 1, 12], "back_s": 6.0, "form": "glass"},
	{"kind": "melt", "at": [0, -0.5, 488], "size": [24, 1, 12], "back_s": 6.0, "form": "glass"},
	{"kind": "fuse", "id": "long", "points": [[9, -8, 500], [9, -8, 540], [-9, -8, 556], [-9, -8, 590]], "opens": "clay"},
	{"kind": "gate", "id": "clay", "at": [0, -4.5, 594], "size": [40, 9, 2]},
	{"kind": "fire", "at": [200, 1, 62], "size": [26, 4, 10]},
	{"kind": "pool", "at": [200, 0, 92], "size": [30, 1.0, 9]},
	{"kind": "fire", "at": [200, 1, 166], "size": [30, 4, 16]},
	{"kind": "pool", "at": [200, 0, 200], "size": [30, 1.0, 9]},
	{"kind": "fire", "at": [200, 1, 274], "size": [30, 4, 16]},
	{"kind": "pool", "at": [200, 0, 308], "size": [30, 1.0, 9]},
	{"kind": "fire", "at": [200, 1, 382], "size": [30, 4, 16]},
	{"kind": "pool", "at": [200, 0, 416], "size": [30, 1.0, 9]},
	{"kind": "fire", "at": [200, 1, 490], "size": [30, 4, 16]},
	{"kind": "pool", "at": [200, 0, 524], "size": [30, 1.0, 9]},
	{"kind": "fire", "at": [400, 1, 74], "size": [30, 4, 18], "top": 1.4},
	{"kind": "pool", "at": [400, 0, 103], "size": [30, 1.0, 9]},
	{"kind": "fire", "at": [400, 22, 180], "size": [44, 4, 18], "top": 1.4},
	{"kind": "pool", "at": [400, 21, 209], "size": [44, 1.0, 9]},
]

var game
var works: HeatWorks
var lane := 0
var starts: Array = STARTS
var facts: Array[String] = []
# One for each row, in its order. A row changes while it burns, so it cannot be a key.
var _views: Array[Node3D] = []
var _lamp: BallLamp
var _shell: MeshInstance3D
var _shell_look: ShaderMaterial
var _sparks: GPUParticles3D
var _trail: GPUParticles3D
var _lights: Array = []
var _sky: MeshInstance3D
var _was := {}
var _flight := {}
var _ready_in := 60
var _opened := false


func _physics_process(_delta: float) -> void:
	if works == null:
		if not _opened and game.flow != null and game.flow.in_stage() and game.player != null and not get_tree().paused:
			_ready_in -= 1
			if _ready_in <= 0:
				_open()
		return
	for key in [KEY_0, KEY_9, KEY_8]:
		var down := Input.is_physical_key_pressed(key)
		var fresh: bool = down and not _was.get(key, false)
		_was[key] = down
		if fresh:
			if key == KEY_8:
				_next_ground()
				return
			if key == KEY_9:
				lane = (lane + 1) % starts.size()
			place()
	if to_local(game.player.shown_position()).y < -60.0:
		place()
	_measure()


# What the last steam throw did, for the report line.
func _measure() -> void:
	if _flight.is_empty():
		return
	var at: Vector3 = to_local(game.player.shown_position())
	_flight.top = maxf(_flight.top, at.y)
	_flight.ticks += 1
	if _flight.ticks > 20 and game.player.state.grounded:
		facts.append("steam heat %.2f in %.0f out %.0f/%.0f: %.0f m far, %.0f m up, %.2f s" % [_flight.heat, _flight.speed,
			_flight.out, _flight.lift, Vector2(at.x - _flight.from.x, at.z - _flight.from.z).length(),
			_flight.top - _flight.from.y, _flight.ticks / 90.0])
		print("[heat] ", facts[-1])
		_flight = {}


func _open() -> void:
	_opened = true
	top_level = true
	global_position = game.player.shown_position() + Vector3.UP * UP_M
	game.ctx.calm = true
	# The park underneath sleeps: no goals, no events, no calls over the picture.
	game.world.set_physics_process(false)
	# Its crews would still aim at the ball from down there, and warn it of hits.
	for enemy in get_tree().get_nodes_in_group("enemy"):
		enemy.queue_free()
	game.hud.quiet(true)
	_build()
	_dress_ball()
	_night()
	place()


func _next_ground() -> void:
	pass


func _build() -> void:
	works = HeatWorks.new()
	add_child(works)
	var rows := _lay()
	# HeatWorks speaks world metres, the yard is only moved up.
	works.setup(game.player, rows.map(_lifted))
	for r in works.rows:
		_views.append(_view(r))
	works.thrown.connect(_on_steam)
	works.melted.connect(func(at, _size): _say("melted", at))
	works.burned.connect(func(at): _say("BURN", at))
	works.lit.connect(func(at): _say("lamp", at))
	works.fuse_lit.connect(func(id): _say("fuse " + id, Vector3.ZERO))
	works.opened.connect(func(id): _say("gate " + id, Vector3.ZERO))


# The one place a yard throws the ball.
func _throw(v: Vector3) -> void:
	game.player.set_velocity_now(v, "steam")


# The ground of this yard, and what stands on it.
func _lay() -> Array:
	for deck in DECKS:
		_deck(deck)
	return ROWS


func _say(what: String, at: Vector3) -> void:
	print("[heat] ", what, " ", to_local(at).round() if at != Vector3.ZERO else "")


func _on_steam(at: Vector3, heat: float, v: Vector3) -> void:
	_flight = {"from": to_local(at), "heat": heat, "speed": Vector2(game.player.state.velocity.x, game.player.state.velocity.z).length(), "out": Vector2(v.x, v.z).length(),
		"lift": v.y, "top": -INF, "ticks": 0}
	_throw(v)
	_puff(at, heat)


func place() -> void:
	works.reset()
	_flight = {}
	var way: Vector3 = starts[lane][1]
	game.player.reset_to(to_global(starts[lane][0]), way * 8.0)
	if game.camera != null:
		game.camera.yaw = atan2(-way.x, -way.z)
		game.camera.pitch = -0.16


func _lifted(row: Dictionary) -> Dictionary:
	var out := row.duplicate(true)
	if out.has("at"):
		out.at = _up(out.at)
	if out.has("points"):
		out.points = out.points.map(_up)
	return out


func _up(p: Array) -> Array:
	var at := to_global(Vector3(p[0], p[1], p[2]))
	return [at.x, at.y, at.z]


# One smooth strip per deck. Two solids that meet would trip a fast ball.
func _deck(row: Dictionary) -> void:
	var curve := Curve2D.new()
	var pts: Array = row.line
	for i in pts.size():
		var here := Vector2(pts[i][0], pts[i][1])
		var way := Vector2.ZERO
		if i > 0 and i < pts.size() - 1:
			way = (Vector2(pts[i + 1][0], pts[i + 1][1]) - Vector2(pts[i - 1][0], pts[i - 1][1])) / 6.0
		curve.add_point(here, -way, way)
	var line := curve.tessellate_even_length(5, 2.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: float = row.wide * 0.5
	for i in range(1, line.size()):
		var a: Vector3 = Vector3(row.x - half, line[i - 1].y, line[i - 1].x)
		var b: Vector3 = a + Vector3.RIGHT * float(row.wide)
		var c: Vector3 = Vector3(row.x - half, line[i].y, line[i].x)
		var d: Vector3 = c + Vector3.RIGHT * float(row.wide)
		for p in [a, b, c, b, d, c]:
			st.add_vertex(p)
	st.generate_normals()
	var mesh := st.commit()
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var solid := mesh.create_trimesh_shape()
	solid.backface_collision = true
	shape.shape = solid
	body.add_child(shape)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = _checker()
	body.add_child(view)
	add_child(body)


static func _checker() -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = "shader_type spatial;\nrender_mode cull_disabled;\nvarying vec3 w;\nvoid vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }\nvoid fragment() {\n\tvec2 c = floor(w.xz / 5.0);\n\tfloat k = mod(c.x + c.y, 2.0);\n\tALBEDO = mix(vec3(0.20), vec3(0.27), k);\n\tROUGHNESS = 0.9;\n}"
	return look


func _view(r: Dictionary) -> Node3D:
	if r.kind == "fuse":
		var holder := Node3D.new()
		for i in range(1, r.line.size()):
			var bit := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.35, 0.35, r.line[i - 1].distance_to(r.line[i]))
			bit.mesh = box
			bit.material_override = _paint(WAX, 0.3)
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
	view.material_override = _paint(paint, glow)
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


static func _paint(color: Color, glow: float) -> StandardMaterial3D:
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


static func _cloud(count: int, life: float, size: Vector2, color: Color, fade: Color) -> GPUParticles3D:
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


static func _flames(size: Vector3, blue: bool) -> GPUParticles3D:
	var out := _cloud(int(size.x * size.z * 0.5), 0.7, Vector2(1.6, 2.4), Color(0.35, 0.65, 1.0, 0.55) if blue else Color(1.0, 0.72, 0.3, 0.55), Color(0.2, 0.1, 0.9, 0.0) if blue else Color(0.9, 0.2, 0.05, 0.0))
	var way: ParticleProcessMaterial = out.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	way.emission_box_extents = Vector3(size.x * 0.5, 0.1, size.z * 0.5)
	way.direction = Vector3.UP
	way.spread = 12.0
	way.initial_velocity_min = 2.5
	way.initial_velocity_max = 6.0
	way.gravity = Vector3.ZERO
	return out


func _puff(at: Vector3, heat: float) -> void:
	var out := _cloud(70, 1.6, Vector2(5, 5), Color(0.95, 0.97, 1.0, 0.55), Color(0.8, 0.86, 0.95, 0.0))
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
	_sparks = _cloud(90, 0.8, Vector2(0.35, 0.35), Color(1.0, 0.8, 0.4, 1.0), Color(1.0, 0.25, 0.05, 0.0))
	var way: ParticleProcessMaterial = _sparks.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	way.emission_sphere_radius = 0.9
	way.spread = 180.0
	way.initial_velocity_max = 3.0
	way.gravity = Vector3(0, -6, 0)
	_sparks.local_coords = false
	add_child(_sparks)
	_sparks.top_level = true
	_trail = _cloud(80, 1.1, Vector2(2.6, 2.6), Color(0.95, 0.97, 1.0, 0.4), Color(0.8, 0.86, 0.95, 0.0))
	_trail.local_coords = false
	_trail.emitting = false
	add_child(_trail)
	_trail.top_level = true


# The colours a smith reads: dull red, orange, straw, white.
static func heat_colour(value: float) -> Color:
	var steps := [Color(0.35, 0.02, 0.0), Color(0.9, 0.18, 0.03), Color(1.0, 0.5, 0.12), Color(1.0, 0.86, 0.55)]
	var at := clampf(value, 0.0, 1.0) * (steps.size() - 1)
	var i := mini(int(at), steps.size() - 2)
	return steps[i].lerp(steps[i + 1], at - i).lerp(Color(0.55, 0.78, 1.0), clampf((value - 1.0) / 0.4, 0.0, 1.0))


# The park's own look comes back every frame, so the night is laid over it every frame, last.
func _night() -> void:
	process_priority = 1000
	_lights = game.find_children("*", "DirectionalLight3D", true, false)
	_sky = MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = game.camera.cam.far * 0.9
	dome.height = dome.radius * 2.0
	_sky.mesh = dome
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = "shader_type spatial;\nrender_mode unshaded, cull_front, fog_disabled, shadows_disabled;\nvarying vec3 d;\nfloat h(vec3 p) { return fract(sin(dot(p, vec3(12.9, 78.2, 37.7))) * 43758.5); }\nvoid vertex() { d = VERTEX; }\nvoid fragment() {\n\tvec3 n = normalize(d);\n\tvec3 c = floor(n * 90.0);\n\tfloat star = step(0.996, h(c)) * smoothstep(0.35, 0.0, length(fract(n * 90.0) - 0.5));\n\tALBEDO = mix(vec3(0.030, 0.034, 0.062), vec3(0.004, 0.007, 0.022), smoothstep(-0.05, 0.5, n.y)) + vec3(0.7, 0.75, 0.9) * star * smoothstep(0.0, 0.3, n.y);\n}"
	_sky.material_override = look
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sky)
	_sky.top_level = true


func _darken() -> void:
	for light in _lights:
		if is_instance_valid(light):
			light.light_energy = 0.34
			light.light_color = Color(0.55, 0.66, 1.0)
	var air: Environment = game.ctx.terrain.environment
	if air != null:
		air.ambient_light_color = Color(0.45, 0.55, 0.9)
		air.ambient_light_energy = 0.3
		air.background_energy_multiplier = 0.05
		air.fog_light_energy = 0.03
		air.background_mode = Environment.BG_COLOR
		air.background_color = Color(0.012, 0.02, 0.05)
		air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR


func _process(_delta: float) -> void:
	if works == null:
		return
	_darken()
	var at: Vector3 = game.player.shown_position()
	_sky.global_position = game.camera.cam.global_position
	var heat := works.glow.value
	var colour := heat_colour(heat)
	_lamp.show_at(at, heat, colour)
	_shell.global_position = at
	_shell_look.set_shader_parameter("hot", Color(colour, minf(1.0, heat)))
	_sparks.global_position = at
	_trail.global_position = at
	_trail.emitting = not _flight.is_empty() and _flight.ticks < 60
	_sparks.emitting = heat > HeatWorks.BallGlow.HOT
	for i in _views.size():
		var r: Dictionary = works.rows[i]
		var view := _views[i]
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
