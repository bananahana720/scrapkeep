extends Node3D

# The picture of the wheels: one batch for the wheels, one for the axles that join two, one for the lines they will roll
# along. The shader rolls each wheel along its path, so an instance is written only when a wheel comes to the next point.

const WheelField := preload("res://src/combat/patterns/wheels/wheel_field.gd")
const WheelMesh := preload("res://src/combat/patterns/wheels/wheel_mesh.gd")
# The line shows where a wheel goes in so many of the next points: two beats or a little more.
const LINE_LEGS := 6
const LINE_WIDE := 0.3
const LINE_UP := 0.05
const HIDDEN := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
const AXLE_M := 6.4
const FAR := AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)

# An instance is no true transform. Its columns hold: when the wheel began to roll, its speed, its radius | its state, when
# that began, the metres it had run at this point with the sign of its lean | the way it rolls | the point.
const SHADER := "shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;
uniform float now;
uniform vec3 danger_paint : source_color;
uniform vec3 mine_paint : source_color;
varying flat vec2 look;
void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 b = MODEL_MATRIX[1].xyz;
	vec3 way = MODEL_MATRIX[2].xyz;
	float state = b.x;
	float size = a.z / 1.5;
	float had = abs(b.z) - 1.0;
	float run = (state > 0.5 && state < 2.5) ? (now - a.x) * a.y : had;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	float out_m = length(p.yz);
	// The player's own has its teeth in.
	if (state > 1.5 && state < 2.5 && out_m > 1.28) { p.yz *= 1.28 / out_m; }
	p.yz *= size;
	if (UV.x < 2.5) { p.x *= mix(1.0, size, 0.5); }
	float turn = 1.5707963 + run / a.z;
	float c = cos(turn);
	float s = sin(turn);
	p = vec3(p.x, p.y * c - p.z * s, p.y * s + p.z * c);
	n = vec3(n.x, n.y * c - n.z * s, n.y * s + n.z * c);
	p.y += a.z;
	float lean = 0.0;
	if (state < 0.5) { lean = 1.0 - smoothstep(0.0, 0.85, (now - b.y) / max(a.x - b.y, 0.01)); }
	if (state > 2.5) { float k = clamp((now - b.y) / 0.45, 0.0, 1.0); lean = k * k; }
	float tip = lean * 1.5 * sign(b.z);
	float ct = cos(tip);
	float st = sin(tip);
	p = vec3(p.x * ct + p.y * st, p.y * ct - p.x * st, p.z);
	n = vec3(n.x * ct + n.y * st, n.y * ct - n.x * st, n.z);
	p.y += abs(st) * 0.4;
	if (state > 2.5) { p.y -= smoothstep(0.8, 1.4, now - b.y) * 1.3; }
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), way));
	vec3 up = cross(way, right);
	vec3 world = MODEL_MATRIX[3].xyz + way * (run - had) + right * p.x + up * p.y + way * p.z;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(right * n.x + up * n.y + way * n.z, 0.0)).xyz);
	look = vec2(state, UV.x);
}
void fragment() {
	vec3 iron = vec3(0.13, 0.12, 0.12);
	vec3 cream = vec3(0.86, 0.78, 0.6);
	// danger: the toothed red edge hits the ball. Teal is the player's own. One that lies or falls is bare iron.
	vec3 rim = look.x < 1.5 ? danger_paint : (look.x < 2.5 ? mine_paint : vec3(0.2, 0.17, 0.15));
	float lit = look.x < 2.5 ? 0.45 : 0.0;
	if (look.y > 1.5) { ALBEDO = iron; }
	else if (look.y > 0.5) { ALBEDO = look.x < 2.5 ? cream : cream * 0.4; }
	else { ALBEDO = rim; EMISSION = rim * lit; }
	ROUGHNESS = 0.55;
	METALLIC = look.y > 1.5 ? 0.6 : 0.15;
}
"

const LINE_SHADER := "shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 danger_paint : source_color;
void fragment() { ALBEDO = danger_paint; }
"

var field: WheelField
var _look := ShaderMaterial.new()
var _wheels := MultiMesh.new()
var _axles := MultiMesh.new()
var _lines := MultiMesh.new()
var _stepped := 0
var _count := -1
var _last: WheelField.Wheel


func setup(wheel_field: WheelField, danger: Color, mine: Color) -> void:
	field = wheel_field
	var _told_each := RenderingServer.frame_pre_draw.connect(_before_drawing)
	name = "LooseWheels"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var code := Shader.new()
	code.code = SHADER
	_look.shader = code
	_look.set_shader_parameter(&"danger_paint", danger)
	_look.set_shader_parameter(&"mine_paint", mine)
	_batch(_wheels, WheelMesh.build(), _look, WheelField.LIMIT, true)
	_batch(_axles, WheelMesh.axle(AXLE_M), _look, 32, true)
	var line := BoxMesh.new()
	line.size = Vector3(LINE_WIDE, 0.02, 1.0)
	# danger: a wheel will roll along this line
	var paint := ShaderMaterial.new()
	var line_code := Shader.new()
	line_code.code = LINE_SHADER
	paint.shader = line_code
	paint.set_shader_parameter(&"danger_paint", danger.darkened(0.25))
	_batch(_lines, line, paint, WheelField.LIMIT * LINE_LEGS, false)


func _batch(batch: MultiMesh, mesh: Mesh, look: Material, room: int, shadow: bool) -> void:
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.custom_aabb = FAR
	batch.instance_count = room
	batch.visible_instance_count = 0
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = batch
	shown.material_override = look
	shown.custom_aabb = FAR
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)


func _before_drawing() -> void:
	# While the field stands still, in a menu or after the fight, so do the wheels.
	if Engine.get_physics_frames() - _stepped > 1 or is_inside_tree() and get_tree().paused:
		_look.set_shader_parameter(&"now", field.clock)
		return
	# The ball is drawn between its last two places, and so are the wheels.
	_look.set_shader_parameter(&"now", field.clock - (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second)


# After each step of the field. `joined` are the ids of the wheels that carry an axle to the one beside them.
func show_field(joined: Dictionary) -> void:
	_stepped = Engine.get_physics_frames()
	var count := field.wheels.size()
	var last: WheelField.Wheel = field.wheels[count - 1] if count > 0 else null
	var all := count != _count or last != _last
	_count = count
	_last = last
	_wheels.visible_instance_count = count
	_lines.visible_instance_count = count * LINE_LEGS
	for i in count:
		var wheel := field.wheels[i]
		if all or wheel.fresh:
			wheel.fresh = false
			_wheels.set_instance_transform(i, _told(wheel))
			_draw_line(i, wheel, all or wheel.state != WheelField.ROLLS)
	var axles := 0
	if not joined.is_empty():
		# The axle hangs between two wheels that roll, the second of which carries it.
		var first: WheelField.Wheel = null
		for wheel in field.wheels:
			var paired := first != null and first.id == wheel.id - 1 and first.state == WheelField.ROLLS
			first = wheel
			if paired and wheel.state == WheelField.ROLLS and joined.has(wheel.id) and axles < _axles.instance_count:
				_axles.set_instance_transform(axles, _told(wheel))
				axles += 1
	_axles.visible_instance_count = axles


func _told(wheel: WheelField.Wheel) -> Transform3D:
	var leg := wheel.leg(field.clock)
	var falls := wheel.state == WheelField.FALLS
	var had := wheel.lies if falls else leg * WheelField.PITCH
	var at := wheel.foot(field.clock) if falls else wheel.path[leg]
	return Transform3D(Vector3(wheel.go, wheel.speed, wheel.r),
		Vector3(wheel.state, wheel.fell if falls else wheel.born, (had + 1.0) * (1.0 if wheel.id % 2 == 0 else -1.0)), wheel.way(field.clock), at)


# Each part of the line keeps its place in the batch until the wheel is past it, so a step writes only the newest one.
func _draw_line(i: int, wheel: WheelField.Wheel, all: bool) -> void:
	var leg := wheel.leg(field.clock)
	for k in range(0 if all or leg == 0 else LINE_LEGS - 1, LINE_LEGS):
		var at := leg + k
		var lies := HIDDEN
		if wheel.state <= WheelField.ROLLS and at + 1 < wheel.path.size():
			var from := wheel.path[at]
			var to := wheel.path[at + 1]
			lies = Transform3D(Basis.looking_at(to - from).scaled_local(Vector3(1.0, 1.0, from.distance_to(to))), (from + to) * 0.5 + Vector3.UP * LINE_UP)
		_lines.set_instance_transform(i * LINE_LEGS + at % LINE_LEGS, lies)
