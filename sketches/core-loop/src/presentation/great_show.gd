extends Node3D
# The view and sound of the great ball: skin, glow, knocks, dust, steam, shards, a second small ball and one light from above.
# All places are the world's. None of its lights follow the run's lamps.

const EventKinds := preload("res://src/core/event_kinds.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatRest := preload("res://src/world/great_rest.gd")
const GreatView := preload("res://src/presentation/great_view.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")

const DUST := Color(0.62, 0.52, 0.42, 0.34)
const STEAM := Color(0.95, 0.97, 1.0, 0.6)
const STEAM_GONE := Color(0.8, 0.86, 0.95, 0.0)
const BRONZE := Color(0.6, 0.4, 0.16)
# How far off its two knocks are felt, and how hard: the flat side coming down, and the edge.
const FELT_M := 170.0
const FELT := {"long": 0.34, "short": 0.16}
# Beyond this it sounds as if from here, only fainter, so its beat always tells where it is.
const HEARD_M := 55.0
const FAINTER_M := 45.0
# Its glow on the walls round it, and how much more once it has taken fire.
const GLOW_M := 120.0
const GLOW_HOT := 7.0
# How wide the light from above falls.
const DAY_ROUND_M := 19.0
const DAY := Color(0.86, 0.93, 1.0)
const DAY_S := 3.0
# The sound of the updraft: how loud, how long until it comes round again, and how dull.
const AIR_DB := -32.0
const AIR_S := 6.0
const AIR_RATE := 22050
const AIR_JOIN_S := 1.0
const AIR_DULL := 0.035
# An iron eye round each chain hole, in the colour of the hook's own line once a throw could reach it.
const EYE_M := 2.3
const EYE_THICK_M := 0.7
const EYE_OUT_M := 7.75
const EYE_LIT_M := Vector2(72.0, 82.0)
const GRIND_EVERY_S := 1.1
const GRIND_M := 90.0
# The second small ball is so many seconds behind the stone, between these distances.
const MATE_BEHIND_S := 1.3
const MATE_BEHIND_M := Vector2(11.0, 60.0)
const MATE_UP_M := 1.2

var player
var camera
var audio
# The second small ball.
var mate: OmniLight3D
var _daylight: SpotLight3D
var _shaft: MeshInstance3D
var _air := AudioStreamPlayer.new()
var _round: GreatBall
var _grind_in := 0.0
var _eyes: StandardMaterial3D
var _eyes_lit := false
var _shadow: Array[Decal] = []


func setup(player_ref, camera_ref, audio_ref) -> void:
	player = player_ref
	camera = camera_ref
	audio = audio_ref
	mate = _light(6.0, 26.0)
	add_child(mate)
	mate.top_level = true
	var dot := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	dot.mesh = mesh
	dot.material_override = HeatView.paint(HeatView.FIRE, 1.6)
	mate.add_child(dot)
	_open_roof()


# Everything of a stone that rolls its round, for as long as it rolls.
func follow(stone: GreatBall) -> void:
	_round = stone
	dress(stone.body())
	_eyes = HeatView.paint(HeatView.SOOT, 0.0)
	for side: float in [-1.0, 1.0]:
		stone.body().add_child(_eye(side))
	stone.knocked.connect(knock)


func _eye(side: float) -> MeshInstance3D:
	var hoop := TorusMesh.new()
	hoop.inner_radius = EYE_M
	hoop.outer_radius = EYE_M + EYE_THICK_M
	var out := MeshInstance3D.new()
	out.mesh = hoop
	out.material_override = _eyes
	out.rotation.z = PI * 0.5
	out.position.x = side * EYE_OUT_M
	return out


func _light_eyes() -> void:
	var lit := _round.centre().distance_to(player.shown_position()) < (EYE_LIT_M.y if _eyes_lit else EYE_LIT_M.x)
	if lit == _eyes_lit:
		return
	_eyes_lit = lit
	var hook: Color = EventKinds.line_color("latched_world")
	_eyes.albedo_color = hook if lit else HeatView.SOOT
	_eyes.emission_enabled = lit
	_eyes.emission = hook
	_eyes.emission_energy_multiplier = 1.0


func _process(delta: float) -> void:
	if _round == null:
		return
	var fast := maxf(_round.now.speed, 1.0)
	var gap := clampf(fast * MATE_BEHIND_S, MATE_BEHIND_M.x, MATE_BEHIND_M.y)
	mate.global_position = _round.to_global(_round.path.where(maxf(0.0, _round.clock - gap / fast)).at + Vector3.UP * MATE_UP_M)
	_light_eyes()
	_grind_in -= delta
	if _grind_in <= 0.0 and _round.centre().distance_to(player.shown_position()) < GRIND_M:
		_grind_in = GRIND_EVERY_S
		hear(_round.centre(), -4.0, clampf(0.5 + fast / 80.0, 0.5, 1.1), "rock_grind_dust_hiss")


# The same shadow runs before a loose stone as before one on its round. `soon` as in great_bout.gd, empty for none.
func shade(soon: Array[Dictionary]) -> void:
	if _shadow.is_empty() and not soon.is_empty():
		_shadow = GreatView.shadow_under(self)
	for patch in _shadow:
		patch.visible = not soon.is_empty()
	if not soon.is_empty():
		GreatView.lay_shadow(_shadow, soon)


# It went over something at `at`.
func flattened(at: Vector3) -> void:
	dust(at, 40, 12.0, Vector3.UP, 80.0)
	hear(at, 2.0, 1.0, "rockfall_boom")


# Puts the skin and its glow on a great ball. `look` changes them.
func dress(on: Node3D) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = _worn_ball()
	view.material_override = _stone_look()
	on.add_child(view)
	view.add_child(_light(2.2, GLOW_M))
	var hot := _light(0.0, GLOW_M)
	hot.name = "Hot"
	view.add_child(hot)
	return view


static func look(view: MeshInstance3D, bands: int, hot: bool, loose: bool) -> void:
	var skin: ShaderMaterial = view.material_override
	skin.set_shader_parameter("bands", bands)
	skin.set_shader_parameter("heat", 1.0 if hot else 0.0)
	skin.set_shader_parameter("loose", 1.0 if loose else 0.0)
	view.get_node("Hot").light_energy = GLOW_HOT if hot else 0.0


static func _light(energy: float, reach: float) -> OmniLight3D:
	var out := OmniLight3D.new()
	out.light_color = HeatView.FIRE
	out.light_energy = energy
	out.omni_range = reach
	return out


# A push in the bowl. `into` points from the ball to the stone.
func pushed_off(strength: float, on_beat: bool, steamed: bool, into: Vector3) -> void:
	var at: Vector3 = player.shown_position()
	camera.kick(into, 0.2 + 0.3 * strength)
	camera.shake(0.12 + 0.25 * strength, 0.35)
	dust(at + into, 20 + int(40 * strength), 9.0, -into, 60.0)
	hear(at, 4.0 * strength, 1.1 if on_beat else 0.85, "rockfall_boom")
	if steamed:
		_steam(at, -into, 30.0)
		hear(at, 5.0, 0.8, "steam_whistle_percussion_drop")


# A push that sends it up a turn. What steam there is goes back and down and is gone in a second.
func pushed_up(way: Vector3, steamed: bool) -> void:
	var at: Vector3 = player.shown_position()
	camera.kick(way, 0.5 if steamed else 0.25)
	camera.shake(0.4 if steamed else 0.2, 0.4)
	dust(at + way + Vector3.DOWN, 40, 8.0, -way, 50.0)
	hear(at, 2.0, 0.9, "rockfall_boom")
	if not steamed:
		return
	for from: Vector3 in [at, mate.global_position]:
		_steam(from, (-way + Vector3.DOWN * 0.35).normalized(), 24.0)
	hear(at, 5.0, 0.8, "steam_whistle_percussion_drop")


func ground_on(at: Vector3, way: Vector3, strength: float) -> void:
	camera.shake(0.05 + 0.2 * strength, 0.2)
	dust(at - way * 3.0 + Vector3.DOWN * GreatBall.RADIUS * 0.8, 8 + int(40 * strength), 4.0, -way, 70.0)
	hear(at, -6.0 + 8.0 * strength, 0.8, "rock_grind_dust_hiss")


func burst(at: Vector3, colour: Color) -> void:
	camera.shake(0.35, 0.5)
	cloud_from(at, 90, Vector2(6.0, 6.0), Color(colour, 0.6), Color(colour, 0.0), Vector3.UP, 80.0, Vector2(12.0, 30.0), 1.3)
	hear(at, 5.0, 0.8, "crater_crump_sub_boom")


func _steam(at: Vector3, way: Vector3, spread: float) -> void:
	cloud_from(at, 90, Vector2(3.5, 3.5), STEAM, STEAM_GONE, way, spread, Vector2(16.0, 34.0), 0.9)


# The light from above comes on over `at`.
func let_day_in(at: Vector3) -> void:
	_daylight.global_position = at + Vector3.UP * GreatRest.HOLE_UP_M
	_shaft.global_position = at + Vector3.UP * (GreatRest.HOLE_UP_M * 0.5 - GreatBall.RADIUS)
	create_tween().tween_method(_let_in, 0.0, 1.0, DAY_S)


func shut_day_out() -> void:
	_let_in(0.0)


func knock(kind: String, at: Vector3) -> void:
	var near := clampf(1.0 - at.distance_to(player.shown_position()) / FELT_M, 0.0, 1.0)
	var foot := at + Vector3.DOWN * GreatBall.RADIUS * 0.85
	if near > 0.0:
		camera.shake(FELT[kind] * near * near, 0.45 if kind == "long" else 0.25)
	if kind == "long":
		hear(at, 4.0, 0.7, "crater_crump_sub_boom")
		dust(foot, 60, 9.0, Vector3.UP, 85.0)
		# A column over the walls, warm from below: where it is, from anywhere.
		cloud_from(foot, 16, Vector2(11.0, 11.0), Color(0.75, 0.42, 0.2, 0.30), Color(0.4, 0.25, 0.2, 0.0), Vector3.UP, 9.0, Vector2(14.0, 34.0), 3.2)
	else:
		hear(at, 0.0, 0.8, "rockfall_boom")
		dust(foot, 20, 5.0, Vector3.UP, 80.0)


func hear(at: Vector3, db: float, pitch: float, sound: String) -> void:
	var here: Vector3 = player.shown_position()
	var far: float = maxf(0.0, at.distance_to(here) - HEARD_M)
	at = here + (at - here).limit_length(HEARD_M)
	db -= far / FAINTER_M
	if audio != null:
		audio.play_at("boss_phase_changed", at, db, pitch, "SFX", sound)


func dust(at: Vector3, count: int, speed: float, way: Vector3, spread: float) -> void:
	cloud_from(at, count, Vector2(4.0, 4.0), DUST, Color(DUST, 0.0), way, spread, Vector2(speed * 0.4, speed), 1.4)


# Pieces that fall and stay.
func shards(at: Vector3, count: int, colour: Color, size: Vector3) -> void:
	for i in count:
		var bit := RigidBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		bit.add_child(shape)
		var view := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		view.mesh = mesh
		view.material_override = HeatView.paint(colour, 0.15)
		bit.add_child(view)
		bit.mass = 0.2
		bit.collision_layer = 0
		add_child(bit)
		var out := Vector3(sin(TAU * i / count), 0.6, cos(TAU * i / count))
		bit.global_position = at + out * 4.0
		bit.linear_velocity = out * 14.0
		bit.angular_velocity = out * 5.0


# The cone of that light, and the dust in it.
func _open_roof() -> void:
	_daylight = SpotLight3D.new()
	_daylight.light_color = DAY
	_daylight.spot_range = GreatRest.HOLE_UP_M * 1.8
	_daylight.spot_angle = rad_to_deg(atan(DAY_ROUND_M / GreatRest.HOLE_UP_M))
	_daylight.spot_attenuation = 0.3
	_daylight.shadow_enabled = true
	_daylight.rotation.x = -PI * 0.5
	add_child(_daylight)
	_daylight.top_level = true
	_shaft = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = GreatRest.HOLE_M
	mesh.bottom_radius = DAY_ROUND_M
	mesh.height = GreatRest.HOLE_UP_M
	mesh.cap_top = false
	mesh.cap_bottom = false
	_shaft.mesh = mesh
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = "shader_type spatial;\nrender_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled;\nuniform float lit = 0.0;\nuniform vec3 day : source_color;\nvoid fragment() {\n\tfloat edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);\n\tALBEDO = day;\n\tALPHA = lit * edge * mix(0.34, 0.06, UV.y * 2.0);\n}"
	look.set_shader_parameter("day", DAY)
	_shaft.material_override = look
	add_child(_shaft)
	_shaft.top_level = true
	_air.stream = _moving_air()
	_air.bus = "SFX"
	add_child(_air)
	_let_in(0.0)


func _let_in(much: float) -> void:
	_daylight.light_energy = 14.0 * much
	_daylight.visible = much > 0.0
	_shaft.visible = much > 0.0
	_shaft.material_override.set_shader_parameter("lit", much)
	_air.volume_db = AIR_DB + linear_to_db(maxf(much, 0.001))
	if _air.playing != (much > 0.0):
		_air.playing = much > 0.0


# Dull noise that swells twice a round, its end laid over its beginning so that it never clicks.
static func _moving_air() -> AudioStreamWAV:
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	var count := int(AIR_S * AIR_RATE)
	var join := int(AIR_JOIN_S * AIR_RATE)
	var made := PackedFloat32Array()
	made.resize(count + join)
	var one := 0.0
	var two := 0.0
	for i in count + join:
		one += (dice.randf_range(-1.0, 1.0) - one) * AIR_DULL
		two += (one - two) * AIR_DULL * 2.0
		made[i] = two * 3.0 * (1.0 + 0.45 * sin(TAU * 2.0 * i / count))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var s := made[i] if i >= join else made[i] * sqrt(float(i) / join) + made[count + i] * sqrt(1.0 - float(i) / join)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = AIR_RATE
	out.loop_mode = AudioStreamWAV.LOOP_FORWARD
	out.loop_end = count
	out.data = data
	return out


func cloud_from(at: Vector3, count: int, size: Vector2, colour: Color, fade: Color, way: Vector3, spread: float, speed: Vector2, life: float) -> void:
	var out := HeatView.cloud(count, life, size, colour, fade)
	out.one_shot = true
	out.explosiveness = 0.95
	var how: ParticleProcessMaterial = out.process_material
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	how.emission_sphere_radius = 1.5
	how.direction = way
	how.spread = spread
	how.initial_velocity_min = speed.x
	how.initial_velocity_max = speed.y
	how.damping_min = speed.x
	how.damping_max = speed.y
	how.gravity = Vector3.ZERO
	add_child(out)
	out.top_level = true
	out.global_position = at
	out.emitting = true
	out.finished.connect(out.queue_free)


static func _worn_ball() -> ArrayMesh:
	var whole := SphereMesh.new()
	whole.radius = GreatBall.RADIUS
	whole.height = GreatBall.RADIUS * 2.0
	whole.radial_segments = 48
	whole.rings = 32
	var arrays := whole.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i].y = maxf(points[i].y, -(GreatBall.RADIUS - GreatBall.FLAT_M))
	arrays[Mesh.ARRAY_VERTEX] = points
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# Bands of worn bronze, so its turning can be seen, and the flat side bright from use.
static func _stone_look() -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = "shader_type spatial;\n#include \"res://assets/shaders/chase_clearance.gdshaderinc\"\nuniform float loose = 0.0;\nuniform float heat = 0.0;\nuniform float bands = 4.0;\nvarying vec3 p;\nvoid vertex() { p = VERTEX; }\nvoid fragment() {\n\tif (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }\n\tfloat band = step(abs(p.x), 1.2) * step(0.5, bands) + step(abs(p.x - 5.0), 0.5) * step(1.5, bands) + step(abs(p.x + 5.0), 0.5) * step(2.5, bands) + step(abs(p.z), 0.5) * 0.7 * step(3.5, bands);\n\tfloat worn = smoothstep(-6.7, -7.0, p.y);\n\tALBEDO = mix(mix(vec3(0.42, 0.38, 0.33), vec3(0.55, 0.36, 0.16), clamp(band, 0.0, 1.0)), vec3(0.85, 0.8, 0.7), worn);\n\tROUGHNESS = mix(0.85, 0.3, max(worn, clamp(band, 0.0, 1.0) * 0.8));\n\tEMISSION = vec3(0.5, 0.42, 0.3) * loose * clamp(band, 0.0, 1.0) + vec3(1.6, 0.5, 0.1) * heat;\n}"
	return look
