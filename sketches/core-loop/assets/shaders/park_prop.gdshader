shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The props of every park. A mesh carries one paint per face and nothing else, so the paint says what the face is made
// of (the palette is C in tools/blender/park/props/kit.py), and surface_wear.gdshaderinc gives that stuff its grain,
// its stains, its chips and its own way with the light.
#include "res://assets/shaders/surface_wear.gdshaderinc"
#include "res://assets/shaders/painted.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform vec3 base_albedo : source_color = vec3(1.0);
uniform float base_roughness : hint_range(0.05, 1.0) = 0.8;
uniform float base_metallic : hint_range(0.0, 1.0) = 0.0;
// Sand that settles on what faces up, and dirt that splashes up from the ground.
uniform vec3 dust : source_color = vec3(0.7765, 0.6353, 0.4549);
uniform vec3 grime : source_color = vec3(0.1412, 0.1647, 0.1569);

const vec3 RUST_DARK = vec3(0.095, 0.036, 0.018);
const vec3 RUST_PALE = vec3(0.215, 0.085, 0.036);
const vec3 BARE = vec3(0.36, 0.36, 0.345);

varying vec3 world;
varying vec3 world_normal;
varying float height;
// x iron, y wood, z paint, w leaves. What is left is stone and concrete, or cloth.
varying vec4 stuff;
varying float cloth;
// Tyres, cables and tarred iron share one near-black. It never rusts in the open, only where an edge is knocked.
varying float tarred;

vec4 stuff_of(vec3 paint) {
	vec3 c = sqrt(max(paint, vec3(0.0)));
	float v = max(max(c.r, max(c.g, c.b)), 0.001);
	float sat = (v - min(c.r, min(c.g, c.b))) / v;
	float red = (c.r - c.g) / v;
	float leaf = smoothstep(-0.14, -0.07, -red) * smoothstep(0.18, 0.28, (c.g - c.b) / v);
	float iron = (1.0 - smoothstep(0.10, 0.20, sat)) * (1.0 - smoothstep(0.36, 0.43, v));
	float wood = smoothstep(0.04, 0.09, red) * (1.0 - smoothstep(0.27, 0.33, red)) * smoothstep(0.12, 0.20, sat)
			* (1.0 - smoothstep(0.66, 0.75, v));
	float cold = smoothstep(0.02, 0.08, -red) * smoothstep(0.14, 0.24, sat) * smoothstep(-0.02, 0.04, (c.b - c.r) / v);
	float hot = smoothstep(0.27, 0.33, red);
	return vec4(iron, wood, max(cold, hot) * (1.0 - leaf), leaf);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	height = VERTEX.y;
	// Half alpha: the far version of a prop with pictures. Its paint is their average, so it is finished and gets nothing on top.
	float raw = step(0.75, COLOR.a);
	stuff = stuff_of(COLOR.rgb) * raw;
	vec3 c = sqrt(max(COLOR.rgb, vec3(0.0)));
	tarred = raw * (1.0 - smoothstep(0.21, 0.27, max(c.r, max(c.g, c.b))));
	// Canvas and bone: pale, and warmer than any concrete.
	cloth = smoothstep(0.06, 0.11, 1.0 - c.b / max(c.r, 0.001)) * smoothstep(0.58, 0.68, c.r) * (1.0 - smoothstep(0.24, 0.32, 1.0 - c.b / max(c.r, 0.001))) * raw;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = normalize(world_normal);
	Wear s = surface_wear(world, n);
	vec3 col = paint_in_range(COLOR).rgb * base_albedo;
	float iron = stuff.x;
	float wood = stuff.y;
	float paint = stuff.z;
	float leaf = stuff.w;
	float soft_stuff = max(0.0, 1.0 - iron - wood - paint - leaf);
	float weave = soft_stuff * cloth;
	float stone = soft_stuff - weave;
	float up = smoothstep(0.5, 0.95, n.y);
	float wall = 1.0 - smoothstep(0.3, 0.75, abs(n.y));

	// What the stuff itself looks like: stains a few hands wide, and the grain in them.
	float cloud = s.far.x - 0.5;
	float patch_ = s.near.x - 0.5;
	float grit = (s.near.y - 0.5) * s.fine;
	float stroke = s.near.z - 0.5;
	col *= 1.0 + 0.34 * cloud + (0.20 * stone + 0.14 * paint + 0.20 * leaf + 0.14 * weave) * patch_ + (0.20 * stone + 0.12 * paint + 0.10 * weave) * grit;
	col *= 1.0 + wood * (0.50 * stroke + 0.14 * grit);
	// Old wood goes grey where the sun and the rain reach it.
	col = mix(col, vec3(dot(col, vec3(0.3, 0.5, 0.2))) * vec3(1.08, 1.02, 0.94), wood * 0.55 * smoothstep(0.35, 0.8, s.far.x));
	float rough = base_roughness + 0.12 * stone + 0.06 * wood + 0.10 * patch_ + 0.08 * grit;
	float metal = base_metallic;

	// Paint chalks, then lets go in flakes. Iron is rubbed bare in one place and rusts in the next.
	float coat = iron + paint;
	// An edge is where things knock against it. Its bend is measured over a pixel, so a pixel wider than the edge has none.
	float bend = (length(dFdx(n)) + length(dFdy(n))) / max(length(dFdx(world)) + length(dFdy(world)), 0.002);
	float edge = smoothstep(5.0, 22.0, bend) * s.fine;
	float let_go = coat * ((0.02 + 0.20 * smoothstep(0.55, 0.95, s.far.w)) * (1.0 - tarred) + 0.45 * edge);
	float soft = mix(0.10, 0.025, s.fine);
	float chipped = wear_share(s.near.w, let_go, soft);
	float around = wear_share(s.near.w, let_go * 2.1, 0.12) * (1.0 - chipped);
	vec3 rust = mix(RUST_DARK, RUST_PALE, clamp(0.5 + patch_ + 0.7 * grit, 0.0, 1.0));
	float shine = iron * (1.0 - tarred) * smoothstep(0.55, 0.75, s.far.z * 0.5 + s.near.z * 0.5);
	rough = mix(rough, 0.50 + 0.22 * s.near.x, coat);
	metal = mix(metal, 0.25, iron * (1.0 - tarred));
	col = mix(col, col * 1.45 + 0.012, shine * 0.6);
	rough = mix(rough, 0.34 + 0.16 * s.near.z, shine);
	col = mix(col, rust, around * 0.45);
	vec3 under = mix(rust, BARE * (0.7 + 0.5 * s.near.z), smoothstep(0.55, 0.8, s.far.x) * 0.7);
	col = mix(col, under, chipped);
	rough = mix(rough, 0.82, max(chipped, around * 0.5));
	metal *= 1.0 - chipped;

	// Rain draws the dirt down a wall. Sand lies on what faces up.
	float run = wall * smoothstep(0.58, 0.95, s.far.z * 0.72 + s.near.z * 0.28) * (1.0 - leaf);
	col *= 1.0 - 0.34 * run;
	float lies = up * smoothstep(0.15, 1.0, s.far.x * 0.6 + s.near.x * 0.25 + s.near.y * 0.15) * (1.0 - 0.7 * leaf);
	col = mix(col, dust * (0.82 + 0.3 * s.near.y), lies * 0.32);
	rough = mix(rough, 0.95, lies * 0.8);
	metal *= 1.0 - lies;

	// The foot of a thing stands in splashed dirt, higher in one place than in the next.
	float foot = max(height, 0.0);
	float splash = (1.0 - smoothstep(0.0, 0.35 + 0.8 * s.far.x, foot)) * 0.5;
	float seat = 1.0 - smoothstep(0.0, 0.22, foot);
	col = mix(col, mix(grime * 0.55, dust * 0.34, s.near.x), clamp(splash * (0.6 + 0.6 * s.near.y), 0.0, 1.0));
	col *= 1.0 - 0.28 * seat;
	rough = mix(rough, 0.95, splash);

	vec3 slope = s.grit * (0.42 * stone + 0.35 * leaf + 0.22 * weave + 0.22 * coat + 1.0 * chipped + 0.15 * wood) + s.strokes * (0.75 * wood + 0.18 * iron);
	slope -= n * dot(n, slope);
	NORMAL = normalize((VIEW_MATRIX * vec4(n + slope, 0.0)).xyz);
	ALBEDO = col;
	// Relief too fine to draw still scatters the light.
	ROUGHNESS = clamp(rough + 0.08 * (1.0 - s.fine), 0.2, 1.0);
	METALLIC = metal;
	AO = 1.0 - 0.35 * seat - 0.25 * stone * (1.0 - smoothstep(0.0, 0.25, s.near.y)) * s.fine;
	AO_LIGHT_AFFECT = 0.5;
}
