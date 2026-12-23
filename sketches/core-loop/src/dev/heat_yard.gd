extends Node3D
# A grey yard high above the first park to try heat in the real game: `agent-play.mjs start --ground heat`.
# Key 0 puts the ball back at the start of the lane it is in, 9 changes the lane, 8 the ground where a yard has several.
# Nothing here ships in a park.

const HeatShow := preload("res://src/presentation/heat_show.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")

const UP_M := 420.0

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
var _heat: HeatShow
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
	_heat = HeatShow.new()
	add_child(_heat)
	_heat.setup(game.player, works)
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
	_heat.steam(at, heat)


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
	_sky.global_position = game.camera.cam.global_position
