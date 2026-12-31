shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform vec3 focus_ball;
uniform float slide = 0.22;
instance uniform vec4 enamel : source_color = vec4(1.0);
// x: how far the rod is out, y: how hot the live part is, z: how much light the settings allow.
instance uniform vec4 drive = vec4(0.0);
varying float grime;

void vertex() {
    VERTEX.x += UV2.x * slide * drive.x;
    grime = 0.5 + 0.5 * sin(VERTEX.x * 41.0 + VERTEX.y * 67.0) * sin(VERTEX.z * 53.0 - VERTEX.x * 19.0);
}

void fragment() {
    // Never a wall before the lens: close to it the arm thins out in a fixed grain.
    float near = smoothstep(0.75, 2.3, -VERTEX.z);
    vec2 cell = mod(FRAGCOORD.xy, 4.0);
    if (near < (floor(cell.x) * 4.0 + mod(floor(cell.y) * 7.0, 4.0) + 0.5) / 16.0) {
        discard;
    }
    float live = 1.0 - smoothstep(0.0, 0.25, COLOR.a);
    float metal = smoothstep(0.6, 0.9, COLOR.a);
    vec3 matter = pow(COLOR.rgb, vec3(2.2));
    ALBEDO = mix(matter * mix(1.0, 0.62, grime * (1.0 - live)), enamel.rgb * 0.25, live);
    METALLIC = metal * 0.85;
    ROUGHNESS = mix(0.42, 0.36 + 0.28 * grime, metal);
    SPECULAR = 0.5;
    float heat = drive.y * drive.z;
    EMISSION = live * mix(enamel.rgb * (0.06 + 2.4 * heat), vec3(2.6), smoothstep(0.55, 1.0, heat));
}
