extends MultiMeshInstance3D

# The lit warning lamp of every machine that is about to hit. It comes on in the frame the blow is
# committed, never blinks, and goes out at the hit. A model says where its lamp sits with an empty
# called WarningLamp; a machine without one carries it on top.

const Palette := preload("res://src/core/palette.gd")

const MOST := 24
const REACH_M := 90.0
const REACH_SQ := REACH_M * REACH_M
const SOCKET := "WarningLamp"
const SCAN_TICKS := 2
# Glass across, by how big the machine stands.
const GLASS_PER_M := 0.12
const GLASS_MIN := 0.22
const GLASS_MAX := 1.2
const GLOW := 4.2
const LIFT := 0.12

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 light : source_color;
// Metres from the lens: the soft glow is gone at x and whole at y. The glass always stays.
uniform vec2 glow_from = vec2(2.5, 4.5);
varying float glow;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec4 mid = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	glow = smoothstep(glow_from.x, glow_from.y, length(mid.xyz));
	// Never thinner than a few pixels: from across the yard it still has to be a lamp.
	size = max(size, -mid.z * 0.022);
	POSITION = PROJECTION_MATRIX * (mid + vec4(VERTEX.xy * size, size * 0.25, 0.0));
}

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float glass = 1.0 - smoothstep(0.20, 0.25, r);
	float spill = pow(max(0.0, 1.0 - r), 2.6) * glow;
	ALBEDO = mix(light, vec3(1.0, 0.72, 0.6), glass * 0.65) * (glass * 1.7 + spill * 0.85);
}
"""

var ctx
var _lit: Array = []
var _tick := 0


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "WarningLamps"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	var quad := QuadMesh.new()
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = SHADER
	paint.set_shader_parameter("light", Palette.HAZARD)
	paint.render_priority = 6
	quad.material = paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = quad
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0


func lit() -> int:
	return _lit.size()


static func warns(enemy) -> bool:
	if not is_instance_valid(enemy) or not enemy.has_method("telegraph"):
		return false
	var mark = enemy.telegraph()
	return is_instance_valid(mark) and mark.is_hostile() and mark.warn_fraction() < 1.0


static func lamp_at(enemy) -> Vector3:
	var socket = enemy.get_meta(SOCKET) if enemy.has_meta(SOCKET) else null
	if socket == null:
		socket = enemy.find_child(SOCKET, true, false)
		enemy.set_meta(SOCKET, socket if socket != null else enemy)
	if is_instance_valid(socket) and socket != enemy:
		return socket.global_position
	return enemy.global_position + Vector3.UP * (float(enemy.half_height) + LIFT)


func _physics_process(_delta: float) -> void:
	var flow = ctx.get("flow") if ctx != null else null
	if flow != null and not flow.in_play():
		if not _lit.is_empty():
			_lit.clear()
		if multimesh != null and multimesh.visible_instance_count != 0:
			multimesh.visible_instance_count = 0
		return
	_tick += 1
	if _tick % SCAN_TICKS != 0:
		return
	_lit.clear()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_pos := cam.global_position
	for enemy in get_tree().get_nodes_in_group(&"enemy"):
		if warns(enemy) and enemy.global_position.distance_squared_to(cam_pos) < REACH_SQ:
			_lit.append(enemy)
			if _lit.size() >= MOST:
				break


func _process(_delta: float) -> void:
	if _lit.is_empty():
		if multimesh != null and multimesh.visible_instance_count != 0:
			multimesh.visible_instance_count = 0
		return
	var flow = ctx.get("flow") if ctx != null else null
	if flow != null and not flow.in_play():
		_lit.clear()
		if multimesh != null and multimesh.visible_instance_count != 0:
			multimesh.visible_instance_count = 0
		return
	var shown := 0
	for enemy in _lit:
		if not warns(enemy):
			continue
		var glass := clampf(float(enemy.half_height) * 2.0 * GLASS_PER_M, GLASS_MIN, GLASS_MAX)
		multimesh.set_instance_transform(shown, Transform3D(Basis.from_scale(Vector3.ONE * glass * GLOW), lamp_at(enemy)))
		shown += 1
	if multimesh.visible_instance_count != shown:
		multimesh.visible_instance_count = shown
