// Filter scan normals with UV gradients. Differentiating noisy relief for lighting flickers as pixel pairs change.
#ifndef SCRAPKEEP_WORLD_SURFACE
#define SCRAPKEEP_WORLD_SURFACE

#include "res://assets/shaders/water_marks.gdshaderinc"
#include "res://assets/shaders/painted.gdshaderinc"
#include "res://assets/shaders/world_patch.gdshaderinc"
#include "res://assets/shaders/pbr_pom.gdshaderinc"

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

// The scans use OpenGL normals. Green points towards decreasing texture V.
WorldScan world_plane(float layer, vec2 uv, vec2 dx, vec2 dy, vec3 u, vec3 v) {
	vec4 ah = textureGrad(world_ah, vec3(uv, layer), dx, dy);
	vec4 nr = textureGrad(world_nr, vec3(uv, layer), dx, dy);
	vec2 tilt = nr.rg * 2.0 - 1.0;
	return WorldScan(ah, (u * tilt.x - v * tilt.y) / max(0.5, nr.b * 2.0 - 1.0), nr.a);
}

WorldScan world_blend(WorldScan a, WorldScan b, float amount) {
	float t = smoothstep(0.27, 0.73, amount + (b.ah.a - a.ah.a) * 0.26);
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
WorldScan world_cut(float layer, vec2 uv, vec2 dx, vec2 dy, vec3 u, vec3 v, float cut) {
	WorldScan a = world_plane(layer, uv, dx, dy, u, v);
	if (cut <= 0.15) { return a; }
	mat2 turn = mat2(vec2(-0.989, 0.148), vec2(-0.148, -0.989));
	WorldScan b = world_plane(layer, turn * uv * 0.78 + vec2(0.37, 0.64),
			turn * dx * 0.78, turn * dy * 0.78,
			turn[0].x * u + turn[1].x * v, turn[0].y * u + turn[1].y * v);
	float t = smoothstep(0.42, 0.58, cut + (b.ah.a - a.ah.a) * 0.27);
	return WorldScan(mix(a.ah, b.ah, t), mix(a.slope, b.slope, t), mix(a.roughness, b.roughness, t));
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
	vec3 normal = normalize(n + slope * mix(0.22, 0.88, fine));
	float gloss = mix(max(s.roughness, 0.82), s.roughness, fine);
	float cavity = 1.0 - 0.34 * (1.0 - smoothstep(0.05, 0.48, s.ah.a));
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

WorldScan world_floor_cut(float layer, vec2 cell, vec2 p, vec2 dx, vec2 dy, float size) {
	vec2 seed = vec2(world_grain(cell), world_grain(cell + 8.51));
	float angle = seed.x * TAU;
	vec2 axis = vec2(cos(angle), sin(angle));
	mat2 turn = mat2(axis, vec2(-axis.y, axis.x));
	return world_plane(layer, turn * p / size + seed, turn * dx / size, turn * dy / size,
			vec3(axis.x, 0.0, -axis.y), vec3(axis.y, 0.0, axis.x));
}

// Overlapping patches share no tile edge. A stone crossing a boundary
// stays with its own scan until the next higher stone covers it.
WorldScan world_scatter(float layer, vec2 p, vec2 dx, vec2 dy, float size) {
	vec2 grid = mat2(vec2(0.206, 0.102), vec2(-0.102, 0.206)) * p + vec2(world_patch(p * 0.67), world_patch(p * 0.54)) * 0.14;
	vec2 cell = floor(grid);
	vec2 f = fract(grid);
	WorldScan a = world_floor_cut(layer, cell, p, dx, dy, size);
	WorldScan b = world_floor_cut(layer, world_next(cell, vec2(1.0, 0.0)), p, dx, dy, size);
	WorldScan c = world_floor_cut(layer, world_next(cell, vec2(0.0, 1.0)), p, dx, dy, size);
	WorldScan d = world_floor_cut(layer, world_next(cell, vec2(1.0)), p, dx, dy, size);
	return world_blend(world_blend(a, b, f.x), world_blend(c, d, f.x), f.y);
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

// Single dominant-axis POM pass for close-up cliffs and rock walls (exactly 1 march per shader).
Surface world_rock_pom_pass(
		Surface pom_surf,
		float pom_layer,
		vec3 pom_p,
		vec3 pom_dx,
		vec3 pom_dy,
		vec3 pom_facet,
		vec3 pom_n,
		vec3 pom_shore,
		float pom_metres,
		float pom_depth_uv) {
	if (pom_quality <= 0 || pom_cam_pos.w <= 0.5 || abs(pom_facet.y) > 0.88) {
		return pom_surf;
	}
	vec3 pom_to_eye = pom_cam_pos.xyz - pom_shore;
	float pom_dist = length(pom_to_eye);
	float pom_px_min = min(length(pom_dx), length(pom_dy));
	float pom_w = pom_distance_fade(pom_dist, 32.0, 75.0) * pom_footprint_fade(pom_px_min, 0.032, 0.095);
	if (pom_w <= 0.01) {
		return pom_surf;
	}
	vec3 pom_af = abs(pom_facet);
	vec3 pom_q = pom_p / pom_metres;
	vec3 pom_du3 = pom_dx / pom_metres;
	vec3 pom_dv3 = pom_dy / pom_metres;
	vec2 pom_uv;
	vec2 pom_du;
	vec2 pom_dv;
	vec3 pom_u;
	vec3 pom_v;
	vec3 pom_ax_n;
	if (pom_af.x >= pom_af.y && pom_af.x >= pom_af.z) {
		pom_uv = pom_q.zy;
		pom_du = pom_du3.zy;
		pom_dv = pom_dv3.zy;
		pom_u = WORLD_Z;
		pom_v = -WORLD_Y;
		pom_ax_n = vec3(pom_facet.x >= 0.0 ? 1.0 : -1.0, 0.0, 0.0);
	} else if (pom_af.z >= pom_af.y) {
		pom_uv = pom_q.xy;
		pom_du = pom_du3.xy;
		pom_dv = pom_dv3.xy;
		pom_u = WORLD_X;
		pom_v = -WORLD_Y;
		pom_ax_n = vec3(0.0, 0.0, pom_facet.z >= 0.0 ? 1.0 : -1.0);
	} else {
		pom_uv = pom_q.xz;
		pom_du = pom_du3.xz;
		pom_dv = pom_dv3.xz;
		pom_u = WORLD_X;
		pom_v = WORLD_Z;
		pom_ax_n = vec3(0.0, pom_facet.y >= 0.0 ? 1.0 : -1.0, 0.0);
	}
	vec3 pom_vw = pom_to_eye / max(pom_dist, 0.001);
	vec3 pom_v_ts = pom_project_dir(pom_vw, pom_u, pom_v, pom_ax_n);
	vec3 pom_l_ts = pom_project_dir(normalize(pom_sun_dir), pom_u, pom_v, pom_ax_n);
	PomHit pom_hit = pom_march_array(world_ah, pom_layer, pom_uv, pom_du, pom_dv, pom_v_ts, pom_l_ts, pom_depth_uv, pom_w, 6, 16, 4, 0.78);
	if (pom_hit.fade <= 0.01) {
		return pom_surf;
	}
	WorldScan pom_at = world_plane(pom_layer, pom_hit.uv, pom_du, pom_dv, pom_u, pom_v);
	float pom_orig_h = textureGrad(world_ah, vec3(pom_uv, pom_layer), pom_du, pom_dv).a;
	float pom_relief_ratio = clamp((0.50 + 1.0 * pom_at.ah.a) / max(0.50 + 1.0 * pom_orig_h, 0.22), 0.56, 1.52);
	pom_surf.albedo *= mix(1.0, pom_relief_ratio, 0.72 * pom_hit.fade);
	pom_surf.albedo *= mix(1.0, pom_hit.shadow, 0.62);
	pom_surf.occlusion *= mix(1.0, pom_hit.shadow, 0.72);
	vec3 pom_slope = pom_at.slope - pom_n * dot(pom_n, pom_at.slope);
	pom_surf.normal = normalize(mix(pom_surf.normal, normalize(pom_n + pom_slope * 1.25), 0.58 * pom_hit.fade));
	return pom_surf;
}

#ifdef ROCK_DEPTH
#include "res://assets/shaders/rock_depth.gdshaderinc"
#endif

// Loose blocks carry their bedding frame through a fixed waterline. A shader that defines ROCK_DEPTH gives the way
// from the camera to p as `eye` and gets back in `own_shade` how much sun and sky reach into the relief.
Surface world_rock(vec3 p, vec3 n, float cover, float wet, vec3 shore, vec3 eye, out vec2 own_shade) {
	own_shade = vec2(1.0);
	vec3 pom_dx3 = dFdx(p);
	vec3 pom_dy3 = dFdy(p);
	vec3 facet = world_facet(p, n);
	if (world_column_m > 0.0) {
		Surface pom_bs = basalt_rock(p, n, cover, wet, shore);
		return world_rock_pom_pass(pom_bs, world_beds.z, p, pom_dx3, pom_dy3, facet, n, shore, 3.2, 0.052);
	}
	if (world_excavation.z > 0.0) {
		Surface pom_qs = quarry_rock(p, n, cover, wet, shore);
		return world_rock_pom_pass(pom_qs, world_beds.z, p, pom_dx3, pom_dy3, facet, n, shore, 3.4, 0.056);
	}
	float fold = world_patch(p.xz / 18.0);
	if (world_beds.x == 0.0) {
		vec3 dry = mix(vec3(0.22, 0.095, 0.06), vec3(0.38, 0.24, 0.17), fold);
		return Surface(dry * (1.0 - 0.52 * wet), n, mix(0.84, 0.32, wet), 1.0);
	}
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
#ifdef ROCK_DEPTH
	Sunk carved = rock_sink(q, dx, dy, facet, w, breakage, cut, eye);
	bool across = w.x > w.z;
	p += vec3(across ? 0.0 : carved.shift.x, -carved.shift.y, across ? carved.shift.x : 0.0);
	shore.y -= carved.shift.y;
	bed -= carved.shift.y;
	q += vec3(across ? 0.0 : carved.shift.x, carved.shift.y, across ? carved.shift.x : 0.0);
	own_shade = vec2(carved.sunlit, carved.open);
#endif
	// Keep the continuous gradients of the uncut rock across UV jumps.
	WorldScan fault = world_stone(world_beds.z, q + vec3(17.0, 5.2, -3.0), dx, dy, w, 23.0, 1.0 - breakage);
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
	WorldScan shale = world_stone(world_beds.y, block, dx * flip, dy * flip, w, 1.83, cut);
	WorldScan blocks = world_stone(world_beds.z, block, dx * flip, dy * flip, w, 5.75, breakage);
	shale.ah.rgb /= vec3(0.208, 0.090, 0.036);
	blocks.ah.rgb /= vec3(0.314, 0.200, 0.106);
	WorldScan s = world_blend(shale, blocks, 0.11 + 0.56 * hard + 0.23 * cut);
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
	if (varnish > 0.0) {
		WorldScan dark = world_stone(world_beds.w, q, dx, dy, w, 3.9, cut);
		dark.ah.rgb *= vec3(1.09, 1.28, 1.84);
		s = world_blend(s, dark, 0.55 * varnish);
	}
	float sand = cover * smoothstep(0.55, 0.72, facet.y);
	if (sand > 0.0) {
		WorldScan dust = world_flat(world_floor_layers.x, p.xz, ground_dx, ground_dy, 1.5);
		dust.ah.rgb *= WORLD_DUST;
		s = world_blend(s, dust, sand);
	}
	Surface pom_fin = world_finish(s, shore, n, pixel, wet);
#ifdef ROCK_DEPTH
	if (dot(eye, eye) <= 0.001 || depth_share(eye) * depth_upright(facet.y) > 0.01) {
		return pom_fin;
	}
#endif
	float pom_bed_layer = hard > 0.52 ? world_beds.z : world_beds.y;
	float pom_bed_m = hard > 0.52 ? 4.2 : 2.1;
	return world_rock_pom_pass(pom_fin, pom_bed_layer, q, dx, dy, facet, n, shore, pom_bed_m, 0.056);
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
// Uses exactly 1 dominant-layer POM march per ground pixel for minimal SPIR-V size and high occupancy.
Surface world_ground(vec3 p, vec3 n, vec4 masks, float wet) {
	vec2 dx = dFdx(p.xz);
	vec2 dy = dFdy(p.xz);
	float pom_px = max(length(dx), length(dy));
	float pom_px_min = min(length(dx), length(dy));
	vec4 field = world_deposit_at(p);

	// Select the single dominant floor scan for our 1 POM march.
	bool pom_is_w2 = world_column_m > 0.0 || world_excavation.z > 0.0;
	vec3 wind = pom_is_w2 ? vec3(0.0) : world_wind(p.xz, field.b) * (1.0 - max(masks.r, masks.a));
	if (!pom_is_w2) {
		masks.g = max(masks.g, 0.42 * wind.y * smoothstep(8.0, 11.0, field.g));
		masks.b = max(masks.b, 0.78 * wind.z);
	}
	float pom_layer = world_floor_layers.x;
	float pom_size = pom_is_w2 ? 1.9 : 1.5;
	float pom_depth_uv = pom_is_w2 ? 0.054 : mix(0.054, 0.036, wind.x);
	if (masks.g > 0.28) {
		pom_layer = world_floor_layers.z;
		pom_size = pom_is_w2 ? 1.8 : mix(0.48, 0.95, field.g < 8.0 ? 1.0 : 0.0);
		pom_depth_uv = 0.060;
	} else if (!pom_is_w2 && masks.b > 0.35) {
		pom_layer = 3.0;
		pom_size = 4.3;
		pom_depth_uv = 0.056;
	} else if (!pom_is_w2 && masks.a > 0.35) {
		pom_layer = world_floor_layers.w;
		pom_size = 2.0;
		pom_depth_uv = 0.054;
	} else if (masks.r > 0.42) {
		pom_layer = world_floor_layers.y;
		pom_size = pom_is_w2 ? 2.0 : 2.53;
		pom_depth_uv = 0.048;
	}

	vec2 pom_uv = p.xz / pom_size;
	vec2 pom_du = dx / pom_size;
	vec2 pom_dv = dy / pom_size;
	vec2 pom_shift_xz = vec2(0.0);
	float pom_shadow = 1.0;
	float pom_fade = 0.0;
	vec2 pom_hit_uv = pom_uv;
	if (pom_quality > 0 && pom_cam_pos.w > 0.5 && abs(n.y) > 0.35 && pom_px_min < 0.085 && (pom_is_w2 || world_beds.x > 0.0)) {
		vec3 pom_to_eye = pom_cam_pos.xyz - p;
		float pom_dist = length(pom_to_eye);
		if (pom_dist < 62.0) {
			float pom_gw = pom_distance_fade(pom_dist, 24.0, 60.0) * pom_footprint_fade(pom_px_min, 0.025, 0.085);
			if (pom_gw > 0.01) {
				vec3 pom_vw = pom_to_eye / max(pom_dist, 0.001);
				vec3 pom_v_ts = pom_project_dir(pom_vw, WORLD_X, WORLD_Z, WORLD_Y);
				vec3 pom_l_ts = pom_project_dir(normalize(pom_sun_dir), WORLD_X, WORLD_Z, WORLD_Y);
				PomHit pom_hit = pom_march_array(world_ah, pom_layer, pom_uv, pom_du, pom_dv, pom_v_ts, pom_l_ts, pom_depth_uv, pom_gw, 6, 16, 4, 0.78);
				pom_hit_uv = pom_hit.uv;
				pom_shift_xz = (pom_hit.uv - pom_uv) * pom_size;
				pom_shadow = pom_hit.shadow;
				pom_fade = pom_hit.fade;
			}
		}
	}

	if (pom_is_w2) {
		Surface pom_w2 = world_column_m > 0.0 ? basalt_ground(p, n, masks, field, wet) : quarry_ground(p, n, masks, field, wet);
		if (pom_fade > 0.01) {
			WorldScan pom_at = world_plane(pom_layer, pom_hit_uv, pom_du, pom_dv, WORLD_X, WORLD_Z);
			float pom_orig_h = textureGrad(world_ah, vec3(pom_uv, pom_layer), pom_du, pom_dv).a;
			float pom_ratio = clamp((0.50 + 1.0 * pom_at.ah.a) / max(0.50 + 1.0 * pom_orig_h, 0.22), 0.56, 1.52);
			pom_w2.albedo *= mix(1.0, pom_ratio, 0.68 * pom_fade);
			pom_w2.albedo *= mix(1.0, pom_shadow, 0.62);
			pom_w2.occlusion *= mix(1.0, pom_shadow, 0.72);
			vec3 pom_slope = pom_at.slope - n * dot(n, pom_at.slope);
			pom_w2.normal = normalize(mix(pom_w2.normal, normalize(n + pom_slope * 1.30), 0.56 * pom_fade));
		}
		return pom_w2;
	}

	float wash = world_patch(p.xz / 36.0);
	if (world_beds.x == 0.0) {
		vec3 dry = mix(vec3(0.31, 0.155, 0.079), vec3(0.49, 0.32, 0.19), wash);
		return Surface(dry * (1.0 - 0.52 * wet), n, mix(0.85, 0.32, wet), 1.0);
	}
	vec2 pom_pxz = p.xz + pom_shift_xz;
	WorldScan s = world_soil(pom_pxz, dx, dy, wind.x);
	if (masks.b > 0.0) {
		WorldScan slab = world_flat(3.0, pom_pxz, dx, dy, 4.3);
		slab.ah.rgb *= vec3(0.8, 0.95, 1.22);
		s = world_blend(s, slab, masks.b);
	}
	if (masks.a > 0.0) {
		s = world_blend(s, world_flat(world_floor_layers.w, pom_pxz, dx, dy, 2.0), masks.a);
	}
	if (masks.g > 0.0) {
		WorldScan shingle = world_gravel(pom_pxz, dx, dy, field.g < 8.0 ? 1.0 : 0.0);
		shingle.ah.rgb *= vec3(1.89, 1.36, 1.12);
		float pebbles = masks.g * (0.38 + 1.16 * shingle.ah.a);
		s = world_blend(s, shingle, pebbles);
	}
	if (masks.r > 0.0) {
		WorldScan packed = world_scatter(world_floor_layers.y, pom_pxz, dx, dy, 2.53);
		float rut = abs(field.r - 3.5 + 0.19 * (world_patch(p.xz * 0.5) - 0.5));
		float wheel = (1.0 - smoothstep(0.16, 0.42, rut)) * (1.0 - smoothstep(0.13, 0.4, length(dx) + length(dy)));
		wheel *= world_ruts_at(p);
		packed.ah.rgb *= vec3(1.21, 1.23, 1.29) * (1.0 + 0.37 * wheel);
		packed.slope *= 1.0 - 0.56 * wheel;
		packed.roughness *= 1.0 - 0.14 * wheel;
		s = world_blend(s, packed, masks.r + (packed.ah.a - s.ah.a) * 0.46);
	}
	s.ah.rgb *= (0.84 + 0.36 * wash) * mix(1.0, pom_shadow, 0.62);
	s.ah.a *= mix(1.0, pom_shadow, 0.60);
	s.slope *= mix(1.0, 1.38, pom_fade);
	return world_finish(s, p, n, pom_px, wet);
}

#include "res://assets/shaders/mine_ground.gdshaderinc"

#endif
