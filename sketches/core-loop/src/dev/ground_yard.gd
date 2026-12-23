extends "res://src/dev/heat_yard.gd"
# Drives a park's ground before it is a park: `agent-play.mjs start --ground <name>` lays the heights (801 x 801, 2 m apart)
# and what stands on them (<name>.json) in the sky above the first park. "round" and "climb" are kept in dev/grounds, packed;
# others may lie as plain floats in artifacts/local/grounds. Key 8 goes on to the next ground, key 7 to the next phase of a fight,
# key 5 to the end of the climb.

const GreatBall := preload("res://src/world/great_ball.gd")
const GreatClimb := preload("res://src/world/great_climb.gd")
const GreatRest := preload("res://src/world/great_rest.gd")
const GreatBout := preload("res://src/world/great_bout.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const KEPT := "res://src/dev/grounds/"
const LOOSE := "res://../../artifacts/local/grounds/"
const N := 801
const STEP := 2.0
const HALF := 800.0
const TILE := 80
const DUST := Color(0.62, 0.52, 0.42, 0.34)
# How far off its two knocks are felt, and how hard: the flat side coming down, and the edge.
const FELT_M := 170.0
const FELT := {"long": 0.34, "short": 0.16}
const GRIND_EVERY_S := 1.1
# Beyond this it sounds as if from here, only fainter, so its beat always tells where it is.
const HEARD_M := 55.0
const FAINTER_M := 45.0
const UNDER_M := 3.0
# Its glow on the walls round it.
const GLOW_M := 120.0
# From the start of the way in to the crossing, less a moment, so that it is seen coming.
const CROSS_S := 8.1

# Half the way between two posts, from middle to middle.
const GATE_HALF := 9.5
# How wide the light from the hole falls.
const DAY_ROUND_M := 19.0
const DAY := Color(0.86, 0.93, 1.0)
var land := PackedFloat32Array()
var stone
var climb
var _posts: Array[StaticBody3D] = []
var _end := GreatRest.new()
var _daylight: SpotLight3D
var _shaft: MeshInstance3D
# Seconds since the hole threw the second small ball up, or below 0.
var _mate_up := -1.0
var _mate_v := Vector3.ZERO
var climb_turns := 0
var bout
var _phase := 0
var _ring_view: MeshInstance3D
var _mouth_views := []
var _glow_light: OmniLight3D
var _stone_view: MeshInstance3D
var _follower: OmniLight3D
var _grind_in := 0.0
var _rides := []


func height(x: float, z: float) -> float:
	var i := clampf((x + HALF) / STEP, 0.0, N - 1.001)
	var j := clampf((z + HALF) / STEP, 0.0, N - 1.001)
	var a := int(i)
	var b := int(j)
	return lerpf(lerpf(land[b * N + a], land[b * N + a + 1], i - a), lerpf(land[(b + 1) * N + a], land[(b + 1) * N + a + 1], i - a), j - b)


func _lay() -> Array:
	var kept := FileAccess.file_exists(KEPT + String(name) + ".heights")
	var base := (KEPT if kept else ProjectSettings.globalize_path("res://").path_join(LOOSE.trim_prefix("res://"))) + String(name)
	land = _unpack(FileAccess.get_file_as_bytes(base + ".heights")) if kept else FileAccess.get_file_as_bytes(base + ".f32").to_float32_array()
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	global_position = Vector3(0, UP_M + 260.0, 0)
	print("[heat] ground ", name)
	for z in range(0, N - 1, TILE):
		for x in range(0, N - 1, TILE):
			_tile(x, z)
	return _stand(plan)


# What stands and rolls on the ground, from its plan.
func _stand(plan: Dictionary) -> Array:
	starts = []
	_rides = []
	for id in plan.lines:
		_rides.append(plan.lines[id].get("ride", []))
		var a: Array = plan.lines[id].pts[0]
		var b: Array = plan.lines[id].pts[1]
		var way := Vector3(b[0] - a[0], 0, b[1] - a[1]).normalized()
		starts.append([Vector3(a[0], height(a[0], a[1]) + 1.3, a[1]), way])
	var rows := []
	for f in plan.fires:
		var row := {"kind": "fire", "at": [f.x, f.y + 1.0, f.z], "size": [f.w, 4.0, f.l]}
		if f.kind == "blue":
			row["top"] = 1.4
		rows.append(row)
	for f in plan.pools:
		rows.append({"kind": "pool", "at": [f.x, f.y, f.z], "size": [f.w, 1.0, f.l]})
	for f in plan.get("glass", []):
		rows.append({"kind": "melt", "form": "glass", "at": [f.x, f.y, f.z], "size": [f.w, 1.2, f.l], "yaw_deg": f.yaw, "back_s": 6.0})
	for f in plan.get("draughts", []):
		rows.append({"kind": "draught", "at": [f.x, f.y, f.z], "size": [f.w, f.h, f.l], "yaw_deg": f.yaw, "push": f.push})
	if plan.has("round"):
		_roll(plan.round)
	if plan.has("climb"):
		_heave(plan.climb, int(plan.climb_turns))
	if plan.has("bout"):
		_fight(plan.bout)
	return rows


# Centimetres, kept as the change of the change from one point to the next: low bytes first, then high bytes.
static func _unpack(packed: PackedByteArray) -> PackedFloat32Array:
	var count := N * N
	var raw := packed.decompress(count * 2, FileAccess.COMPRESSION_DEFLATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var above := PackedInt32Array()
	above.resize(N)
	for j in N:
		var here := 0
		for i in N:
			var k := j * N + i
			var step := raw[k] | (raw[count + k] << 8)
			above[i] += step - 65536 if step > 32767 else step
			here += above[i]
			out[k] = here * 0.01
	return out


static func _all_grounds() -> Array:
	var out := []
	for file in DirAccess.get_files_at(KEPT) + DirAccess.get_files_at(ProjectSettings.globalize_path("res://").path_join(LOOSE.trim_prefix("res://"))):
		if file.get_extension() in ["heights", "f32"] and file.get_basename() not in out:
			out.append(file.get_basename())
	return out


func _next_ground() -> void:
	var all := _all_grounds()
	var at := (all.find(String(name)) + 1) % all.size()
	for child in get_children():
		if child not in [_lamp, _shell, _sparks, _trail, _sky]:
			child.queue_free()
	works = null
	stone = null
	climb = null
	bout = null
	_phase = 0
	_mouth_views = []
	lane = 0
	_views = {}
	name = all[at]
	await get_tree().process_frame
	_build()
	place()


func _tile(x0: int, z0: int) -> void:
	var data := PackedFloat32Array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in TILE + 1:
		for i in TILE + 1:
			var y := land[(z0 + j) * N + x0 + i]
			data.append(y)
			st.add_vertex(Vector3((x0 + i) * STEP - HALF, y, (z0 + j) * STEP - HALF))
	for j in TILE:
		for i in TILE:
			var a := j * (TILE + 1) + i
			for k in [a, a + 1, a + TILE + 1, a + 1, a + TILE + 2, a + TILE + 1]:
				st.add_index(k)
	st.generate_normals()
	var view := MeshInstance3D.new()
	view.mesh = st.commit()
	view.material_override = _clay()
	add_child(view)
	var shape := HeightMapShape3D.new()
	shape.map_width = TILE + 1
	shape.map_depth = TILE + 1
	shape.map_data = data
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.scale = Vector3(STEP, 1.0, STEP)
	holder.position = Vector3((x0 + TILE * 0.5) * STEP - HALF, 0, (z0 + TILE * 0.5) * STEP - HALF)
	var body := StaticBody3D.new()
	body.add_child(holder)
	add_child(body)


# Flat ground pale, steep ground dark, one fine line every 10 m of height.
static func _clay() -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = "shader_type spatial;\nvarying vec3 w;\nvarying float up;\nvoid vertex() { w = VERTEX; up = NORMAL.y; }\nvoid fragment() {\n\tvec2 c = floor(w.xz / 5.0);\n\tfloat k = mod(c.x + c.y, 2.0);\n\tvec3 flat_look = mix(vec3(0.42, 0.41, 0.40), vec3(0.48, 0.47, 0.45), k);\n\tvec3 steep = vec3(0.20, 0.15, 0.13);\n\tALBEDO = mix(steep, flat_look, smoothstep(0.80, 0.95, up));\n\tfloat l = abs(fract(w.y / 10.0 - 0.5) - 0.5) / max(fwidth(w.y / 10.0), 0.0001);\n\tALBEDO *= mix(0.6, 1.0, clamp(l, 0.0, 1.0));\n\tROUGHNESS = 0.9;\n}"
	return look


func _roll(rows: Array) -> void:
	stone = GreatBall.new()
	add_child(stone)
	# It passes the crossing just before a ball that comes straight down the way in.
	stone.setup(game.player, rows.map(func(q): return [q[0], q[2], q[1], q[3]]))
	stone.struck.connect(func(v):
		print("[heat] STRUCK at ", to_local(game.player.shown_position()).round())
		_throw(v))
	stone.knocked.connect(_knock)
	stone.body().let_go.connect(_slung)
	_dress_stone(stone.body())


func _slung(v: Vector3) -> void:
	print("[heat] LET GO %.0f on, %.0f up" % [Vector2(v.x, v.z).length(), v.y])
	_throw(v)


func _dress_stone(on: Node3D) -> void:
	_stone_view = MeshInstance3D.new()
	_stone_view.mesh = _worn_ball()
	_stone_view.material_override = _stone_look()
	on.add_child(_stone_view)
	on.add_child(_light(2.2, GLOW_M))
	_follower = _light(6.0, 26.0)
	add_child(_follower)
	var dot := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	dot.mesh = mesh
	mesh.radius = 1.0
	mesh.height = 2.0
	dot.material_override = _paint(FIRE, 1.6)
	_follower.add_child(dot)


static func _light(energy: float, reach: float) -> OmniLight3D:
	var out := OmniLight3D.new()
	out.light_color = FIRE
	out.light_energy = energy
	out.omni_range = reach
	return out


func _heave(rows: Array, turns: int) -> void:
	climb = GreatClimb.new()
	add_child(climb)
	climb_turns = turns
	climb.setup(game.player, rows, turns, height)
	climb.glow = works.glow if works != null else null
	climb.pushed.connect(_pushed)
	climb.shoved.connect(_shoved)
	climb.arrived.connect(func(): print("[heat] HOME"))
	climb.rested.connect(func(): _end.begin(climb.centre() + Vector3.DOWN * (GreatBall.RADIUS - GreatBall.FLAT_M)))
	_open_roof()
	_end.daylight.connect(_day)
	_end.drew_breath.connect(func():
		print("[heat] BREATH")
		_hear(to_global(climb.centre()), 3.0, 0.5, "steam_whistle_percussion_drop"))
	_end.thrown.connect(func(v):
		print("[heat] THROWN UP")
		_mate_up = 0.0
		_mate_v = Vector3.UP * GreatRest.UP
		_throw(v))
	_end.gone_up.connect(func(): print("[heat] THROUGH THE HOLE %.0f m off its middle" % Vector2(game.player.shown_position().x - climb.centre().x - global_position.x, game.player.shown_position().z - climb.centre().z - global_position.z).length()))
	climb.knocked.connect(func(kind, at): _knock(kind, to_global(at)))
	climb.body().let_go.connect(_slung)
	_dress_stone(climb.body())


# The bowl before the climb. The climb's own ball sleeps until this one has come down at its foot.
func _fight(plan: Dictionary) -> void:
	var climb_view := _stone_view
	bout = GreatBout.new()
	add_child(bout)
	bout.setup(game.player, plan, height)
	bout.glow = works.glow if works != null else null
	bout.knocked.connect(func(kind, at): _knock(kind, to_global(at)))
	bout.struck.connect(func(v):
		print("[heat] STRUCK at ", to_local(game.player.shown_position()).round())
		_throw(v))
	bout.pushed.connect(_bout_pushed)
	bout.opened.connect(_mouth_open)
	bout.kindled.connect(func(at): _burst(to_global(at), FIRE, "HOT"))
	bout.thrown.connect(func(at): _burst(to_global(at), Color(0.95, 0.97, 1.0), "UP"))
	bout.landed.connect(_landed)
	bout.barred.connect(func(at): _burst(to_global(at), CLAY, "BARRED"))
	for gate in plan.get("gates", []):
		var side := Vector3(gate[1], 0, -gate[0]).normalized() * GATE_HALF
		for s: float in [-1.0, 1.0]:
			_posts.append(_post(Vector3(gate[0], 0, gate[1]) + side * s))
	bout.band_burst.connect(_band)
	bout.body().let_go.connect(_slung)
	_dress_stone(bout.body())
	bout.set_meta("view", _stone_view)
	_glow_light = _light(0.0, GLOW_M)
	bout.body().add_child(_glow_light)
	_stone_view = climb_view
	_ring_view = MeshInstance3D.new()
	_ring_view.mesh = _ring_mesh(float(plan.ring))
	_ring_view.material_override = _paint(Color(0.95, 0.66, 0.28), 1.1)
	add_child(_ring_view)
	for mouth in plan.mouths:
		var door := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 11.0
		disc.bottom_radius = 11.0
		disc.height = 3.0
		door.mesh = disc
		door.material_override = _paint(CLAY, 0.25)
		add_child(door)
		var at := Vector3(mouth[0], height(mouth[0], mouth[1]) + 9.0, mouth[1]) * Vector3(1.05, 1.0, 1.05)
		door.look_at_from_position(to_global(at), to_global(Vector3(0, at.y, 0)))
		door.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		_mouth_views.append(door)


func _from_the_foot(turns := climb_turns) -> void:
	_end.reset()
	_mate_up = -1.0
	_follower.visible = true
	_let_in(0.0)
	climb.reset(turns)


# Key 5: the stone has just come over the top and the player is right behind it.
func _to_the_end() -> void:
	if bout != null:
		_start_phase(GreatBout.THROWN)
	_from_the_foot(0)
	var way: Vector3 = climb.way()
	var at: Vector3 = climb.centre() - way * 15.0
	at.y = height(at.x, at.z) + Tuning.RADIUS + 0.1
	game.player.reset_to(to_global(at), way * 6.0)
	game.camera.yaw = atan2(-way.x, -way.z)


# The second small ball goes up beside the first, a moment later, and is gone when it is through the hole.
func _raise_mate(delta: float) -> void:
	if _mate_up < 0.0 or not _follower.visible:
		return
	_mate_up += delta
	if _mate_up < 0.15:
		return
	var beside: Vector3 = (climb.mate - climb.centre()).normalized() * 3.0
	_mate_v += (_end.rise(_follower.position - beside, _mate_v) + Vector3.DOWN * GreatRest.GRAVITY) * delta
	_follower.position += _mate_v * delta
	_follower.visible = not _end.through(_follower.position)


# A round of daylight from the hole above, and the dust that shows it.
func _open_roof() -> void:
	_daylight = SpotLight3D.new()
	_daylight.light_color = DAY
	_daylight.spot_range = GreatRest.HOLE_UP_M * 1.8
	_daylight.spot_angle = rad_to_deg(atan(DAY_ROUND_M / GreatRest.HOLE_UP_M))
	_daylight.spot_attenuation = 0.3
	_daylight.shadow_enabled = true
	_daylight.rotation.x = -PI * 0.5
	add_child(_daylight)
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
	_let_in(0.0)


func _let_in(much: float) -> void:
	_daylight.light_energy = 14.0 * much
	_shaft.visible = much > 0.0
	_shaft.material_override.set_shader_parameter("lit", much)


func _day() -> void:
	print("[heat] DAYLIGHT")
	_daylight.position = climb.centre() + Vector3.UP * GreatRest.HOLE_UP_M
	_shaft.position = climb.centre() + Vector3.UP * (GreatRest.HOLE_UP_M * 0.5 - GreatBall.RADIUS)
	create_tween().tween_method(_let_in, 0.0, 1.0, 3.0)
	game.ctx.events.moment_seen.emit("radio_back", {})


# One of the two posts of a way: a ball goes through between them, the stone does not.
func _post(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 2.2
	shape.height = 24.0
	holder.shape = shape
	body.add_child(holder)
	var view := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.8
	mesh.bottom_radius = 2.2
	mesh.height = 24.0
	view.mesh = mesh
	view.material_override = _paint(Color(0.62, 0.58, 0.52), 0.12)
	body.add_child(view)
	add_child(body)
	body.position = Vector3(at.x, height(at.x, at.z) + 8.0, at.z)
	return body


# The worn ring on the floor, so the ball beside it says how far it is off.
func _ring_mesh(ring: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 181:
		var out := Vector3(sin(TAU * i / 180.0), 0.0, cos(TAU * i / 180.0))
		for r in [ring - 2.6, ring + 2.6]:
			var at: Vector3 = out * r
			st.set_normal(Vector3.UP)
			st.add_vertex(at + Vector3.UP * (height(at.x, at.z) + 0.25))
	return st.commit()


func _start_phase(phase: int) -> void:
	_phase = phase
	var fights := phase < GreatBout.THROWN
	if fights:
		bout.begin(phase)
	_wake_ball(bout, fights)
	_wake_ball(climb, not fights)
	if not fights:
		_from_the_foot()
	_ring_view.visible = phase == GreatBout.GROOVE
	# Its landing breaks the posts of the way out, the last two.
	for i in range(maxi(0, _posts.size() - 2), _posts.size()):
		if not fights and _posts[i].visible:
			_shards(_posts[i].global_position, 8, Color(0.62, 0.58, 0.52), Vector3(3.0, 2.2, 2.4))
		_posts[i].visible = fights
		_posts[i].process_mode = Node.PROCESS_MODE_INHERIT if fights else Node.PROCESS_MODE_DISABLED
	bout.get_meta("view").material_override.set_shader_parameter("bands", 4 - phase)
	for i in _mouth_views.size():
		_mouth_views[i].visible = fights and bout.shut[i]
	print("[heat] PHASE %d" % (phase + 1))


# Four times a second where both balls are, for whoever drives this by orders.
func _report() -> void:
	if Engine.get_physics_frames() % 22 != 0 or not bout.visible:
		return
	var me: Vector3 = to_local(game.player.shown_position())
	var v: Vector3 = game.player.state.velocity
	print("[at] me %.0f,%.0f going %.0f,%.0f yaw %.0f heat %.1f | it %.0f,%.0f going %.0f,%.0f off %.1f%s" % [me.x, me.z, v.x, v.z, rad_to_deg(game.camera.yaw), works.glow.value,
		bout.at.x, bout.at.z, bout.speed.x, bout.speed.z, bout.off, " HOT" if bout.hot else ""])


func _wake_ball(which: Node3D, awake: bool) -> void:
	which.visible = awake
	which.process_mode = Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED


func _bout_pushed(strength: float, on_beat: bool, steamed: bool, v: Vector3) -> void:
	print("[heat] PUSH %.2f%s%s, off %.1f, %.0f m/s" % [strength, " BEAT" if on_beat else "", " STEAM" if steamed else "", bout.off, bout.speed.length()])
	var at: Vector3 = game.player.shown_position()
	var into: Vector3 = at.direction_to(to_global(bout.centre()))
	_throw(v)
	game.camera.kick(into, 0.2 + 0.3 * strength)
	game.camera.shake(0.12 + 0.25 * strength, 0.35)
	_dust(at + into, 20 + int(40 * strength), 9.0, -into, 60.0)
	_hear(at, 0.0 + 4.0 * strength, 1.1 if on_beat else 0.85, "rockfall_boom")
	if steamed:
		_cloud_from(at, 90, Vector2(3.5, 3.5), Color(0.95, 0.97, 1.0, 0.6), Color(0.8, 0.86, 0.95, 0.0), -into, 30.0, Vector2(16.0, 34.0), 0.9)
		_hear(at, 5.0, 0.8, "steam_whistle_percussion_drop")


func _mouth_open(mouth: int, at: Vector3) -> void:
	print("[heat] MOUTH %d open" % (mouth + 1))
	_mouth_views[mouth].visible = false
	_burst(to_global(at), CLAY, "MOUTH")
	_shards(to_global(at) + Vector3.UP * 8.0, 14, CLAY, Vector3(2.4, 1.6, 1.2))


func _band(phase: int, at: Vector3) -> void:
	print("[heat] BAND %d gone" % phase)
	_phase = phase
	_ring_view.visible = false
	bout.get_meta("view").material_override.set_shader_parameter("bands", 4 - phase)
	_shards(to_global(at) + Vector3.UP * 12.0, 10, Color(0.6, 0.4, 0.16), Vector3(3.4, 0.4, 1.4))
	_burst(to_global(at), Color(0.9, 0.7, 0.4), "")


func _landed(_at: Vector3) -> void:
	print("[heat] DOWN at the foot of the climb")
	game.camera.shake(0.8, 0.8)
	_start_phase(GreatBout.THROWN)


func _burst(at: Vector3, colour: Color, what: String) -> void:
	if what != "":
		print("[heat] ", what)
	game.camera.shake(0.35, 0.5)
	_cloud_from(at, 90, Vector2(6.0, 6.0), Color(colour, 0.6), Color(colour, 0.0), Vector3.UP, 80.0, Vector2(12.0, 30.0), 1.3)
	_hear(at, 5.0, 0.8, "crater_crump_sub_boom")


# Pieces that fall and stay.
func _shards(at: Vector3, count: int, colour: Color, size: Vector3) -> void:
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
		view.material_override = _paint(colour, 0.15)
		bit.add_child(view)
		bit.mass = 0.2
		bit.collision_layer = 0
		add_child(bit)
		var out := Vector3(sin(TAU * i / count), 0.6, cos(TAU * i / count))
		bit.global_position = at + out * 4.0
		bit.linear_velocity = out * 14.0
		bit.angular_velocity = out * 5.0


func _knock(kind: String, at: Vector3) -> void:
	var near := clampf(1.0 - at.distance_to(game.player.shown_position()) / FELT_M, 0.0, 1.0)
	var foot := at + Vector3.DOWN * GreatBall.RADIUS * 0.85
	if near > 0.0:
		game.camera.shake(FELT[kind] * near * near, 0.45 if kind == "long" else 0.25)
	if kind == "long":
		_hear(at, 4.0, 0.7, "crater_crump_sub_boom")
		_dust(foot, 60, 9.0, Vector3.UP, 85.0)
		# A column over the walls, warm from below: where it is, from anywhere.
		_cloud_from(foot, 16, Vector2(11.0, 11.0), Color(0.75, 0.42, 0.2, 0.30), Color(0.4, 0.25, 0.2, 0.0), Vector3.UP, 9.0, Vector2(14.0, 34.0), 3.2)
	else:
		_hear(at, 0.0, 0.8, "rockfall_boom")
		_dust(foot, 20, 5.0, Vector3.UP, 80.0)


func _hear(at: Vector3, db: float, pitch: float, sound: String) -> void:
	var here: Vector3 = game.player.shown_position()
	var far: float = maxf(0.0, at.distance_to(here) - HEARD_M)
	at = here + (at - here).limit_length(HEARD_M)
	db -= far / FAINTER_M
	game.audio().play_at("boss_phase_changed", at, db, pitch, "SFX", sound)


# It goes: the ball is taken along at its speed, and what steam there is goes back and down and is gone in a second.
func _pushed(left: int, strength: float, steamed: bool, carry: float) -> void:
	print("[heat] PUSH %.2f%s, %d turns left" % [strength, " STEAM" if steamed else "", left])
	var way: Vector3 = climb.way()
	var speed: Vector3 = game.player.state.velocity
	_throw(speed + way * maxf(0.0, carry - speed.dot(way)))
	game.camera.kick(way, 0.5 if steamed else 0.25)
	game.camera.shake(0.4 if steamed else 0.2, 0.4)
	var at: Vector3 = game.player.shown_position()
	_dust(at + way + Vector3.DOWN, 40, 8.0, -way, 50.0)
	_hear(at, 2.0, 0.9, "rockfall_boom")
	if not steamed:
		return
	for from: Vector3 in [at, to_global(climb.mate)]:
		_cloud_from(from, 90, Vector2(3.5, 3.5), Color(0.95, 0.97, 1.0, 0.6), Color(0.8, 0.86, 0.95, 0.0), (-way + Vector3.DOWN * 0.35).normalized(), 24.0, Vector2(16.0, 34.0), 0.9)
	_hear(at, 5.0, 0.8, "steam_whistle_percussion_drop")


func _shoved(strength: float) -> void:
	var at: Vector3 = climb.to_global(climb.centre())
	var way: Vector3 = climb.way()
	game.camera.shake(0.05 + 0.2 * strength, 0.2)
	_dust(at - way * 3.0 + Vector3.DOWN * GreatBall.RADIUS * 0.8, 8 + int(40 * strength), 4.0, -way, 70.0)
	_hear(at, -6.0 + 8.0 * strength, 0.8, "rock_grind_dust_hiss")


func _dust(at: Vector3, count: int, speed: float, way: Vector3, spread: float) -> void:
	_cloud_from(at, count, Vector2(4.0, 4.0), DUST, Color(DUST, 0.0), way, spread, Vector2(speed * 0.4, speed), 1.4)


func _cloud_from(at: Vector3, count: int, size: Vector2, colour: Color, fade: Color, way: Vector3, spread: float, speed: Vector2, life: float) -> void:
	var out := _cloud(count, life, size, colour, fade)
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


func place() -> void:
	super()
	if bout != null:
		_start_phase(_phase)
	elif climb != null:
		_from_the_foot()
	if stone == null:
		return
	var here: Vector3 = starts[lane][0]
	var ride: Array = _rides[lane]
	if ride.is_empty():
		# It passes the crossing just before a ball that comes straight down the way in.
		stone.clock = fposmod(stone.path.wait_for(Vector3(0, 0, -345), 0.0) - CROSS_S, stone.path.lap_s())
		return
	# Beside it or behind it, already as fast as it is.
	stone.clock = stone.path.wait_for(here, 0.0)
	stone.now = stone.path.where(stone.clock)
	var way: Vector3 = stone.now.way
	var at: Vector3 = stone.path.where(maxf(0.0, stone.clock - ride[0] / stone.now.speed)).at + Vector3.UP.cross(way).normalized() * ride[1]
	at.y = height(at.x, at.z) + Tuning.RADIUS + 0.1
	game.player.reset_to(to_global(at), way * stone.now.speed)
	game.camera.yaw = atan2(-way.x, -way.z)


# Whoever is pressed through the ground comes up again on the spot, as fast as they were.
func _physics_process(delta: float) -> void:
	super(delta)
	if works == null or land.is_empty():
		return
	if bout != null:
		var down := Input.is_physical_key_pressed(KEY_7)
		if down and not _was.get(KEY_7, false):
			_start_phase((_phase + 1) % 4)
		_was[KEY_7] = down
		_report()
	if climb != null:
		var over := Input.is_physical_key_pressed(KEY_5)
		if over and not _was.get(KEY_5, false):
			_to_the_end()
		_was[KEY_5] = over
	_raise_mate(delta)
	var breath := _end.step(delta, to_local(game.player.ball_position()), game.player.state.velocity)
	if breath != Vector3.ZERO:
		game.player.add_external_accel(breath)
	var at: Vector3 = to_local(game.player.shown_position())
	var top := height(at.x, at.z)
	if absf(at.x) < HALF and absf(at.z) < HALF and at.y < top - UNDER_M:
		print("[heat] UNDER THE GROUND at ", at.round())
		var v: Vector3 = game.player.state.velocity
		game.player.reset_to(to_global(Vector3(at.x, top + Tuning.RADIUS + 0.3, at.z)), Vector3(v.x, 0.0, v.z))


func _process(delta: float) -> void:
	super(delta)
	if bout != null:
		bout.get_meta("view").material_override.set_shader_parameter("heat", 1.0 if bout.hot else 0.0)
		_glow_light.light_energy = 7.0 if bout.hot else 0.0
		if _mate_up < 0.0:
			_follower.visible = climb.visible
	if climb != null:
		if _mate_up < 0.0:
			_follower.position = climb.mate
		_stone_view.material_override.set_shader_parameter("loose", 1.0 if climb.loose() else 0.0)
	if stone == null:
		return
	var gap := clampf(stone.now.speed * 1.3, 11.0, 60.0)
	_follower.position = stone.path.where(maxf(0.0, stone.clock - gap / maxf(stone.now.speed, 1.0))).at + Vector3.UP * 1.2
	_grind_in -= delta
	if _grind_in <= 0.0 and stone.centre().distance_to(game.player.shown_position()) < 90.0:
		_grind_in = GRIND_EVERY_S
		_hear(stone.centre(), -4.0, clampf(0.5 + stone.now.speed / 80.0, 0.5, 1.1), "rock_grind_dust_hiss")

