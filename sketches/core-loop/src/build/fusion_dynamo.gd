extends RefCounted

const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SEGMENTS := 16
const SPOKES := 8
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_never, shadows_disabled;
uniform vec4 focus_ball;
instance uniform vec4 primary : source_color;
instance uniform vec4 secondary : source_color;
instance uniform vec2 forms;
instance uniform vec3 strike;
instance uniform vec4 cycle;
varying flat vec3 ball_view;
varying vec3 pigment;
varying float strength;

void vertex() {
    ball_view = (VIEW_MATRIX * vec4(focus_ball.xyz, 1.0)).xyz;
    float part = VERTEX.x;
    float along = UV.x;
    float side = UV.y;
    float beat = cycle.y;
    float charge = cycle.z;
    float mate = mod(part, 2.0);
    float form = mix(forms.x, forms.y, mate);
    pigment = mix(primary.rgb, secondary.rgb, mate);
    strength = cycle.w;
    if (part < 8.0) {
        float angle = (part + 0.86 * along) * TAU / 8.0 + cycle.x;
        vec2 axis = vec2(cos(angle), sin(angle));
        float tooth = 1.0 - abs(2.0 * along - 1.0);
        float crest = smoothstep(0.28, 0.36, along) * (1.0 - smoothstep(0.79, 0.87, along));
        if (form > 2.5) {
            crest = sin(PI * along) * (0.68 + 0.32 * sin(along * TAU * 2.0));
        } else if (form > 1.5) {
            crest = tooth * tooth * 1.45;
        } else if (form > 0.5) {
            crest = along * 1.35 - step(0.49, along) * 0.56;
        }
        float rise = crest * (0.65 + 1.05 * beat + 0.50 * charge);
        float radius = 0.92 + 0.055 * side + 0.04 * crest - 0.06 * charge;
        float height = 0.08 + (side + 1.0) * rise * 0.5;
        VERTEX = (MODELVIEW_MATRIX * vec4(axis.x * radius, height, axis.y * radius, 1.0)).xyz;
        strength *= (0.50 + 0.32 * beat + 0.18 * charge) * smoothstep(0.0, 0.25, tooth);
    } else {
        float sign_side = 1.0 - 2.0 * mate;
        vec2 axis = vec2(cos(cycle.x), sin(cycle.x)) * sign_side;
        vec3 root = (MODELVIEW_MATRIX * vec4(axis.x * 0.9, 0.55, axis.y * 0.9, 1.0)).xyz;
        vec3 end = MODELVIEW_MATRIX[3].xyz + mat3(VIEW_MATRIX) * strike;
        float arch = 4.0 * along * (1.0 - along);
        vec2 tangent = end.xy - root.xy + vec2(0.0, 13.0 * (1.0 - 2.0 * along));
        vec2 across = length(tangent) > 0.001 ? normalize(vec2(-tangent.y, tangent.x)) : vec2(1.0, 0.0);
        float kink = form < 1.5 ? sin(along * 37.0) * 0.29 : sin(along * 12.0) * 0.15;
        VERTEX = mix(root, end, along);
        VERTEX.y += arch * 3.25;
        VERTEX.xy += across * (kink * arch + side * (0.11 + 0.15 * arch));
        float front = (1.0 - beat) * 2.4 + 0.28;
        strength *= beat * step(0.001, dot(strike, strike)) * smoothstep(along - 0.2, along, front);
    }
}

void fragment() {
    vec3 across = ball_view - VIEW * dot(ball_view, VIEW);
    float clearance = focus_ball.w > 0.0 ? smoothstep(1.35, 3.5, dot(across, across) / (focus_ball.w * focus_ball.w)) : 1.0;
    float edge = abs(UV.y);
    float glint = 1.0 - smoothstep(0.07, 0.32, edge);
    vec3 enamel = mix(pigment * 1.65, vec3(1.85, 1.90, 1.75), glint);
    ALBEDO = mix(enamel, vec3(0.025, 0.016, 0.055), smoothstep(0.68, 0.89, edge));
    ALPHA = strength * clearance * smoothstep(1.3, 3.9, -VERTEX.z);
}
"""

var _mesh: ArrayMesh
var _material := ShaderMaterial.new()
var _focus := Vector4.INF


func _init() -> void:
	_material.shader = Shader.new()
	_material.shader.code = SHADER
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in SPOKES + 2:
		for segment in SEGMENTS:
			for corner in [0, 1, 2, 2, 1, 3]:
				var along := (segment + float(corner >> 1)) / SEGMENTS
				surface.set_uv(Vector2(along, 2.0 * (corner % 2) - 1.0))
				surface.add_vertex(Vector3(part, along, corner % 2))
	_mesh = surface.commit()
	_mesh.custom_aabb = AABB(Vector3(-1.2, -5.0, -1.2), Vector3(2.4, 15.0, 2.4))


func focus(ball: Vector4) -> void:
	if ball != _focus:
		_focus = ball
		_material.set_shader_parameter(&"focus_ball", ball)


func light(node: MeshInstance3D, forms: Vector2, primary: Color, secondary: Color) -> void:
	node.mesh = _mesh
	node.material_override = _material
	node.set_instance_shader_parameter(&"forms", forms)
	node.set_instance_shader_parameter(&"primary", primary)
	node.set_instance_shader_parameter(&"secondary", secondary)
	node.set_instance_shader_parameter(&"strike", Vector3.ZERO)


static func pose(fusion: Dictionary) -> void:
	var node: MeshInstance3D = fusion["preview"]
	var left: float = fusion["left"]
	var elapsed: float = fusion["seconds"] - left
	var since: float = fusion["interval"] - fusion["beat"] if fusion["interval"] > 0.0 else elapsed
	var beat := 1.0 - smoothstep(0.09, 0.36, since)
	var charge := 1.0 - smoothstep(0.0, 0.20, fusion["beat"]) if fusion["interval"] > 0.0 else 0.0
	var opacity := FlashGuard.info(smoothstep(0.0, 0.25, left))
	var cycle := Vector4(elapsed * 1.75, beat, charge, opacity)
	if MotionPrefs.reduced_motion:
		cycle = Vector4(0.0, 0.0, 0.5, opacity)
	node.set_instance_shader_parameter(&"cycle", cycle)
