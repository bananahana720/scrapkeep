// Filter scan normals with UV gradients. Differentiating noisy relief for lighting flickers as pixel pairs change.
#ifndef SCRAPKEEP_WORLD_SURFACE
#define SCRAPKEEP_WORLD_SURFACE

#include "res://assets/shaders/water_marks.gdshaderinc"
#include "res://assets/shaders/painted.gdshaderinc"
#include "res://assets/shaders/world_patch.gdshaderinc"

global uniform sampler2DArray world_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray world_nr : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D world_deposits : filter_linear_mipmap, repeat_disable;
// What lies on the rock: dry-stone paving in red, the ground beside a ball's track in green, canvas in blue.
global uniform sampler2D world_cover : filter_linear, repeat_disable;
global uniform sampler2D world_lava : filter_linear, repeat_disable;
global uniform sampler2D world_bedding : filter_linear, repeat_enable;
global uniform sampler2DArray world_works : filter_linear_mipmap, repeat_disable;
global uniform vec4 world_works_rect;
global uniform vec2 world_dip;
global uniform vec3 world_excavation;
global uniform float world_column_m;
global uniform vec4 world_beds;
global uniform vec4 world_floor_layers;

struct Surface {
	vec3 albedo;
	vec3 normal;
	float roughness;
	float occlusion;
};

struct WorldScan {
	vec4 ah;
	vec3 slope;
	float roughness;
};

// world_finish() shades no hollow below this, so how open two scans are differs by at most 1 less this.
const float WORLD_LEAST_OPEN = 0.72;

// Whether any pixel of this block of two by two says so. Slopes are measured across such a block, so its four pixels
// must go the same way.
bool world_any(bool here) {
	float any = float(here);
	any = max(any, abs(dFdxFine(any)));
	any = max(any, abs(dFdyFine(any)));
	return any > 0.5;
}

// A ground is soil, rock or, on a narrow band of slopes, both. Each is computed only where it shows. Rock begins where
// `flatness`, more or less by what the two scans' hollows add (`uneven`), is under `soil`. From `rock` down it is alone.
bool world_soil_shows(float flatness, float rock, float uneven) {
	return world_any(flatness + uneven * (1.0 - WORLD_LEAST_OPEN) > rock);
}

bool world_rock_shows(float flatness, float soil, float uneven, float soil_open) {
	return world_any(flatness + uneven * (soil_open - 1.0) < soil);
}

Surface world_unseen(vec3 n) {
	return Surface(vec3(0.0), n, 1.0, 1.0);
}

// The scans use OpenGL normals. Green points towards decreasing texture V.
// Slope in xyz, along `u` and `v`, and roughness in w.
vec4 world_tilt(float layer, vec2 uv, vec2 dx, vec2 dy, vec3 u, vec3 v) {
	vec4 nr = textureGrad(world_nr, vec3(uv, layer), dx, dy);
	vec2 tilt = nr.rg * 2.0 - 1.0;
	return vec4((u * tilt.x - v * tilt.y) / max(0.5, nr.b * 2.0 - 1.0), nr.a);
}

WorldScan world_plane(float layer, vec2 uv, vec2 dx, vec2 dy, vec3 u, vec3 v) {
	vec4 tilt = world_tilt(layer, uv, dx, dy, u, v);
	return WorldScan(textureGrad(world_ah, vec3(uv, layer), dx, dy), tilt.xyz, tilt.w);
}

// Where one scan goes over into another, the stones that stand higher cover first. The height of one of the two, from 0
// to 1, already says at most places that the other is hidden whatever its own height is, and then it is not read.
const float BLEND_UNDER = 0.27;
const float BLEND_OVER = 0.73;
const float BLEND_HEIGHT = 0.26;

bool world_over_shows(float under, float amount) {
	return amount + (1.0 - under) * BLEND_HEIGHT > BLEND_UNDER;
}

bool world_over_shows(WorldScan under, float amount) {
	return world_over_shows(under.ah.a, amount);
}

float world_blend_share(float under, float over, float amount) {
	return smoothstep(BLEND_UNDER, BLEND_OVER, amount + (over - under) * BLEND_HEIGHT);
}

WorldScan world_blend(WorldScan a, WorldScan b, float amount) {
	float t = world_blend_share(a.ah.a, b.ah.a, amount);
	return WorldScan(mix(a.ah, b.ah, t), mix(a.slope, b.slope, t), mix(a.roughness, b.roughness, t));
}

// Lifts the soil scan to dry desert dust, on the flats and on every ledge.
const vec3 WORLD_DUST = vec3(1.38, 1.69, 2.24);
const vec3 WORLD_X = vec3(1.0, 0.0, 0.0);
const vec3 WORLD_Y = vec3(0.0, 1.0, 0.0);
const vec3 WORLD_Z = vec3(0.0, 0.0, 1.0);

WorldScan world_flat(float layer, vec2 p, vec2 dx, vec2 dy, float metres) {
	return world_plane(layer, p / metres, dx / metres, dy / metres, WORLD_X, WORLD_Z);
}

// Use the triangle under this pixel for projection. Interpolated normals
// still light the wall, but can aim straight up halfway round a sharp lip.
vec3 world_facet(vec3 p, vec3 n) {
	vec3 a = cross(dFdx(p), dFdy(p));
	return dot(a, a) > 1e-22 ? normalize(a) * (dot(a, n) < 0.0 ? -1.0 : 1.0) : n;
}

// Turn the second cut almost upside down so bedding stays nearly horizontal.
// Rotate gradients and the normal basis with the scan.
// The cut that shows more is read first, and the other only if it may show, as in world_over_shows(). Slope and roughness
// are a texture of their own. They are read last, for what has come to show.
WorldScan world_cut(float layer, vec2 uv, vec2 dx, vec2 dy, vec3 u, vec3 v, float cut) {
	const mat2 turn = mat2(vec2(-0.989, 0.148), vec2(-0.148, -0.989));
	vec2 uv_b = turn * uv * 0.78 + vec2(0.37, 0.64);
	vec2 dx_b = turn * dx * 0.78;
	vec2 dy_b = turn * dy * 0.78;
	bool second = cut >= 0.5;
	float share = min(cut, 1.0 - cut);
	vec4 ah = textureGrad(world_ah, vec3(second ? uv_b : uv, layer), second ? dx_b : dx, second ? dy_b : dy);
	float t = 0.0;
	if (share + (1.0 - ah.a) * 0.27 > 0.42) {
		vec4 far = textureGrad(world_ah, vec3(second ? uv : uv_b, layer), second ? dx : dx_b, second ? dy : dy_b);
		t = smoothstep(0.42, 0.58, share + (far.a - ah.a) * 0.27);
		ah = mix(ah, far, t);
	}
	float turned = second ? 1.0 - t : t;
	vec4 tilt = vec4(0.0);
	if (turned < 1.0) { tilt += (1.0 - turned) * world_tilt(layer, uv, dx, dy, u, v); }
	if (turned > 0.0) {
		tilt += turned * world_tilt(layer, uv_b, dx_b, dy_b, turn[0].x * u + turn[1].x * v, turn[0].y * u + turn[1].y * v);
	}
	return WorldScan(ah, tilt.xyz, tilt.w);
}

WorldScan world_stone(float layer, vec3 p, vec3 dx, vec3 dy, vec3 w, float metres, float cut) {
	vec3 q = p / metres;
	vec3 du = dx / metres;
	vec3 dv = dy / metres;
	WorldScan s = WorldScan(vec4(0.0), vec3(0.0), 0.0);
	if (w.x > 0.0) {
		WorldScan a = world_cut(layer, q.zy, du.zy, dv.zy, WORLD_Z, -WORLD_Y, cut);
		s.ah += w.x * a.ah;
		s.slope += w.x * a.slope;
		s.roughness += w.x * a.roughness;
	}
	if (w.y > 0.0) {
		WorldScan b = world_cut(layer, q.xz, du.xz, dv.xz, WORLD_X, WORLD_Z, cut);
		s.ah += w.y * b.ah;
		s.slope += w.y * b.slope;
		s.roughness += w.y * b.roughness;
	}
	if (w.z > 0.0) {
		WorldScan c = world_cut(layer, q.xy, du.xy, dv.xy, WORLD_X, -WORLD_Y, cut);
		s.ah += w.z * c.ah;
		s.slope += w.z * c.slope;
		s.roughness += w.z * c.roughness;
	}
	return s;
}

Surface world_finish(WorldScan s, vec3 p, vec3 n, float pixel, float moisture) {
	vec2 traces = water_marks(p);
	float wet = max(moisture, traces.x);
	s.ah.rgb = mix(s.ah.rgb, s.ah.rgb * 1.3 + vec3(0.18, 0.16, 0.135), 0.67 * traces.y);
	vec3 slope = s.slope - n * dot(n, s.slope);
	float fine = 1.0 - smoothstep(0.025, 0.24, pixel);
	vec3 normal = normalize(n + slope * mix(0.22, 0.84, fine));
	float gloss = mix(max(s.roughness, 0.82), s.roughness, fine);
	float cavity = 1.0 - (1.0 - WORLD_LEAST_OPEN) * (1.0 - smoothstep(0.05, 0.45, s.ah.a));
	return Surface(s.ah.rgb * (1.0 - 0.52 * wet), normal, mix(gloss, 0.32, wet), cavity);
}

// Each texel is centred on a two-metre ground sample. Distances saturate
// at 24 m in the graph bake. The third channel stores rise over run.
vec4 world_deposit_at(vec3 p) {
	vec2 coord = (p.xz * 0.5 + 400.5) / 801.0;
	return texture(world_deposits, coord) * vec4(24.0, 24.0, 1.0, 24.0);
}

// Beside a mark that a ball left, the road's own wheel ruts step back.
float world_ruts_at(vec3 p) {
	return 1.0 - texture(world_cover, (p.xz * 0.5 + 400.5) / 801.0).g;
}

// Road centreline, foot of a steep slope, grade and watercourse.
vec4 world_deposit_masks(vec3 p, vec4 field, float wear) {
	float grit = world_patch(p.xz * 1.45) - 0.5;
	float drift = world_patch(p.xz * 0.26 + 3.7) - 0.5;
	float edge = field.r + 1.7 * drift + 0.72 * grit;
	float lane = 1.0 - smoothstep(4.0, 6.5, edge);
	float shoulder = smoothstep(4.0, 5.6, edge) * (1.0 - smoothstep(5.5, 7.9, edge));
	float sediment = field.a + 1.54 * drift + 1.1 * grit;
	float fan = 1.0 - smoothstep(0.0, 13.0, field.g);
	float mud = (1.0 - smoothstep(0.14, 1.65, sediment)) * (1.0 - smoothstep(0.04, 0.26, field.b));
	float stream = (1.0 - smoothstep(3.4, 6.0, sediment)) * (1.0 - mud);
	float rubble = smoothstep(0.29, 0.55, field.b) * fan;
	float gravel = max(shoulder * 0.61, max(rubble * 0.56, stream * (0.36 + 0.19 * fan))) * (1.0 + 0.51 * grit);
	float slab = smoothstep(0.12, 0.36, field.b + 0.16 * drift + 0.08 * grit) * (1.0 - stream);
	return vec4(max(wear, lane), gravel, slab * (1.0 - rubble), mud);
}

// How one patch of the floor lies: the cosine and sine of its turn, and where its scan begins.
vec4 world_patch_lie(vec2 cell) {
	vec2 seed = vec2(world_grain(cell), world_grain(cell + 8.51));
	float angle = seed.x * TAU;
	return vec4(cos(angle), sin(angle), seed);
}

vec4 world_patch_ah(float layer, vec4 lie, vec2 q, vec2 dx, vec2 dy) {
	mat2 turn = mat2(lie.xy, vec2(-lie.y, lie.x));
	return textureGrad(world_ah, vec3(turn * q + lie.zw, layer), turn * dx, turn * dy);
}

vec4 world_patch_tilt(float layer, vec4 lie, vec2 q, vec2 dx, vec2 dy) {
	mat2 turn = mat2(lie.xy, vec2(-lie.y, lie.x));
	return world_tilt(layer, turn * q + lie.zw, turn * dx, turn * dy, vec3(lie.x, 0.0, -lie.y), vec3(lie.y, 0.0, lie.x));
}

// Overlapping patches share no tile edge. A stone crossing a boundary
// stays with its own scan until the next higher stone covers it.
// The nearest of the four patches is read first and each other only if it may show. See world_cut().
WorldScan world_scatter(float layer, vec2 p, vec2 dx, vec2 dy, float size) {
	vec2 grid = mat2(vec2(0.206, 0.102), vec2(-0.102, 0.206)) * p + vec2(world_patch(p * 0.67), world_patch(p * 0.54)) * 0.14;
	vec2 cell = floor(grid);
	vec2 f = fract(grid);
	vec2 near = step(vec2(0.5), f);
	vec2 far = 1.0 - near;
	vec2 share = min(f, 1.0 - f);
	vec2 q = p / size;
	dx /= size;
	dy /= size;
	vec4 lie_a = world_patch_lie(world_next(cell, near));
	vec4 lie_b = vec4(0.0);
	vec4 lie_c = vec4(0.0);
	vec4 lie_d = vec4(0.0);
	vec4 ah = world_patch_ah(layer, lie_a, q, dx, dy);
	float along = 0.0;
	float beyond = 0.0;
	float up = 0.0;
	if (world_over_shows(ah.a, share.x)) {
		lie_b = world_patch_lie(world_next(cell, vec2(far.x, near.y)));
		vec4 b = world_patch_ah(layer, lie_b, q, dx, dy);
		along = world_blend_share(ah.a, b.a, share.x);
		ah = mix(ah, b, along);
	}
	if (world_over_shows(ah.a, share.y)) {
		lie_c = world_patch_lie(world_next(cell, vec2(near.x, far.y)));
		vec4 row = world_patch_ah(layer, lie_c, q, dx, dy);
		if (world_over_shows(row.a, share.x)) {
			lie_d = world_patch_lie(world_next(cell, far));
			vec4 d = world_patch_ah(layer, lie_d, q, dx, dy);
			beyond = world_blend_share(row.a, d.a, share.x);
			row = mix(row, d, beyond);
		}
		up = world_blend_share(ah.a, row.a, share.y);
		ah = mix(ah, row, up);
	}
	vec4 shown = vec4((1.0 - along) * (1.0 - up), along * (1.0 - up), (1.0 - beyond) * up, beyond * up);
	vec4 tilt = vec4(0.0);
	if (shown.x > 0.0) { tilt += shown.x * world_patch_tilt(layer, lie_a, q, dx, dy); }
	if (shown.y > 0.0) { tilt += shown.y * world_patch_tilt(layer, lie_b, q, dx, dy); }
	if (shown.z > 0.0) { tilt += shown.z * world_patch_tilt(layer, lie_c, q, dx, dy); }
	if (shown.w > 0.0) { tilt += shown.w * world_patch_tilt(layer, lie_d, q, dx, dy); }
	return WorldScan(ah, tilt.xyz, tilt.w);
}

WorldScan world_gravel(vec2 p, vec2 dx, vec2 dy, float foot) {
	float size = mix(0.48, 0.95, foot);
	WorldScan s = world_scatter(world_floor_layers.z, p, dx, dy, size);
	float far = smoothstep(0.025, 0.15, max(length(dx), length(dy)) / size);
	s.slope *= 1.0 - far;
	s.ah.rgb = mix(s.ah.rgb, vec3(0.2, 0.145, 0.086), far);
	s.roughness = mix(s.roughness, 0.91, far);
	return s;
}

// Wind sorts a desert flat. Sand settles in long tongues, small stones stay
// behind where it was blown off, and worn bedrock shows through between them.
// Returns the sand, the stones and the bedrock.
vec3 world_wind(vec2 p, float grade) {
	vec2 along = mat2(vec2(0.91, -0.41), vec2(0.41, 0.91)) * p;
	float sheet = 0.58 * world_patch(along / vec2(43.0, 13.0)) + 0.42 * world_patch(along / vec2(9.7, 3.4) + 5.3);
	float level = 1.0 - smoothstep(0.09, 0.3, grade);
	float shelf = 0.68 * world_patch(p / 7.3 + 2.1) + 0.32 * world_patch(p / 1.7 + 9.4);
	return level * vec3(smoothstep(0.47, 0.66, sheet), 1.0 - smoothstep(0.27, 0.47, sheet),
			smoothstep(0.66, 0.79, shelf) * (1.0 - smoothstep(0.5, 0.62, sheet)));
}

WorldScan world_soil(vec2 p, vec2 dx, vec2 dy, float sand) {
	WorldScan s = world_scatter(world_floor_layers.x, p, dx, dy, 1.5);
	s.ah.rgb *= WORLD_DUST;
	s.ah.rgb = mix(s.ah.rgb, vec3(0.5, 0.29, 0.168) * (0.86 + 0.28 * s.ah.a), 0.66 * sand);
	s.slope *= 1.0 - 0.68 * sand;
	s.ah.a = mix(s.ah.a, 0.36 + 0.2 * s.ah.a, sand);
	return s;
}

#include "res://assets/shaders/quarry_surface.gdshaderinc"
#include "res://assets/shaders/basalt_surface.gdshaderinc"

#ifdef ROCK_DEPTH
#include "res://assets/shaders/rock_depth.gdshaderinc"
#endif

// Loose blocks carry their bedding frame through a fixed waterline. A shader that defines ROCK_DEPTH gives the way
// from the camera to p as `eye` and gets back in `own_shade` how much sun and sky reach into the relief.
Surface world_rock(vec3 p, vec3 n, float cover, float wet, vec3 shore, vec3 eye, out vec2 own_shade) {
	own_shade = vec2(1.0);
	if (world_column_m > 0.0) {
		return basalt_rock(p, n, cover, wet, shore);
	}
	if (world_excavation.z > 0.0) {
		return quarry_rock(p, n, cover, wet, shore);
	}
	float fold = world_patch(p.xz / 18.0);
	if (world_beds.x == 0.0) {
		vec3 dry = mix(vec3(0.22, 0.095, 0.06), vec3(0.38, 0.24, 0.17), fold);
		return Surface(dry * (1.0 - 0.52 * wet), n, mix(0.84, 0.32, wet), 1.0);
	}
	vec3 facet = world_facet(p, n);
	vec3 w = max(pow(abs(facet), vec3(8.0)) - 0.001, vec3(0.0));
	w /= dot(w, vec3(1.0));
	float bed = p.y + dot(p.xz, world_dip) + 0.21 * (fold - 0.5);
	vec2 along = vec2(p.x + p.z, bed);
	float breakage = world_patch(along / 4.6);
	float cut = world_patch(vec2(p.x - p.z, bed) / 2.3);
	vec3 q = vec3(p.x, -bed, p.z);
	q.xz += vec2(breakage, -breakage) * 0.54;
	q.y += 0.14 * cut;
	vec2 ground_dx = dFdx(p.xz);
	vec2 ground_dy = dFdy(p.xz);
	vec3 dx = dFdx(q);
	vec3 dy = dFdy(q);
	float pixel = max(length(dx), length(dy));
	// A scan 23 m wide shows nothing of a step into the wall, so it is read once, on the face.
	WorldScan fault = world_stone(world_beds.z, q + vec3(17.0, 5.2, -3.0), dx, dy, w, 23.0, 1.0 - breakage);
#ifdef ROCK_DEPTH
	Sunk carved = rock_sink(q, dx, dy, facet, w, fault.ah.a, breakage, cut, eye);
	bool across = w.x > w.z;
	p += vec3(across ? 0.0 : carved.shift.x, -carved.shift.y, across ? carved.shift.x : 0.0);
	shore.y -= carved.shift.y;
	bed -= carved.shift.y;
	q += vec3(across ? 0.0 : carved.shift.x, carved.shift.y, across ? carved.shift.x : 0.0);
	own_shade = vec2(carved.sunlit, carved.open);
#endif
	// Keep the continuous gradients of the uncut rock across UV jumps.
	float h = bed + (fault.ah.a - 0.5) * 0.32 + 0.09 * (cut - 0.5);
	float phase = h / world_beds.x;
	vec4 strata = textureLod(world_bedding, vec2(phase, 0.25), 0.0);
	float hard = strata.a;
	float below = textureLod(world_bedding, vec2(phase, 0.75), 0.0).g;
	// Choose one block at a joint. An interpolated key would step
	// through dozens of offsets across a single filtered texel.
	int index = int(fract(phase) * float(textureSize(world_bedding, 0).x));
	float key = floor(phase) + round(texelFetch(world_bedding, ivec2(index, 1), 0).r * 255.0);
	float blur = 0.7 * pixel / world_beds.x;
	vec3 lower = textureLod(world_bedding, vec2(phase - blur, 0.25), 0.0).rgb;
	vec3 upper = textureLod(world_bedding, vec2(phase + blur, 0.25), 0.0).rgb;
	strata.rgb = (lower + 2.0 * strata.rgb + upper) * 0.25;
	vec2 span = vec2(4.0) + 7.0 * vec2(world_grain(vec2(key, 3.5)), world_grain(vec2(4.3, key)));
	vec2 grid = (q.xz + vec2(0.23, 0.17) * (fault.ah.a - 0.5)) / span + vec2(0.27, 0.61) * key;
	vec2 cell = floor(grid) + vec2(key, -key);
	vec2 edge = abs(fract(grid + 0.5) - 0.5) * span;
	float joint = min(mix(edge.x, 2.0, w.x), mix(edge.y, 2.0, w.z));
	float crack = (1.0 - smoothstep(0.01, 0.065, joint)) * (1.0 - smoothstep(0.018, 0.045, pixel));
	vec3 offset = vec3(world_grain(cell), world_grain(cell.yx + 8.1), world_grain(cell + 3.7));
	float mirror = offset.z > 0.5 ? -1.0 : 1.0;
	vec3 flip = vec3(mirror, 1.0, mirror);
	vec3 block = q * flip + offset * 17.0;
	// The one of the two that shows more is read first, and the other only if it shows.
	float blocky = 0.11 + 0.56 * hard + 0.23 * cut;
	bool shaly = blocky < 0.5;
	WorldScan s = world_stone(shaly ? world_beds.y : world_beds.z, block, dx * flip, dy * flip, w,
			shaly ? 1.83 : 5.75, shaly ? cut : breakage);
	vec3 shale_tone = vec3(0.208, 0.090, 0.036);
	vec3 block_tone = vec3(0.314, 0.200, 0.106);
	s.ah.rgb /= shaly ? shale_tone : block_tone;
	float share = min(blocky, 1.0 - blocky);
	if (world_over_shows(s, share)) {
		WorldScan other = world_stone(shaly ? world_beds.z : world_beds.y, block, dx * flip, dy * flip, w,
				shaly ? 5.75 : 1.83, shaly ? breakage : cut);
		other.ah.rgb /= shaly ? block_tone : shale_tone;
		s = world_blend(s, other, share);
	}
	s.slope *= flip;
	float cleft = smoothstep(0.1, 0.6, fault.ah.a);
	s.ah.rgb *= strata.rgb * (0.69 + 0.42 * cleft) * (0.88 + 0.21 * fold) * (1.0 - 0.49 * crack);
	s.slope += 0.39 * fault.slope;
#ifdef ROCK_DEPTH
	s.slope += vec3(across ? 0.0 : carved.slope.x, -carved.slope.y, across ? carved.slope.x : 0.0);
#endif

	// Ledge runoff gathers in narrow tongues, then tapers with the fall.
	float along_wall = p.x + p.z;
	vec2 flow = vec2(along_wall, bed / 12.0);
	float blot = 0.69 * world_patch(flow) + 0.31 * world_patch(flow * 2.54 + 8.27);
	float tongue = blot * (1.0 - 0.42 * below) * (1.12 - 0.34 * s.ah.a);
	float varnish = smoothstep(0.57, 0.66, tongue) * (1.0 - smoothstep(0.84, 1.0, below));
	varnish *= 1.0 - smoothstep(0.28, 0.65, facet.y);
	if (world_over_shows(s, 0.55 * varnish)) {
		WorldScan dark = world_stone(world_beds.w, q, dx, dy, w, 3.9, cut);
		dark.ah.rgb *= vec3(1.09, 1.28, 1.84);
		s = world_blend(s, dark, 0.55 * varnish);
	}
	float sand = cover * smoothstep(0.55, 0.72, facet.y);
	if (world_over_shows(s, sand)) {
		WorldScan dust = world_flat(world_floor_layers.x, p.xz, ground_dx, ground_dy, 1.5);
		dust.ah.rgb *= WORLD_DUST;
		s = world_blend(s, dust, sand);
	}
	return world_finish(s, shore, n, pixel, wet);
}

Surface world_rock(vec3 p, vec3 n, float cover, float wet, vec3 shore) {
	vec2 own_shade;
	return world_rock(p, n, cover, wet, shore, vec3(0.0), own_shade);
}

// World metres in, world normal out. Cover settles only on upward faces.
Surface world_rock(vec3 p, vec3 n, float cover, float wet) {
	return world_rock(p, n, cover, wet, p);
}

// Soil under packed road, loose gravel, exposed slab and dried mud (RGBA).
Surface world_ground(vec3 p, vec3 n, vec4 masks, float wet) {
	vec4 field = world_deposit_at(p);
	if (world_column_m > 0.0) {
		return basalt_ground(p, n, masks, field, wet);
	}
	if (world_excavation.z > 0.0) {
		return quarry_ground(p, n, masks, field, wet);
	}
	float wash = world_patch(p.xz / 36.0);
	if (world_beds.x == 0.0) {
		vec3 dry = mix(vec3(0.31, 0.155, 0.079), vec3(0.49, 0.32, 0.19), wash);
		return Surface(dry * (1.0 - 0.52 * wet), n, mix(0.85, 0.32, wet), 1.0);
	}
	vec2 dx = dFdx(p.xz);
	vec2 dy = dFdy(p.xz);
	vec3 wind = world_wind(p.xz, field.b) * (1.0 - max(masks.r, masks.a));
	masks.g = max(masks.g, 0.42 * wind.y * smoothstep(8.0, 11.0, field.g));
	masks.b = max(masks.b, 0.78 * wind.z);
	WorldScan s = world_soil(p.xz, dx, dy, wind.x);
	if (world_over_shows(s, masks.b)) {
		WorldScan slab = world_flat(3.0, p.xz, dx, dy, 4.3);
		slab.ah.rgb *= vec3(0.8, 0.95, 1.22);
		s = world_blend(s, slab, masks.b);
	}
	if (world_over_shows(s, masks.a)) {
		s = world_blend(s, world_flat(world_floor_layers.w, p.xz, dx, dy, 2.0), masks.a);
	}
	if (world_over_shows(s, masks.g * (0.38 + 1.16))) {
		WorldScan shingle = world_gravel(p.xz, dx, dy, field.g < 8.0 ? 1.0 : 0.0);
		shingle.ah.rgb *= vec3(1.89, 1.36, 1.12);
		float pebbles = masks.g * (0.38 + 1.16 * shingle.ah.a);
		s = world_blend(s, shingle, pebbles);
	}
	if (masks.r > 0.0 && world_over_shows(s, masks.r + (1.0 - s.ah.a) * 0.46)) {
		WorldScan packed = world_scatter(world_floor_layers.y, p.xz, dx, dy, 2.53);
		float rut = abs(field.r - 3.5 + 0.19 * (world_patch(p.xz * 0.5) - 0.5));
		float wheel = (1.0 - smoothstep(0.16, 0.42, rut)) * (1.0 - smoothstep(0.13, 0.4, length(dx) + length(dy)));
		wheel *= world_ruts_at(p);
		packed.ah.rgb *= vec3(1.21, 1.23, 1.29) * (1.0 + 0.37 * wheel);
		packed.slope *= 1.0 - 0.56 * wheel;
		packed.roughness *= 1.0 - 0.14 * wheel;
		s = world_blend(s, packed, masks.r + (packed.ah.a - s.ah.a) * 0.46);
	}
	s.ah.rgb *= 0.84 + 0.36 * wash;
	return world_finish(s, p, n, max(length(dx), length(dy)), wet);
}

#include "res://assets/shaders/mine_ground.gdshaderinc"

#endif
