shader_type spatial;
render_mode cull_disabled, unshaded;
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Sand-cast iron. Hot channels advect downhill, leaving a still, blue-black
// skin. Use the attack clock so cooling stops when the fight pauses.
uniform float rim;
uniform float seconds;
uniform float open_heat;
uniform float brightness;
// Dry ground: centre in the bowl, then radius.
uniform vec3 dry;
varying vec2 bowl;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(cell), hash21(cell + vec2(1, 0)), f.x),
		mix(hash21(cell + vec2(0, 1)), hash21(cell + vec2(1)), f.x), f.y);
}

float grain(vec2 p) {
	return 0.59 * noise2(p) + 0.28 * noise2(p * 2.13 + 7.1) + 0.13 * noise2(p * 4.21);
}

void vertex() {
	bowl = VERTEX.xz;
}

void fragment() {
	if (!IN_SHADOW_PASS && (VERTEX.z > -0.45 || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) { discard; }
	if (length(bowl - dry.xy) < dry.z) { discard; }
	float radius = max(1.0, length(bowl));
	float drop = rim - radius;
	vec2 radial = bowl / radius;
	float warp = grain(bowl * 0.43) - 0.5;
	vec2 stream = radial * (radius + seconds * 3.1 + warp);
	float ore = grain(stream * 0.66);
	float furrow = grain(radial * 39.0 + warp * 0.6);
	float lip = 1.0 - smoothstep(0.0, 2.7, drop + 1.4 * warp);
	float head = seconds * 33.0 - drop + warp * 2.6;
	float front = 1.0 - smoothstep(0.0, 1.15, abs(head));
	float pool = smoothstep(-1.4, 0.5, head);
	float skin = grain(bowl * 0.71 + vec2(warp, -warp));
	float seam = abs(skin - 0.5);
	float split = 1.0 - smoothstep(0.005, 0.012 + open_heat * 0.049, seam);
	float cut = (1.0 - open_heat) * 0.54;
	float river = smoothstep(0.30 + cut, 0.56 + cut, furrow * 0.49 + ore * 0.51 + lip * 0.31);
	float heat = max(split * 0.84, river) * pool * open_heat;
	float white = max(front, lip * river) * open_heat;
	vec3 scale = mix(vec3(0.009, 0.008, 0.012), vec3(0.075, 0.065, 0.07), skin);
	vec3 iron = mix(vec3(0.58, 0.057, 0.004), vec3(1.45, 0.40, 0.015), ore);
	iron = mix(iron, vec3(1.8, 1.24, 0.51), white);
	// While it burns, the skin between the channels glows too. Black iron is always safe.
	float glow = open_heat * pool * (0.55 + 0.45 * ore);
	ALBEDO = scale + brightness * (iron * max(heat, white) + vec3(0.62, 0.085, 0.004) * glow) + vec3(0.16, 0.036, 0.003) * open_heat * (1.0 - pool);
}
