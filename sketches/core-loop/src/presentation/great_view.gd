extends Node3D
# The great ball on its round (world/great_ball.gd), and what tells of it to somebody who looks elsewhere: its shadow runs on
# before it along the groove, grit in the groove hops, and it rumbles from the side it comes from. Beside a road it rolls over
# (world/great_crossing.gd) stand signs, flat and dark while the road is free. They swing up and show their red face, first on the
# side it comes from. It hangs under its ball and goes when it goes.

const GreatBall := preload("res://src/world/great_ball.gd")
const GreatCrossing := preload("res://src/world/great_crossing.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const StokerView := preload("res://src/presentation/stoker_view.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")

# How far off its two knocks are felt, and how hard: the flat side coming down, and the edge.
const FELT_M := 170.0
const FELT := {"long": 0.34, "short": 0.16}
const GRIND_EVERY_S := 1.1
const GRIND_HEARD_M := 90.0
# So many seconds before it, long drawn and round in front, made of patches one behind the other.
const SHADOW_S := 2.8
const SHADOW_PATCHES := 10
const SHADOW_WIDE_M := 25.0
const SHADOW_DARK := Vector2(0.55, 0.97)
const GRIT := 150
const GRIT_EVERY_M := 0.45
const GRIT_BESIDE_M := 8.0
const GRIT_FROM_S := 3.0
const GRIT_HOPS_M := 0.75
# Only for somebody this near to the groove.
const GRIT_SEEN_M := 60.0
# Flakes of the ash the groove is full of, a little paler where they broke.
const GRIT_LOOK := Color(0.49, 0.485, 0.475)
const GRIT_SIZE := Vector3(0.46, 0.40, 0.05)
const RUMBLE_FROM_S := 3.2
const RUMBLE_EVERY_S := 0.4
const RUMBLE_SEEN_M := 80.0
# Heard from this near, on the side it comes from.
const RUMBLE_AT_M := 24.0
const HALF_M := 1000.0
# The signs: a disc on a post, seen from the road, and how long it takes to swing round.
const SIGN_UP_M := 6.4
const SIGN_M := 2.3
const SIGN_BESIDE_M := 2.6
const SIGN_FROM_GROOVE_M := 12.5
const SIGN_SWINGS_S := 0.16
const RED := StokerView.RED
const PALE := Color(0.93, 1.0, 0.80)

var stone: GreatBall
# Called with a place, decibels, a pitch and the name of a sound.
var hear: Callable
# Called with how much and for how long.
var shake: Callable
# The ball as it is drawn.
var ball_at: Callable
# The ground's at x, z.
var height: Callable
var _shadow: Array[Decal] = []
var _grit: MultiMeshInstance3D
var _look: ShaderMaterial
var signs: Array[Dictionary] = []
var _red := StokerView.near_thin(HeatView.paint(RED, 1.5))
var _dark := StokerView.near_thin(HeatView.paint(StokerView.BRONZE.darkened(0.4), 0.0))
var _rumble_in := 0.0
var _grind_in := 0.0
var _bell_in := 0.0


# `layers` are the picture layers that take the shadow.
func show_signs(from: GreatBall, heard: Callable, ball_where: Callable, ground: Callable, layers := 0xFFFFF) -> void:
	stone = from
	hear = heard
	ball_at = ball_where
	height = ground
	stone.add_child(self)
	_shadow = shadow_under(self, layers)
	_grit = MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	var bit := PrismMesh.new()
	bit.size = GRIT_SIZE
	bit.left_to_right = 0.25
	many.mesh = bit
	many.instance_count = GRIT
	_grit.multimesh = many
	var look := HeatView.paint(GRIT_LOOK, 0.0)
	# Ash, not brick.
	look.albedo_texture = null
	_grit.material_override = look
	_grit.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# It goes along with the player, so it has no box of its own.
	_grit.custom_aabb = AABB(Vector3.ONE * -HALF_M, Vector3.ONE * HALF_M * 2.0)
	add_child(_grit)


# The ball itself, its knocks, and the signs at the roads it rolls over.
func show_ball(shaken: Callable, roads: Array) -> void:
	shake = shaken
	var view := MeshInstance3D.new()
	view.mesh = worn_ball()
	_look = stone_look()
	_look.set_shader_parameter("loose", 0.35)
	view.material_override = _look
	stone.body().add_child(view)
	var _heard := stone.knocked.connect(_knock)
	for road: GreatCrossing in roads:
		_set_signs(road)


func _hear(at: Vector3, db: float, pitch: float, sound: String) -> void:
	hear.call(at, db, pitch, sound)


static func worn_ball() -> ArrayMesh:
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
static func stone_look() -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = "shader_type spatial;\n#include \"res://assets/shaders/chase_clearance.gdshaderinc\"\nuniform float loose = 0.0;\nuniform float heat = 0.0;\nuniform float bands = 4.0;\nvarying vec3 p;\nvoid vertex() { p = VERTEX; }\nvoid fragment() {\n\tif (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }\n\tfloat band = step(abs(p.x), 1.2) * step(0.5, bands) + step(abs(p.x - 5.0), 0.5) * step(1.5, bands) + step(abs(p.x + 5.0), 0.5) * step(2.5, bands) + step(abs(p.z), 0.5) * 0.7 * step(3.5, bands);\n\tfloat worn = smoothstep(-6.7, -7.0, p.y);\n\tALBEDO = mix(mix(vec3(0.42, 0.38, 0.33), vec3(0.55, 0.36, 0.16), clamp(band, 0.0, 1.0)), vec3(0.85, 0.8, 0.7), worn);\n\tROUGHNESS = mix(0.85, 0.3, max(worn, clamp(band, 0.0, 1.0) * 0.8));\n\tEMISSION = vec3(0.5, 0.42, 0.3) * loose * clamp(band, 0.0, 1.0) + vec3(1.6, 0.5, 0.1) * heat;\n}"
	return look


func _knock(kind: String, at: Vector3) -> void:
	var near := clampf(1.0 - at.distance_to(ball_at.call()) / FELT_M, 0.0, 1.0)
	var foot := at + Vector3.DOWN * GreatBall.RADIUS * 0.85
	if near > 0.0:
		shake.call(FELT[kind] * near * near, 0.45 if kind == "long" else 0.25)
	var long := kind == "long"
	_hear(at, 4.0 if long else 0.0, 0.7 if long else 0.8, "crater_crump_sub_boom" if long else "rockfall_boom")
	StokerView.dust(self, to_local(foot), 60 if long else 20, 9.0 if long else 5.0, Vector3.UP, 85.0)


# --- at the road ---

func _set_signs(road: GreatCrossing) -> void:
	var right := road.way.cross(Vector3.UP)
	for side: int in [-1, 1]:
		for far: int in [-1, 1]:
			var at: Vector3 = road.at + right * side * (float(road.row.half_m) + SIGN_BESIDE_M) + road.way * far * SIGN_FROM_GROOVE_M
			at.y = height.call(at.x, at.z)
			var post := Node3D.new()
			post.add_child(StokerView.box(Vector3(0.35, SIGN_UP_M, 0.35), Vector3(0, SIGN_UP_M * 0.5, 0), StokerView.BRONZE, 0.2))
			post.add_child(StokerView.lamp(Vector3(0, SIGN_UP_M + SIGN_M + 0.4, 0)))
			var disc := Node3D.new()
			disc.position.y = SIGN_UP_M
			var face := _face(SIGN_M, 0.16)
			disc.add_child(face)
			# A bar across the face, for whoever does not see the red.
			var bar := _bar()
			disc.add_child(bar)
			post.add_child(disc)
			StokerView.clear_of_the_ball(post)
			add_child(post)
			post.transform = Transform3D(Basis(right, Vector3.UP, right.cross(Vector3.UP)), at)
			signs.append({"road": road, "side": side, "disc": disc, "face": face, "bar": bar, "shown": 0.0, "post": post})


func _face(radius: float, thick: float) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var plate := CylinderMesh.new()
	plate.top_radius = radius
	plate.bottom_radius = radius
	plate.height = thick
	out.mesh = plate
	out.rotation.x = PI * 0.5
	return out


func _bar() -> MeshInstance3D:
	return StokerView.box(Vector3(SIGN_M * 1.4, SIGN_M * 0.36, 0.3), Vector3.ZERO, PALE, 1.2)


func _show_roads(delta: float) -> void:
	var rings := {}
	for one in signs:
		var road: GreatCrossing = one.road
		var on := road.shows(one.side, stone.clock)
		if on and one.shown == 0.0:
			_hear(to_global(one.post.position) + Vector3.UP * SIGN_UP_M, 5.0, 0.9, "clank")
		one.shown = move_toward(one.shown, 1.0 if on else 0.0, delta / SIGN_SWINGS_S)
		# Flat it is a thin dark line from every side. Shown, it goes on nodding with the beat.
		one.disc.rotation.x = PI * 0.5 * (1.0 - ease(one.shown, 0.5))
		one.disc.rotation.y = sin(stone.clock * TAU / CrewDefs.BEAT_S) * 0.22 if on else 0.0
		one.bar.visible = one.shown > 0.0
		one.face.material_override = _red if one.shown > 0.0 else _dark
		if on:
			rings[one.road] = one
	_bell_in -= delta
	if _bell_in <= 0.0 and not rings.is_empty():
		_bell_in = CrewDefs.BEAT_S * 0.5
		for one: Dictionary in rings.values():
			_hear(to_global(one.post.position) + Vector3.UP * SIGN_UP_M, 2.0, 0.75, "bay_bell_ring")


# --- before it comes ---

# Soft at both ends, so that patches that lie half over each other make one shadow, and soft to the sides.
static func _shadow_picture() -> Image:
	var out := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		var along := pow(sin(PI * (y + 0.5) / 32.0), 2.0)
		for x in 64:
			var beside := absf((x + 0.5) / 32.0 - 1.0)
			out.set_pixel(x, y, Color(0.004, 0.005, 0.012, along * (1.0 - smoothstep(0.4, 0.95, beside))))
	return out


# Always the same for one spot, and nothing like it for the next.
static func _scatter(at: float) -> float:
	return fposmod(sin(at * 12.9898) * 43758.5453, 1.0)


static func shadow_under(on: Node3D, layers := 0xFFFFF) -> Array[Decal]:
	var out: Array[Decal] = []
	var dark := ImageTexture.create_from_image(_shadow_picture())
	for i in SHADOW_PATCHES:
		var patch := Decal.new()
		patch.texture_albedo = dark
		patch.cull_mask = layers
		patch.upper_fade = 0.01
		patch.lower_fade = 0.01
		on.add_child(patch)
		out.append(patch)
	return out


func _show_shadow() -> void:
	var soon: Array[Dictionary] = []
	for i in SHADOW_PATCHES:
		soon.append(stone.path.where(stone.clock + SHADOW_S * (i + 1.0) / SHADOW_PATCHES))
	lay_shadow(_shadow, soon)


# `soon` is where the stone will be, its "at", "way" and "speed", at even steps up to SHADOW_S from now.
static func lay_shadow(patches: Array[Decal], soon: Array[Dictionary]) -> void:
	for i in patches.size():
		var far := (i + 1.0) / SHADOW_PATCHES
		var there := soon[i]
		var way := Vector3(there.way.x, 0.0, there.way.z).normalized()
		var patch := patches[i]
		patch.size = Vector3(SHADOW_WIDE_M * sqrt(maxf(0.06, 1.0 - far * far)), 16.0, maxf(there.speed * SHADOW_S / SHADOW_PATCHES * 2.0, 4.0))
		patch.transform = Transform3D(Basis(way.cross(Vector3.UP), Vector3.UP, -way), there.at)
		patch.modulate = Color(1, 1, 1, lerpf(SHADOW_DARK.y, SHADOW_DARK.x, far))


# The mark of the lap nearest to the player as it is passed next, and in how many seconds. Below 0 just after a pass.
func _next_pass(here: Vector3) -> Vector2:
	var lap := stone.path.lap_s()
	var out := Vector2(0.0, INF)
	var mark := stone.path.nearest(here)
	for m: float in [mark, stone.path.lap_m() - mark] if stone.path.returns else [mark]:
		var wait := stone.path.wait_on_lap(m, stone.clock)
		if wait > lap * 0.5:
			wait -= lap
		if absf(wait) < absf(out.y):
			out = Vector2(m, wait)
	return out


func _show_grit(pass_by: Vector2) -> void:
	var mark := pass_by.x
	var wait := pass_by.y
	var speed: float = maxf(stone.path.where(stone.clock + wait).speed, 1.0)
	var span := GRIT * GRIT_EVERY_M
	for k in GRIT:
		# Each has its own place on the round and stays there while the player goes by.
		var own := k * GRIT_EVERY_M
		var at := own + span * roundf((mark + span * 0.25 - own) / span)
		at += _scatter(at) * 2.0
		var spot: Vector3 = stone.path.along(at).at
		var way: Vector3 = stone.path.along(at).way
		var beside := (_scatter(at * 1.37 + 5.0) * 2.0 - 1.0) * GRIT_BESIDE_M
		spot += way.cross(Vector3.UP).normalized() * beside
		var left := wait + (at - mark) / speed
		var stirred := smoothstep(GRIT_FROM_S, 0.4, left) if left > 0.0 else exp(left * 2.5)
		var hop := absf(sin(stone.clock * (15.0 + 6.0 * sin(at * 37.0)) + at * 13.0)) * stirred * GRIT_HOPS_M
		spot.y = float(height.call(spot.x, spot.z)) + 0.05 + hop
		# At rest each lies flat, no two of a size. In the air they tumble.
		var size := Vector3(0.55 + 0.75 * _scatter(at * 2.3 + 1.0), 0.55 + 0.75 * _scatter(at * 3.1 + 2.0), 1.0)
		var lies := Basis.from_euler(Vector3(hop * 5.0, _scatter(at) * TAU, hop * 3.0)) * Basis(Vector3.RIGHT, -PI * 0.5)
		_grit.multimesh.set_instance_transform(k, Transform3D(lies * Basis.from_scale(size), spot))


func _process(delta: float) -> void:
	_show_shadow()
	_show_roads(delta)
	var here := to_local(ball_at.call())
	var pass_by := _next_pass(here)
	var there: Vector3 = stone.path.along(pass_by.x).at
	var off := there.distance_to(here)
	_grit.visible = off < GRIT_SEEN_M
	if _grit.visible:
		_show_grit(pass_by)
	_rumble_in -= delta
	if _rumble_in <= 0.0 and pass_by.y > 0.0 and pass_by.y < RUMBLE_FROM_S and off < RUMBLE_SEEN_M:
		_rumble_in = RUMBLE_EVERY_S
		var near := 1.0 - pass_by.y / RUMBLE_FROM_S
		var from: Vector3 = ball_at.call()
		_hear(from + (stone.centre() - from).limit_length(RUMBLE_AT_M), lerpf(-8.0, 6.0, near), lerpf(0.45, 0.6, near), "rockfall_boom")
	_grind_in -= delta
	if _look != null and _grind_in <= 0.0 and stone.centre().distance_to(ball_at.call()) < GRIND_HEARD_M:
		_grind_in = GRIND_EVERY_S
		_hear(stone.centre(), -4.0, clampf(0.5 + stone.now.speed / 80.0, 0.5, 1.1), "rock_grind_dust_hiss")
