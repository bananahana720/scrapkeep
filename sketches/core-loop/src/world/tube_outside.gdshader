shader_type spatial;
render_mode cull_front;

#include "res://src/world/tube_window.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// The outside of a water tube: the same iron plates as inside, dull and dry, in the bands that hold them. It has no
// lamps and no water, so the lit mouth is the only thing that looks like a way in.
// UV and UV2 are those of water_tube.gdshader: metres down the tube, the share of the way round, metres round it.

uniform sampler2D iron_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

const float SEGMENT = 8.0;
const float AROUND = 5.0;
const float BAND_HALF_M = 0.38;
const float BOLT_EVERY_M = 1.3;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 pane;
	if (window_edge(world, pane) < 1.0 || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 iron = texture(iron_colour, vec2(UV.x / SEGMENT, UV.y * AROUND)).rgb;
	float along = (fract(UV.x / SEGMENT + 0.5) - 0.5) * SEGMENT;
	float pixel = max(fwidth(UV.x), 0.01);
	float band = 1.0 - smoothstep(BAND_HALF_M, BAND_HALF_M + pixel, abs(along));
	float under = (1.0 - smoothstep(BAND_HALF_M, BAND_HALF_M + 0.5, abs(along))) * (1.0 - band);
	// Whole bolts round the band, so none is cut where the way round closes.
	float bolts = floor(UV2.x / BOLT_EVERY_M);
	vec2 to_bolt = vec2(along, (fract(UV.y * bolts) - 0.5) * UV2.x / bolts);
	float bolt = 1.0 - smoothstep(0.13, 0.13 + pixel, length(to_bolt));

	vec3 colour = mix(vec3(dot(iron, vec3(0.30, 0.59, 0.11))), iron, 0.7) * vec3(0.44, 0.40, 0.37);
	colour = mix(colour * (1.0 - 0.55 * under), colour * 1.5 + 0.015, band);
	colour *= 1.0 + 0.6 * bolt;
	ALBEDO = colour;
	// The faint light of its own that every piece of the tube has.
	EMISSION = colour * 0.16;
	ROUGHNESS = mix(0.72, 0.5, band);
	METALLIC = 0.3;
	NORMAL = -NORMAL;
}
