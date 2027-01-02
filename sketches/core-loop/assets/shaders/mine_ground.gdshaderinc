// What a mine drives, spills and drips on its ground. The map comes from the park file's works, see tools/park_works.gd.

// Crushed rock lies on a bench in the colour of the face it was cut from, rim to floor.
vec3 mine_bench_tone(float y) {
	const vec3 tones[7] = {
		vec3(0.352, 0.226, 0.166), vec3(0.395, 0.300, 0.186), vec3(0.268, 0.244, 0.270), vec3(0.376, 0.318, 0.222),
		vec3(0.430, 0.414, 0.378), vec3(0.318, 0.326, 0.300), vec3(0.318, 0.326, 0.300)
	};
	float level = clamp(-y / world_excavation.z, 0.0, 5.0);
	int above = int(level);
	return mix(tones[above], tones[above + 1], smoothstep(0.30, 0.70, fract(level)));
}

// Height of a wheel rut's cross section and its slope away from the road's centre. Metres.
vec2 mine_rut(float d, float centre) {
	float t = d - centre;
	float a = abs(t);
	float groove = 1.0 - smoothstep(0.16, 0.36, a);
	float crest = smoothstep(0.30, 0.44, a) * (1.0 - smoothstep(0.50, 0.86, a));
	float wall = smoothstep(0.15, 0.27, a) * (1.0 - smoothstep(0.31, 0.44, a));
	float fall = smoothstep(0.44, 0.56, a) * (1.0 - smoothstep(0.70, 0.90, a));
	return vec2(0.55 * crest - groove, sign(t) * (0.62 * wall - 0.24 * fall));
}

// The wheel road's map without blur: a look along the road is no neighbour of the next pixel's look.
vec4 mine_field(vec2 at) {
	return textureLod(world_deposits, (at * 0.5 + 400.5) / 801.0, 0.0) * vec4(24.0, 24.0, 1.0, 24.0);
}

// Which way the wheel road runs at p. Its distance map has no slope on the middle line, so look beside it there.
vec2 mine_road_way(vec2 p) {
	vec2 best = vec2(0.0);
	for (int i = 0; i < 3 && length(best) < 0.6; i++) {
		vec2 q = p + vec2(i == 0 ? 0.0 : 2.3, i == 0 ? 0.0 : (i == 1 ? 2.3 : -2.3));
		vec2 lean = vec2(mine_field(q + vec2(1.0, 0.0)).r - mine_field(q - vec2(1.0, 0.0)).r,
				mine_field(q + vec2(0.0, 1.0)).r - mine_field(q - vec2(0.0, 1.0)).r) * 0.5;
		best = length(lean) > length(best) ? lean : best;
	}
	return vec2(-best.y, best.x) / max(length(best), 1e-4);
}

// How near a haul road is to a fall that its wheels go on down: 1 at the kink, 0 from 28 metres off.
float mine_brow(vec3 p, float road) {
	vec2 at = (p.xz - world_works_rect.xy) / max(world_works_rect.zw, vec2(1.0));
	if (world_works_rect.z == 0.0 || road > 7.0 || textureLod(world_works, vec3(at, 0.0), 0.0).r > 0.8) { return 0.0; }
	// The map's small copy tells at once where the ground is level all round.
	if (textureLod(world_deposits, (p.xz * 0.5 + 400.5) / 801.0, 4.0).b < 0.003) { return 0.0; }
	vec2 way = mine_road_way(p.xz);
	// Each look reaches a little further or less far from place to place, so no step shows between two of them.
	float reach = world_patch(p.xz * 0.45 + 19.0) + 0.5 * (world_patch(p.xz * 1.9 + 3.0) - 0.5);
	float brow = 0.0;
	for (int i = 0; i < 4; i++) {
		float off = 7.0 * (float(i) + clamp(reach, 0.0, 1.0));
		for (float side = -1.0; side < 2.0; side += 2.0) {
			vec4 there = mine_field(p.xz + way * off * side);
			brow = max(brow, (1.0 - off / 28.0) * smoothstep(0.10, 0.20, there.b) * (1.0 - smoothstep(4.0, 7.0, there.r)));
		}
	}
	return brow;
}

// Between the foot of a fall and a haul road that passes in front of it the wheels have worn the ground on from one to
// the other. x: metres to the middle of that stretch, 99 away from any. y: how well worn it is, least half way along.
vec2 mine_run_out(vec3 p, vec4 field) {
	if (world_works_rect.z == 0.0 || field.g > 23.0 || field.r > 9.0) { return vec2(99.0, 0.0); }
	if (textureLod(world_deposits, (p.xz * 0.5 + 400.5) / 801.0, 4.0).b < 0.003) { return vec2(99.0, 0.0); }
	vec2 away = vec2(mine_field(p.xz + vec2(6.0, 0.0)).g - mine_field(p.xz - vec2(6.0, 0.0)).g,
			mine_field(p.xz + vec2(0.0, 6.0)).g - mine_field(p.xz - vec2(0.0, 6.0)).g);
	if (length(away) < 1.5) { return vec2(99.0, 0.0); }
	away = normalize(away);
	vec2 foot = p.xz - away * field.g;
	vec4 fall = mine_field(foot - away * 5.0);
	if (fall.b < 0.3 || fall.r > 10.0) { return vec2(99.0, 0.0); }
	// A road that passes in front of the foot lies there to the left and to the right as well. One that starts at a
	// fall or leads up to it does not.
	vec2 across = vec2(-away.y, away.x) * 16.0;
	vec4 lane = vec4(14.0, 14.0, 21.0, 21.0);
	for (int i = 0; i < 4; i++) {
		vec2 beside = foot + away * lane[i] + (i % 2 == 0 ? across : -across);
		lane[i] = textureLod(world_works, vec3((beside - world_works_rect.xy) / world_works_rect.zw, 0.0), 0.0).r;
	}
	if (min(lane.x, lane.z) > 0.85 || min(lane.y, lane.w) > 0.85) { return vec2(99.0, 0.0); }
	float here = textureLod(world_works, vec3((p.xz - world_works_rect.xy) / world_works_rect.zw, 0.0), 0.0).r;
	float behind = textureLod(world_works, vec3((p.xz - away * 8.0 - world_works_rect.xy) / world_works_rect.zw, 0.0), 0.0).r;
	float worn = 1.0 - 0.46 * smoothstep(0.5, 9.0, field.g) * smoothstep(0.5, 1.0, here);
	return vec2(fall.r, worn * (1.0 - smoothstep(-0.10, 0.25, here - behind)));
}

// grade: the fall of the ground here. road: metres to the middle of the wheel road. brow: see mine_brow().
Surface mine_ground(Surface base, vec3 p, vec3 n, float grade, float road, float brow) {
	vec2 at = (p.xz - world_works_rect.xy) / world_works_rect.zw;
	if (world_works_rect.z == 0.0) { return base; }
	// Over its last metres the map fades into ground where nobody worked. The colour of the benches runs on past it.
	vec2 from_rim = min(at, 1.0 - at) * world_works_rect.zw;
	float mapped = smoothstep(0.0, 8.0, min(from_rim.x, from_rim.y));
	vec2 dx = dFdx(p.xz);
	vec2 dy = dFdy(p.xz);
	float pixel = max(length(dx), length(dy));
	float near = 1.0 - smoothstep(0.03, 0.20, pixel);
	vec4 laid = mix(vec4(1.0, 1.0, 0.0, 0.0), texture(world_works, vec3(at, 0.0)), mapped);
	vec4 worn = mix(vec4(0.0, 1.0, 0.0, 0.0), texture(world_works, vec3(at, 1.0)), mapped);
	float grit = world_patch(p.xz * 2.3) - 0.5;
	float clod = world_patch(p.xz * 0.71 + 4.1) - 0.5;
	float drift = world_patch(p.xz * 0.17 + 9.3) - 0.5;
	float flat_ground = 1.0 - smoothstep(0.10, 0.24, grade);

	// Fines slide down from the bench above in tongues.
	float tongue = world_patch(p.xz * vec2(0.23, 0.05)) - 0.5;
	vec3 tone = mine_bench_tone(p.y - 7.0 * tongue * smoothstep(0.05, 0.30, grade));
	float value = dot(base.albedo, vec3(0.23, 0.68, 0.09));
	base.albedo = mix(base.albedo, tone * clamp(value / 0.33, 0.42, 1.45), 0.80);
	base.albedo *= 1.0 + 0.30 * drift;

	// The blast leaves a rim of cracked dark rock, and nobody drives there.
	float back = worn.g * 12.0 + 1.9 * clod + 1.1 * grit;
	float rim = (1.0 - smoothstep(1.4, 4.4, back)) * step(worn.g, 0.95);
	if (rim > 0.0) {
		WorldScan broken = world_flat(world_floor_layers.w, p.xz, dx, dy, 3.4);
		vec3 chips = mine_bench_tone(p.y) * 0.56 * (0.55 + 0.95 * broken.ah.a);
		float t = smoothstep(0.30, 0.62, rim + 0.38 * (broken.ah.a - 0.5));
		base.albedo = mix(base.albedo, chips, t);
		base.normal = normalize(mix(base.normal, normalize(n + broken.slope * 1.25 * near), t));
		base.roughness = mix(base.roughness, 0.88, t);
		base.occlusion *= 1.0 - 0.35 * t * (1.0 - broken.ah.a);
	}

	// Ore that rolled off a load or down a face, its own colour throughout. The scan keeps one size:
	// a size that changes from place to place pulls the stones into threads.
	float heap = laid.b;
	if (heap > 0.0) {
		WorldScan ore = world_scatter(world_floor_layers.z, p.xz, dx, dy, 2.2);
		float cover = heap * 1.35 + 0.42 * clod + 0.30 * grit + 0.62 * (ore.ah.a - 0.5);
		float t = smoothstep(0.24, 0.40, cover);
		vec3 dug = mine_bench_tone(p.y + world_excavation.z) * mix(vec3(1.0), vec3(0.82, 1.03, 0.98), step(0.62, fract(p.y * 0.05 + 0.3)));
		base.albedo = mix(base.albedo, dug * (0.40 + 1.05 * ore.ah.a), t);
		base.normal = normalize(mix(base.normal, normalize(n + ore.slope * 1.15 * near), t));
		base.roughness = mix(base.roughness, 0.93, t);
		base.occlusion = mix(base.occlusion, 0.62 + 0.38 * ore.ah.a, t);
	}

	// A graded road: a packed bed, a windrow of stones the grader pushed aside, and the ruts of loaded wheels.
	float lane = laid.r * 2.0;
	float single = laid.g * 8.0;
	if ((lane < 1.6 || single < 5.4) && flat_ground > 0.0) {
		vec2 step_m = vec2(1.0) / world_works_rect.zw;
		vec2 lean = vec2(textureLod(world_works, vec3(at + vec2(step_m.x, 0.0), 0.0), 0.0).r - textureLod(world_works, vec3(at - vec2(step_m.x, 0.0), 0.0), 0.0).r,
				textureLod(world_works, vec3(at + vec2(0.0, step_m.y), 0.0), 0.0).r - textureLod(world_works, vec3(at - vec2(0.0, step_m.y), 0.0), 0.0).r);
		vec2 veer = vec2(textureLod(world_works, vec3(at + vec2(step_m.x, 0.0), 0.0), 0.0).g - textureLod(world_works, vec3(at - vec2(step_m.x, 0.0), 0.0), 0.0).g,
				textureLod(world_works, vec3(at + vec2(0.0, step_m.y), 0.0), 0.0).g - textureLod(world_works, vec3(at - vec2(0.0, step_m.y), 0.0), 0.0).g);
		vec2 out_road = lean / max(length(lean), 1e-4);
		vec2 out_track = veer / max(length(veer), 1e-4);
		float d = lane * 5.5;
		// Everything the road leaves beside it has faded out where this part of the ground ends.
		float within = 1.0 - smoothstep(7.5, 8.7, d);
		// The edge is no line: broad bays and short tongues, then the gravel thins over two metres into
		// clumps and single stones. The noise lattices are turned so no wave repeats along the road.
		mat2 turn = mat2(vec2(0.79, 0.61), vec2(-0.61, 0.79));
		vec2 turned = turn * p.xz;
		float bay = d + 2.2 * (world_patch(turned / 4.3) - 0.5);
		float edge = bay + 1.7 * (world_patch(turned.yx / 1.15 + 31.0) - 0.5);
		float held = (1.0 - smoothstep(4.3, 6.5, edge)) * flat_ground * within;
		// A grader leaves its ridge in heaps, with long gaps between. It follows the bays, not the tongues.
		float windrow = smoothstep(4.9, 6.0, bay) * (1.0 - smoothstep(6.0, 7.4, bay)) * flat_ground * within;
		if (windrow > 0.0) { windrow *= smoothstep(0.44, 0.70, world_patch(turned / 6.0 + 13.0)); }
		if (edge < 7.8 && within > 0.0) {
			WorldScan packed = world_scatter(world_floor_layers.y, p.xz, dx, dy, 2.0);
			vec3 dust = mix(vec3(0.365, 0.345, 0.312), tone, 0.34) * (0.70 + 0.52 * packed.ah.a);
			// Near, the thinning gravel breaks on its own grain; far off it is a plain soft fade. Towards a fall the
			// wheels have carried it off, and the bed the incline is made of comes through.
			float fine = 1.0 - smoothstep(0.09, 0.45, pixel);
			float speck = world_patch(turned * 3.3 + 7.0);
			float grain = 0.5 + 0.9 * (packed.ah.a + speck - 1.0) * fine;
			float soft = clamp(0.08 + 1.5 * pixel, 0.08, 0.5);
			float t = smoothstep(grain - soft, grain + soft, held * 1.3 - 0.15 - 1.15 * brow);
			base.albedo = mix(base.albedo, dust, 0.3 * (1.0 - smoothstep(4.6, 7.8, edge)) * flat_ground * within * (1.0 - brow));
			base.albedo = mix(base.albedo, dust, t);
			base.normal = normalize(mix(base.normal, normalize(n + packed.slope * 0.45 * near), t));
			base.roughness = mix(base.roughness, 0.90, t);
			// Stones the wheels have thrown off the bed, one to a cell at most.
			float strewn = (1.0 - smoothstep(5.0, 7.6, edge)) * (1.0 - t) * flat_ground * fine * within * (1.0 - 0.8 * brow);
			if (strewn > 0.0) {
				vec2 cell = floor(turned / 0.42);
				if (world_grain(cell + 7.0) < 0.7 * strewn) {
					vec2 off = turned - (cell + 0.3 + 0.4 * vec2(world_grain(cell + 3.0), world_grain(cell + 11.0))) * 0.42;
					float spin = TAU * world_grain(cell + 23.0);
					vec2 lie = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * off;
					float size = 0.06 + 0.11 * world_grain(cell + 19.0) * world_grain(cell + 41.0);
					float round = max(abs(lie.x) + 0.45 * abs(lie.y), 1.35 * abs(lie.y));
					float pebble = (1.0 - smoothstep(size - pixel, size + pixel, round + 0.05 * (speck - 0.5))) * min(1.0, 3.0 * strewn);
					vec2 lean = transpose(turn) * off / size;
					// Its own shade round the foot, so it reads on pale earth too.
					base.albedo *= 1.0 - 0.28 * (1.0 - smoothstep(1.0, 1.6, round / size)) * (1.0 - pebble) * min(1.0, 3.0 * strewn);
					base.albedo = mix(base.albedo, dust * (0.85 + 0.45 * world_grain(cell + 31.0)), pebble);
					base.normal = normalize(mix(base.normal, normalize(n + vec3(lean.x, 0.0, lean.y) * 0.8), pebble));
				}
			}
		}
		if (windrow > 0.0) {
			WorldScan stones = world_scatter(world_floor_layers.z, p.xz, dx, dy, 1.7);
			float ridge = smoothstep(0.18, 0.80, windrow * (0.5 + 0.9 * stones.ah.a) + 0.22 * grit);
			base.albedo = mix(base.albedo, tone * (0.54 + 0.82 * stones.ah.a), ridge);
			vec3 bank = vec3(out_road.x, 0.0, out_road.y) * clamp((bay - 6.0) * 1.2, -1.0, 1.0) * 0.26;
			base.normal = normalize(mix(base.normal, normalize(n + (stones.slope * 1.1 + bank) * near), ridge));
			base.occlusion *= 1.0 - 0.3 * ridge * (1.0 - stones.ah.a);
		}
		// The water cart runs down one side and stops. What it wets dries from the edges.
		float damp = smoothstep(0.49, 0.56, worn.r + 0.11 * clod + 0.05 * grit) * held * (1.0 - brow);
		base.albedo *= 1.0 - 0.46 * damp;
		base.roughness -= 0.17 * damp;

		float wander = 0.34 * (world_patch(p.xz * 0.061 + 2.0) - 0.5) + 0.10 * clod;
		// On the incline the wheels keep to 0.82 and 3.1 metres (quarry_ground()). The ruts here run into those.
		float join = smoothstep(0.05, 0.60, brow);
		float axle = mix(d, road, join);
		wander *= 1.0 - join;
		vec2 a = mine_rut(axle + wander, mix(1.28, 0.82, join));
		vec2 b = mine_rut(axle - wander, mix(2.95, 3.10, join)) * (1.0 - join);
		float kept = smoothstep(0.20, 0.44, world_patch(p.xz * 0.043 + 6.4)) * held;
		vec2 rut = a * held * 0.85 + b * kept;
		// Here and there a loaded truck has swung wide: its pair of ruts leaves the bed and comes back.
		float wide = flat_ground * (1.0 - rim) * within;
		if (wide > 0.0) { wide *= smoothstep(0.44, 0.62, world_patch(p.xz * 0.031 + 2.0)); }
		if (wide > 0.0) {
			float swung = d + 4.6 * (world_patch(p.xz * 0.045 + 8.0) - 0.5) + 0.3 * clod;
			rut += (mine_rut(swung, 4.5) + mine_rut(swung, 6.2)) * wide * 0.8;
		}
		// The two halves of the road lean away from each other, so the middle line itself lies level.
		// The map's own slope is nothing there and 0.18 beside it.
		vec3 push = vec3(out_road.x, 0.0, out_road.y) * rut.y * smoothstep(0.02, 0.13, length(lean));
		float gone = smoothstep(0.26, 0.48, world_patch(p.xz * 0.056 + 1.7) + 0.2 * grit) * flat_ground;
		vec2 c = mine_rut(single + 0.6 * wander, 1.28) * gone * (1.0 - held) * (1.0 - rim);
		push += vec3(out_track.x, 0.0, out_track.y) * c.y;
		float cut = rut.x + c.x;
		base.normal = normalize(base.normal - push * near);
		float groove = max(0.0, -cut);
		base.albedo *= 1.0 - (0.30 - 0.10 * damp) * groove;
		base.albedo *= 1.0 + 0.26 * max(0.0, cut);
		base.occlusion *= 1.0 - 0.24 * groove * near;
		base.roughness -= 0.10 * groove;
	}

	quarry_wear(base, p, pixel, min(length(dx), length(dy)), drift, clod, tongue, flat_ground * (1.0 - rim) * (1.0 - 0.75 * (1.0 - smoothstep(4.6, 7.8, lane * 5.5))));

	// Holes drilled for the next blast, in staggered rows along the lip, each in a cone of its own pale dust.
	float drilled = worn.b * (1.0 - smoothstep(0.25, 0.70, pixel)) * flat_ground;
	if (drilled > 0.0) {
		const vec2 spacing = vec2(4.6, 4.0);
		vec2 grid = p.xz / spacing;
		float stagger = 0.5 * mod(floor(grid.y), 2.0);
		vec2 centre = (floor(grid + vec2(stagger, 0.0)) + vec2(0.5 - stagger, 0.5)) * spacing;
		centre += 0.9 * (vec2(world_patch(centre * 0.37), world_patch(centre.yx * 0.41 + 5.0)) - 0.5);
		drilled *= step(0.5, textureLod(world_works, vec3((centre - world_works_rect.xy) / world_works_rect.zw, 1.0), 0.0).b);
		vec2 off = p.xz - centre;
		float r = length(off);
		float cone = (1.0 - smoothstep(0.62, 0.98, r + 0.30 * grit)) * drilled;
		float hole = (1.0 - smoothstep(0.13, 0.19, r)) * drilled;
		base.albedo = mix(base.albedo, mix(tone, vec3(0.50, 0.48, 0.44), 0.45) * (1.22 + 0.4 * grit), cone);
		base.normal = normalize(mix(base.normal, normalize(n + vec3(off.x, 0.0, off.y) / max(r, 1e-3) * 0.55), cone * near));
		base.albedo = mix(base.albedo, vec3(0.012), hole);
		base.roughness = mix(base.roughness, 0.95, cone);
	}
	return base;
}

// Water that stands in the pit. src/presentation/mine_water.gd keeps the clock and the rings, and mirrors
// mine_pool_level() for the ball's splash.
global uniform float mine_water_clock;
// Four rings on the water, a column each: x, z, seconds old, how strong (0 where there is none).
global uniform mat4 mine_water_rings;
// The level at which the ground goes under.
const float POOL_EDGE = 0.56;
// The rim of the cut as an oval, middle and half size in metres, and its height over the floor.
const vec4 PIT_RIM = vec4(-90.0, 110.0, 440.0, 350.0);
const float PIT_RIM_M = 145.0;

// Grows from 0 at the end of a pool's crust to the middle. A ragged line, the same at every distance.
float mine_pool_level(float pool, vec2 at) {
	return pool + 0.26 * (world_patch(at * 0.17 + 9.3) - 0.5) + 0.09 * (world_patch(at * 0.71 + 4.1) - 0.5)
			+ 0.03 * (world_patch(at * 2.3) - 0.5);
}

// Slope the rings of a ball give the water, and in z the light on their crests.
vec3 mine_pool_rings(vec2 at, float pixel) {
	float crest = 0.0;
	vec2 slope = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		vec4 ring = mine_water_rings[i];
		if (ring.w <= 0.0) { continue; }
		vec2 off = at - ring.xy;
		float r = max(length(off), 0.05);
		float front = r - 0.8 - 3.8 * ring.z + 0.30 * (world_patch(at * 1.3 + ring.xy) - 0.5);
		float wide = 0.6 + 0.6 * ring.z;
		float train = exp(-front * front / (wide * wide)) * ring.w * exp(-1.3 * ring.z) * exp(-5.0 * pixel * pixel);
		slope += off / r * train * sin(front * 7.5) * 0.40;
		crest += train * smoothstep(0.72, 1.0, cos(front * 7.5)) * smoothstep(0.25, 0.75, world_patch(at * 2.6 + 5.0));
	}
	return vec3(slope, crest);
}

// Slope of the water, and in z the light on its crests: a breath of wind, and the rings a ball leaves. Waves shorter than two pixels are left out.
vec3 mine_pool_slope(vec2 at, float pixel) {
	vec2 slope = vec2(0.0);
	float turn = 0.7;
	float size = 1.7;
	for (int i = 0; i < 4; i++) {
		vec2 along = vec2(cos(turn), sin(turn));
		float k = 6.2832 / size;
		float phase = dot(at, along) * k + mine_water_clock * sqrt(9.8 * k) * 0.5 + 2.6 * world_patch(at * 0.45 + float(i) * 7.0);
		slope += along * cos(phase) * exp(-0.2 * k * k * pixel * pixel);
		turn += 2.1;
		size *= 0.62;
	}
	slope *= 0.008 * (0.35 + 1.3 * world_patch(at * 0.16 + vec2(mine_water_clock * 0.11, 2.0)));
	return vec3(slope, 0.0) + mine_pool_rings(at, pixel);
}

// What the water mirrors in direction `ray`: rgb the wall of the cut, a how much of the wall stands there.
// Above the rim the engine's own sky is mirrored.
vec4 mine_pool_wall(vec3 p, vec3 ray) {
	vec2 flat_way = normalize(ray.xz + vec2(1e-5, 0.0));
	vec2 from = (p.xz - PIT_RIM.xy) / PIT_RIM.zw;
	vec2 way = flat_way / PIT_RIM.zw;
	float a = dot(way, way);
	float b = dot(from, way);
	float reach = (-b + sqrt(max(b * b - a * (dot(from, from) - 1.0), 0.0))) / a;
	float rise = max(ray.y, 0.0) / max(length(ray.xz), 1e-4);
	float share = reach * rise / PIT_RIM_M;
	// The benches climb slowly at first and steeply at the rim.
	float up = PIT_RIM_M * min(share * share * share, 1.0);
	float around = atan(flat_way.y, flat_way.x) * 24.0;
	float seam = world_patch(vec2(around * 0.3, up * 0.55)) - 0.5;
	vec3 tone = mine_bench_tone(p.y + up + 5.0 * seam) * (0.9 + 0.7 * seam + 0.5 * (world_patch(vec2(around * 2.0, up * 0.16)) - 0.5));
	return vec4(tone, 1.0 - smoothstep(0.93, 1.0, share + 0.06 * seam));
}

// Pit water: a thin line of salt, ground that is dark because it is wet, stones and ore that stand out of the
// shallows, and dark water that mirrors the sky and the walls. `eye` points at the lens. `shine` is what the wall adds
// to the picture, and its w how much of this place is open water.
Surface mine_pool(Surface base, vec3 p, vec3 n, vec3 eye, out vec4 shine) {
	shine = vec4(0.0);
	vec2 at = (p.xz - world_works_rect.xy) / world_works_rect.zw;
	if (world_works_rect.z == 0.0 || min(at.x, at.y) < 0.0 || max(at.x, at.y) > 1.0) { return base; }
	float pool = textureLod(world_works, vec3(at, 0.0), 0.0).a;
	if (pool <= 0.0) { return base; }
	vec2 dx = dFdx(p.xz);
	vec2 dy = dFdy(p.xz);
	float pixel = max(length(dx), length(dy));
	float level = mine_pool_level(pool, p.xz);
	float grit = world_patch(p.xz * 3.1) - 0.5;
	float clod = world_patch(p.xz * 0.9 + 2.0) - 0.5;

	float salt = smoothstep(0.10, 0.20, level + 0.05 * clod) * (1.0 - smoothstep(0.24, 0.40, level + 0.08 * grit));
	base.albedo = mix(base.albedo, vec3(0.52, 0.51, 0.47) * (0.86 + 0.40 * grit), salt * (0.38 + 0.5 * clod));
	float wet = smoothstep(0.30, 0.50, level + 0.10 * clod + 0.05 * grit);

	// Washed ore lies where the ground is wet, more of it toward the water.
	WorldScan ore = world_flat(world_floor_layers.z, p.xz, dx, dy, 1.5);
	float strewn = smoothstep(0.52, 0.72, ore.ah.a + 0.45 * smoothstep(0.38, 0.56, level) - 0.22 + 0.5 * clod) * wet;
	float near = 1.0 - smoothstep(0.03, 0.20, pixel);
	base.albedo = mix(base.albedo, mine_bench_tone(p.y + world_excavation.z) * (0.22 + 0.85 * ore.ah.a), strewn);
	base.normal = normalize(mix(base.normal, normalize(n + ore.slope * 1.2 * near), strewn));
	base.occlusion = mix(base.occlusion, 0.55 + 0.45 * ore.ah.a, strewn);
	base.albedo *= mix(vec3(1.0), vec3(0.36, 0.32, 0.27), wet);
	// Soaked through next to the water, and glossy there.
	float soaked = smoothstep(0.43, 0.55, level + 0.05 * clod);
	base.albedo *= 1.0 - 0.45 * soaked;
	base.roughness = mix(mix(base.roughness, 0.42, wet), 0.20, soaked);

	// A stone's height in the scan lifts it out of the shallows.
	float depth = level - POOL_EDGE;
	float lift = max(ore.ah.a - 0.50, 0.0) * 0.26;
	float water = smoothstep(0.0, 0.012 + pixel * 0.02, depth - lift);
	if (water <= 0.0) { return base; }
	float deep = 1.0 - exp(-max(depth, 0.0) * 13.0);
	vec3 slope = mine_pool_slope(p.xz, pixel);
	vec3 top = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 bed = base.albedo * vec3(0.62, 0.66, 0.56);
	base.albedo = mix(base.albedo, mix(bed, vec3(0.010, 0.016, 0.013), deep) + vec3(0.10, 0.12, 0.125) * min(slope.z, 1.0), water);
	base.normal = normalize(mix(base.normal, top, water));
	base.roughness = mix(base.roughness, 0.03, water);
	vec3 ray = reflect(-eye, top);
	vec4 wall = mine_pool_wall(p, ray);
	float glance = 0.03 + 0.97 * pow(1.0 - clamp(dot(eye, top), 0.0, 1.0), 4.0);
	shine = vec4(wall.rgb * 1.15 * wall.a * glance * water, water);
	// Where the wall stands in the mirror, the sky does not.
	base.occlusion = mix(base.occlusion, 1.0 - wall.a, water);
	return base;
}

// The face and the roughness of open water and of the wet ground round it, without the ground's own scans: what mirrors
// the sky. The lines are those of mine_pool().
void mine_pool_mirror(vec3 p, inout vec3 n, inout float roughness) {
	vec2 at = (p.xz - world_works_rect.xy) / world_works_rect.zw;
	if (world_works_rect.z == 0.0 || min(at.x, at.y) < 0.0 || max(at.x, at.y) > 1.0) { return; }
	float pool = textureLod(world_works, vec3(at, 0.0), 0.0).a;
	if (pool <= 0.0) { return; }
	vec2 dx = dFdx(p.xz);
	vec2 dy = dFdy(p.xz);
	float pixel = max(length(dx), length(dy));
	float level = mine_pool_level(pool, p.xz);
	float clod = world_patch(p.xz * 0.9 + 2.0) - 0.5;
	float grit = world_patch(p.xz * 3.1) - 0.5;
	float lift = max(world_flat(world_floor_layers.z, p.xz, dx, dy, 1.5).ah.a - 0.50, 0.0) * 0.26;
	float water = smoothstep(0.0, 0.012 + pixel * 0.02, level - POOL_EDGE - lift);
	roughness = mix(roughness, 0.42, smoothstep(0.30, 0.50, level + 0.10 * clod + 0.05 * grit));
	roughness = mix(roughness, 0.20, smoothstep(0.43, 0.55, level + 0.05 * clod));
	roughness = mix(roughness, 0.03, water);
	vec3 slope = mine_pool_slope(p.xz, pixel);
	n = normalize(mix(n, normalize(vec3(-slope.x, 1.0, -slope.y)), water));
}
