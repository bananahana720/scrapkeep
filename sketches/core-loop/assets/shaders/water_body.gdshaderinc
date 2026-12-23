#ifndef WATER_BODY
#define WATER_BODY

// What every water in the game is made of: its waves, its foam, what it swallows and what it mirrors. A water brings
// its own numbers and says where it is white. tools/water_maps.py bakes the two maps and explains their channels.
// Positions are metres in the water's own frame: x with the current, y across it.
#ifdef WATER_PLAIN
global uniform sampler2D water_waves : filter_linear_mipmap, repeat_enable;
global uniform sampler2D water_foam : filter_linear_mipmap, repeat_enable;
#else
global uniform sampler2D water_waves : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D water_foam : filter_linear_mipmap_anisotropic, repeat_enable;
#endif

const float WAVES_M = 8.0;
const float FOAM_M = 4.0;
const float SLOPE_FULL = 0.9;
const float HEIGHT_RMS_M = 0.035;

const vec3 SILT_SWALLOWS = vec3(1.05, 0.92, 1.45);
const vec3 SILT = vec3(0.128, 0.108, 0.070);
// Still water behind a dam has dropped its silt: deep dark green.
const vec3 STILL = vec3(0.022, 0.052, 0.036);
// A river that runs clear over sand: dark olive. Teal is the player's.
const vec3 OLIVE = vec3(0.040, 0.052, 0.022);
// A flood carries the red banks with it. In its troughs it is darker than dry wood, but silt throws light back
// even in the shade. Light gets through its crests.
const vec3 FLOOD_DEEP = vec3(0.050, 0.037, 0.030);
const vec3 FLOOD_LIT = vec3(0.146, 0.108, 0.090);
const vec3 CREAM = vec3(0.86, 0.83, 0.77);
// Thin foam on a flood is more silt than air.
const vec3 SCUM = vec3(0.330, 0.255, 0.195);

// xy: slope along and across, z: metres up. `size` 5 makes the waves five times as long and as high.
vec3 water_wave(vec2 at, float size) {
	vec3 w = texture(water_waves, at / (WAVES_M * size)).rgb;
	return vec3((w.rg * 2.0 - 1.0) * SLOPE_FULL, (w.b - 0.5) * 7.0 * HEIGHT_RMS_M * size);
}

// Waves standing in a current that runs through them, `long_m` from crest to crest: metres up, and the slope along it.
// They come in groups of a few and leave smooth water between.
vec2 water_standing(vec2 at, float long_m, float high_m) {
	float gust = textureLod(water_waves, vec2(at.x / (long_m * 15.0), 0.37 + at.y / (long_m * 23.0)), 3.0).b;
	float high = high_m * smoothstep(0.38, 0.62, gust);
	float phase = at.x * 6.2832 / long_m + 1.3 * sin(at.y * 3.9 / long_m + gust * 20.0) + gust * 9.0;
	float crest = 0.5 + 0.5 * sin(phase);
	return vec2(crest * crest * 2.0 - 0.75, 2.0 * crest * cos(phase) * 6.2832 / long_m) * high;
}

// Right before the lens water is only a glimpse and never a wall of one colour.
float water_near(vec3 vertex) {
	return smoothstep(0.5, 3.0, -vertex.z);
}

float water_lift(vec2 at, float size, float lod) {
	return (textureLod(water_waves, at / (WAVES_M * size), lod).b - 0.5) * 7.0 * HEIGHT_RMS_M * size;
}

// The share `cover` of the surface that is white, from a map that ranks its pixels. The edge stays a pixel wide, and
// where the holes are smaller than a pixel the share itself is left, so far foam pales and does not sparkle.
float water_white(float rank, float cover, float soft) {
	float edge = soft + fwidth(rank) * 0.75;
	return clamp((rank - 1.0 + cover * (1.0 + edge) ) / edge, 0.0, 1.0);
}

// The bow wave of a ball and the V it leaves. `rel` is metres ahead of the ball and aside of it, in the way it goes through
// the water; `len` how long the V is by now, `aside` how far it has drifted apart since, `torn` -0.5 to 0.5 what frays it.
// x: how white, yz: how it leans the water ahead and aside.
vec3 water_wake(vec2 rel, float len, float strength, float aside, float torn) {
	float trail = -rel.x;
	if (strength <= 0.0 || trail < -1.4 || trail > len) {
		return vec3(0.0);
	}
	float run = max(0.0, trail);
	float arm = abs(rel.y) - (0.75 + 0.36 * run + aside) + torn * (0.9 + 0.22 * run);
	float fade = strength * smoothstep(-1.4, 0.0, trail) * (1.0 - smoothstep(len * 0.25, len, trail));
	float ridge = exp(-arm * arm / (0.10 + 0.03 * run));
	float wash = 1.0 - smoothstep(-0.5, 0.3, arm);
	float white = ridge * 0.95 + wash * mix(0.50, 0.12, smoothstep(0.0, 7.0, run));
	return vec3(white, 0.0, sign(rel.y) * (ridge * 0.9 * sign(-arm) + wash * 0.25)) * fade;
}

#ifdef WATER_SEES
uniform sampler2D water_scene : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D water_depth : hint_depth_texture, repeat_disable, filter_nearest;

// Metres from the surface to what lies behind it, along the line of sight.
float water_gap(vec2 screen, vec3 surface, mat4 unproject) {
	vec4 bed = unproject * vec4(screen * 2.0 - 1.0, textureLod(water_depth, screen, 0.0).r, 1.0);
	return (surface.z - bed.z / max(bed.w, 1e-6)) / max(-normalize(surface).z, 0.05);
}

// The picture mirrored along `ray`, alpha 0 where the screen does not hold it. The depth buffer knows opaque things only.
vec4 water_mirror(vec3 start, vec3 ray, mat4 projection, float dither) {
	vec4 origin = projection * vec4(start, 1.0);
	vec4 way = projection * vec4(ray, 0.0);
	float near_m = 0.0;
	float far_m = max(0.12, -start.z * 0.006) * (0.92 + 0.16 * dither);
	for (int i = 0; i < 14; i++) {
		vec4 clip = origin + far_m * way;
		if (clip.w < 0.05 || max(abs(clip.x), abs(clip.y)) >= clip.w) {
			break;
		}
		float z = textureLod(water_depth, clip.xy / clip.w * 0.5 + 0.5, 0.0).r;
		if (z * clip.w >= clip.z) {
			for (int j = 0; j < 4; j++) {
				float mid = (near_m + far_m) * 0.5;
				vec4 there = origin + mid * way;
				if (textureLod(water_depth, there.xy / there.w * 0.5 + 0.5, 0.0).r * there.w >= there.z) {
					far_m = mid;
				} else {
					near_m = mid;
				}
			}
			clip = origin + far_m * way;
			vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
			z = textureLod(water_depth, uv, 0.0).r;
			vec2 rim = min(uv, 1.0 - uv);
			float held = smoothstep(0.0, 0.08, min(rim.x, rim.y));
			float past = (z * clip.w - clip.z) / max(z + projection[2].z, 0.00001);
			held *= 1.0 - smoothstep(0.15, 0.5 + 0.08 * far_m, past);
			return vec4(textureLod(water_scene, uv, 0.0).rgb, held);
		}
		near_m = far_m;
		far_m = far_m * 1.55 + 0.1;
	}
	return vec4(0.0);
}

struct WaterRun {
	vec2 at;          // metres along and across
	float travel;     // metres the water has run by now
	float stretch;    // how long its foam is drawn, 1 for a slow river, 3 for a flume. The same all over one water: it
	                  // divides the metres run, so where it changed the foam would shear apart
	vec2 lean;        // slope of the waves the caller has made
	float chop;       // 0 smooth, 1 a rough river
	float cover;      // the share that is white
	vec3 silt;        // the colour of its depth: SILT for a river
	float stirred;    // 0 its own colour, 1 the mud of a flood
	float crest;      // in a flood, 0 the trough of a wave and 1 its top
	float coarse;     // 0 foam in shreds, 1 in the big torn pieces a breaking wave throws
	float airy;       // 0 the thin foam of a flood is mostly silt, 1 it is as white as a river's
	float gloss;      // 1 mirrors all it can, 0.5 so broken up that little of the sky holds together in it
	float swallows;   // 1 silty, 0.2 clear
	float pixel;      // metres in a pixel
};

struct WaterFace {
	vec3 albedo;
	vec3 emission;
	vec3 normal;
	vec4 mirror;
	float rough;
	float specular;
	vec3 back;
	float white;
	float web;
};

WaterRun water_run(vec2 at, float travel, float stretch) {
	WaterRun w;
	w.at = at;
	w.travel = travel;
	w.stretch = stretch;
	w.lean = vec2(0.0);
	w.chop = 1.0;
	w.cover = 0.0;
	w.silt = SILT;
	w.stirred = 0.0;
	w.crest = 0.5;
	w.coarse = 0.0;
	w.airy = 0.0;
	w.gloss = 1.0;
	w.swallows = 1.0;
	w.pixel = max(length(dFdx(at)), length(dFdy(at)));
	return w;
}

// `frame` holds the current, the way across it and up, in view space. Write mirror to RADIANCE.
WaterFace water_face(WaterRun w, mat3 frame, vec3 vertex, vec3 view, vec2 screen, vec2 pixel_at, mat4 projection, mat4 unproject) {
	WaterFace f;
	vec2 run = w.at - vec2(w.travel, 0.0);
	vec2 slow = w.at - vec2(w.travel * 0.8, 0.0);
	vec3 chop = water_wave(run * vec2(0.85, 1.1) + w.lean * 1.5, 1.0);
	vec3 ripple = water_wave(slow.yx * vec2(1.0, 0.8) + chop.xy * 0.6, 0.27);
	float far = smoothstep(0.03, 0.9, w.pixel);

	vec2 bent = run + chop.xy * 0.12;
	float lace = texture(water_foam, bent / (FOAM_M * vec2(w.stretch, 1.15))).r;
	lace = mix(lace, texture(water_foam, bent / (FOAM_M * vec2(w.stretch * 2.1, 3.1)) + 0.53).r, w.coarse);
	// A second layer slides past the first, so pieces form, tear and are gone.
	float strings = texture(water_foam, (bent - vec2(w.travel * 0.07, 0.0)) / (FOAM_M * vec2(w.stretch * 1.6, 1.9)) + 0.37).b;
	float froth = texture(water_foam, (slow + run * 0.5) / (FOAM_M * vec2(1.3, 0.9))).g;
	// Mixed ranks bunch round the middle. This spreads them again.
	f.web = smoothstep(0.08, 0.92, mix(lace, strings, mix(0.42, 0.24, w.coarse)));
	f.white = water_white(f.web, clamp(w.cover, 0.0, 1.0), 0.38);
	float thick = water_white(f.web, clamp(w.cover - 0.28, 0.0, 1.0), 0.45);
	f.white *= mix(mix(0.62, 1.0, smoothstep(0.2, 0.6, froth)), 1.0, max(thick, smoothstep(0.012, 0.06, w.pixel)));

	vec2 lean = w.lean + (chop.xy * 0.9 + ripple.xy * 0.55) * w.chop + (vec2(lace, strings) - 0.5) * thick * 0.5 * (1.0 - far);
	f.normal = normalize(frame[2] - frame[0] * lean.x - frame[1] * lean.y);
	// The back of a wave mirrors the next wave and not the ground under it: no mirrored ray may dip below the water.
	vec3 sky = reflect(-view, f.normal);
	float dips = 0.07 - dot(sky, frame[2]);
	if (dips > 0.0 && dot(view, frame[2]) > 0.0) {
		sky = normalize(sky + frame[2] * dips * 1.5);
		f.normal = normalize(sky + view);
	}
	float facing = clamp(dot(view, f.normal), 0.0, 1.0);

	// What lies under it, seen through moving water, and the silt that hides it.
	float gap = water_gap(screen, vertex, unproject);
	vec2 seen = screen + (f.normal - frame[2]).xy * 0.05 * clamp(gap, 0.0, 1.0) / max(1.0, -vertex.z * 0.12);
	float gap_there = water_gap(seen, vertex, unproject);
	if (gap_there < 0.0) {
		seen = screen;
		gap_there = max(gap, 0.0);
	}
	vec3 through = exp(-SILT_SWALLOWS * gap_there * w.swallows);
	vec3 bottom = textureLod(water_scene, seen, 0.0).rgb;
	vec3 silt = mix(w.silt, mix(FLOOD_DEEP, FLOOD_LIT, clamp(w.crest, 0.0, 1.0)), clamp(w.stirred, 0.0, 1.0));

	// Schlick, flattened by waves too small to see.
	float mirror = 0.02 + 0.98 * pow(1.0 - facing, 5.0) * mix(1.0, 0.55, far) * w.gloss;
	float dither = fract(52.98 * fract(dot(pixel_at, vec2(0.0671, 0.00584))));
	vec4 hit = f.white < 0.9 ? water_mirror(vertex, sky, projection, dither) : vec4(0.0);

	vec3 foam = mix(CREAM * 0.72, SCUM, clamp(w.stirred, 0.0, 1.0) * (1.0 - far * 0.5) * (1.0 - w.airy));
	foam = mix(foam, CREAM, thick) * mix(0.86, 1.08, froth);
	f.albedo = mix(silt * (1.0 - through) * (1.0 - mirror), foam, f.white);
	f.emission = bottom * through * (1.0 - mirror) * (1.0 - f.white);
	f.mirror = hit;
	// Foam that is still being thrown is soaked and shines. Foam that has settled is dull.
	f.rough = mix(mix(0.07, 0.30, far) + 0.22 * (1.0 - w.gloss), mix(0.85, 0.42, w.coarse), f.white);
	f.specular = mix(0.5 * w.gloss, 0.25, f.white);
	f.back = foam * f.white * 0.25;
	return f;
}
#endif
#endif
