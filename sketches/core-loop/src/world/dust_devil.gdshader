shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert_wrap;

// Puffs of dust that go round and up. VERTEX.xz is the corner of a puff, VERTEX.y its place in the climb,
// UV2 its angle and its spread, COLOR.r is 1 for the low skirt and 0 for the column.
uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform vec4 foot : source_color = vec4(0.36, 0.20, 0.12, 1.0);
uniform vec4 crown : source_color = vec4(0.80, 0.64, 0.48, 1.0);
uniform float radius = 20.0;
uniform float height = 60.0;
uniform float rate = 1.0;
// Tiring air (src/world/rising_air.gd): thinner, and this many seconds behind.
uniform float shown = 1.0;
uniform float lag_s = 0.0;

varying float climb;
varying float opacity;
varying float above;
varying vec2 offset;

void vertex() {
	float t = (TIME - lag_s) * rate;
	float skirt = COLOR.r;
	float h = mix(fract(VERTEX.y + t * 0.05), 0.0, skirt);
	float spread = UV2.y;
	float angle = UV2.x + t * mix(0.85, 0.6, skirt) + h * 5.0;
	float ring = radius * mix(mix(0.34, 0.64, h) * (0.8 + 0.2 * spread), 0.56 + 0.24 * spread, skirt);
	float size = radius * mix(mix(0.24, 0.36, h), 0.22, skirt);
	vec3 centre = vec3(cos(angle) * ring, mix(h * height, 1.0 + 2.6 * spread, skirt), sin(angle) * ring);
	centre.x += sin(t * 0.3 + h * 2.2) * radius * 0.1 * h;
	vec3 eye = (MODELVIEW_MATRIX * vec4(centre, 1.0)).xyz;
	// A puff at the lens would only grey the picture out, so it thins and then folds away.
	float near = smoothstep(size * 0.5, size * 1.8, length(eye));
	vec2 corner = VERTEX.xz * 2.0 * size * step(0.001, near);
	eye.xy += corner;
	above = centre.y + (INV_VIEW_MATRIX * vec4(corner, 0.0, 0.0)).y;
	climb = clamp(above / height, 0.0, 1.0);
	offset = vec2(UV2.x * 0.37 + t * 0.012, spread - h * 0.4);
	opacity = near * mix(smoothstep(0.0, 0.05, h) * (1.0 - smoothstep(0.5, 1.0, h)) * 0.62, 0.7, skirt);
	POSITION = PROJECTION_MATRIX * vec4(eye, 1.0);
	VERTEX = eye;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 uv = UV * 0.45 + offset;
	float mass = texture(erosion, uv).r;
	float curl = texture(erosion, uv * 2.43 - offset * 1.6).r;
	float body = 1.0 - smoothstep(0.3, 0.95, length(p) + (mass - 0.5) * 0.5 + (curl - 0.5) * 0.28);
	NORMAL = normalize(vec3(p.x, -p.y, 0.0) + vec3(vec2(mass, curl) * 0.5 - 0.25, max(0.15, 1.0 - dot(p, p))));
	ALBEDO = mix(foot.rgb, crown.rgb, smoothstep(0.0, 0.38, climb) * (0.8 + 0.4 * (curl - 0.5)));
	ROUGHNESS = 1.0;
	// The dust lies against the ground without a cut line.
	ALPHA = body * opacity * shown * smoothstep(-0.1, 1.6, above);
}
