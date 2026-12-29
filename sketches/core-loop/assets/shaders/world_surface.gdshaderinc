// Filter scan normals with UV gradients. Differentiating noisy relief for lighting flickers as pixel pairs change.
#ifndef SCRAPKEEP_WORLD_SURFACE
#define SCRAPKEEP_WORLD_SURFACE

#include "res://assets/shaders/water_marks.gdshaderinc"
#include "res://assets/shaders/painted.gdshaderinc"
#include "res://assets/shaders/world_patch.gdshaderinc"
#include "res://assets/shaders/craft_pom.gdshaderinc"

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

// Near-camera POM variant of world_plane for well-defined tangent planes.
// Performs zero extra texture taps when pom_quality <= 0.01 or cam_dist >= 36 m.
WorldScan world_plane_pom(float layer, vec2 uv, vec2 dx, vec2 dy, vec3 u, vec3 v,
		vec3 surf_n, vec3 view_dir, float cam_dist, float depth_uv, out float ws_occ) {
	vec3 ws_view_ts = vec3(dot(view_dir, u), dot(view_dir, v), dot(view_dir, surf_n));
	vec2 ws_pom_uv = craft_pom_array(world_ah, layer, uv, dx, dy, ws_view_ts, depth_uv, cam_dist);
	vec4 ah = textureGrad(world_ah, vec3(ws_pom_uv, layer), dx, dy);
	vec4 nr = textureGrad(world_nr, vec3(ws_pom_uv, layer), dx, dy);
	ws_occ = craft_pom_occlusion(world_ah, layer, ws_pom_uv, dx, dy, ah.a, ws_view_ts, depth_uv, cam_dist, 0.34);
	vec2 tilt = nr.rg * 2.0 - 1.0;
	return WorldScan(ah, (u * tilt.x - v * tilt.y) / max(0.5, nr.b * 2.0 - 1.0), nr.a);
}

WorldScan world_blend(WorldScan a, WorldScan b, float amount) {
	float t = smoothstep(0.27, 0.73, amount + (b.ah.a - a.ah.a) * 0.26);
	return WorldScan(mix(a.ah, b.ah, t), craft_whiteout_slope_mix(a.slope, b.slope, t), mix(a.roughness, b.roughness, t));
}

// Lifts the soil scan to dry desert dust, on the flats and on every ledge.
const vec3 WORLD_DUST = vec3(1.38, 1.69, 2.24);
const vec3 WORLD_X = vec3(1.0, 0.0, 0.0);
const vec3 WORLD_Y = vec3(0.0, 1.0, 0.0);
const vec3 WORLD_Z = vec3(0.0, 0.0, 1.0);

WorldScan world_flat(float layer, vec2 p, vec2 dx, vec2 dy, float metres) {
	return world_plane(layer, p / metres, dx / metres, dy / metres, WORLD_X, WORLD_Z);
}

WorldScan world_flat_pom(float layer, vec2 p, vec2 dx, vec2 dy, float metres,
		vec3 surf_n, vec3 view_dir, float cam_dist, float depth_m, out float ws_occ) {
	return world_plane_pom(layer, p / metres, dx / metres, dy / metres, WORLD_X, WORLD_Z,
			surf_n, view_dir, cam_dist, depth_m / max(metres, 0.1), ws_occ);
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
	return WorldScan(mix(a.ah, b.ah, t), craft_whiteout_slope_mix(a.slope, b.slope, t), mix(a.roughness, b.roughness, t));
}

WorldScan world_cut_pom(float layer, vec2 uv, vec2 dx, vec2 dy, vec3 u, vec3 v, float cut,
		vec3 surf_n, vec3 view_dir, float cam_dist, float depth_uv, out float ws_occ) {
	float ws_occ_a = 1.0;
	WorldScan a = world_plane_pom(layer, uv, dx, dy, u, v, surf_n, view_dir, cam_dist, depth_uv, ws_occ_a);
	if (cut <= 0.15) {
		ws_occ = ws_occ_a;
		return a;
	}
	mat2 turn = mat2(vec2(-0.989, 0.148), vec2(-0.148, -0.989));
	vec3 ws_ub = turn[0].x * u + turn[1].x * v;
	vec3 ws_vb = turn[0].y * u + turn[1].y * v;
	float ws_occ_b = 1.0;
	WorldScan b = world_plane_pom(layer, turn * uv * 0.78 + vec2(0.37, 0.64),
			turn * dx * 0.78, turn * dy * 0.78,
			ws_ub, ws_vb, surf_n, view_dir, cam_dist, depth_uv * 0.78, ws_occ_b);
	float t = smoothstep(0.42, 0.58, cut + (b.ah.a - a.ah.a) * 0.27);
	ws_occ = mix(ws_occ_a, ws_occ_b, t);
	return WorldScan(mix(a.ah, b.ah, t), craft_whiteout_slope_mix(a.slope, b.slope, t), mix(a.roughness, b.roughness, t));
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

WorldScan world_stone_pom(float layer, vec3 p, vec3 dx, vec3 dy, vec3 w, float metres, float cut,
		vec3 surf_n, vec3 view_dir, float cam_dist, float depth_m, out float ws_occ) {
	if (pom_quality <= 0.01 || cam_dist >= 36.0) {
		ws_occ = 1.0;
		return world_stone(layer, p, dx, dy, w, metres, cut);
	}
	vec3 q = p / metres;
	vec3 du = dx / metres;
	vec3 dv = dy / metres;
	float ws_duv = depth_m / max(metres, 0.1);
	WorldScan s = WorldScan(vec4(0.0), vec3(0.0), 0.0);
	float ws_occ_sum = 0.0;
	if (w.x > 0.0) {
		float ws_ax = 1.0;
		WorldScan a = w.x > 0.35
			? world_cut_pom(layer, q.zy, du.zy, dv.zy, WORLD_Z, -WORLD_Y, cut, surf_n, view_dir, cam_dist, ws_duv, ws_ax)
			: world_cut(layer, q.zy, du.zy, dv.zy, WORLD_Z, -WORLD_Y, cut);
		s.ah += w.x * a.ah;
		s.slope += w.x * a.slope;
		s.roughness += w.x * a.roughness;
		ws_occ_sum += w.x * ws_ax;
	}
	if (w.y > 0.0) {
		float ws_ay = 1.0;
		WorldScan b = w.y > 0.35
			? world_cut_pom(layer, q.xz, du.xz, dv.xz, WORLD_X, WORLD_Z, cut, surf_n, view_dir, cam_dist, ws_duv, ws_ay)
			: world_cut(layer, q.xz, du.xz, dv.xz, WORLD_X, WORLD_Z, cut);
		s.ah += w.y * b.ah;
		s.slope += w.y * b.slope;
		s.roughness += w.y * b.roughness;
		ws_occ_sum += w.y * ws_ay;
	}
	if (w.z > 0.0) {
		float ws_az = 1.0;
		WorldScan c = w.z > 0.35
			? world_cut_pom(layer, q.xy, du.xy, dv.xy, WORLD_X, -WORLD_Y, cut, surf_n, view_dir, cam_dist, ws_duv, ws_az)
			: world_cut(layer, q.xy, du.xy, dv.xy, WORLD_X, -WORLD_Y, cut);
		s.ah += w.z * c.ah;
		s.slope += w.z * c.slope;
		s.roughness += w.z * c.roughness;
		ws_occ_sum += w.z * ws_az;
	}
	ws_occ = clamp(ws_occ_sum, 0.45, 1.0);
	return s;
}

Surface world_finish(WorldScan s, vec3 p, vec3 n, float pixel, float moisture) {
	vec2 traces = water_marks(p);
	float wet = max(moisture, traces.x);
	s.ah.rgb = mix(s.ah.rgb, s.ah.rgb * 1.3 + vec3(0.18, 0.16, 0.135), 0.67 * traces.y);
	float fine = 1.0 - smoothstep(0.025, 0.24, pixel);
	float ws_slope_scale = mix(0.22, 0.84, fine) * mix(1.0, 0.80, wet);
	vec3 normal = craft_rnm_world_apply(n, s.slope, ws_slope_scale);
	float gloss = mix(max(s.roughness, 0.82), s.roughness, fine);
	// Wet sheen & roughness energy conservation with Kaplanyan/Hill specular anti-aliasing.
	float ws_wet_rough = mix(gloss, mix(0.22, 0.34, clamp(s.roughness, 0.0, 1.0)), wet);
	float ws_final_rough = craft_specular_aa_roughness(normal, ws_wet_rough, 0.32, 0.16);
	float cavity = 1.0 - 0.30 * (1.0 - smoothstep(0.05, 0.45, s.ah.a));
	vec3 ws_wet_albedo = s.ah.rgb * mix(1.0, 0.48, wet);
	return Surface(ws_wet_albedo, normal, ws_final_rough, cavity);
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

// Loose blocks carry their bedding frame through a fixed waterline.
Surface world_rock_impl(vec3 p, vec3 n, float cover, float wet, vec3 shore, vec3 cam_pos, bool use_pom) {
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
	vec3 ws_to_cam = cam_pos - p;
	float ws_cam_dist = use_pom ? length(ws_to_cam) : 1000.0;
	vec3 ws_view_dir = use_pom ? (ws_to_cam / max(ws_cam_dist, 0.001)) : vec3(0.0, 1.0, 0.0);
	bool ws_near_pom = use_pom && pom_quality > 0.01 && ws_cam_dist < 36.0;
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
	float ws_shale_occ = 1.0;
	float ws_block_occ = 1.0;
	WorldScan shale = ws_near_pom
		? world_stone_pom(world_beds.y, block, dx * flip, dy * flip, w, 1.83, cut, facet * flip, ws_view_dir * flip, ws_cam_dist, 0.032, ws_shale_occ)
		: world_stone(world_beds.y, block, dx * flip, dy * flip, w, 1.83, cut);
	WorldScan blocks = ws_near_pom
		? world_stone_pom(world_beds.z, block, dx * flip, dy * flip, w, 5.75, breakage, facet * flip, ws_view_dir * flip, ws_cam_dist, 0.055, ws_block_occ)
		: world_stone(world_beds.z, block, dx * flip, dy * flip, w, 5.75, breakage);
	shale.ah.rgb /= vec3(0.208, 0.090, 0.036);
	blocks.ah.rgb /= vec3(0.314, 0.200, 0.106);
	float ws_mix_w = 0.11 + 0.56 * hard + 0.23 * cut;
	WorldScan s = world_blend(shale, blocks, ws_mix_w);
	float ws_pom_occ = mix(ws_shale_occ, ws_block_occ, smoothstep(0.27, 0.73, ws_mix_w + (blocks.ah.a - shale.ah.a) * 0.26));
	s.slope *= flip;
	float cleft = smoothstep(0.1, 0.6, fault.ah.a);
	s.ah.rgb *= strata.rgb * (0.69 + 0.42 * cleft) * (0.88 + 0.21 * fold) * (1.0 - 0.49 * crack);
	s.slope += 0.39 * fault.slope;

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
		float ws_dust_occ = 1.0;
		WorldScan dust = ws_near_pom
			? world_flat_pom(world_floor_layers.x, p.xz, ground_dx, ground_dy, 1.5, n, ws_view_dir, ws_cam_dist, 0.024, ws_dust_occ)
			: world_flat(world_floor_layers.x, p.xz, ground_dx, ground_dy, 1.5);
		dust.ah.rgb *= WORLD_DUST;
		s = world_blend(s, dust, sand);
		ws_pom_occ = mix(ws_pom_occ, ws_dust_occ, sand);
	}
	Surface ws_out = world_finish(s, shore, n, pixel, wet);
	ws_out.occlusion *= ws_pom_occ;
	return ws_out;
}

Surface world_rock(vec3 p, vec3 n, float cover, float wet, vec3 shore) {
	return world_rock_impl(p, n, cover, wet, shore, vec3(0.0), false);
}

Surface world_rock(vec3 p, vec3 n, float cover, float wet, vec3 shore, vec3 cam_pos) {
	return world_rock_impl(p, n, cover, wet, shore, cam_pos, true);
}

// World metres in, world normal out. Cover settles only on upward faces.
Surface world_rock(vec3 p, vec3 n, float cover, float wet) {
	return world_rock_impl(p, n, cover, wet, p, vec3(0.0), false);
}

// Soil under packed road, loose gravel, exposed slab and dried mud (RGBA).
Surface world_ground_impl(vec3 p, vec3 n, vec4 masks, float wet, vec3 cam_pos, bool use_pom) {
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
	vec3 ws_to_cam = cam_pos - p;
	float ws_cam_dist = use_pom ? length(ws_to_cam) : 1000.0;
	vec3 ws_view_dir = use_pom ? (ws_to_cam / max(ws_cam_dist, 0.001)) : vec3(0.0, 1.0, 0.0);
	bool ws_near_pom = use_pom && pom_quality > 0.01 && ws_cam_dist < 36.0;
	float ws_pom_occ = 1.0;
	vec3 wind = world_wind(p.xz, field.b) * (1.0 - max(masks.r, masks.a));
	masks.g = max(masks.g, 0.42 * wind.y * smoothstep(8.0, 11.0, field.g));
	masks.b = max(masks.b, 0.78 * wind.z);
	WorldScan s = world_soil(p.xz, dx, dy, wind.x);
	if (masks.b > 0.0) {
		float ws_slab_occ = 1.0;
		WorldScan slab = ws_near_pom
			? world_flat_pom(3.0, p.xz, dx, dy, 4.3, n, ws_view_dir, ws_cam_dist, 0.045, ws_slab_occ)
			: world_flat(3.0, p.xz, dx, dy, 4.3);
		slab.ah.rgb *= vec3(0.8, 0.95, 1.22);
		s = world_blend(s, slab, masks.b);
		ws_pom_occ = mix(ws_pom_occ, ws_slab_occ, masks.b);
	}
	if (masks.a > 0.0) {
		float ws_mud_occ = 1.0;
		WorldScan mud_scan = ws_near_pom
			? world_flat_pom(world_floor_layers.w, p.xz, dx, dy, 2.0, n, ws_view_dir, ws_cam_dist, 0.028, ws_mud_occ)
			: world_flat(world_floor_layers.w, p.xz, dx, dy, 2.0);
		s = world_blend(s, mud_scan, masks.a);
		ws_pom_occ = mix(ws_pom_occ, ws_mud_occ, masks.a);
	}
	if (masks.g > 0.0) {
		WorldScan shingle = world_gravel(p.xz, dx, dy, field.g < 8.0 ? 1.0 : 0.0);
		shingle.ah.rgb *= vec3(1.89, 1.36, 1.12);
		float pebbles = masks.g * (0.38 + 1.16 * shingle.ah.a);
		s = world_blend(s, shingle, pebbles);
	}
	if (masks.r > 0.0) {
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
	Surface ws_out = world_finish(s, p, n, max(length(dx), length(dy)), wet);
	ws_out.occlusion *= ws_pom_occ;
	return ws_out;
}

Surface world_ground(vec3 p, vec3 n, vec4 masks, float wet) {
	return world_ground_impl(p, n, masks, wet, vec3(0.0), false);
}

Surface world_ground(vec3 p, vec3 n, vec4 masks, float wet, vec3 cam_pos) {
	return world_ground_impl(p, n, masks, wet, cam_pos, true);
}

#include "res://assets/shaders/mine_ground.gdshaderinc"

#endif
