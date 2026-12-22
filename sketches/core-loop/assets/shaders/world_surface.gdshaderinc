#ifndef SCRAPKEEP_WORLD_SURFACE
#define SCRAPKEEP_WORLD_SURFACE

#include "res://assets/shaders/water_marks.gdshaderinc"

global uniform sampler2DArray world_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray world_nr : filter_linear_mipmap_anisotropic, repeat_enable;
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

WorldScan world_stone(float layer, vec3 p, vec3 dx, vec3 dy, vec3 w, float metres) {
	vec3 q = p / metres;
	vec3 du = dx / metres;
	vec3 dv = dy / metres;
	WorldScan s = WorldScan(vec4(0.0), vec3(0.0), 0.0);
	if (w.x > 0.0) {
		WorldScan a = world_plane(layer, q.zy, du.zy, dv.zy, WORLD_Z, -WORLD_Y);
		s.ah += w.x * a.ah;
		s.slope += w.x * a.slope;
		s.roughness += w.x * a.roughness;
	}
	if (w.y > 0.0) {
		WorldScan b = world_plane(layer, q.xz, du.xz, dv.xz, WORLD_X, WORLD_Z);
		s.ah += w.y * b.ah;
		s.slope += w.y * b.slope;
		s.roughness += w.y * b.roughness;
	}
	if (w.z > 0.0) {
		WorldScan c = world_plane(layer, q.xy, du.xy, dv.xy, WORLD_X, -WORLD_Y);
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
	float fold = world_patch(p.xz / 51.0);
	float outcrop = world_patch(p.xz / 9.5);
	float bed = p.y + 3.6 * fold + 0.64 * outcrop + dot(p.xz, vec2(0.056, -0.028));
	float hard = world_patch(vec2(bed / max(world_beds.x, 5.0), 0.24 * fold + 1.7));
	float sand = cover * smoothstep(0.54, 0.97, n.y) * (0.42 + 0.58 * outcrop);
	if (world_beds.x == 0.0) {
		vec3 dry = mix(vec3(0.24, 0.095, 0.056), vec3(0.53, 0.31, 0.19), hard + sand * 0.32);
		return Surface(dry * (1.0 - 0.52 * wet), n, mix(0.84, 0.32, wet), 1.0);
	}
	vec3 q = vec3(p.x, -bed, p.z);
	q.xz += vec2(outcrop, -outcrop);
	vec2 ground_dx = dFdx(p.xz);
	vec2 ground_dy = dFdy(p.xz);
	vec3 dx = dFdx(q);
	vec3 dy = dFdy(q);
	vec3 w = max(pow(abs(n), vec3(5.0)) - 0.008, vec3(0.0));
	w /= dot(w, vec3(1.0));
	WorldScan shale = world_stone(world_beds.y, q, dx, dy, w, 3.8);
	WorldScan blocks = world_stone(world_beds.z, q, dx, dy, w, 16.7);
	WorldScan s = world_blend(shale, blocks, 0.13 + 0.57 * hard + 0.14 * outcrop);
	float stain = world_patch(p.xz * 0.37 + vec2(p.y * 0.013, p.y * 0.033));
	float varnish = smoothstep(0.48, 0.92, stain) * (1.0 - smoothstep(0.38, 0.87, n.y));
	if (varnish > 0.0) {
		WorldScan dark = world_stone(world_beds.w, q, dx, dy, w, 6.3);
		s = world_blend(s, dark, varnish * 0.76);
	}
	s.ah.rgb *= vec3(1.09, 0.81, 0.78) * (0.83 + 0.34 * fold);
	if (sand > 0.0) {
		WorldScan dust = world_flat(world_floor_layers.y, p.xz, ground_dx, ground_dy, 2.53);
		s = world_blend(s, dust, sand);
	}
	return world_finish(s, p, n, max(length(dx), length(dy)), wet);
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
	if (masks.b > 0.0) {
		s = world_blend(s, world_flat(3.0, p.xz, dx, dy, 4.3), masks.b);
	}
	if (masks.a > 0.0) {
		s = world_blend(s, world_flat(world_floor_layers.w, p.xz, dx, dy, 2.0), masks.a);
	}
	if (masks.g > 0.0) {
		s = world_blend(s, world_flat(world_floor_layers.z, p.xz, dx, dy, 2.0), masks.g);
	}
	if (masks.r > 0.0) {
		s = world_blend(s, world_flat(world_floor_layers.y, p.xz, dx, dy, 2.53), masks.r);
	}
	s.ah.rgb *= 0.84 + 0.36 * wash;
	return world_finish(s, p, n, max(length(dx), length(dy)), wet);
}

#endif
