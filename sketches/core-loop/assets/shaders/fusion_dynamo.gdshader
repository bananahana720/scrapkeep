shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_never, shadows_disabled;
uniform vec4 focus_ball;
instance uniform vec4 primary : source_color;
instance uniform vec4 secondary : source_color;
instance uniform vec2 forms;
instance uniform vec3 strike;
instance uniform vec4 cycle;
instance uniform float expiry;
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
    if (part >= 10.0) {
        // Fixed, crisp ink-edged conductor at the actual damage radius.
        float angle = (part - 10.0 + along) * TAU / 8.0;
        float radius = 0.978 + 0.022 * side;
        VERTEX = (MODELVIEW_MATRIX * vec4(cos(angle) * radius, 0.12, sin(angle) * radius, 1.0)).xyz;
        strength *= 1.0 - smoothstep(0.0, 0.14, expiry - abs(2.0 * along - 1.0));
    } else if (part < 8.0) {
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
        float rise = crest * (0.26 + 0.52 * beat + 0.22 * charge) * (1.0 - expiry);
        float radius = 0.90 + 0.032 * side + 0.03 * crest - 0.24 * expiry;
        float height = 0.07 + (side + 1.0) * rise * 0.5;
        VERTEX = (MODELVIEW_MATRIX * vec4(axis.x * radius, height, axis.y * radius, 1.0)).xyz;
        strength *= (0.44 + 0.30 * beat + 0.16 * charge) * smoothstep(0.0, 0.25, tooth) * (1.0 - expiry * 0.85);
    } else if (beat <= 0.0 || dot(strike, strike) < 0.001) {
        VERTEX = MODELVIEW_MATRIX[3].xyz;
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
        float front = (1.0 - beat) * 2.4 + 0.28 - mate * 0.55;
        strength *= beat * smoothstep(along - 0.2, along, front);
    }
}

void fragment() {
    vec3 across = ball_view - VIEW * dot(ball_view, VIEW);
    float clearance = focus_ball.w > 0.0 ? smoothstep(2.60, 5.40, dot(across, across) / (focus_ball.w * focus_ball.w)) : 1.0;
    float edge = abs(UV.y);
    float glint = 1.0 - smoothstep(0.08, 0.36, edge);
    float crackle = 0.85 + 0.15 * sin(UV.x * 28.0 + cycle.x * 6.0);
    vec3 enamel = mix(pigment * 1.72 * crackle, vec3(2.05, 2.15, 2.00), glint);
    ALBEDO = mix(enamel, vec3(0.022, 0.022, 0.068), smoothstep(0.76, 0.93, edge));
    ALPHA = strength * clearance * smoothstep(1.3, 3.9, -VERTEX.z);
}
