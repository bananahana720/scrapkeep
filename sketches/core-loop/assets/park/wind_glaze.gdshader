shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// World 3's speed cloth: weathered sailcloth sewn from lengths that run the way it pushes, tarred marks for "faster",
// roped and pegged along its edge. Everything is measured in metres, so a strip may be 8 or 80 m wide.
// UV.y  = metres along the strip. The push works both ways, so every mark reads the same from both ends.
// UV2.x = metres to the nearest edge.
// UV2.y = metres across, from the middle line.
uniform sampler2D weave : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;

const float LENGTH_M = 4.0;
// It lies under the runners of highdraft_cloth.gd, which share its lift over the ground.
const float UNDER_M = 0.05;
const vec3 CANVAS = vec3(0.60, 0.525, 0.415);
const vec3 OCHRE = vec3(0.60, 0.31, 0.085);
const vec3 TAR = vec3(0.105, 0.068, 0.042);
const vec3 THREAD = vec3(0.17, 0.115, 0.07);
const vec3 ROPE = vec3(0.36, 0.27, 0.16);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// A line of the given half width, faded where it gets thinner than a pixel.
float line(float d, float half_w, float px) {
	return (1.0 - smoothstep(half_w, half_w + px, abs(d))) * clamp(half_w * 2.0 / px, 0.0, 1.0);
}

void vertex() {
	VERTEX.y -= UNDER_M;
}

void fragment() {
	vec2 at = vec2(UV2.y, UV.y);
	vec2 px = max(fwidth(at), vec2(0.0001));
	float edge = UV2.x;
	// One length lies on the middle line.
	float strip = floor(at.x / LENGTH_M + 0.5);
	float in_strip = at.x - strip * LENGTH_M;
	float to_seam = LENGTH_M * 0.5 - abs(in_strip);

	vec3 cloth = CANVAS * mix(0.80, 1.10, hash(vec2(strip, 9.0)));
	cloth = mix(cloth, OCHRE, step(0.70, hash(vec2(strip, 3.0))) * 0.55);
	// Mended places, sewn on.
	vec2 cell = vec2(strip, floor(at.y / 7.0));
	vec2 size = vec2(mix(0.7, 1.4, hash(cell + 4.0)), mix(0.9, 2.2, hash(cell + 7.0)));
	vec2 inside = size - abs(vec2(in_strip, at.y - (cell.y + 0.5) * 7.0) - vec2(0.5, 1.6) * (hash(cell + 11.0) - 0.5));
	float hem = min(inside.x, inside.y);
	float patched = step(0.80, hash(cell + 1.0)) * smoothstep(0.0, max(px.x, px.y), hem);
	cloth = mix(cloth, CANVAS * (hash(cell + 2.0) < 0.5 ? vec3(1.16, 1.12, 1.04) : vec3(0.92, 0.72, 0.48)), patched);
	cloth = mix(cloth, THREAD, 0.75 * patched * line(hem - 0.12, 0.03, max(px.x, px.y)));

	float grime = soft(at * 0.11) * 0.6 + soft(at * 0.43) * 0.4;
	cloth *= mix(0.80, 1.10, grime);
	float near = 1.0 - smoothstep(0.25, 1.2, max(px.x, px.y));
	cloth *= mix(vec3(1.0), texture(weave, at.yx * 0.25 + strip * 0.37).rgb * 1.22, 0.7 * near);
	// Balls have rolled it smooth along its length.
	cloth *= 1.0 - 0.16 * smoothstep(0.55, 0.9, soft(vec2(at.x * 1.3, at.y * 0.06)));

	// Two arrows back to back on every third length: faster, whichever way.
	if (abs(mod(strip + 1.0, 3.0) - 1.0) < 0.5) {
		float along = abs(mod(at.y, 9.0) - 4.5);
		float arrow = line((along - 2.1 + abs(in_strip)) * 0.7071, 0.24, max(px.x, px.y));
		arrow *= step(0.55, along) * smoothstep(0.0, px.x, 1.5 - abs(in_strip));
		cloth = mix(cloth, TAR, arrow * mix(0.72, 0.94, grime));
	}

	// The seams: a folded edge that throws a little shade, and a row of thread on both sides.
	cloth *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.55, to_seam));
	cloth = mix(cloth, cloth * 0.42, line(to_seam, 0.07, px.x));
	cloth = mix(cloth, THREAD, 0.7 * line(to_seam - 0.22, 0.03, px.x));

	// The edge is turned over a rope and pegged down.
	cloth *= mix(0.62, 1.0, smoothstep(0.55, 0.55 + px.x, edge));
	float rope = line(edge - 0.16, 0.14, px.x);
	cloth = mix(cloth, ROPE * (0.72 + 0.5 * abs(sin(at.y * 9.0 + edge * 14.0))), rope);
	vec2 peg = vec2(edge - 0.8, mod(at.y + 2.0, 4.0) - 2.0);
	cloth = mix(cloth, TAR, (1.0 - smoothstep(0.17, 0.17 + max(px.x, px.y), length(peg))));

	// It sags between its seams, creases aslant where it is pulled, and gathers at every peg.
	vec2 fold_at = vec2(at.x * 0.9 + at.y * 0.32, at.y * 0.20 - at.x * 0.10);
	float crease = soft(fold_at) - soft(fold_at + vec2(0.35, 0.0)) + 0.6 * (soft(fold_at * 2.3) - soft(fold_at * 2.3 + vec2(0.3, 0.0)));
	float gather = sin(at.y * 6.0) * exp(-edge * 0.8) * exp(-peg.y * peg.y * 0.6);
	vec2 slope = vec2(0.20 * sin(6.28318 * in_strip / LENGTH_M) + crease * 0.28 * near, gather * 0.25 * near);
	cloth *= 1.0 - 0.22 * crease * near;
	vec3 to_x = dFdx(VERTEX);
	vec3 to_y = dFdy(VERTEX);
	vec2 at_x = dFdx(at);
	vec2 at_y = dFdy(at);
	float turn = sign(at_x.x * at_y.y - at_x.y * at_y.x);
	vec3 across = normalize(to_x * at_y.y - to_y * at_x.y) * turn;
	vec3 along = normalize(to_y * at_x.x - to_x * at_y.x) * turn;
	NORMAL = normalize(NORMAL + across * slope.x + along * slope.y);

	ALBEDO = cloth;
	ROUGHNESS = 0.92;
	SPECULAR = 0.16;
}
