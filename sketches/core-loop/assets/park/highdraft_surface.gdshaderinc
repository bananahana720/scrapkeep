// World 3 is granite. Table tops of peeled slabs with turf in the hollows, walls split by upright joints.
// The map granite_tops.webp (tools/granite_tops.py) says where the slabs lie and where soil gathers.
#ifndef SCRAPKEEP_HIGHDRAFT_SURFACE
#define SCRAPKEEP_HIGHDRAFT_SURFACE
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/surface_wear.gdshaderinc"

global uniform sampler2D world_tops : filter_linear_mipmap_anisotropic, repeat_enable;
// Where lightning strikes again and again: middle x and z, and how far the burnt rock reaches.
global uniform vec4 world_burnt;

const float HIGH_TOPS_M = 128.0;
const float HIGH_TOPS_SLOPE = 0.6;
// Layers of the stack world_three.
const float HIGH_FACE = 0.0;
const float HIGH_FLUTE = 1.0;
const float HIGH_GRAIN = 2.0;
const float HIGH_LICHEN = 3.0;
const float HIGH_PAVING = 4.0;
const float HIGH_ROAD = 5.0;
const float HIGH_TURF = 6.0;
const float HIGH_CHIPS = 7.0;
const float HIGH_MASS_M = 83.0;
const float HIGH_SPLIT_M = 5.3;
const float HIGH_GRIT_M = 3.7;
// Dry granite in linear light. The scans only add their own variation to it.
const vec3 HIGH_GREY = vec3(0.352, 0.350, 0.344);

WorldScan high_flat(float layer, vec2 p, vec2 dx, vec2 dy, float metres, float cut) {
	return world_cut(layer, p / metres, dx / metres, dy / metres, WORLD_X, WORLD_Z, cut);
}

vec4 high_cover_at(vec3 p) {
	return texture(world_cover, (p.xz * 0.5 + 400.5) / 801.0);
}

// How wet the canvas is here, and how much of it lies under standing water.
float high_canvas_damp(vec2 on) {
	return world_patch(on * 0.043 + 9.1) + 0.35 * (world_patch(on * 0.21 + 2.3) - 0.5);
}

float high_canvas_water(vec3 face, float damp) {
	return smoothstep(0.975, 0.997, face.y) * smoothstep(0.40, 0.62, damp);
}

float high_canvas_gloss(vec3 p, vec3 face, float hung, float roughness) {
	return hung > 0.0 ? mix(roughness, mix(0.90, 0.32, high_canvas_water(face, high_canvas_damp(p.xz))), hung) : roughness;
}

// How much of a scan's own colour stays when its mean is taken out.
vec3 high_tone(vec3 scan, vec3 mean, float keep) {
	vec3 rel = scan / mean;
	return mix(vec3(dot(rel, vec3(0.33, 0.45, 0.22))), rel, keep);
}

float high_roll(vec2 cell, float k) {
	return fract(sin(dot(cell, vec2(12.9898, 78.233)) + k * 3.71) * 43758.5453);
}

// The way lightning took over the rock, `d` metres from where it struck: branches that part in two each time the distance
// doubles, first at `first` of its reach. Returns the rock it charred and the soot around that.
vec2 high_bolt(vec2 d, float reach, float first, float turn, float wide, float glow, float pixel) {
	float bend = 0.09 * reach;
	vec2 q = d / bend;
	d += bend * (vec2(world_patch(q / 1.7 + turn * 9.0), world_patch(q / 1.7 + 31.0)) - 0.5)
			+ 0.3 * bend * (vec2(world_patch(q * 2.0 + 7.0), world_patch(q * 2.0 + turn * 5.0)) - 0.5);
	float far = length(d);
	float r = far / reach;
	float grown = max(0.0, log2(max(r, 1.0e-4) / first));
	float step = floor(grown);
	float many = 5.0 * exp2(step);
	float way = (atan(d.y, d.x) / TAU + turn) * many;
	float parting = r > first ? 0.25 * smoothstep(0.0, 1.0, grown - step) : 0.0;
	float off = abs(abs(fract(way) - 0.5) - parting) / many * TAU * far;
	float alive = smoothstep(0.0, 0.2, high_roll(vec2(mod(floor(way), many), step), turn) - 0.75 * r + 0.12);
	float out_of_reach = smoothstep(0.7, 1.0, r + 0.25 * (world_patch(q + 3.0) - 0.5));
	// Never one width, torn at the edges and broken off in places: this is fight ground, and a clean line reads as an attack.
	float torn = world_patch(q * 5.3 + 11.0) + 0.6 * (world_patch(q * 23.0) - 0.5) + 0.35 * (world_patch(q * 71.0) - 0.5);
	float half_m = wide * mix(1.0, 0.18, clamp(r, 0.0, 1.0)) * 2.1 * smoothstep(0.12, 0.95, torn);
	float charred = (1.0 - smoothstep(0.55 * half_m, half_m * 1.3 + pixel, off)) * min(1.0, 2.0 * half_m / pixel) * alive;
	float soot = max(0.85 * alive * exp(-off / glow), 1.0 - smoothstep(0.4 * first, 3.0 * first, r));
	return vec2(charred, soot) * (1.0 - out_of_reach);
}

// One great strike runs from the middle over the whole rock, few and small ones lie around it.
vec2 high_bolts(vec2 at, float pixel) {
	vec2 cell = floor(at / 37.0);
	float size = high_roll(cell, 3.0);
	vec2 mid = (cell + 0.5 + 0.4 * (vec2(high_roll(cell, 1.0), high_roll(cell, 2.0)) - 0.5)) * 37.0;
	vec2 great = high_bolt(at, 0.78 * world_burnt.z, 0.17, 0.13, 0.42, 1.5, pixel);
	if (high_roll(cell, 5.0) > 0.5) {
		return great;
	}
	return max(great, high_bolt(at - mid, 11.0 * mix(0.4, 1.0, size * size), 0.12, high_roll(cell, 4.0), 0.09, 0.3, pixel));
}

Surface high_ground(vec3 p, vec3 n) {
	vec4 field = world_deposit_at(p);
	vec4 cover = high_cover_at(p);
	vec2 dx = dFdx(p.xz);
	vec2 dy = dFdy(p.xz);
	float pixel = max(length(dx), length(dy));
	vec4 tops = texture(world_tops, p.xz / HIGH_TOPS_M);
	vec2 rise = (tops.rg * 2.0 - 1.0) * HIGH_TOPS_SLOPE;
	float broad = world_patch(p.xz / 37.0 + 1.7);
	float mid = world_patch(p.xz / 7.9 + 5.1);
	float fine = world_patch(p.xz * 1.35);
	float grit = world_patch(p.xz * 5.3);

	// Bare rock.
	WorldScan s = high_flat(HIGH_FACE, p.xz, dx, dy, 20.0, 0.15 + 0.8 * broad);
	s.ah.rgb = HIGH_GREY * high_tone(s.ah.rgb, vec3(0.305, 0.276, 0.239), 0.4);
	WorldScan grain = high_flat(HIGH_GRAIN, p.xz, dx, dy, 2.0, mid);
	float near = 1.0 - smoothstep(0.012, 0.06, pixel);
	s.ah.rgb *= mix(vec3(1.0), high_tone(grain.ah.rgb, vec3(0.150, 0.111, 0.077), 0.35), 0.8 * near);
	s.slope = s.slope * 0.6 + grain.slope * 0.55 * near;
	s.ah.a = mix(s.ah.a, tops.b, 0.6);
	// Every slab weathered in its own way.
	s.ah.rgb *= 0.80 + 0.36 * mid * tops.b + 0.12 * broad;
	float crust = smoothstep(0.50, 0.78, 0.62 * mid + 0.38 * fine + 0.10 * (tops.b - 0.5));
	if (crust > 0.0) {
		WorldScan lichen = high_flat(HIGH_LICHEN, p.xz, dx, dy, 3.0, fine);
		lichen.ah.rgb = high_tone(lichen.ah.rgb, vec3(1.0), 0.62) * vec3(1.62, 1.55, 1.50);
		s = world_blend(s, lichen, crust * 0.66);
	}
	// Dirt lies in the joints.
	s.ah.rgb *= mix(1.0, 0.45 + 0.55 * smoothstep(0.12, 0.42, tops.b), 1.0 - smoothstep(0.05, 0.4, pixel));

	// How burnt the rock is, from the middle outwards.
	vec2 struck = p.xz - world_burnt.xy;
	float heat = world_burnt.z > 0.0 ? 1.0 - smoothstep(0.2, 0.95, length(struck) / world_burnt.z + 0.35 * (broad - 0.5)) : 0.0;

	// Wind keeps the rims bare. Soil gathers inland, off the road and never on a steep shoulder.
	float bare = 1.0 - smoothstep(2.0, 17.0, field.a + 7.0 * (mid - 0.5));
	float walked = 1.0 - smoothstep(3.6, 9.5, field.r + 2.6 * (mid - 0.5));
	float soil = tops.a + 0.30 * (broad - 0.5) + 0.07 * (fine - 0.5) - 0.30 * bare - 0.17 * walked - 0.8 * smoothstep(0.35, 0.75, field.b) - 0.5 * heat;
	float chips = smoothstep(0.415, 0.47, soil + 0.05 * (grit - 0.5) + 0.30 * smoothstep(0.35, 0.05, tops.b) * (1.0 - bare));
	chips = max(chips, 0.9 * (1.0 - smoothstep(1.0, 5.0, field.g)) * smoothstep(0.3, 0.6, fine));
	// Loose stone does not stay on a bank.
	chips *= 1.0 - smoothstep(0.22, 0.52, field.b);
	if (chips > 0.0) {
		WorldScan scree = high_flat(HIGH_CHIPS, p.xz, dx, dy, 3.0, mid);
		scree.ah.rgb *= vec3(1.55, 1.48, 1.40);
		s = world_blend(s, scree, chips);
	}
	float turf = smoothstep(0.462, 0.535, soil + 0.045 * (grit - 0.5) + 0.10 * (s.ah.a - 0.5) * (1.0 - chips));
	if (turf > 0.0) {
		WorldScan grass = high_flat(HIGH_TURF, p.xz, dx, dy, 2.51, fine);
		float lush = smoothstep(0.30, 0.72, 0.55 * mid + 0.45 * smoothstep(0.5, 0.72, soil));
		vec3 straw = vec3(0.292, 0.232, 0.104);
		vec3 green = vec3(0.158, 0.178, 0.056);
		grass.ah.rgb = mix(straw, green, lush) * high_tone(grass.ah.rgb, vec3(0.144, 0.108, 0.042), 0.55);
		// Blades shade each other. Seen flat they look lighter than from above.
		grass.slope *= 1.6;
		grass.roughness = 0.95;
		s = world_blend(s, grass, turf);
		rise *= 1.0 - 0.72 * turf;
	}
	rise *= 1.0 - 0.6 * chips * (1.0 - turf);

	// Carts wore the road through turf and into the rock.
	float edge = field.r + 1.5 * (mid - 0.5) + 0.9 * (fine - 0.5);
	float lane = 1.0 - smoothstep(2.5, 4.1, edge);
	if (lane > 0.0) {
		WorldScan road = high_flat(HIGH_ROAD, p.xz, dx, dy, 3.0, mid);
		road.ah.rgb = mix(road.ah.rgb, vec3(dot(road.ah.rgb, vec3(0.33, 0.45, 0.22))), 0.35) * vec3(1.42, 1.44, 1.52);
		float rut = 1.0 - smoothstep(0.10, 0.50, abs(field.r - 1.15 + 0.35 * (mid - 0.5)));
		road.ah.rgb *= 1.0 - 0.16 * rut + 0.10 * (fine - 0.5);
		road.slope *= 1.0 - 0.5 * rut;
		float sheet = lane * (1.0 - 0.75 * smoothstep(0.62, 0.92, tops.b) * smoothstep(0.55, 0.42, soil));
		s = world_blend(s, road, sheet);
		rise *= 1.0 - 0.75 * lane;
	}
	float laid = smoothstep(0.40, 0.60, cover.r + 0.42 * (fine - 0.5) + 0.2 * (grit - 0.5));
	if (laid > 0.0) {
		WorldScan paving = high_flat(HIGH_PAVING, p.xz, dx, dy, 1.8, broad * 0.3);
		float gap = 1.0 - smoothstep(0.30, 0.52, paving.ah.a);
		paving.ah.rgb = mix(paving.ah.rgb * vec3(2.30, 2.50, 2.75), vec3(0.120, 0.115, 0.048), gap * smoothstep(0.35, 0.7, mid));
		s = world_blend(s, paving, laid);
		rise *= 1.0 - 0.85 * laid;
	}
	if (world_burnt.z > 0.0 && dot(struck, struck) < world_burnt.z * world_burnt.z) {
		vec2 bolt = high_bolts(struck, pixel);
		// Burnt stone is dark, dull and without any warmth. Where the skin has sprung off since, the rock is clean again.
		s.ah.rgb = mix(s.ah.rgb, vec3(dot(s.ah.rgb, vec3(0.33, 0.45, 0.22))) * vec3(0.97, 1.0, 1.03), 0.8 * heat);
		float sooty = 0.85 * heat * smoothstep(0.25, 0.75, 0.6 * mid + 0.4 * fine + 0.35 * heat - 0.1 + 0.5 * (0.5 - tops.b));
		s.ah.rgb *= 1.0 - 0.72 * max(bolt.y, sooty);
		s.ah.rgb *= 1.0 - 0.80 * bolt.x;
		s.roughness = mix(s.roughness, 0.97, max(bolt.x, 0.6 * sooty));
	}
	s.slope -= vec3(rise.x, 0.0, rise.y) * 1.35;
	return world_finish(s, p, n, pixel, 0.0);
}

// Black lichen below a place where water leaves the rock. One lane in two has a streak, few are strong, and each
// begins and ends at heights of its own.
float high_streak(vec2 at, float lane_m, float pixel) {
	at.x += 1.3 * (world_patch(vec2(at.x / 11.0, at.y / 17.0)) - 0.5);
	float lane = floor(at.x / lane_m);
	float shift = fract(sin(lane * 12.9898 + lane_m) * 43758.5453);
	float storey = floor(at.y / 52.0 + shift);
	vec4 roll = fract(sin(vec4(1.0, 2.3, 3.7, 5.1) * (lane * 7.13 + storey * 31.7 + 0.37)) * 43758.5453);
	if (roll.x > 0.55) {
		return 0.0;
	}
	float tall = mix(5.0, 40.0, roll.y * roll.y);
	float down = ((storey + 0.98 - shift) * 52.0 - 10.0 * roll.w - at.y) / tall;
	float wide = mix(0.25, 1.1, roll.z) * (1.15 - 0.6 * clamp(down, 0.0, 1.0)) * (0.7 + 0.6 * world_patch(at / vec2(0.7, 3.1)));
	float off = abs(at.x - (lane + mix(0.3, 0.7, roll.w)) * lane_m);
	float mask = 1.0 - smoothstep(0.35 * wide, wide + pixel, off);
	return mask * smoothstep(0.0, 0.04, down) * (1.0 - smoothstep(0.35, 1.0, down)) * (roll.w > 0.72 ? 0.8 : 0.16);
}

// Standing granite. Two upright joint sets, dark tongues where water comes down, green on what little lies flat.
Surface high_rock(vec3 p, vec3 n, float cover, float wet, vec3 shore) {
	vec3 facet = world_facet(p, n);
	vec3 w = max(pow(abs(facet), vec3(7.0)) - 0.002, vec3(0.0));
	w /= dot(w, vec3(1.0));
	float along = p.x + p.z;
	float across = p.x - p.z;
	float fold = world_patch(vec2(along / 27.0, p.y / 71.0));
	float cut = world_patch(vec2(across / 9.0, p.y / 23.0) + 3.1);
	// The scans run downwards, see world_stone().
	vec3 q = vec3(p.x + 1.1 * (cut - 0.5), -p.y, p.z + 1.1 * (fold - 0.5));
	vec3 dx = dFdx(q);
	vec3 dy = dFdy(q);
	float pixel = max(length(dx), length(dy));
	// A wall seen along its face has pixels long and thin. The scans are filtered along them, so detail stays as long
	// as the pixel is thin. By the long side alone every steep flank went smooth.
	float thin = sqrt(length(cross(dx, dy)));
	// The upright scan carries the wall: joints, broken blocks. Where a slab has come off lately the face is calm.
	vec3 tall = vec3(1.0, 0.55, 1.0);
	// From afar the pillars draw the wall. All the small cracks together would look like bark, so by 80 m only a
	// coarser, softer cut of the same rock is left.
	float far = smoothstep(0.030, 0.085, thin);
	WorldScan s;
	if (far < 1.0) {
		s = world_stone(HIGH_FLUTE, q * tall, dx * tall, dy * tall, w, 24.0, cut);
		s.ah.rgb = HIGH_GREY * high_tone(s.ah.rgb, vec3(0.415, 0.283, 0.193), 0.25);
		float calm = 0.45 * smoothstep(0.52, 0.74, 0.7 * fold + 0.3 * cut);
		if (calm > 0.0) {
			WorldScan face = world_stone(HIGH_FACE, q, dx, dy, w, 20.0, cut);
			face.ah.rgb = HIGH_GREY * 1.06 * high_tone(face.ah.rgb, vec3(0.305, 0.276, 0.239), 0.4);
			s = world_blend(s, face, calm);
		}
	}
	if (far > 0.0) {
		WorldScan mass = world_stone(HIGH_FLUTE, q * tall, dx * tall, dy * tall, w, HIGH_MASS_M, cut);
		mass.ah.rgb = HIGH_GREY * mix(vec3(1.0), high_tone(mass.ah.rgb, vec3(0.415, 0.283, 0.193), 0.25), 0.6);
		mass.slope *= 0.6;
		if (far < 1.0) {
			s.ah = mix(s.ah, mass.ah, far);
			s.slope = mix(s.slope, mass.slope, far);
			s.roughness = mix(s.roughness, mass.roughness, far);
		} else {
			s = mass;
		}
	}
	float near = 1.0 - smoothstep(0.022, 0.075, thin);
	if (near > 0.0) {
		// The same rock once more, a hand to half a metre wide: split edges, broken corners. It cuts the soft dark
		// of the large scan into single cracks and says where the face is fresh and where it is worn smooth.
		WorldScan split = world_stone(HIGH_FLUTE, q, dx, dy, w, HIGH_SPLIT_M, 0.0);
		float tone = dot(split.ah.rgb / vec3(0.415, 0.283, 0.193), vec3(0.33, 0.45, 0.22));
		// Grain, flakes and worn patches, read from the side the triangle faces most.
		vec3 size = abs(facet);
		bool flat_z = size.z > size.x && size.z > size.y;
		bool flat_y = !flat_z && size.y > size.x;
		vec2 at = (flat_z ? q.yx : flat_y ? q.xz : q.yz) / HIGH_GRIT_M;
		vec2 ax = (flat_z ? dx.yx : flat_y ? dx.xz : dx.yz) / HIGH_GRIT_M;
		vec2 ay = (flat_z ? dy.yx : flat_y ? dy.xz : dy.yz) / HIGH_GRIT_M;
		// x clouds, y grit, w flakes.
		vec4 grit = textureGrad(wear_fields, at, ax, ay);
		vec2 tilt = textureGrad(wear_slopes, at, ax, ay).rg * 2.0 - 1.0;
		vec3 rough = (flat_y ? -WORLD_X : WORLD_Y) * tilt.x - (flat_z ? WORLD_X : WORLD_Z) * tilt.y;
		float lit = dot(s.ah.rgb, vec3(0.33, 0.45, 0.22)) / 0.35;
		// Some slabs are shattered, others stand whole.
		float shattered = mix(0.3, 1.0, smoothstep(0.38, 0.62, 0.6 * cut + 0.4 * grit.x));
		float crack = 1.0 - smoothstep(0.20, 0.50, lit + 0.55 * shattered * (tone - 1.0) + 0.16 * (grit.w - 0.5));
		vec3 sharp = HIGH_GREY * mix(mix(0.66, 1.16, smoothstep(0.35, 1.25, lit)), 0.30, crack);
		sharp *= mix(1.0, clamp(tone, 0.3, 1.5), 0.6 * shattered) * (0.88 + 0.28 * grit.y) * (0.90 + 0.24 * grit.w);
		s.ah.rgb = mix(s.ah.rgb, sharp, near);
		s.slope = s.slope * 0.85 + near * (0.8 * shattered * split.slope + 0.6 * rough);
		s.roughness = mix(s.roughness, mix(0.96, 0.58, smoothstep(0.45, 0.85, grit.x) * (1.0 - crack)), 0.8 * near);
	}
	// Whole bodies weathered dark, others are fresh. From afar the tone of each pillar says that, soft stains would blur it.
	float old = world_patch(vec2(along / 13.0 + 7.7, p.y / 46.0));
	s.ah.rgb *= mix(mix(0.86, 1.05, smoothstep(0.32, 0.66, 0.75 * old + 0.25 * cut)), 1.0, 0.8 * far);
	float streak = max(high_streak(vec2(along, p.y), 7.0, pixel), high_streak(vec2(along + 91.0, p.y + 17.0), 4.3, pixel));
	s.ah.rgb *= mix(vec3(1.0), vec3(0.40, 0.40, 0.41), streak * (1.0 - 0.6 * far) * (1.0 - smoothstep(0.35, 0.75, facet.y)));
	float crust = smoothstep(0.55, 0.8, 0.6 * cut + 0.4 * world_patch(vec2(along, p.y) * 0.9)) * smoothstep(-0.1, 0.5, facet.y);
	if (crust > 0.0) {
		WorldScan lichen = world_stone(HIGH_LICHEN, q, dx, dy, w, 3.0, cut);
		lichen.ah.rgb = high_tone(lichen.ah.rgb, vec3(1.0), 0.6) * vec3(1.55, 1.5, 1.42);
		s = world_blend(s, lichen, 0.6 * crust);
	}
	float ledge = cover * smoothstep(0.60, 0.80, facet.y);
	if (ledge > 0.0) {
		WorldScan grass = world_flat(HIGH_TURF, p.xz, dFdx(p.xz), dFdy(p.xz), 2.51);
		grass.ah.rgb = mix(vec3(0.200, 0.165, 0.070), vec3(0.098, 0.116, 0.034), cut) * high_tone(grass.ah.rgb, vec3(0.144, 0.108, 0.042), 0.55);
		s = world_blend(s, grass, ledge);
	}
	return world_finish(s, shore, n, pixel, wet);
}

#endif
