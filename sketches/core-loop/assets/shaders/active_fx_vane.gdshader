shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform vec3 focus_ball;
instance uniform vec4 enamel : source_color = vec4(1.0);
instance uniform vec4 drive = vec4(0.0);
instance uniform vec2 motif;
varying flat vec3 ball_view;
varying float stream;

void vertex() {
    ball_view = (VIEW_MATRIX * vec4(focus_ball, 1.0)).xyz;
    stream = 1.0 - COLOR.a;
    if (stream > 0.5 && drive.y <= 0.08) {
        VERTEX = vec3(0.0);
    } else if (stream > 0.5) {
        float travel = UV.x * (1.0 - 0.32 * COLOR.g);
        float curl = sin(11.0 * travel - drive.x * 13.0 + COLOR.g * 3.0);
        float sweep = drive.y * sin(UV.x * PI);
        float kink = motif.y == 1.0 ? 0.21 * cos(UV.x * 10.0 * PI) : 0.0;
        if (motif.y == 3.0) {
            kink = 0.31 * curl;
        }
        VERTEX.z += travel * (0.35 + 2.90 * drive.y);
        VERTEX.y += travel * (2.2 * motif.x * drive.y - 0.20);
        VERTEX.x += travel * (0.18 + drive.y * 0.59) + sweep * (kink + UV.y * 0.10);
    }
}

void fragment() {
    vec3 offset = ball_view - VIEW * dot(ball_view, VIEW);
    float clear = smoothstep(0.96, 1.34, dot(offset, offset)) * smoothstep(0.75, 2.3, -VERTEX.z);
    float front = 1.0 - smoothstep(0.0, 0.29, abs(UV.x - 1.45 * (1.0 - drive.z)));
    float light = drive.w * (0.55 * front + 0.35 * drive.z);
    if (stream > 0.5) {
        float edge = abs(UV.y);
        float cut = 1.0;
        if (motif.y == 0.0 || motif.y == 2.0) {
            float cell = fract(UV.x * 3.0 - 0.26 * edge);
            cut = motif.y == 0.0 ? step(0.22, cell) : 1.0 - smoothstep(0.72, 1.0, edge + abs(cell * 2.0 - 1.0));
        }
        float core = 1.0 - smoothstep(0.04, 0.30, edge);
        ALBEDO = mix(enamel.rgb, vec3(1.5), core * 0.84) * (1.15 + light);
        ALPHA = clear * cut * (1.0 - UV.x * UV.x) * (1.0 - edge * edge) * drive.y * drive.w;
    } else {
        vec3 blade = mix(COLOR.rgb * enamel.rgb * (0.28 + light * 4.2), vec3(1.95), smoothstep(0.60, 0.90, drive.z) * drive.w);
        vec3 line = mix(enamel.rgb * 0.62, vec3(1.85), 0.06 + light * 0.94);
        ALBEDO = UV.y < 0.5 ? COLOR.rgb : (UV.y < 1.5 ? blade : line);
        ALPHA = clear;
    }
}
