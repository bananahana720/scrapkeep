shader_type spatial;

#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://src/world/tube_window.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// The inside of a water tube: riveted iron segments with wet stone where one is missing, the water
// running down it and lamps that light one after another ahead of the ball. UV.x is metres down
// the tube and UV.y the way round the oval in its own turned frame, so everything drawn along a
// line of one UV.y climbs the wall and crosses the ceiling just as the water carries the ball.

uniform sampler2D iron_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D iron_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float water_ms = 35.0;
// Keep ordinary bores closed. A return bend can fold between the lens and the ball.
uniform bool cut_bore = false;
// Metres down the tube up to which the lamps burn, and how bright, 0 to 1.
uniform float lit_to = -1000.0;
uniform float lit = 0.0;
// Metres down the tube where the ball is: the lamps round it light the wall between them.
uniform float ride = -1000.0;
// Metres between two lamps.
uniform float lamp_gap = 20.0;
// 1 for the iron collar round an end, with its own ring of steady lamps.
uniform float collar = 0.0;
uniform float collar_m = 100.0;
uniform vec3 lamp : source_color = vec3(1.0, 0.74, 0.42);
global uniform float water_flow_scale;

const float SEGMENT = 8.0;
const float AROUND = 5.0;
const float LAMP_SIDE = 0.17;

varying vec3 world;
varying float round_m;

float grain(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float eddy(vec2 p) {
	vec2 base = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(base), grain(base + vec2(1.0, 0.0)), f.x),
			mix(grain(base + vec2(0.0, 1.0)), grain(base + vec2(1.0)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	round_m = mix(UV2.x, collar_m, collar);
}

void fragment() {
	if (cut_bore && !IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec2 pane;
	float edge = window_edge(world, pane);
	if (edge < 1.0) {
		discard;
	}
	// The axes of the drawing on the wall: along the tube and round it.
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	float turned = ux.x * uy.y - uy.x * ux.y < 0.0 ? -1.0 : 1.0;
	vec3 along = normalize(dx * uy.y - dy * ux.y) * turned;
	vec3 across = normalize(dy * ux.x - dx * uy.x) * turned;
	vec3 eye = vec3(dot(VIEW, along), dot(VIEW, across), max(dot(VIEW, NORMAL), 0.25));

	float side = UV.y > 0.5 ? UV.y - 1.0 : UV.y;
	vec2 cell = vec2(UV.x / SEGMENT, UV.y * AROUND);
	// Twice as many plates where the flare is wide, so the rivets stay round.
	float wide = smoothstep(58.0, 74.0, round_m);
	vec3 colour = texture(iron_colour, cell).rgb;
	vec3 bump = texture(iron_normal, cell).xyz * 2.0 - 1.0;
	if (wide > 0.0) {
		vec2 twice = cell * vec2(1.0, 2.0);
		colour = mix(colour, texture(iron_colour, twice).rgb, wide);
		bump = mix(bump, texture(iron_normal, twice).xyz * 2.0 - 1.0, wide);
	}
	// Years of water took the red out of the rust and left brown stains running down from the joints.
	colour = mix(vec3(dot(colour, vec3(0.30, 0.59, 0.11))), colour, 0.52) * vec3(0.52, 0.49, 0.46);
	colour *= 0.80 + 0.35 * eddy(vec2(UV.x * 0.16, UV.y * round_m * 0.9)) * eddy(vec2(UV.x * 0.7, UV.y * round_m * 0.35));
	float rough = 0.46;
	float metal = 0.35;

	// The joint between two segments stands proud, one ring every 8 m.
	float joint = (fract(cell.x + 0.5) - 0.5) * SEGMENT;
	float proud = 1.0 - smoothstep(0.20, 0.30, abs(joint));
	colour = mix(colour, colour * 1.35 + 0.02, proud);
	bump.x += clamp(joint / 0.25, -1.0, 1.0) * (1.0 - smoothstep(0.28, 0.42, abs(joint))) * smoothstep(0.12, 0.24, abs(joint)) * 0.9;
	colour *= 1.0 - 0.5 * smoothstep(0.55, 0.30, abs(joint)) * (1.0 - proud);

	// Lamps, two to a ring, either side of the stream.
	float ring = floor(UV.x / lamp_gap);
	float lamp_x = (ring + 0.5) * lamp_gap;
	vec2 to_lamp = vec2(UV.x - lamp_x, (abs(side) - LAMP_SIDE) * round_m);
	float reach = length(to_lamp);
	float burns = lit * smoothstep(-2.0, 2.0, lit_to - lamp_x);

	if (collar < 0.5) {
		// A missing segment: wet stone set back behind the iron.
		vec2 plate = floor(cell * vec2(1.0, 1.0));
		vec2 within = (abs(fract(cell) - 0.5) * 2.0) * 1.0;
		float torn = 0.84 + 0.09 * eddy(cell * 7.0) + 0.05 * eddy(cell * 31.0);
		float gone = step(grain(plate + 3.7), 0.17) * step(0.0, UV.x) * step(1.35, edge)
				* step(0.5, plate.y) * step(plate.y, AROUND - 1.5);
		float open = gone * (1.0 - smoothstep(torn - 0.006, torn, max(within.x, within.y)));
		if (open > 0.0) {
			vec2 deep = (cell * vec2(SEGMENT, SEGMENT) - eye.xy / eye.z * 0.6) / 4.7;
			vec2 step_x = ux * vec2(1.0, AROUND * SEGMENT) / 4.7;
			vec2 step_y = uy * vec2(1.0, AROUND * SEGMENT) / 4.7;
			WorldScan rock = world_plane(world_beds.z, deep, step_x, step_y, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0));
			vec3 stone = rock.ah.rgb * vec3(2.2, 2.7, 3.4) * 0.8;
			float shade = smoothstep(torn, torn - 0.22, max(within.x, within.y));
			colour = mix(colour, stone * mix(0.25, 1.0, shade), open);
			bump = mix(bump, vec3(rock.slope.xy, 1.0), open);
			rough = mix(rough, 0.24, open);
			metal *= 1.0 - open;
		}
	}
	// The flange a window is bolted to.
	if (edge < 2.5 && collar < 0.5) {
		vec2 rim = window_rim(world, pane, edge);
		float flange = 1.0 - smoothstep(0.50, 0.53, rim.x);
		colour = mix(colour * mix(1.0, 0.55, smoothstep(0.80, 0.50, rim.x)), texture(iron_colour, vec2(rim.y / 5.0, 0.42)).rgb * vec3(0.40, 0.37, 0.34), flange);
		bump = mix(bump, vec3(0.0, 0.0, 1.0), flange);
		vec2 bolt = vec2(rim.x - 0.27, (fract(rim.y / 0.62) - 0.5) * 0.62);
		float head = 1.0 - smoothstep(0.075, 0.09, length(bolt));
		colour *= 1.0 - 0.55 * flange * (smoothstep(0.15, 0.08, length(bolt)) - head);
		colour = mix(colour, colour * 1.45, head * flange);
	}

	// The stream runs along the side that starts at the bottom, with thin threads all round.
	float run = UV.x - TIME * water_ms * 0.6 * water_flow_scale;
	float off = side * round_m;
	float wander = (eddy(vec2(run * 0.05, 3.0)) - 0.5) * 1.6;
	float half_w = 2.3 + (round_m - 39.0) * 0.05;
	float stream = 1.0 - smoothstep(half_w - 0.5, half_w + 0.5, abs(off + wander));
	float weave = eddy(vec2(run * 0.09, off * 0.8)) * 1.6;
	float streak = eddy(vec2(run * 0.12, off * 1.7 + weave));
	float fine = eddy(vec2(run * 0.55, off * 6.5 + weave * 3.0));
	float bank = smoothstep(0.7, 0.0, abs(abs(off + wander) - half_w));
	float foam = clamp(smoothstep(0.50, 0.85, streak) * (0.45 + 0.75 * fine) + bank * smoothstep(0.25, 0.75, fine), 0.0, 1.0);
	float rills = UV.y * AROUND * 16.0 + (eddy(vec2(run * 0.04, UV.y * AROUND * 3.0)) - 0.5) * 1.6;
	float thread = smoothstep(0.70, 0.86, eddy(vec2(run * 0.05, rills))) * smoothstep(0.30, 0.80, eddy(vec2(run * 0.33 + 7.0 * eddy(vec2(rills * 0.7, 5.0)), rills * 2.0)));
	thread *= (1.0 - stream) * (1.0 - collar);
	vec3 flow = mix(vec3(0.012, 0.075, 0.09), vec3(0.66, 0.88, 0.87), foam * 0.85);
	stream *= 1.0 - collar;
	colour = mix(colour, flow, stream * 0.92);
	colour = mix(colour, vec3(0.42, 0.56, 0.57), thread * 0.5);
	float water = max(stream, thread);
	bump = mix(bump, vec3((fine - 0.5) * 0.25, (streak - 0.5) * 0.6 + (fine - 0.5) * 0.5, 1.0), water * 0.9);
	rough = mix(rough, 0.12, water);
	metal *= 1.0 - water;

	vec3 glow = colour * vec3(0.10, 0.12, 0.13);
	glow += vec3(0.22, 0.50, 0.54) * (foam * stream * 0.38 + thread * 0.10);
	// Light standing in the mouth, so the road sees the way in.
	glow += lamp * colour * 0.9 * smoothstep(6.0, -14.0, UV.x) * smoothstep(-34.0, -20.0, UV.x) * (1.0 - collar);

	float by = (UV.x - ride - 7.0) / 13.0;
	glow += lamp * colour * 0.55 * lit * exp(-by * by) * (1.0 - collar);

	if (collar < 0.5) {
		float pool = exp(-reach * reach / 14.0);
		glow += lamp * (colour * 1.8 + 0.015) * pool * (0.10 + burns);
		float bezel = 1.0 - smoothstep(0.62, 0.66, reach);
		float glass = 1.0 - smoothstep(0.40, 0.44, reach);
		float cage = 1.0 - smoothstep(0.03, 0.05, min(abs(to_lamp.x), abs(to_lamp.y)));
		colour = mix(colour, vec3(0.10, 0.085, 0.07), bezel);
		glow = mix(glow, vec3(0.0), bezel);
		glow = mix(glow, lamp * mix(0.35, 3.4, burns) * (1.0 - cage * 0.8), glass);
		water *= 1.0 - bezel;
	} else {
		// Steady lamps round the rim, seen from the road.
		float count = floor(collar_m / 6.0);
		vec2 dot_at = vec2(UV.x - 1.2, (fract(UV.y * count) - 0.5) * round_m / count);
		float near = length(dot_at);
		glow += lamp * (colour * 1.6 + 0.02) * exp(-near * near / 4.0) * 1.5;
		glow = mix(glow, lamp * 3.6, 1.0 - smoothstep(0.32, 0.37, near));
	}

	ALBEDO = colour;
	EMISSION = glow;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.45;
	NORMAL = normalize(along * bump.x + across * bump.y + NORMAL * max(bump.z, 0.2));
}
