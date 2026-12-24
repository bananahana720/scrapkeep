shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert_wrap;

// One breath of steam or dust: soft cards that face the eye, spread and wear away.
// VERTEX.xz is the corner of a card, UV2 its angle round the middle and how far out and up it sits.
uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.80, 0.72, 0.60, 1.0);
uniform float dense = 0.5;
instance uniform float age = 0.0;
instance uniform float size = 1.0;
instance uniform float ground = -1000.0;

varying float opacity;
varying float above;
varying vec2 offset;

void vertex() {
	float grow = size * mix(0.4, 1.15, 1.0 - (1.0 - age) * (1.0 - age));
	float reach = grow * mix(0.5, 0.36, UV2.y);
	vec3 centre = vec3(cos(UV2.x), 0.0, sin(UV2.x)) * grow * 0.42 * UV2.y;
	centre.y = grow * 0.5 * (fract(UV2.y * 2.7) - 0.5);
	vec3 eye = (MODELVIEW_MATRIX * vec4(centre, 1.0)).xyz;
	// The eye follows the ball through the cloud. A card between the two would hide the ball, so it thins long before the
	// lens and then folds away.
	float near = smoothstep(reach * 0.8, reach * 3.4, length(eye));
	vec2 corner = VERTEX.xz * 2.0 * reach * step(0.001, near);
	eye.xy += corner;
	above = (INV_VIEW_MATRIX * vec4(eye, 1.0)).y - ground;
	offset = vec2(UV2.x * 0.37, UV2.y - age * 0.12);
	opacity = near * dense * (1.0 - age * age);
	POSITION = PROJECTION_MATRIX * vec4(eye, 1.0);
	VERTEX = eye;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 uv = UV * 0.45 + offset;
	float mass = texture(erosion, uv).r;
	float curl = texture(erosion, uv * 2.43 - offset * 1.6).r;
	float body = 1.0 - smoothstep(0.2, 0.92, length(p) + (mass - 0.5) * 0.55 + (curl - 0.5) * 0.3 + age * 0.25);
	// Whatever the noise says, nothing is left at the card's edge.
	body *= 1.0 - smoothstep(0.75, 1.0, length(p));
	NORMAL = normalize(vec3(p.x, -p.y, 0.0) + vec3(vec2(mass, curl) * 0.5 - 0.25, max(0.15, 1.0 - dot(p, p))));
	ALBEDO = tint.rgb * (0.85 + 0.3 * curl);
	ROUGHNESS = 1.0;
	// It lies against the ground without a cut line.
	ALPHA = body * opacity * smoothstep(-0.1, 1.2, above);
}
