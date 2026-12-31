extends Node3D

# What a shot or a charge knocks off the thing it hits: sparks and torn bits from metal, shards and dust from rock,
# splinters from wood, clods from sand, drops from water. Everything flies from the point of contact to one side and
# a little up, off metal also back the way the shot came, so it shows the hit and does not hide it. Two fixed pools; the shader does the
# flying, so a shot costs a few writes and the frames after it next to nothing. Drawn under every danger mark, and
# gives off no light.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")

const PIECES := 160
const PUFFS := 24
const PRIORITY := -2
# Birth times wrap here: the renderer may keep them as half floats, and those are only exact when small.
const CLOCK := 8.0
const FALL := 22.0
# How far from its middle a charge's pieces start, in reaches: past the machine it lies under.
const BLAST_START := 0.4
# So many hits in one picture throw all they have, the next ones a share of it, and those past MOST_HITS nothing: against a
# pack nobody counts the bits, and each of them costs time in the very picture in which everything lands.
const FULL_HITS := 2
const MOST_HITS := 4
const CROWDED := 0.34
# What is knocked off these has the colour of the ground of that place, if `ground_at` knows it.
const EARTH := ["rock", "sand"]
const NONE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

# One row per layer of what flies. "streak" lies along its flight, "tumble" turns over, "puff" is soft and faces the eye.
# `out` and `up` are metres a second, `dark` is how far the tone goes towards charcoal. `back` is how fast it
# bounces back off a machine, `off` its rise there, small enough that it soon falls. `charge` is how many a charge
# throws, `big` how much larger they are then: clods and stones are few, because dark lumps over a machine hide it.
const THROWN := {
	"metal": [
		{"shape": "streak", "count": 7, "charge": 14, "big": 1.4, "size": Vector3(0.09, 0.09, 0.7), "out": Vector2(4.0, 9.0), "back": Vector2(4.0, 8.0), "off": Vector2(-2.5, 1.5), "up": Vector2(0.5, 4.0), "life": 0.3, "tone": Palette.SAND, "dark": 0.0},
		{"shape": "tumble", "count": 3, "charge": 6, "big": 1.6, "size": Vector3(0.26, 0.06, 0.18), "out": Vector2(2.5, 5.5), "back": Vector2(2.0, 4.0), "off": Vector2(-1.0, 2.0), "up": Vector2(2.5, 5.0), "life": 0.6, "tone": Palette.STEEL, "dark": 0.2},
	],
	"rock": [
		{"shape": "tumble", "count": 6, "charge": 4, "big": 1.8, "size": Vector3(0.2, 0.14, 0.26), "out": Vector2(1.5, 5.0), "up": Vector2(4.0, 9.0), "life": 0.7, "tone": Palette.SANDSTONE, "dark": 0.3},
		{"shape": "puff", "count": 3, "charge": 0, "big": 1.0, "size": Vector3.ONE * 0.9, "out": Vector2(0.5, 1.6), "up": Vector2(0.8, 2.4), "life": 0.5, "tone": Palette.SANDSTONE, "dark": 0.1},
	],
	"wood": [
		{"shape": "tumble", "count": 8, "charge": 16, "big": 1.6, "size": Vector3(0.07, 0.05, 0.5), "out": Vector2(2.0, 6.0), "up": Vector2(4.5, 9.5), "life": 0.7, "tone": Palette.SAND, "dark": 0.15},
	],
	"sand": [
		{"shape": "tumble", "count": 4, "charge": 4, "big": 2.4, "size": Vector3(0.14, 0.12, 0.14), "out": Vector2(1.0, 3.5), "up": Vector2(4.0, 8.0), "life": 0.6, "tone": Palette.SANDSTONE, "dark": 0.2},
		{"shape": "puff", "count": 3, "charge": 0, "big": 1.0, "size": Vector3.ONE * 0.8, "out": Vector2(0.4, 1.4), "up": Vector2(1.4, 3.6), "life": 0.5, "tone": Palette.SAND, "dark": 0.1},
	],
	"water": [
		{"shape": "streak", "count": 9, "charge": 26, "big": 1.5, "size": Vector3(0.1, 0.1, 0.45), "out": Vector2(0.5, 2.5), "up": Vector2(7.0, 12.0), "life": 0.7, "tone": Palette.ICE, "dark": 0.1},
	],
}

# INSTANCE_CUSTOM is the flight and the time of birth; COLOR.a is the life in seconds, plus 2 for a streak.
const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float now = 0.0;
uniform float wrap = 8.0;
uniform float fall = 22.0;
uniform float opacity = 1.0;
uniform float soft = 0.0;
varying float left;
varying float lit;
void vertex() {
	float streak = step(1.5, COLOR.a);
	float life = COLOR.a - 2.0 * streak;
	float age = mod(now - INSTANCE_CUSTOM.w + wrap, wrap);
	float t = clamp(age / life, 0.0, 1.0);
	left = 1.0 - t;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float pull = fall * mix(1.0, 0.12, soft);
	vec3 at = MODEL_MATRIX[3].xyz + INSTANCE_CUSTOM.xyz * age - vec3(0.0, 0.5 * pull * age * age, 0.0);
	vec3 flight = INSTANCE_CUSTOM.xyz - vec3(0.0, pull * age, 0.0);
	float turn = age * 14.0 + INSTANCE_CUSTOM.x * 5.0;
	vec3 ahead = normalize(mix(vec3(cos(turn), sin(turn * 0.7), sin(turn)), flight + vec3(0.001), streak));
	vec3 across = normalize(cross(ahead, vec3(0.13, 1.0, 0.07)));
	vec3 over = cross(across, ahead);
	vec3 hard = (across * VERTEX.x * size.x + over * VERTEX.y * size.y + ahead * VERTEX.z * size.z) * mix(1.0, 0.25, t * t);
	vec3 facing = (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size.x * mix(0.5, 1.6, t);
	lit = mix(0.72 + 0.28 * (across.y * NORMAL.x + over.y * NORMAL.y + ahead.y * NORMAL.z), 1.0, soft);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = at + mix(hard, facing, soft) * step(age, life);
}
void fragment() {
	float body = 1.0 - smoothstep(0.6, 0.95, length(UV * 2.0 - 1.0));
	ALBEDO = COLOR.rgb * lit;
	ALPHA = opacity * mix(1.0, body * 0.6 * left, soft);
}
"""

# The flight of every piece the latest hit threw.
var last: Array[Vector3] = []
# The colour each of them has, as it is drawn.
var last_tones: Array[Color] = []

var _hard: MultiMesh
var _soft: MultiMesh
var _looks: Array[ShaderMaterial] = []
var _next := {}
# Which hit each place in a pool belongs to, so a spent hit never takes away a newer one's piece.
var _owner := {}
var _hits := 0
var _in_picture := 0
var _opacity := -1.0
var _thrown: Array = []
var _now := 0.0
var _side := 1.0
var _rng := RandomNumberGenerator.new()


# Takes a place, gives the colour of its ground, clear where that is not known.
var ground_at := Callable()


func _init() -> void:
	_rng.seed = 0xC41F5


func build() -> void:
	if _hard != null:
		return
	_hard = _pool(BoxMesh.new(), PIECES, 0.0)
	_soft = _pool(QuadMesh.new(), PUFFS, 1.0)
	_next = {_hard: 0, _soft: 0}
	_owner = {_hard: PackedInt32Array(), _soft: PackedInt32Array()}
	for many: MultiMesh in _owner:
		_owner[many].resize(many.instance_count)
	hide()
	set_process(false)


# A shot flying along `flight` met `stuff` at this point. `normal` is the wall it met; off a
# machine, which gives none, the bits bounce back towards the shooter and to both sides. `share` scales how much comes off,
# `sparks` how strongly this gun makes it fly: more pieces, larger ones, and further out past the machine's sides.
# `tone` is the pilot's colour; without one each piece keeps its own.
func strike(stuff: String, at: Vector3, flight: Vector3, normal := Vector3.ZERO, share := 1.0, sparks := 1.0, tone := Color.TRANSPARENT) -> void:
	_in_picture += 1
	if _in_picture > MOST_HITS:
		last.clear()
		last_tones.clear()
		return
	if _in_picture > FULL_HITS:
		share *= CROWDED
	var across := flight.cross(Vector3.UP).normalized()
	if across == Vector3.ZERO:
		across = Vector3.RIGHT
	if normal == Vector3.ZERO:
		var back := -Vector3(flight.x, 0.0, flight.z).normalized()
		_throw(stuff, at, "count", share * sparks, func(out: float, row: Dictionary) -> Vector3:
			_side = -_side
			out *= sqrt(sparks)
			return across * _side * out + back * _rng.randf_range(row["back"].x, row["back"].y) if row.has("back") else across * _side * out, 0.0, sqrt(sparks), "off", tone)
		return
	var off := Vector3(normal.x, 0.0, normal.z)
	_throw(stuff, at, "count", share, func(out: float, _row: Dictionary) -> Vector3:
		var way := 1.0 if _rng.randf() < 0.5 else -1.0
		return across * way * out + off * _rng.randf_range(1.0, 3.0))


# A charge went off on `stuff`. Its pieces leave to both sides of `sight`, the way the player looks at it, and start
# clear of the middle, so none of them ever stands between the player and what the charge hit.
func blast(stuff: String, at: Vector3, reach: float, sight := Vector3.FORWARD) -> void:
	var across := sight.cross(Vector3.UP).normalized()
	if across == Vector3.ZERO:
		across = Vector3.RIGHT
	var hard := clampf(reach / 3.0, 0.8, 1.6)
	_throw(stuff, at, "charge", 1.0, func(out: float, _row: Dictionary) -> Vector3:
		_side = -_side
		return across.rotated(Vector3.UP, _rng.randf_range(-0.6, 0.6)) * _side * (out + 3.0) * hard, reach * BLAST_START)


func clear() -> void:
	for burst in _thrown:
		_drop(burst)
	_thrown.clear()
	_in_picture = 0
	last.clear()
	hide()
	set_process(false)


func live() -> int:
	return _thrown.reduce(func(sum, burst): return sum + burst["at"].size(), 0)


# One view of each material, for the warm-up behind the loading cover.
func warm_views() -> Array[Node3D]:
	build()
	var out: Array[Node3D] = []
	for child in get_children():
		var view := child.duplicate() as MultiMeshInstance3D
		var many: MultiMesh = child.multimesh
		var one := MultiMesh.new()
		one.transform_format = many.transform_format
		one.use_colors = many.use_colors
		one.use_custom_data = many.use_custom_data
		one.mesh = many.mesh
		one.instance_count = 1
		one.set_instance_transform(0, Transform3D.IDENTITY)
		view.multimesh = one
		view.top_level = false
		out.append(view)
	return out


func _throw(stuff: String, at: Vector3, many_of: String, times: float, way: Callable, start := 0.0, larger := 1.0,
		rise := "up", own := Color.TRANSPARENT) -> void:
	build()
	last.clear()
	last_tones.clear()
	_hits += 1
	if own.a <= 0.0 and stuff in EARTH and ground_at.is_valid():
		own = ground_at.call(at)
	for row: Dictionary in THROWN.get(stuff, []):
		if int(row[many_of]) == 0:
			continue
		var big := float(row["big"]) if many_of == "charge" else larger
		var many := _soft if row["shape"] == "puff" else _hard
		var lift: Vector2 = row.get(rise, row["up"])
		var tone: Color = (own if own.a > 0.0 else row["tone"] as Color).lerp(Palette.CHARCOAL, float(row["dark"])).srgb_to_linear()
		tone.a = float(row["life"]) + (2.0 if row["shape"] == "streak" else 0.0)
		var spots := PackedInt32Array()
		# Half as many streaks when flashes are reduced: they are the brightest thing here.
		var count := float(row[many_of]) * times * (0.5 if FlashGuard.on and row["shape"] == "streak" else 1.0)
		for i in maxi(1, roundi(count)):
			var flight: Vector3 = way.call(_rng.randf_range(row["out"].x, row["out"].y), row)
			var from := at + Vector3(flight.x, 0.0, flight.z).normalized() * start
			flight.y = _rng.randf_range(lift.x, lift.y)
			var spot: int = _next[many]
			_next[many] = (spot + 1) % many.instance_count
			many.set_instance_transform(spot, Transform3D(Basis.from_scale(row["size"] * big * _rng.randf_range(0.75, 1.3)), from))
			many.set_instance_color(spot, tone)
			many.set_instance_custom_data(spot, Color(flight.x, flight.y, flight.z, _now))
			_owner[many][spot] = _hits
			spots.append(spot)
			last.append(flight)
			last_tones.append(tone)
		_thrown.append({"many": many, "at": spots, "left": float(row["life"]), "hit": _hits})
	var shows := FlashGuard.info(1.0)
	if shows != _opacity:
		_opacity = shows
		for look in _looks:
			look.set_shader_parameter("opacity", shows)
	if not visible:
		show()
		set_process(true)


func _process(delta: float) -> void:
	_in_picture = 0
	_now = fmod(_now + delta, CLOCK)
	for look in _looks:
		look.set_shader_parameter("now", _now)
	for i in range(_thrown.size() - 1, -1, -1):
		_thrown[i]["left"] -= delta
		if _thrown[i]["left"] <= 0.0:
			_drop(_thrown[i])
			_thrown.remove_at(i)
	if _thrown.is_empty():
		hide()
		set_process(false)


# A spent piece is taken away before the clock comes round to its birth again. One already thrown anew stays.
func _drop(burst: Dictionary) -> void:
	var many: MultiMesh = burst["many"]
	for spot in burst["at"]:
		if _owner[many][spot] == burst["hit"]:
			many.set_instance_transform(spot, NONE)


func _pool(mesh: Mesh, count: int, soft: float) -> MultiMesh:
	var shader := Shader.new()
	shader.code = SHADER
	var look := ShaderMaterial.new()
	look.shader = shader
	look.set_shader_parameter("soft", soft)
	look.set_shader_parameter("fall", FALL)
	look.set_shader_parameter("wrap", CLOCK)
	look.render_priority = PRIORITY
	_looks.append(look)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, NONE)
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.material_override = look
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.top_level = true
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	add_child(view)
	return many
