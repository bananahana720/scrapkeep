shader_type spatial;

// The floor and walls of the very old hole, in the World 1 scans: talus and washed gravel on the
// slopes, bare beds showing through near the rim and along the four ribs, dried mud at the low
// point, and the ground round the vent cooked by what comes out of it. It is never opened along the
// chase view: this rock is all ground, and a slope cut open would show sky.

#include "res://assets/shaders/world_surface.gdshaderinc"

// Middle and radius of the throat in x and z; no ground is drawn inside it.
uniform vec3 throat = vec3(0.0, 22.0, 9.0);
uniform float rim_r = 110.0;
// The one line of tread down the far wall, as points on the plan.
uniform vec2 tread_line[12];
// The far land's brush, the same colour as far_land.gdshader's.
uniform vec3 plant_colour : source_color = vec3(0.27, 0.26, 0.17);

varying vec3 at;
varying vec3 face;

// The rain's rills down the loose ground, in metres of depth. Noise laid on the compass direction
// stretches down the slope and closes on itself all the way round.
float rills(vec2 p) {
	float r = max(length(p), 1.0);
	vec2 dir = p / r;
	float sway = world_patch(p / 9.0) - 0.5;
	float fine = world_patch(dir * 29.0 + vec2(5.0 - r * 0.2, 1.4 * sway));
	float runs = smoothstep(0.4, 0.75, world_patch(p / 19.0 + 31.0));
	return smoothstep(0.3, 0.8, fine) * 0.16 * runs + world_patch(p / 3.1) * 0.24 + world_patch(p / 1.2) * 0.1;
}

// Distance across the tread line and distance along it.
vec2 tread_at(vec2 p) {
	float best = 1e6;
	float along = 0.0;
	float run = 0.0;
	for (int i = 0; i < 11; i++) {
		vec2 a = tread_line[i];
		vec2 leg = tread_line[i + 1] - a;
		float len = length(leg);
		float t = clamp(dot(p - a, leg) / (len * len), 0.0, 1.0);
		float d = distance(p, a + leg * t);
		if (d < best) {
			best = d;
			along = run + t * len;
		}
		run += len;
	}
	return vec2(best, along);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	float from_vent = distance(at.xz, throat.xy);
	if (from_vent < throat.z) { discard; }
	// The ground does not end on a line: it thins in ragged patches over the far land, which lies
	// just under it out here (tools/crater_land.py UNDER).
	// Only the flat table thins: a hole in a butte would show the land far under it.
	float thinned = smoothstep(200.0, 306.0, max(abs(at.x), abs(at.z))) * (1.0 - smoothstep(-6.0, -2.0, at.y));
	if (thinned > 0.0) {
		float patches = 0.6 * world_patch(at.xz / 19.0 + 8.0) + 0.28 * world_patch(at.xz / 6.1) + 0.12 * world_patch(at.xz / 2.2);
		if (smoothstep(0.24, 0.76, patches) < thinned * 1.02 - 0.01) { discard; }
	}
	vec3 n = normalize(face);
	float r = length(at.xz);
	float bearing = atan(at.x, at.z);
	float big = world_patch(at.xz / 23.0);
	float mid = world_patch(at.xz / 7.3 + 11.0);
	float small = world_patch(at.xz / 2.1 + 4.0);
	float broken = 0.55 * big + 0.3 * mid + 0.15 * small;

	// The ribs on the diagonals stand out as rock; the gullies between carry what falls off them.
	float rib = max(0.0, -cos(4.0 * bearing));
	rib *= rib * smoothstep(22.0, 50.0, r);
	float gully = max(0.0, cos(4.0 * bearing));
	gully = pow(gully, 6.0) * smoothstep(18.0, 40.0, r);

	// Old throws rolled the rib lines and the way home into pale, packed tracks.
	float along_rib = abs(mod(bearing, PI * 0.5) - PI * 0.25) * r;
	float track = (1.0 - smoothstep(0.8, 2.6, along_rib + 2.0 * (small - 0.5)))
			* smoothstep(22.0, 34.0, r) * (1.0 - smoothstep(86.0, 98.0, r));
	track = max(track, (1.0 - smoothstep(3.0, 6.5, abs(at.x) + 2.0 * (mid - 0.5))) * step(0.0, at.z) * smoothstep(34.0, 48.0, r));

	float mud = (1.0 - smoothstep(9.0, 20.0, length(at.xz - vec2(-3.0, -5.0)) + 14.0 * (broken - 0.5)));
	float gravel = clamp(gully * (0.5 + mid) + smoothstep(0.42, 0.68, world_patch(at.xz / 4.2 + 23.0) + 0.3 * (small - 0.5))
			* smoothstep(20.0, 60.0, r), 0.0, 1.0);
	float grit = world_patch(at.xz * 1.3);
	float slab = 0.7 * smoothstep(0.6, 0.8, big + 0.5 * (small - 0.5) + 0.3 * (grit - 0.5)) * (1.0 - gully);

	float heat = 1.0 - smoothstep(throat.z + 2.0, throat.z + 12.0, from_vent + 6.0 * (broken - 0.5));
	Surface ground = world_ground(at, n, vec4(track, gravel * (1.0 - track), slab, mud), 0.45 * heat * mid);
	// The open soil is one small scan, and its repeat shows from the saddle: laid again as
	// overlapping turned patches, which share no tile edge.
	float loose = (1.0 - track) * (1.0 - mud) * (1.0 - slab) * (1.0 - 0.6 * gravel);
	if (loose > 0.01) {
		WorldScan soil = world_scatter(world_floor_layers.x, at.xz, dFdx(at.xz), dFdy(at.xz), 2.3);
		vec3 tone = soil.ah.rgb * vec3(1.45, 1.58, 1.64) * (0.84 + 0.36 * world_patch(at.xz / 36.0));
		ground.albedo = mix(ground.albedo, tone * (1.0 - 0.52 * 0.45 * heat * mid), loose);
		vec3 tilt = soil.slope - n * dot(n, soil.slope);
		ground.normal = normalize(mix(ground.normal, normalize(n + tilt * 0.7), loose));
		ground.occlusion = mix(ground.occlusion, 1.0 - 0.28 * (1.0 - smoothstep(0.05, 0.45, soil.ah.a)), loose);
	}

	// The wall is the country's own beds, cut through. Fallen stuff is banked against their foot in
	// cones, broad at the floor and running up to a point, so rock stands in level runs above and
	// between them.
	float bed = at.y + 2.2 * (mid - 0.5) + 4.0 * (big - 0.5);
	vec2 dir = at.xz / max(r, 1.0);
	float cone = 0.95 * world_patch(dir * 8.0 + vec2(1.3 * big, r * 0.006))
			+ 0.4 * world_patch(dir * 23.0 + vec2(0.7 * mid, r * 0.03)) + 0.22 * (small - 0.5);
	float climb = smoothstep(34.0, rim_r + 4.0, r + 16.0 * (big - 0.5));
	float crest = smoothstep(rim_r - 7.0, rim_r - 1.0, r + 7.0 * (broken - 0.5));
	float bare = smoothstep(-0.07, 0.07, 1.55 * climb - cone - 0.32 + 0.7 * rib + 0.5 * crest) - gully;
	bare *= 1.0 - smoothstep(rim_r + 6.0, rim_r + 15.0, r + 6.0 * (mid - 0.5));
	float rocky = clamp(bare, 0.0, 1.0) * (1.0 - track) * (1.0 - mud);
	Surface stone = ground;
	if (rocky > 0.001) {
		stone = world_rock(at, n, 0.2, 0.3 * heat * small);
	}
	// Loose ground laps unevenly onto the beds: the higher scan shows through first.
	float edge = smoothstep(0.3, 0.7, rocky + (dot(stone.albedo, vec3(0.33)) - dot(ground.albedo, vec3(0.33))) * 0.4
			+ 0.3 * (small - 0.5));
	edge *= step(0.001, rocky);
	vec3 albedo = mix(ground.albedo, stone.albedo, edge);
	vec3 normal = normalize(mix(ground.normal, stone.normal, edge));
	float roughness = mix(ground.roughness, stone.roughness, edge);
	float occlusion = mix(ground.occlusion, stone.occlusion, edge);

	// Hard beds stand out as steps: a steep face toward the middle of the bowl, a flat ledge above
	// it that keeps its own dust, and shadow tucked under the lip.
	float course = fract(bed / 5.2 + 0.85 * world_patch(vec2(bed / 11.0, 2.0)) + 0.2 * (big - 0.5));
	float riser = smoothstep(0.02, 0.1, course) * (1.0 - smoothstep(0.55, 0.66, course));
	vec3 face_way = normalize(vec3(-dir.x, 0.35, -dir.y));
	vec3 bent = riser > 0.5 ? face_way : vec3(0.0, 1.0, 0.0);
	float step_of = edge * (1.0 - smoothstep(rim_r + 2.0, rim_r + 8.0, r));
	normal = normalize(mix(normal, normalize(bent + normal - n), 0.6 * step_of));
	albedo *= 1.0 - step_of * 0.34 * smoothstep(0.4, 0.58, course) * (1.0 - smoothstep(0.58, 0.66, course));
	// Dust and rubble lie along the ledges and bury some of them altogether.
	float drift = smoothstep(0.62, 0.8, course) * smoothstep(0.3, 0.65, mid)
			+ smoothstep(0.55, 0.75, world_patch(vec2(dir.x * 17.0 + bed / 3.0, dir.y * 17.0)) + 0.3 * (small - 0.5));
	drift = clamp(drift, 0.0, 1.0) * step_of;
	albedo = mix(albedo, ground.albedo * (0.82 + 0.4 * grit), 0.8 * drift);
	normal = normalize(mix(normal, ground.normal, drift));

	// Steam has left a pale crust in a broken ring, and soot lies nearest the mouth.
	float crust = smoothstep(throat.z + 9.0, throat.z + 4.0, from_vent) * smoothstep(0.55, 0.72, mid + 0.35 * (small - 0.5));
	albedo = mix(albedo, vec3(0.55, 0.50, 0.40), 0.6 * crust);
	float soot = smoothstep(throat.z + 5.5, throat.z + 0.5, from_vent + 3.0 * (small - 0.5));
	albedo *= 1.0 - 0.55 * soot;
	// Iron weeps rust down the slope from the grate and the collar.
	float below_vent = smoothstep(0.0, -10.0, at.z - throat.y) * smoothstep(throat.z + 9.0, throat.z, from_vent);
	float run = smoothstep(0.5, 0.8, world_patch(vec2(at.x * 0.9, at.z * 0.12)));
	albedo = mix(albedo, albedo * vec3(1.25, 0.72, 0.45), below_vent * run);

	// Too far off to count a grain, the scan's repeat shows as a pattern: it gives way to its own
	// mean colour, mottled at sizes the eye reads as ground.
	float pixel = max(length(dFdx(at.xz)), length(dFdy(at.xz)));
	float far = smoothstep(0.018, 0.075, pixel);
	vec3 mean = textureLod(world_ah, vec3(0.5, 0.5, world_floor_layers.x), 12.0).rgb * vec3(1.45, 1.58, 1.64);
	mean *= 0.86 + 0.2 * mid + 0.16 * small - 0.14 * grit * gravel;
	float flatten = far * (1.0 - edge) * (1.0 - mud);
	albedo = mix(albedo, mean * (1.0 + 0.35 * track), flatten);
	normal = normalize(mix(normal, n, flatten));
	occlusion = mix(occlusion, 1.0, flatten);

	// Broad patches of paler and darker ground, grey where the gravel is fresh.
	float wide = world_patch(at.xz / 61.0 + 3.0);
	float fresh = smoothstep(0.45, 0.8, world_patch(at.xz / 31.0 + 17.0) + 0.3 * gully);
	float grey = dot(albedo, vec3(0.3, 0.55, 0.15));
	albedo = mix(albedo, grey * vec3(1.2, 1.04, 0.86), 0.08 + 0.3 * fresh);
	// The far land takes over at a straight edge (crater_land.gd HALF), so long before it the floor
	// takes on that land's tone, washes and brush, laid at the same places in the world.
	float outward = smoothstep(170.0, 312.0, max(abs(at.x), abs(at.z)) + 30.0 * (big - 0.5));
	float washes = 0.82 + 0.42 * world_patch(vec2(dot(at.xz, vec2(0.8, 0.6)) / 38.0, dot(at.xz, vec2(-0.6, 0.8)) / 145.0));
	float brush = smoothstep(0.42, 0.72, 0.55 * world_patch(at.xz / 130.0 + 9.0) + 0.45 * world_patch(at.xz / 19.0));
	albedo *= mix(vec3(0.72 + 0.52 * wide), washes * vec3(0.91, 0.93, 1.24), outward);
	albedo = mix(albedo, plant_colour, 0.55 * brush * outward);

	// The rills catch the low sun on one bank and hold shadow and damp soil in the bed.
	float slope_of = smoothstep(18.0, 46.0, r) * (1.0 - track) * (1.0 - edge)
			* (1.0 - smoothstep(rim_r - 4.0, rim_r + 6.0, r));
	if (slope_of > 0.0) {
		const float STEP = 0.35;
		float deep = rills(at.xz);
		vec2 rise = vec2(rills(at.xz + vec2(STEP, 0.0)) - deep, rills(at.xz + vec2(0.0, STEP)) - deep) / STEP;
		normal = normalize(normal - vec3(rise.x, 0.0, rise.y) * 0.8 * slope_of);
		albedo *= mix(1.0, 0.88 + 0.22 * smoothstep(0.1, 0.7, deep), slope_of);
	}

	// Fans of paler scree spread downhill from the beds.
	float fan = world_patch(dir * 19.0 + vec2(r * 0.07 + 4.0 * big, 2.0 * mid));
	albedo *= 1.0 + 0.3 * (smoothstep(0.45, 0.85, fan) - 0.4) * climb * (1.0 - edge);

	// Tread prints: a pressed bed with a row of lug bars across it and a thrown-up edge each side.
	if (at.x < -10.0 && at.z > -34.0) {
		vec2 tread = tread_at(at.xz);
		float off = tread.x + 0.12 * (small - 0.5);
		if (off < 1.35) {
			float bed_of = 1.0 - smoothstep(0.72, 0.88, off);
			float lug = smoothstep(0.42, 0.5, abs(fract((tread.y + off * 0.7) / 0.85) - 0.5) * 2.0 - 0.0);
			float ridge = smoothstep(0.8, 0.98, off) * (1.0 - smoothstep(1.05, 1.35, off));
			albedo *= 1.0 - bed_of * (0.22 + 0.3 * (1.0 - lug)) + 0.16 * ridge * (0.5 + grit);
			roughness = mix(roughness, 1.0, bed_of);
		}
	}

	ALBEDO = albedo;
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal);
	ROUGHNESS = roughness;
	SPECULAR = 0.25;
	AO = occlusion;
	AO_LIGHT_AFFECT = 0.38;
}
