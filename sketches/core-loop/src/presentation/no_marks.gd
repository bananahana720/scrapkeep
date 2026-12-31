extends Node3D
# The "no" a hit that changes nothing leaves where it struck: a flat, lopsided puff of dry dust that is squeezed out
# sideways and sinks while crumbs fall from it, and a short wide scrape that stays about a second on the plate. Falling
# says no, brightness says yes: nothing here rises, glows or wears a counting colour. No ring, no star, no word.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# Metres, for a ball's blow. The dust in it is about as wide as the ball's glass, the room round it is for what falls.
const PUFF_M := Vector2(2.6, 2.0)
const PUFF_S := 0.55
const PUFF_OPEN_S := 0.12
const PUFF_FADE_S := 0.3
const SCRAPE_M := Vector2(1.5, 0.6)
const SCRAPE_HOLD_S := 0.8
const SCRAPE_S := 1.1
# Metres above the point struck, where the ball does not cover it. The scrape stands this much higher still,
# clear of the dust that falls from under it.
const LIFT_M := 1.5
const SCRAPE_ABOVE_M := 0.55
# A shot's marks do not come lower or grow smaller on the plate than this share of a ball's.
const LEAST_SHARE := 0.65
# Metres the puff comes back off the plate as it opens.
const OFF_M := 0.35
const DUST := Color("cdc3ae")
const SHADE := Color("564c43")
# A dark gouge with a lip of pale metal under it, so one of the two stands out from any plate.
const SCRATCH := Color("cbc8bd")
const GROOVE := Color("1d1916")
const KEPT := 3
# No part of a mark is drawn over the ball: this far round its middle, cage and all, seen from the lens.
const BALL_CLEAR_M := Tuning.RADIUS * 1.32

const _VERTEX := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform float alpha = 1.0;
uniform float pull = 1.4;
uniform vec3 ball_world = vec3(0.0, -10000.0, 0.0);
uniform float ball_m = 1.32;
varying vec3 view_at;
varying vec3 view_ball;

void vertex() {
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	// Drawn toward the eye along its own ray, same size on screen, so the plate it struck does not cut it.
	float near = 1.0 - min(0.5, pull / max(0.01, -centre.z));
	view_at = (centre + vec3(VERTEX.xy * length(MODEL_MATRIX[0].xyz), 0.0)) * near;
	view_ball = (VIEW_MATRIX * vec4(ball_world, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(view_at, 1.0);
}

// 0 where the line from the eye to this pixel passes through the ball.
float clear_of_ball() {
	vec3 line = normalize(view_at);
	float along = dot(view_ball, line);
	return along > 0.0 ? smoothstep(ball_m, ball_m * 1.1, length(view_ball - line * along)) : 1.0;
}
"""

const _PUFF := """
uniform vec4 dust : source_color = vec4(1.0);
uniform vec4 shade : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec2 size = vec2(2.6, 2.0);
uniform float age = 0.0;
uniform float open = 1.0;
uniform float side = 1.0;

float blot(vec2 p, vec2 middle, vec2 radii) {
	return length((p - middle) / radii);
}

void fragment() {
	// Metres from the middle of the quad, mirrored so one puff leans left and the next right.
	vec2 p = vec2((UV.x - 0.5) * size.x * side, (0.5 - UV.y) * size.y);
	float spread = mix(0.5, 1.0, open) + 0.7 * age;
	// It hangs for a blink, then goes down ever faster, wider and thinner.
	vec2 q = vec2(p.x / spread, (p.y - 0.5 + 4.0 * age * age) * (1.0 + 1.6 * age));
	float d = min(blot(q, vec2(-0.3, 0.02), vec2(0.6, 0.38)), blot(q, vec2(0.3, -0.05), vec2(0.64, 0.27)));
	d = min(d, blot(q, vec2(0.86, -0.13), vec2(0.27, 0.15)));
	// Ragged and grainy, so it is dry dirt and no cloud.
	d += 0.17 * sin(q.x * 17.0 + 1.3) * sin(q.y * 21.0) + 0.1 * sin(q.x * 9.0 - q.y * 13.0);
	float grain = smoothstep(0.0, 0.6, sin(q.x * 23.0 + 2.0 * sin(q.y * 17.0)) * sin(q.y * 29.0 + 2.0 * sin(q.x * 13.0)));
	// The underside comes apart first.
	d += age * 2.2 * (1.0 - smoothstep(-0.25, 0.15, q.y)) * step(0.0, sin(q.x * 19.0) * sin(q.x * 7.0 + 1.0));
	float a = alpha * (1.0 - smoothstep(0.75, 1.05, d));
	// Heavy underneath.
	vec3 colour = mix(dust.rgb, shade.rgb, (1.0 - smoothstep(-0.22, 0.1, q.y)) * 0.7 + 0.25 * grain);
	// Dark crumbs of many sizes leave the underside one after another.
	for (int i = 0; i < 8; i++) {
		float n = float(i);
		float t = max(0.0, age - 0.03 * mod(n * 5.0, 8.0));
		vec2 at = vec2((-0.72 + 0.2 * n + 0.11 * sin(n * 7.3)) * spread, 0.3 - 0.18 * sin(n * 4.1) - 0.6 * t - 2.2 * t * t);
		float r = 0.075 + 0.05 * fract(n * 0.618);
		// Lopsided bits, each turned its own way.
		vec2 off = p - at;
		float away = max(length(off), 1.25 * abs(dot(off, vec2(cos(n * 2.3), sin(n * 2.3)))));
		float crumb = (1.0 - smoothstep(r * 0.8, r, away)) * smoothstep(-0.85, -0.6, at.y) * step(0.001, t);
		colour = mix(colour, mix(shade.rgb, dust.rgb, mod(n, 3.0) * 0.2), crumb);
		a = max(a, crumb);
	}
	ALBEDO = colour;
	ALPHA = a * clear_of_ball();
}
"""

const _SCRAPE := """
uniform vec4 scratch : source_color = vec4(1.0);
uniform vec4 groove : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec2 size = vec2(1.5, 0.6);

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * size.x, (0.5 - UV.y) * size.y);
	p.y -= p.x * 0.16;
	float pale = 0.0;
	float dark = 0.0;
	// Three strokes side by side, each its own length.
	for (int i = 0; i < 3; i++) {
		vec3 stroke = i == 0 ? vec3(-0.12, 0.18, 0.5) : (i == 1 ? vec3(0.04, 0.0, 0.68) : vec3(-0.02, -0.17, 0.42));
		float along = (p.x - stroke.x) / stroke.z;
		float taper = max(0.0, 1.0 - along * along);
		float wide = 0.052 * sqrt(taper);
		float here = step(0.001, taper);
		dark = max(dark, (1.0 - smoothstep(wide * 0.7, wide + 0.0001, abs(p.y - stroke.y))) * here);
		pale = max(pale, (1.0 - smoothstep(wide * 0.3, wide * 0.5 + 0.0001, abs(p.y - stroke.y + wide * 1.3))) * here);
	}
	ALBEDO = mix(scratch.rgb, groove.rgb, dark);
	ALPHA = alpha * max(dark, pale) * clear_of_ball();
}
"""

static var _shaders := {}

var _puffs: Array[Dictionary] = []
var _scrapes: Array[Dictionary] = []
var _stamped := 0
# Where the ball is drawn now, as the owner of these marks knows it.
var ball_at := Callable()


static func reset_for_tests() -> void:
	_shaders = {}


static func _make(body: String, size: Vector2, colours: Dictionary, priority: int) -> MeshInstance3D:
	if not _shaders.has(body):
		var shader := Shader.new()
		shader.code = _VERTEX + body
		_shaders[body] = shader
	var mat := ShaderMaterial.new()
	mat.shader = _shaders[body]
	mat.render_priority = priority
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("ball_m", BALL_CLEAR_M)
	for key in colours:
		mat.set_shader_parameter(key, colours[key])
	var quad := QuadMesh.new()
	quad.size = size
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _make_puff() -> MeshInstance3D:
	return _make(_PUFF, PUFF_M, {"dust": DUST, "shade": SHADE}, 1)


# Over the dust, so the falling puff never hides it.
static func _make_scrape() -> MeshInstance3D:
	return _make(_SCRAPE, SCRAPE_M, {"scratch": SCRATCH, "groove": GROOVE}, 2)


static func warm_views() -> Array[Node3D]:
	var views: Array[Node3D] = [_make_puff(), _make_scrape()]
	for view: MeshInstance3D in views:
		(view.material_override as ShaderMaterial).set_shader_parameter("alpha", 0.01)
	return views


func _init() -> void:
	name = "NoMarks"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	set_process(not _puffs.is_empty() or not _scrapes.is_empty())


## `at` is the point struck on `target`, `back` the way off the plate, `share` 1 for a ball's blow and less for a shot.
func stamp(target: Node3D, at: Vector3, back: Vector3, share := 1.0) -> void:
	var on_plate := maxf(share, LEAST_SHARE)
	var spot := at + Vector3.UP * LIFT_M * on_plate
	var puff := _make_puff()
	puff.top_level = true
	add_child(puff)
	_stamped += 1
	(puff.material_override as ShaderMaterial).set_shader_parameter("side", 1.0 if _stamped % 2 == 1 else -1.0)
	# The dust sits in the upper part of its quad.
	_puffs.append({"node": puff, "from": spot + Vector3.DOWN * 0.5 * share, "back": back, "share": share, "age": 0.0})
	# It goes where the machine goes, and is drawn the puff's way: a decal does not take on a machine's plates.
	# It is no part of the machine: a machine looks through all its parts again whenever one comes or goes.
	var scrape := _make_scrape()
	scrape.top_level = true
	add_child(scrape)
	var place := Transform3D(Basis.from_scale(Vector3.ONE * on_plate),
		target.to_local(spot + Vector3.UP * SCRAPE_ABOVE_M * on_plate))
	_scrapes.append({"node": scrape, "age": 0.0, "on": weakref(target), "place": place})
	if not target.visibility_changed.is_connected(_drop_lost):
		target.visibility_changed.connect(_drop_lost)
	while _puffs.size() > KEPT:
		_drop(_puffs.pop_front())
	while _scrapes.size() > KEPT:
		_drop(_scrapes.pop_front())
	set_process(true)
	_draw()


## How many puffs are in the air, and how many scrapes still show.
func puffs() -> int:
	return _puffs.size()


func scuffs() -> int:
	return _scrapes.size()


func clear() -> void:
	for row in _puffs + _scrapes:
		_drop(row)
	_puffs.clear()
	_scrapes.clear()
	set_process(false)


# A scrape ends with the machine it is on. One that dies in a crowd is hidden and may stand up again elsewhere before
# the next frame, so this is also called the moment a machine is hidden.
func _drop_lost() -> void:
	for row: Dictionary in _scrapes.duplicate():
		var target: Node3D = row.on.get_ref()
		if target == null or not target.is_visible_in_tree():
			_drop(row)
			_scrapes.erase(row)


func _drop(row: Dictionary) -> void:
	if is_instance_valid(row.node):
		row.node.queue_free()


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	for rows: Array in [_puffs, _scrapes]:
		for row: Dictionary in rows:
			row.age += delta
	while not _puffs.is_empty() and _puffs[0].age >= PUFF_S:
		_drop(_puffs.pop_front())
	while not _scrapes.is_empty() and _scrapes[0].age >= SCRAPE_S:
		_drop(_scrapes.pop_front())
	_drop_lost()
	_draw()
	if _puffs.is_empty() and _scrapes.is_empty():
		set_process(false)


func _clear_of(node: MeshInstance3D) -> void:
	if ball_at.is_valid():
		(node.material_override as ShaderMaterial).set_shader_parameter("ball_world", ball_at.call())


func _draw() -> void:
	for row: Dictionary in _puffs:
		# With reduced motion the dust hangs where it opened and only fades.
		var open := 1.0 if MotionPrefs.reduced_motion else 1.0 - pow(1.0 - minf(row.age / PUFF_OPEN_S, 1.0), 2.0)
		var node: MeshInstance3D = row.node
		node.global_position = row.from + row.back * OFF_M * open
		node.basis = Basis.IDENTITY.scaled(Vector3.ONE * row.share)
		var mat := node.material_override as ShaderMaterial
		_clear_of(node)
		mat.set_shader_parameter("open", open)
		mat.set_shader_parameter("age", 0.0 if MotionPrefs.reduced_motion else row.age)
		mat.set_shader_parameter("alpha", 1.0 - smoothstep(PUFF_FADE_S, PUFF_S, row.age))
	for row: Dictionary in _scrapes:
		var target: Node3D = row.on.get_ref()
		if target != null and target.is_inside_tree():
			row.node.global_transform = target.get_global_transform_interpolated() * row.place
			_clear_of(row.node)
			(row.node.material_override as ShaderMaterial).set_shader_parameter("alpha",
				1.0 - smoothstep(SCRAPE_HOLD_S, SCRAPE_S, row.age))
