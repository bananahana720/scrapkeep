shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// The net under the parks with open sky: undyed hemp, knotted by hand. From a deck only its heavy ropes show against the
// cloud, far off nothing of it does. The fine mesh comes in while you fall, well before it catches you.
uniform vec4 hemp : source_color = vec4(0.84, 0.79, 0.69, 1.0);
// The same rope from afar, mostly its shaded side. Cooler, or a low sun would turn it orange.
uniform vec4 hemp_far : source_color = vec4(0.55, 0.585, 0.61, 1.0);
uniform vec4 tar : source_color = vec4(0.27, 0.22, 0.18, 1.0);
uniform vec4 flash : source_color = vec4(1.0, 0.93, 0.74, 1.0);
uniform float rope_step = 30.0;
uniform float rope_width = 0.70;
uniform float cord_step = 3.6;
uniform float cord_width = 0.17;
// How high over the net the lens is when the fine mesh begins and when it is all there, and how far off it ends.
uniform vec2 mesh_high = vec2(64.0, 47.0);
uniform vec2 mesh_far = vec2(150.0, 80.0);
// Metres from the lens where the heavy ropes begin to go and are gone.
uniform vec2 ropes_far = vec2(170.0, 290.0);
// Metres from the lens where a rope is gone and where it is whole. A thrown ball takes the camera through the net.
uniform vec2 lens_near = vec2(1.5, 5.0);
// World X/Z, how far the net is pushed down there, and how wide the dent is.
uniform vec4 dent = vec4(0.0, 0.0, 0.0, 46.0);
// A net that hangs on a hinge takes its ropes along when it turns. One that lies still counts them in the world.
uniform bool swings = false;

// The two ways the ropes run, 64 degrees apart, so the cells are diamonds. Neither is a way you roll.
const vec2 ONE_WAY = vec2(0.6691, 0.7431);
const vec2 OTHER_WAY = vec2(-0.3746, 0.9272);

varying vec3 at;
varying vec2 lies;
varying float pull;

float chance(float a, float b) {
	vec3 v = fract(vec3(a, b, a) * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

// Where the rope with this number lies. No two cells are the same size.
float line_at(float number, float loose, float seed) {
	return number + loose * (chance(number, seed) - 0.5);
}

// The share of a pixel this wide that a strip covers. Exact, so a thin rope fades and never sparkles.
float share(float away, float wide, float pixel) {
	return clamp(min(away + 0.5 * pixel, 0.5 * wide) - max(away - 0.5 * pixel, -0.5 * wide), 0.0, pixel) / pixel;
}

// Ropes across `p.x`, tied to those across `p.y`. Between two knots each hangs through, as slack rope does.
// x: how much of the pixel is rope. y: from -1 on one side of the rope to 1 on the other.
vec2 ropes(vec2 p, vec2 pixel, float step_m, float wide, float loose, float slack, vec2 seed) {
	vec2 cell = p / step_m;
	float before = floor(cell.y);
	before -= step(cell.y, line_at(before, loose, seed.y));
	before += step(line_at(before + 1.0, loose, seed.y), cell.y);
	float from = line_at(before, loose, seed.y);
	float span = line_at(before + 1.0, loose, seed.y) - from;
	float t = clamp((cell.y - from) / span, 0.0, 1.0);
	float hang = 4.0 * t * (1.0 - t) * slack * span;
	// Drawn tight at its ends, so it swells toward the knot.
	float here = wide * (1.0 + 0.55 * exp(-min(t, 1.0 - t) * span * step_m / (2.0 * wide)));
	vec2 seen = vec2(0.0);
	float middle = floor(cell.x + 0.5);
	for (int i = -1; i <= 1; i++) {
		float number = middle + float(i);
		float way = chance(number + 0.5, before + seed.x) * 1.5 - 0.5;
		float away = (cell.x - line_at(number, loose, seed.x) - hang * way) * step_m;
		float much = share(away, here, pixel.x);
		seen.y = mix(seen.y, clamp(away / (0.5 * here), -1.0, 1.0), step(seen.x, much) * step(0.0001, much));
		seen.x = min(seen.x + much, 1.0);
	}
	return seen;
}

// The knot nearest to this place. x: how much of the pixel it fills, y and z: where in it, from -1 to 1.
vec3 knots(vec2 p, vec2 pixel, float step_m, float wide, float loose, vec2 seed) {
	vec2 cell = p / step_m;
	vec2 number = floor(cell + 0.5);
	vec2 off = vec2(cell.x - line_at(number.x, loose, seed.x), cell.y - line_at(number.y, loose, seed.y));
	vec2 next = number + vec2(off.x > 0.0 ? 1.0 : -1.0, off.y > 0.0 ? 1.0 : -1.0);
	vec2 other = vec2(cell.x - line_at(next.x, loose, seed.x), cell.y - line_at(next.y, loose, seed.y));
	bvec2 closer = lessThan(abs(other), abs(off));
	off = vec2(closer.x ? other.x : off.x, closer.y ? other.y : off.y) * step_m;
	number = vec2(closer.x ? next.x : number.x, closer.y ? next.y : number.y);
	// Tied by hand: lumps where the turns of the lashing cross, no two alike.
	float turn = atan(off.y, off.x);
	float bulge = 1.0 + 0.16 * sin(2.0 * turn + TAU * chance(number.x, number.y + 0.5)) + 0.09 * sin(5.0 * turn + TAU * chance(number.y, number.x + 0.5));
	float away = length(off) / bulge;
	float soft = max(max(pixel.x, pixel.y), 0.02);
	float fill = min(1.0, wide * wide / (soft * soft));
	return vec3((1.0 - smoothstep(0.5 * wide - 0.5 * soft, 0.5 * wide + 0.5 * soft, away)) * fill, clamp(2.0 * off / wide, -1.0, 1.0));
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lies = swings ? VERTEX.xz : at.xz;
	float reach = clamp(1.0 - length(at.xz - dent.xy) / dent.w, 0.0, 1.0);
	pull = reach * reach * step(0.05, abs(dent.z));
	VERTEX.y -= dent.z * reach * reach;
	at.y -= dent.z * reach * reach;
}

// Lays one set of ropes over what is there already.
void lay(inout vec4 cloth, vec2 rope, vec2 side, float along, float wide, float pixel, float far_off) {
	// Round and laid of three strands. The light comes from one side, the other stays dark.
	float near = 1.0 - smoothstep(0.06 * wide, 0.28 * wide, pixel);
	float round_dark = 1.0 - 0.45 * rope.y * rope.y - 0.18 * rope.y * sign(side.x + 0.3 * side.y);
	float strands = 0.5 + 0.5 * sin(TAU * (along / (1.5 * wide) + 0.45 * rope.y));
	vec3 c = mix(hemp.rgb * mix(0.78, round_dark * (0.80 + 0.32 * strands), near), hemp_far.rgb, far_off);
	cloth = vec4(mix(cloth.rgb, c, rope.x), max(cloth.a, rope.x));
}

void tie(inout vec4 cloth, vec3 knot, vec3 colour) {
	// Turns of cord over a lump that is bright on one side.
	float turns = 0.5 + 0.5 * sin(9.0 * (knot.y + 0.35 * knot.z) + 2.0 * knot.z * knot.z);
	float light = 1.1 - 0.45 * dot(knot.yz, knot.yz) + 0.35 * (knot.z - knot.y);
	cloth = vec4(mix(cloth.rgb, colour * max(light, 0.35) * (0.72 + 0.5 * turns), knot.x), max(cloth.a, knot.x));
}

void fragment() {
	float metres = length(VERTEX);
	vec2 p = vec2(dot(lies, vec2(ONE_WAY.y, -ONE_WAY.x)), dot(lies, vec2(OTHER_WAY.y, -OTHER_WAY.x)));
	vec2 pixel = max(fwidth(p), vec2(0.0005));
	float fine = smoothstep(mesh_high.x, mesh_high.y, CAMERA_POSITION_WORLD.y - at.y) * smoothstep(mesh_far.x, mesh_far.y, metres);
	float heavy = 1.0 - smoothstep(ropes_far.x, ropes_far.y, metres);
	float far_off = smoothstep(60.0, 125.0, metres);
	vec4 cloth = vec4(mix(hemp.rgb * 0.78, hemp_far.rgb, far_off), 0.0);
	if (fine > 0.0) {
		lay(cloth, ropes(p, pixel, cord_step, cord_width, 0.35, 0.09, vec2(3.0, 10.0)), ONE_WAY, p.y, cord_width, pixel.x, far_off);
		lay(cloth, ropes(p.yx, pixel.yx, cord_step, cord_width, 0.35, 0.09, vec2(10.0, 3.0)), OTHER_WAY, p.x, cord_width, pixel.y, far_off);
		tie(cloth, knots(p, pixel, cord_step, 2.6 * cord_width, 0.35, vec2(3.0, 10.0)), hemp.rgb * 0.62);
		cloth.a *= fine;
	}
	if (heavy > 0.0) {
		vec4 strong = vec4(cloth.rgb, 0.0);
		lay(strong, ropes(p, pixel, rope_step, rope_width, 0.55, 0.07, vec2(41.0, 48.0)), ONE_WAY, p.y, rope_width, pixel.x, far_off);
		lay(strong, ropes(p.yx, pixel.yx, rope_step, rope_width, 0.55, 0.07, vec2(48.0, 41.0)), OTHER_WAY, p.x, rope_width, pixel.y, far_off);
		tie(strong, knots(p, pixel, rope_step, 2.5 * rope_width, 0.55, vec2(41.0, 48.0)), tar.rgb);
		strong.a *= heavy;
		cloth = vec4(mix(cloth.rgb, strong.rgb, strong.a / max(max(strong.a, cloth.a), 0.001)), max(strong.a, cloth.a));
	}
	ALBEDO = mix(cloth.rgb, flash.rgb, pull * 0.45);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	ALPHA = clamp(cloth.a, 0.0, 1.0) * smoothstep(lens_near.x, lens_near.y, metres);
}
