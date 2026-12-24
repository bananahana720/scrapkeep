#ifndef WATER_SURGE
#define WATER_SURGE

// The front of a wave that runs: wide lobes of rolling foam, and behind it rafts of foam drawn out along the water with
// open water between. Needs water_body.gdshaderinc. `past` is metres behind the front, `at` metres along and across.

// How far the point lies behind the ragged front. `ahead` is what it would be behind a straight one.
float surge_past(float ahead, float across, float t) {
	float lobes = (textureLod(water_waves, vec2(across / 60.0, t * 0.1), 4.0).b - 0.5) * 15.0;
	float past = ahead + lobes;
	return past + (textureLod(water_waves, vec2((past - t * 3.0) / 30.0, across / 22.0), 4.0).b - 0.5) * 4.0;
}

// Lumps that roll back through the front, 0 to 1.
float surge_lumps(float past, float across, float t, float lod) {
	return smoothstep(0.2, 0.8, textureLod(water_foam, vec2((past + t * 5.0) / 16.0, across / 13.0), lod).g);
}

// Its height, as a share of the whole.
float surge_lift(float past, float lumps) {
	return (1.0 - exp(-max(past, 0.0) / 1.5)) * (1.0 - smoothstep(4.0, 14.0, past)) * (0.7 + 0.5 * lumps);
}

// The share of white. Rafts of 3 to 6 m, pieces between them, and shreds only round their edges. Mud is seen under
// less foam, so it looks wet. `run` is metres in the water's own frame.
float surge_cover(float past, vec2 run, float mud) {
	float cover = mix(0.98, mix(0.9, 0.45, mud), smoothstep(0.0, 1.6, past));
	cover = mix(cover, mix(0.72, 0.36, mud), smoothstep(1.6, 4.0, past));
	cover = mix(cover, 0.48, smoothstep(4.0, 11.0, past));
	cover = mix(cover, 0.26, smoothstep(11.0, 26.0, past));
	cover = mix(cover, 0.08, smoothstep(26.0, 60.0, past));
	float herd = (textureLod(water_waves, run / vec2(70.0, 34.0), 4.0).b - 0.5) * smoothstep(0.0, 6.0, past) * min(cover * 3.0, 1.0);
	cover = clamp(cover + herd, 0.0, 1.0);
	float rafts = texture(water_foam, run / vec2(52.0, 11.0) + vec2(0.21, 0.4)).r;
	float pieces = texture(water_foam, run / vec2(19.0, 4.2) + vec2(0.6, 0.13)).r;
	float rank = smoothstep(0.1, 0.9, mix(rafts, pieces, 0.26));
	return smoothstep(-0.48, 0.24, rank - 1.0 + cover) * min(cover * 6.0, 1.0);
}
#endif
