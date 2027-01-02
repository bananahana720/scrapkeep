shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
stencil_mode write, compare_always, 128;

// Painted steel with a skin of its own: relief, creases and edges are baked from a detailed model onto UV, and
// everything finer comes from the shared tiles. For the few things that are seen from close by and fill the picture.

#include "res://assets/shaders/surface_wear.gdshaderinc"

uniform vec4 coat : source_color = vec4(0.95, 0.71, 0.17, 1.0);
// The iron under the coat, and what the years leave on it.
uniform vec4 iron : source_color = vec4(0.30, 0.29, 0.28, 1.0);
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
// R how open a place lies to the sky, G how far its edge sticks out: 0.5 is flat.
uniform sampler2D skin : hint_default_white, filter_linear_mipmap_anisotropic;
// 0 fresh from the paint shop, 1 most of the paint gone.
uniform float wear : hint_range(0.0, 1.0) = 0.35;

const vec3 RUST_PALE = vec3(0.34, 0.125, 0.045);
const vec3 RUST_DARK = vec3(0.085, 0.032, 0.018);

varying vec3 place;
varying vec3 place_normal;

void vertex() {
	// Its own place and not the world's: the wear turns and swings with the thing.
	place = VERTEX;
	place_normal = NORMAL;
}

void fragment() {
	// The inside of a shell, and the torn edges that lie off the picture, never saw paint.
	float bare = FRONT_FACING ? step(UV.x, -0.5) : 1.0;
	Wear s = surface_wear(place, normalize(place_normal));
	vec2 baked = texture(skin, UV).rg;
	float open = mix(baked.r, 0.6, bare);
	float edge = smoothstep(0.60, 0.92, baked.g) * (1.0 - bare);
	float crease = 1.0 - mix(smoothstep(0.10, 0.44, baked.g), 1.0, bare);
	float grit = (s.near.y - 0.5) * s.fine;

	// Paint goes first where things knock against it, then in plates on the flats.
	float part = clamp(wear * (0.02 + 0.42 * smoothstep(0.62, 0.97, s.far.w)) + edge * (0.35 + 0.9 * wear), 0.0, 1.0);
	float soft = mix(0.10, 0.025, s.fine);
	float chipped = max(wear_share(s.near.w, part, soft), bare);
	float rim = wear_share(s.near.w, min(part * 1.6, 1.0), 0.10) * (1.0 - chipped);

	vec3 paint = coat.rgb * (1.0 + 0.24 * (s.far.x - 0.5) + 0.12 * (s.near.x - 0.5) + 0.10 * grit);
	// Sun takes the colour out of what sticks out, soot and grease stay in the creases.
	paint = mix(paint, paint * vec3(0.42, 0.33, 0.26), clamp((1.0 - open) * 0.75 + crease * 0.45 + 0.25 * (s.near.x - 0.5), 0.0, 0.85));
	vec3 rust = mix(RUST_DARK, RUST_PALE, clamp(0.45 + 0.8 * (s.near.x - 0.5) + 0.8 * grit, 0.0, 1.0));
	float bright = edge * smoothstep(0.35, 0.65, s.near.z);
	vec3 metal_colour = mix(mix(iron.rgb, rust, smoothstep(0.35, 0.7, s.far.x + 0.3 * (1.0 - open))), iron.rgb * 1.7, bright);

	// Rust runs down from every break in the paint.
	float run = smoothstep(0.62, 0.95, s.far.z * 0.6 + s.near.z * 0.4) * (0.3 + 0.7 * (1.0 - open)) * (0.4 + wear);
	paint = mix(paint, rust * 1.6, clamp(run * 0.6 + rim * 0.5, 0.0, 1.0));

	ALBEDO = mix(paint, metal_colour, chipped);
	METALLIC = mix(0.05, mix(0.35, 0.8, bright), chipped);
	ROUGHNESS = clamp(mix(0.44 + 0.22 * s.near.x + 0.10 * grit + 0.2 * (1.0 - open), mix(0.80, 0.34, bright), chipped) + 0.06 * (1.0 - s.fine), 0.2, 1.0);
	AO = open;
	AO_LIGHT_AFFECT = 0.35;
	vec3 bent = mix(texture(relief, UV).xyz * 2.0 - 1.0, vec3(0.0), bare);
	bent.z = sqrt(max(0.0, 1.0 - dot(bent.xy, bent.xy)));
	vec3 n = normalize(TANGENT * bent.x + BINORMAL * bent.y + NORMAL * bent.z);
	vec3 slope = s.grit * (0.10 + 0.55 * chipped);
	slope = (VIEW_MATRIX * MODEL_MATRIX * vec4(slope, 0.0)).xyz;
	NORMAL = normalize(n + slope - n * dot(n, slope));
}
