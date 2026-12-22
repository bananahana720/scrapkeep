#ifndef SCRAPKEEP_WORLD_SURFACE
#define SCRAPKEEP_WORLD_SURFACE

#include "res://assets/shaders/water_marks.gdshaderinc"

global uniform sampler2DArray world_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray world_nr : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D world_bedding : filter_linear_mipmap, repeat_enable;
global uniform vec2 world_dip;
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

float world_grain(vec2 cell) {
	vec3 v = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float world_patch(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(world_grain(cell), world_grain(cell + vec2(1.0, 0.0)), f.x),
			mix(world_grain(cell + vec2(0.0, 1.0)), world_grain(cell + 1.0), f.x), f.y);
}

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
	vec2 marks = water_marks(p);
	float wet = max(moisture, marks.x);
	s.ah.rgb = mix(s.ah.rgb, s.ah.rgb * 1.3 + vec3(0.18, 0.16, 0.135), 0.67 * marks.y);
	vec3 slope = s.slope - n * dot(n, s.slope);
	float fine = 1.0 - smoothstep(0.025, 0.24, pixel);
	vec3 normal = normalize(n + slope * mix(0.22, 0.84, fine));
	float roughness = mix(max(s.roughness, 0.82), s.roughness, fine);
	float cavity = 1.0 - 0.28 * (1.0 - smoothstep(0.05, 0.45, s.ah.a));
	return Surface(s.ah.rgb * (1.0 - 0.52 * wet), normal, mix(roughness, 0.32, wet), cavity);
}

// World metres in, world normal out. Cover settles only on upward faces.
Surface world_rock(vec3 p, vec3 n, float cover, float wet) {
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
	WorldScan shale = world_stone(world_beds.y, q, dx, dy, w, 1.83, cut);
	WorldScan blocks = world_stone(world_beds.z, q, dx, dy, w, 5.75, breakage);
	// Bring both scans to the same exposure before colouring the beds.
	shale.ah.rgb /= vec3(0.208, 0.090, 0.036);
	blocks.ah.rgb /= vec3(0.314, 0.200, 0.106);
	float h = bed + (blocks.ah.a + shale.ah.a - 1.0) * 0.19;
	vec2 uv = vec2(h / world_beds.x, 0.5);
	vec2 gx = vec2(dx.y / world_beds.x, 0.0);
	vec2 gy = vec2(dy.y / world_beds.x, 0.0);
	vec4 strata = textureGrad(world_bedding, uv, gx, gy);
	float hard = strata.a;
	WorldScan s = world_blend(shale, blocks, 0.11 + 0.56 * hard + 0.23 * cut);
	// Wide joints and varnish trails survive when the fine cracks filter out.
	WorldScan fault = world_stone(world_beds.z, q + vec3(17.0, 5.2, -3.0), dx, dy, w, 28.0, 1.0 - breakage);
	float cleft = smoothstep(0.1, 0.6, fault.ah.a);
	s.ah.rgb *= strata.rgb * (0.69 + 0.42 * cleft) * (0.88 + 0.21 * fold);
	s.slope += 0.39 * fault.slope;
	float stain = world_patch(p.xz * 0.48 + vec2(p.y * 0.013, p.y * 0.033));
	float above = textureGrad(world_bedding, uv + vec2((1.0 + 3.4 * stain) / world_beds.x, 0.0), gx, gy).a;
	float varnish = smoothstep(0.48, 0.9, stain) * (1.0 - smoothstep(0.38, 0.87, facet.y));
	if (varnish > 0.0) {
		WorldScan dark = world_stone(world_beds.w, q, dx, dy, w, 3.9, cut);
		dark.ah.rgb *= vec3(0.88, 1.02, 1.61);
		s = world_blend(s, dark, varnish * (0.43 + 0.49 * above));
	}
	float sand = cover * smoothstep(0.63, 0.96, facet.y) * (0.53 + 0.47 * breakage);
	if (sand > 0.0) {
		WorldScan dust = world_flat(world_floor_layers.y, p.xz, ground_dx, ground_dy, 2.53);
		s = world_blend(s, dust, sand);
	}
	return world_finish(s, p, n, pixel, wet);
}

// Soil under packed road, loose gravel, exposed slab and dried mud (RGBA).
Surface world_ground(vec3 p, vec3 n, vec4 masks, float wet) {
	float wash = world_patch(p.xz / 36.0);
	if (world_beds.x == 0.0) {
		vec3 dry = mix(vec3(0.31, 0.155, 0.079), vec3(0.49, 0.32, 0.19), wash);
		return Surface(dry * (1.0 - 0.52 * wet), n, mix(0.85, 0.32, wet), 1.0);
	}
	vec2 dx = dFdx(p.xz);
	vec2 dy = dFdy(p.xz);
	WorldScan s = world_flat(world_floor_layers.x, p.xz, dx, dy, 1.5);
	s.ah.rgb *= vec3(1.45, 1.58, 1.64);
	if (masks.b > 0.0) {
		WorldScan slab = world_flat(3.0, p.xz, dx, dy, 4.3);
		slab.ah.rgb *= vec3(0.89, 0.82, 0.78);
		s = world_blend(s, slab, masks.b);
	}
	if (masks.a > 0.0) {
		s = world_blend(s, world_flat(world_floor_layers.w, p.xz, dx, dy, 2.0), masks.a);
	}
	if (masks.g > 0.0) {
		WorldScan loose = world_flat(world_floor_layers.z, p.xz, dx, dy, 1.3);
		float scatter = world_patch(p.xz * 2.4);
		float stones = masks.g * (0.53 + 0.64 * scatter);
		s = world_blend(s, loose, stones);
	}
	if (masks.r > 0.0) {
		WorldScan packed = world_flat(world_floor_layers.y, p.xz, dx, dy, 2.53);
		packed.ah.rgb *= vec3(1.42, 1.38, 1.34);
		s = world_blend(s, packed, masks.r);
	}
	s.ah.rgb *= 0.84 + 0.36 * wash;
	return world_finish(s, p, n, max(length(dx), length(dy)), wet);
}

#endif
