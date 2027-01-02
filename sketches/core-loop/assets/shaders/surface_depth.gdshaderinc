// Real depth in a surface that is flat in the model (parallax occlusion mapping): the eye's ray is followed into the
// wall until it meets the stone, and from there a second ray looks for the sun. Nothing is moved: what stands proudest
// lies on the true face, all else lies behind it, so a ball that touches the wall touches what is seen. Surfaces a ball
// rolls on get none.
//
// A shader writes `struct DepthSite` (what it knows of this spot before the walk) and
// `float depth_below(vec2 at, DepthSite site)` (metres below the face), and then includes this file.
#ifndef SCRAPKEEP_SURFACE_DEPTH
#define SCRAPKEEP_SURFACE_DEPTH

// xyz towards the sun, w how deep depth is drawn: 1 in full, 0 not at all (src/presentation/graphics_preset.gd).
global uniform vec4 surface_depth;
// What the depth costs: steps into the wall at a shallow angle (head-on takes a quarter of them), and towards the sun.
global uniform vec2 surface_depth_steps;

// How much of its depth a surface moves by. The shade takes all of it. A skin that already lies off its solid moves less.
#ifndef DEPTH_MOVED
#define DEPTH_MOVED 1.0
#endif

const float DEPTH_FULL_M = 10.0;
const float DEPTH_GONE_M = 20.0;
// A look flatter than this is walked as if it were this steep, or the relief swims.
const float DEPTH_FLATTEST = 0.3;

struct Sunk {
	// Metres from the face to what is seen there, along the two ways of the face.
	vec2 shift;
	// Metres below the face.
	float below;
	// Slope of the relief there, along the two ways of the face: add it to the normal.
	vec2 slope;
	// 1 where the sun gets in, 0 in the shade of the relief itself.
	float sunlit;
	// 1 on the face, less the deeper it lies.
	float open;
};

// How much of the depth is drawn at a spot `eye` away from the camera (world metres, camera to spot).
float depth_share(vec3 eye) {
	return surface_depth.w * (1.0 - smoothstep(DEPTH_FULL_M, DEPTH_GONE_M, length(eye))) * step(0.001, dot(eye, eye));
}

// Depth is for walls. What leans back far enough to roll on (55 degrees and flatter) stays as flat as it feels.
float depth_upright(float lean) {
	return 1.0 - smoothstep(0.3, 0.55, abs(lean));
}

// `at` on the face, `u` and `v` its two ways in the world, `n` its outward way, `deep` the deepest the relief goes.
Sunk surface_sink(vec2 at, vec3 eye, vec3 n, vec3 u, vec3 v, float deep, float share, DepthSite site) {
	vec3 sight = normalize(eye);
	float into = max(-dot(sight, n), DEPTH_FLATTEST);
	vec3 along = sight - n * dot(sight, n);
	float full = deep * share * DEPTH_MOVED;
	vec2 slant = vec2(dot(along, u), dot(along, v)) / into * full;
	// A short way needs fewer steps, and so does one that fades out. Joints and holes in concrete are narrow, so it takes more
	// steps than its depth asks for.
	float count = max(1.0, round(surface_depth_steps.x * (deep < 0.1 ? 0.5 : DEPTH_MOVED) * share * mix(1.0, 0.27, smoothstep(DEPTH_FLATTEST, 0.85, into))));
	float stride = 1.0 / count;
	float ray = 0.0;
	float gap = depth_below(at, site) / deep;
	float before = gap;
	for (float i = 0.0; i < count && gap > 0.0; i += 1.0) {
		before = gap;
		ray += stride;
		gap = depth_below(at + slant * ray, site) / deep - ray;
	}
	// Between the last step outside the stone and the first one in it. The line between them is a good enough guess.
	if (gap < 0.0 && ray > 0.0) {
		ray += stride * (before / max(before - gap, 1e-5) - 1.0);
	}
	vec2 there = at + slant * ray;
	float here = ray > 0.0 ? depth_below(there, site) : before * deep;
	// Heights come in 256 steps, packed in blocks of four: measured any closer, a smooth groove shows ribs.
	float reach = clamp(0.003 * length(eye), max(0.012, 0.1 * deep), 0.04);
	// Sunlight changes only with the lean towards the sun, so that is the one way to measure it.
	float up = dot(surface_depth.xyz, n);
	vec3 side = surface_depth.xyz - n * up;
	vec2 rise = vec2(dot(side, u), dot(side, v));
	vec2 sunward = rise / max(length(rise), 1e-4);
	vec2 slope = sunward * (depth_below(there + sunward * reach, site) - here);
	// Where the cracks move less, they lean less too: under a low sun the full lean turns half a cliff black.
	slope = slope / reach * share * sqrt(DEPTH_MOVED);
	// Where the sun only grazes the wall, an edge that leans into it would shine like a ring around every hole.
	slope *= min(1.0, mix(0.15, 1.6, smoothstep(0.05, 0.4, abs(up))) / max(length(slope), 1e-4));
	float sunlit = 1.0;
	if (up > 0.02 && here > 0.002) {
		vec2 climb = rise / max(up, 0.16) * here;
		float covered = 0.0;
		for (float i = 1.0; i <= surface_depth_steps.y; i += 1.0) {
			float t = (i - 0.35) / surface_depth_steps.y;
			float over = here * (1.0 - t) - depth_below(there + climb * share * t, site);
			covered = max(covered, over / (0.12 * deep + 0.25 * here * t));
		}
		sunlit = 1.0 - clamp(covered, 0.0, 1.0) * share;
	}
	return Sunk(slant * ray, here * share * DEPTH_MOVED, slope, sunlit, 1.0 - 0.6 * share * clamp(here / deep, 0.0, 1.0));
}

// Hands the shade to the light. Godot lets a surface dim the sun only through AO, so the sky dims a little with it.
void depth_shade(float sunlit, float open, inout float ao, inout float light_affect) {
	ao *= open * mix(0.42, 1.0, sunlit);
	light_affect = mix(1.0, light_affect, sunlit);
}

#endif
