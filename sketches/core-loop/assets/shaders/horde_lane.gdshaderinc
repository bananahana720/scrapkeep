// One stencil class for both passes. The earliest hit owns each exposed pixel.
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

#ifdef STRIPES
#include "res://assets/shaders/impact_stripe.gdshaderinc"
#endif
global uniform float threat_fill_scale;
uniform vec3 hazard_col : source_color;
uniform vec3 ink_col : source_color;
uniform float depth_pull;
uniform float flash_scale;
uniform float floor_dot;
uniform float stripe_lamp = 0.0;
uniform vec2 lens;

instance uniform vec3 centre;
instance uniform vec2 heading;
instance uniform vec4 phase; // length or radius, half-width, wind-up share, seconds until strike
instance uniform vec2 runner = vec2(0.0, -1.0); // travel and contact reach, or a full formation
instance uniform vec2 fan = vec2(0.0); // sine and cosine of the volley half-angle
instance uniform bool rim_only = false;

varying vec2 lane;
varying vec3 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 delta = ground.xz - centre.xz;
	lane = vec2(dot(delta, heading), dot(delta, vec2(heading.y, -heading.x)));
	// Match the terrain pull of the other marks without changing their footprint.
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float distance_to_eye = max(length(eye.xyz), 0.0001);
	vec4 pulled = PROJECTION_MATRIX * vec4(eye.xyz * (max(distance_to_eye - depth_pull, 0.05) / distance_to_eye), 1.0);
	POSITION = PROJECTION_MATRIX * eye;
	POSITION.z = pulled.z / pulled.w * POSITION.w;
}

void fragment() {
	float along = lane.x;
	float lateral = abs(lane.y);
	bool running = phase.z >= 1.0 && runner.y >= 0.0;
	float start = running ? max(0.0, runner.x - runner.y) : 0.0;
	float clearance = min(phase.y - lateral, min(along - start, phase.x - along));
	bool volley = fan.x > 0.0;
	if (volley) {
		clearance = min(along * fan.x - lateral * fan.y, phase.x - length(lane));
	}
	float aa = clamp(fwidth(clearance), 0.006, 0.055);
	float heat = 1.0 - smoothstep(0.045, 0.34, phase.w);
	float rim = min(phase.y * 0.28, 0.135 + 0.08 * heat);
	// The lane is folded over the terrain. Leave steep faces out of both
	// stencil passes so a projected wall cannot hide a warning on the floor.
	vec3 face = cross(dFdx(ground), dFdy(ground));
	if (face.y * face.y < floor_dot * floor_dot * dot(face, face)
			|| clearance < 0.0 || (clearance < rim) != rim_only) {
		discard;
	}
	vec3 paint = mix(hazard_col * 0.55, hazard_col, heat);
	float opacity;
	if (rim_only) {
		// The dark edge holds two pixels far off, so the warning reads in grey.
		float dark = clamp(2.0 * fwidth(clearance), 0.07, rim * 0.7);
		float stroke = smoothstep(dark - aa, dark + aa, clearance);
		paint = mix(ink_col, paint, stroke);
		opacity = mix(1.0, mix(0.64, 0.98, heat), stroke);
	} else {
		// A narrow moving point gives direction even in greyscale. The second
		// barb opens during the last third of a second, then leads the body.
		float wing = min(1.0, phase.y * 0.72);
		float tip = mix(0.9, phase.x - 0.45, phase.z);
		if (running) {
			tip = min(phase.x - 0.3, runner.x + runner.y + 0.4);
		}
		float trail = tip - along - lateral * 0.73;
		float point = min(abs(trail), abs(trail - 0.56) + (1.0 - heat) * 0.38);
		float ink = max(point - (0.065 + heat * 0.075), lateral - wing);
		if (volley) {
			// Three beads spread as the lobber loads. Shells mark their own impact circles.
			float offset = abs(lateral - 0.7 * tip * fan.x);
			ink = length(vec2(length(lane) - tip, min(lateral, offset))) - 0.19;
		}
		float arrow = 1.0 - smoothstep(-aa, aa, ink);
		float trim = (1.0 - smoothstep(0.045 - aa, 0.045 + aa, ink)) * (1.0 - stripe_lamp);
		float band = 1.0;
#ifdef STRIPES
		float stripe = dot(ground.xz, vec2(0.90, -0.44)) / 1.05;
		float fw = clamp(fwidth(stripe), 0.003, 0.16);
		band = mix(0.36, 1.0, smoothstep(0.17 - fw, 0.17 + fw, abs(fract(stripe) - 0.5)));
		band = mix(band, 0.64, impact_stripe_blend(ground.xz));
#endif
		paint *= band;
		float density = 0.32 + 0.38 * heat;
		if (stripe_lamp > 0.5) {
			paint = hazard_col;
			density = mix(0.14, 0.72, smoothstep(0.4, 0.9, band)) * mix(0.7, 1.0, heat);
		}
		if (phase.z >= 1.0 && !running && !volley) {
			density = 0.94;
		}
		opacity = density * threat_fill_scale * COLOR.a;
		paint = mix(paint, ink_col, trim);
		paint = mix(paint, mix(hazard_col, vec3(1.0, 0.75, 0.38), heat * flash_scale), arrow);
		opacity = mix(opacity, mix(0.5, 0.98, heat), trim);
	}
	ALBEDO = paint;
	ALPHA = opacity * smoothstep(lens.x, lens.y, length(VERTEX));
}
