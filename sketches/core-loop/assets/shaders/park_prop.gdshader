shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The props of every park. A mesh carries the paint of each face, and in its alpha what the face is made of (STUFFS in
// tools/blender/park/props/kit.py names it where the model is made). surface_wear.gdshaderinc gives that stuff its
// grain, its stains, its chips and its own way with the light.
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

// The codes of STUFFS in kit.py. 0 and 16 mean that nobody named it: it is drawn plain, and prop-stuff.test.mjs fails.
const float STUFF_STEPS = 16.0;
const int STONE = 1;
const int CLOTH = 2;
const int WOOD = 3;
const int LEAF = 4;
const int PAINT = 5;
const int IRON = 6;
const int TAR = 7;
const int PLAIN = 8;
// One stuff for a whole face, so the four pixels of a block always go the same way below.
varying flat int stuff;
// How strongly it shows clouds a few hands wide, grit in its colour, grit in its relief, and the dirt that rain draws
// down it. Those streaks look like the grain of wood, so what soaks the rain up or is too soft to hold them has none.
varying flat vec4 grain;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	height = VERTEX.y;
	stuff = int(round(COLOR.a * STUFF_STEPS));
	switch (stuff) {
		case STONE: grain = vec4(0.20, 0.20, 0.42, 0.10); break;
		case CLOTH: grain = vec4(0.14, 0.10, 0.22, 0.0); break;
		case WOOD: grain = vec4(0.0, 0.14, 0.15, 0.34); break;
		case LEAF: grain = vec4(0.20, 0.0, 0.35, 0.0); break;
		case PAINT: grain = vec4(0.14, 0.12, 0.22, 0.34); break;
		case IRON: case TAR: grain = vec4(0.0, 0.0, 0.22, 0.34); break;
		default: grain = vec4(0.0); break;
	}
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = normalize(world_normal);
	Wear s = surface_wear(world, n);
	vec3 col = paint_in_range(COLOR).rgb * base_albedo;
	float up = smoothstep(0.5, 0.95, n.y);
	float wall = 1.0 - smoothstep(0.3, 0.75, abs(n.y));

	// What the stuff itself looks like: stains a few hands wide, and the grain in them.
	float cloud = s.far.x - 0.5;
	float patch_ = s.near.x - 0.5;
	float grit = (s.near.y - 0.5) * s.fine;
	col *= 1.0 + 0.34 * cloud + grain.x * patch_ + grain.y * grit;
	float rough = base_roughness + 0.10 * patch_ + 0.08 * grit;
	float metal = base_metallic;
	vec3 slope = s.grit * grain.z;
	float hollow = 0.0;

	if (stuff == STONE) {
		rough += 0.12;
		hollow = 0.25 * (1.0 - smoothstep(0.0, 0.25, s.near.y)) * s.fine;
	} else if (stuff == WOOD) {
		col *= 1.0 + 0.50 * (s.near.z - 0.5);
		// Old wood goes grey where the sun and the rain reach it.
		col = mix(col, vec3(dot(col, vec3(0.3, 0.5, 0.2))) * vec3(1.08, 1.02, 0.94), 0.55 * smoothstep(0.35, 0.8, s.far.x));
		rough += 0.06;
		slope += s.strokes * 0.75;
	} else if (stuff == PAINT || stuff == IRON || stuff == TAR) {
		// Paint chalks, then lets go in flakes. Iron is rubbed bare in one place and rusts in the next. Tyres, cables and
		// tarred iron never rust in the open, only where an edge is knocked.
		//
		// An edge is where things knock against it. Its bend is measured over a pixel, so a pixel wider than the edge has none.
		float bend = (length(dFdx(n)) + length(dFdy(n))) / max(length(dFdx(world)) + length(dFdy(world)), 0.002);
		float let_go = 0.45 * smoothstep(5.0, 22.0, bend) * s.fine;
		if (stuff != TAR) {
			let_go += 0.02 + 0.20 * smoothstep(0.55, 0.95, s.far.w);
		}
		float chipped = wear_share(s.near.w, let_go, mix(0.10, 0.025, s.fine));
		float around = wear_share(s.near.w, let_go * 2.1, 0.12) * (1.0 - chipped);
		vec3 rust = mix(RUST_DARK, RUST_PALE, clamp(0.5 + patch_ + 0.7 * grit, 0.0, 1.0));
		rough = 0.50 + 0.22 * s.near.x;
		if (stuff == IRON) {
			float shine = smoothstep(0.55, 0.75, s.far.z * 0.5 + s.near.z * 0.5);
			metal = 0.25;
			col = mix(col, col * 1.45 + 0.012, shine * 0.6);
			rough = mix(rough, 0.34 + 0.16 * s.near.z, shine);
		}
		if (stuff != PAINT) {
			slope += s.strokes * 0.18;
		}
		col = mix(col, rust, around * 0.45);
		col = mix(col, mix(rust, BARE * (0.7 + 0.5 * s.near.z), smoothstep(0.55, 0.8, s.far.x) * 0.7), chipped);
		rough = mix(rough, 0.82, max(chipped, around * 0.5));
		metal *= 1.0 - chipped;
		slope += s.grit * chipped;
	}

	// Rain draws the dirt down a wall. Sand lies on what faces up.
	col *= 1.0 - grain.w * wall * smoothstep(0.58, 0.95, s.far.z * 0.72 + s.near.z * 0.28);
	float lies = up * smoothstep(0.15, 1.0, s.far.x * 0.6 + s.near.x * 0.25 + s.near.y * 0.15) * (stuff == LEAF ? 0.3 : 1.0);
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

	slope -= n * dot(n, slope);
	NORMAL = normalize((VIEW_MATRIX * vec4(n + slope, 0.0)).xyz);
	ALBEDO = col;
	// Relief too fine to draw still scatters the light.
	ROUGHNESS = clamp(rough + 0.08 * (1.0 - s.fine), 0.2, 1.0);
	METALLIC = metal;
	AO = 1.0 - 0.35 * seat - hollow;
	AO_LIGHT_AFFECT = 0.5;
}
