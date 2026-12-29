shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Riveted steel of the old works, one plate at a time (src/presentation/pipe_look.gd builds the plates).
// Paint lies over primer over rust. Where balls and water run the plate is rubbed bright, and a thin
// sheet of water can run along it. Seams and rivets come from the plate's own size, so they sit right
// on a plate of any size. Real size throughout: metres.
//
// UV      place on the plate, along and across
// UV2     size of the plate
// COLOR   r a number of its own, g which rivets (see rivets()) plus SHELL on the outside of a channel, b how open to the
//         sky, a which paint
// CUSTOM0 along the channel, across it from the middle (signed), 1 on a surface that is ridden, 1 under a sheet of water
// CUSTOM1 where the rubbed lane lies across, its half width, the same two for the water

uniform sampler2D wear_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dents_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Teal, cream, signal orange, iron grey, red lead, yellow.
uniform vec3 paints[6] : source_color;
// The biggest plate a crew could swap on the spot.
const float PATCH_M2 = 9.0;
// How much paint is gone from a plate that nothing rubs.
uniform float age : hint_range(0.0, 1.0) = 0.16;
uniform float water_mps = 15.0;
// Daylight that the red ground and the open sky throw back into the shade.
uniform vec3 ground_light : source_color = vec3(0.62, 0.40, 0.27);
uniform vec3 sky_light : source_color = vec3(0.46, 0.55, 0.66);
uniform float shade_fill = 0.34;
// What the walls of the hall give back in the sky's place.
uniform vec3 hall_light : source_color = vec3(0.60, 0.57, 0.52);
global uniform float water_flow_scale;
// How far this wall has faded out from between the lens and the ball, and the height below which it stays
// (src/presentation/standing_wall.gd).
uniform vec2 stands_aside = vec2(0.0);
// How far the outside of this channel has opened up (src/presentation/open_shell.gd).
uniform float shell_open = 0.0;

const float TILE = 4.0;
const float RIVET = 0.025;
const float INSET = 0.065;
const float PITCH = 0.16;
const int SHELL = 4;
// A sheet of water over a whole plate has a wave every so many metres.
const float WAVE_M = 5.0;

varying flat vec2 size;
varying flat vec4 plate;
varying vec4 lane;
varying vec4 way;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/works_hall.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"
#include "res://assets/shaders/baked_gi.gdshaderinc"

void vertex() {
	size = UV2;
	plate = COLOR;
	way = CUSTOM0;
	lane = CUSTOM1;
}

// Place on a tile of `tile_m` that slides along at `mps`. Only the part within a tile is added, or a long game
// would run out of digits.
float ahead(float run, float tile_m, float mps) {
	return run / tile_m - fract(TIME * mps / tile_m);
}

vec4 wear(vec2 at) {
	return texture(wear_tex, at);
}

// The nearest rivet of a row: `along` runs down the row, `off` is the distance from its middle line.
vec2 in_row(float along, float off, float length_m, float pitch, float shift) {
	float count = max(1.0, round((length_m - 2.0 * INSET) / pitch));
	float gap = (length_m - 2.0 * INSET) / count;
	float at = (along - INSET) / gap - shift;
	float k = clamp(round(at), 0.0, count - 2.0 * shift);
	return vec2((at - k) * gap, off);
}

vec2 nearer(vec2 a, vec2 b) {
	return dot(a, a) < dot(b, b) ? a : b;
}

// From the nearest rivet to here. Modes: 1 round the edge with a double row at the two ends, 2 one row
// along each long side, 3 a full grid, as on a gusset.
vec2 rivets(vec2 p, int mode) {
	vec2 best = vec2(9.0);
	float side = p.y < size.y * 0.5 ? p.y - INSET : p.y - size.y + INSET;
	float end = p.x < size.x * 0.5 ? p.x - INSET : p.x - size.x + INSET;
	float inner = p.x < size.x * 0.5 ? p.x - INSET - 0.09 : p.x - size.x + INSET + 0.09;
	if (mode == 1) {
		best = in_row(p.x, side, size.x, PITCH * 1.15, 0.0);
		best = nearer(best, in_row(p.y, end, size.y, PITCH, 0.0).yx);
		best = nearer(best, in_row(p.y, inner, size.y, PITCH, 0.5).yx);
	} else if (mode == 2) {
		best = in_row(p.x, side, size.x, PITCH, 0.0);
	} else if (mode == 3) {
		vec2 count = max(vec2(1.0), round((size - 2.0 * INSET) / 0.13));
		vec2 gap = (size - 2.0 * INSET) / count;
		vec2 at = (p - INSET) / gap;
		best = (at - clamp(round(at), vec2(0.0), count)) * gap;
	}
	return best;
}

vec3 rust_colour(float bloom, float fine) {
	vec3 dark = vec3(0.052, 0.027, 0.018);
	vec3 brown = vec3(0.150, 0.062, 0.028);
	vec3 orange = vec3(0.330, 0.135, 0.045);
	vec3 col = mix(dark, brown, smoothstep(0.05, 0.55, bloom));
	return mix(col, orange, smoothstep(0.62, 1.0, bloom * 0.75 + fine * 0.35));
}

bool stood_aside(vec3 at, vec2 pixel) {
	float gone = stands_aside.x * smoothstep(0.0, 0.35, at.y - stands_aside.y);
	return gone > fract(52.982 * fract(dot(pixel, vec2(0.06711, 0.00584))));
}

// Of an open channel's outside, plates, ribs and girders alike, what is nearer than the ball is gone. The top of the lip
// stays, so the wall's line is still read, but for the stretch that would brush the lens.
bool shell_cut(bool shell, vec3 eye, mat4 view, vec2 pixel) {
	float ball_z = (view * vec4(horde_sight_ball.xyz, 1.0)).z;
	if (shell_open <= 0.0 || horde_sight_ball.w <= 0.0 || ball_z >= -0.1) {
		return false;
	}
	float near = shell ? 1.0 - smoothstep(0.88, 1.15, eye.z / ball_z) : 1.0 - smoothstep(1.5, 3.5, -eye.z);
	return shell_open * near > fract(52.982 * fract(dot(pixel, vec2(0.06711, 0.00584))));
}

void fragment() {
	int mode = int(round(plate.g * 8.0));
	bool shell = mode >= SHELL;
	mode -= shell ? SHELL : 0;
	if (!IN_SHADOW_PASS && (lens_cut(VERTEX, FRAGCOORD.xy) || way.z < 0.5 && shell_cut(shell, VERTEX, VIEW_MATRIX, FRAGCOORD.xy) || chase_cut_ridden(VERTEX, NORMAL, VIEW_MATRIX, FRAGCOORD.xy)
			|| stood_aside((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, FRAGCOORD.xy))) {
		discard;
	}
	float pixel = max(length(dFdx(UV)), length(dFdy(UV)));
	bool ridden = way.z > 0.5;
	float seed = plate.r;
	int paint = int(round(plate.a * 8.0));
	vec2 p = UV;

	// Which way is down on this face.
	vec3 fall = (VIEW_MATRIX * vec4(0.0, -1.0, 0.0, 0.0)).xyz;
	vec2 down = vec2(dot(fall, TANGENT), dot(fall, BINORMAL));
	float steep = length(down);
	down = steep > 0.05 ? down / steep : vec2(0.0, 1.0);

	// Water first: what lies under it is seen through its ripples.
	float mps = water_mps * mix(0.12, 1.0, water_flow_scale);
	float worn_wet = 0.0;
	float film = 0.0;
	float damp = 0.0;
	float foam = 0.0;
	float deep = 0.0;
	vec2 ripple = vec2(0.0);
	if (lane.w > 0.05) {
		float across = way.y - lane.z;
		float ragged = wear(vec2(ahead(way.x, 31.0, mps), way.y / 9.0)).r - 0.5;
		float edge = abs(across) / lane.w + ragged * 0.34;
		film = 1.0 - smoothstep(0.93, 0.99, edge);
		damp = 1.0 - smoothstep(1.02, 1.34, edge + (wear(way.xy / 7.0).g - 0.5) * 0.2);
		worn_wet = 1.0 - smoothstep(0.75, 1.15, edge);
		vec2 fast = texture(dents_tex, vec2(ahead(way.x, 7.0, mps), way.y / 2.6)).xy * 2.0 - 1.0;
		vec2 slow = texture(dents_tex, vec2(ahead(way.x, 17.0, mps * 0.31), way.y / 5.5 + 0.37)).xy * 2.0 - 1.0;
		ripple = (fast * vec2(0.5, 1.0) + slow * vec2(0.8, 1.1)) * film;
		float strings = wear(vec2(ahead(way.x, 19.0, mps), way.y / 3.1)).b;
		float lace = wear(vec2(ahead(way.x, 11.0, mps * 0.93), way.y / 4.2)).g;
		float rim = smoothstep(0.62, 0.97, edge);
		float churn = wear(vec2(ahead(way.x, 43.0, mps * 0.8), way.y / 13.0)).r;
		foam = film * smoothstep(0.70 - rim * 0.22 - churn * 0.26, 1.10, strings * 0.60 + lace * 0.44);
		if (way.w > 0.5) {
			// Thin water on a wide steep plate gathers into low waves that lie across its way, foaming at the front.
			float warp = wear(vec2(ahead(way.x, WAVE_M * 6.0, mps), way.y / 11.0)).r - 0.5;
			float wave = fract(ahead(way.x, WAVE_M, mps) + warp * 1.1 + way.y * 0.03);
			float crest = smoothstep(0.78, 0.93, wave) * (1.0 - smoothstep(0.95, 0.99, wave));
			float tail = smoothstep(0.30, 0.90, wave) * (1.0 - smoothstep(0.95, 0.99, wave));
			foam = film * clamp(foam * 0.20 + crest * (0.60 + 0.7 * lace) * smoothstep(0.25, 0.5, churn + 0.12)
				+ tail * smoothstep(0.52, 0.80, lace) * 0.30, 0.0, 1.0);
			ripple.x -= tail * film * 0.9;
			deep = film * (0.65 + 0.35 * (1.0 - tail));
		}
		p += ripple * 0.05;
	}

	vec2 own = (p + vec2(seed * 61.0, seed * 173.0)) / TILE;
	vec4 near = wear(own);
	vec4 broad = wear(way.xy / 27.0 + vec2(seed * 0.0, 0.21));
	float travel = wear(vec2(way.x / 6.0, way.y / TILE)).b;
	float drip = wear(abs(down.y) > abs(down.x) ? vec2(own.x, own.y * 0.6) : vec2(own.y, own.x * 0.6)).a;

	// Edges of the plate: a dark gap, dirt that settled against it, and the bevel of the lap.
	vec2 rim_at = min(p, size - p);
	float to_edge = min(rim_at.x, rim_at.y);
	float gap = (1.0 - smoothstep(0.004, 0.009 + pixel, to_edge)) * min(1.0, 0.016 / max(pixel, 0.001));
	float grime = (1.0 - smoothstep(0.0, 0.16, to_edge)) * 0.6;

	// Rivets, and the stain each one leaves below itself.
	vec2 off = rivets(p, mode);
	float seen = 1.0 - smoothstep(RIVET * 0.45, RIVET * 1.3, pixel);
	float far_row = (1.0 - seen) * 0.10 * (1.0 - smoothstep(0.10, 0.26, to_edge)) * float(mode == 1 || mode == 2);
	float from_head = length(off);
	float head = (1.0 - smoothstep(RIVET - pixel, RIVET + pixel * 0.5, from_head)) * seen;
	float ring = (1.0 - smoothstep(RIVET, RIVET * 1.7, from_head)) * (1.0 - head) * seen;
	vec2 below = rivets(p - down * 0.10, mode);
	vec2 spill = vec2(dot(below, down), dot(below, vec2(-down.y, down.x)));
	float stain = (1.0 - smoothstep(0.35, 1.0, length(spill / vec2(0.12, 0.022)))) * seen * smoothstep(0.25, 0.75, steep);

	// How far this spot is rubbed. The lane is widest where the noise lets it.
	float rubbed = 0.0;
	if (lane.y > 0.05) {
		float lane_off = (way.y - lane.x) / lane.y;
		rubbed = exp(-lane_off * lane_off);
	}
	float bright = smoothstep(0.40, 0.72, rubbed + (travel - 0.5) * 0.36 + (broad.r - 0.5) * 0.34 + head * 0.12);

	float trodden = max(smoothstep(0.20, 0.55, rubbed + (travel - 0.5) * 0.12), worn_wet);
	if (lane.w > 0.05) {
		// Nothing keeps its paint between the water and the lane beside it.
		vec2 span = vec2(min(lane.x, lane.z), max(lane.x, lane.z));
		float between = smoothstep(span.x - 0.4, span.x + 0.4, way.y) * (1.0 - smoothstep(span.y - 0.4, span.y + 0.4, way.y));
		trodden = max(trodden, between * smoothstep(0.1, 0.5, 0.35 + broad.g * 0.4));
	}
	float gone = age * (0.15 + 1.5 * fract(seed * 5.3)) * (0.45 + 1.1 * broad.r) + trodden * 0.95 + (ring * 0.25 + head * 0.14) * (1.0 - trodden)
		+ grime * 0.16 * near.r + smoothstep(0.80, 1.0, drip) * 0.10 * steep;
	// One small plate in sixteen was replaced late: primer, never painted over.
	bool patched = ridden && fract(seed * 7.31) < 0.062 && size.x * size.y < PATCH_M2;
	float painted = smoothstep(gone - 0.012, gone + 0.012 + pixel * 0.4, near.g);
	float primed = smoothstep(gone - 0.075, gone - 0.045 + pixel * 0.4, near.g);
	vec3 coat = paints[patched ? 4 : paint];
	coat *= 0.84 + 0.32 * fract(seed * 3.7);
	// Sun and dust chalk the paint, water draws the chalk down.
	coat = mix(coat, vec3(dot(coat, vec3(0.3, 0.5, 0.2))) * 1.25 + 0.035, 0.16 + 0.20 * broad.r);
	coat *= 0.86 + 0.26 * drip * mix(0.4, 1.0, steep) + 0.05 * near.r;
	float coat_rough = mix(0.42, 0.66, fract(seed * 11.3)) + 0.12 * near.r;

	vec3 rust = rust_colour(near.r, near.b);
	vec3 under = mix(rust, paints[4] * (0.55 + 0.4 * near.r), primed * 0.85);
	// Traffic keeps the rust off long before it brings up a shine.
	vec3 dull = mix(vec3(0.20, 0.185, 0.17), vec3(0.34, 0.32, 0.30), travel);
	under = mix(under, mix(dull, under, 0.35 * near.r), trodden);
	vec3 col = mix(under, coat, painted);
	float rough = mix(0.90, coat_rough, painted);
	float metal = 0.0;

	// Rust that ran: out of laps and rivets, down over the paint.
	float ran = clamp(stain * (0.35 + 0.65 * near.r) + ring * 0.7
		+ grime * smoothstep(0.55, 0.95, drip) * 0.9, 0.0, 1.0) * (1.0 - bright * 0.75) * (1.0 - trodden * 0.85);
	col = mix(col, rust * 1.05, ran * 0.72);
	rough = mix(rough, 0.86, ran * 0.6);

	// Bare steel: grey with a brown breath where water stood, scored along the run.
	vec3 steel = mix(vec3(0.36, 0.355, 0.29), vec3(0.72, 0.74, 0.57), smoothstep(0.1, 0.9, travel * 0.7 + near.b * 0.3));
	vec3 bronze = mix(vec3(0.24, 0.15, 0.085), vec3(0.40, 0.29, 0.17), near.b);
	float breath = smoothstep(0.35, 0.85, broad.g * 0.5 + near.r * 0.55 - (rubbed - 0.6) * 0.8);
	steel = mix(steel, bronze, breath * 0.85);
	col = mix(col, steel, bright);
	rough = mix(rough, mix(0.34, 0.60, near.b) + breath * 0.15, bright);
	metal = bright * mix(0.48, 0.2, breath);

	col *= 1.0 - gap * 0.88;
	// Light falls on a head from above, and it stands in its own shadow below.
	float low_side = dot(off, down) / max(from_head, 0.001) * steep;
	col *= 1.0 - ring * (0.42 + 0.34 * low_side);
	col *= 1.0 + head * (0.22 - 0.55 * low_side * from_head / RIVET);
	col *= 1.0 - (grime * 0.34 + far_row) * (1.0 - bright * 0.5);
	metal *= 1.0 - gap;

	// Sand lies on whatever faces up and nobody rides.
	float up = dot(NORMAL, -fall);
	float sand = smoothstep(0.55, 0.95, up) * smoothstep(0.42, 0.78, broad.r * 0.7 + near.r * 0.4) * (1.0 - rubbed) * (1.0 - damp);
	col = mix(col, vec3(0.36, 0.215, 0.13), sand * 0.55);
	rough = mix(rough, 0.95, sand * 0.7);
	metal *= 1.0 - sand;

	// Relief: the plate's own waves, the rivet heads, the lap.
	vec2 lean = (texture(dents_tex, own * 0.5).xy * 2.0 - 1.0) * mix(0.10, 0.05, bright);
	lean += off / RIVET * head * 1.25;
	// Paint has a thickness: its broken edge catches the light and drops a shadow on the rust.
	if (pixel < 0.02) {
		float step_m = 0.006 + pixel;
		vec2 slope = vec2(wear(own + vec2(step_m / TILE, 0.0)).g, wear(own + vec2(0.0, step_m / TILE)).g) - near.g;
		float lip = painted * (1.0 - painted) * 4.0 + smoothstep(gone - 0.05, gone, near.g) * (1.0 - painted);
		lean -= slope / (length(slope) + 0.004) * lip * 0.7 * (1.0 - smoothstep(0.008, 0.02, pixel)) * (1.0 - trodden);
		col *= 1.0 - (1.0 - painted) * smoothstep(gone - 0.06, gone, near.g) * 0.45 * (1.0 - trodden);
	}
	vec2 lap = vec2(p.x < size.x * 0.5 ? -1.0 : 1.0, p.y < size.y * 0.5 ? -1.0 : 1.0)
		* (1.0 - smoothstep(vec2(0.006), vec2(0.022), rim_at)) * (1.0 - smoothstep(0.004, 0.02, pixel));
	lean += lap * 0.5;

	float open = plate.b;
	open = min(open, hall_shade((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz));
	if (lane.w > 0.05) {
		col *= mix(1.0, 0.46, damp);
		rough = mix(rough, 0.16, damp * 0.8);
		vec3 water = way.w > 0.5 ? vec3(0.080, 0.215, 0.215) : vec3(0.170, 0.300, 0.285);
		vec3 sheet = mix(col, water, 0.34 + 0.58 * deep);
		col = mix(col, sheet, film);
		metal *= 1.0 - film * 0.85;
		rough = mix(rough, 0.055, film);
		lean = mix(lean, lean * 0.14 + ripple * 0.42, film);
		col = mix(col, vec3(0.80, 0.84, 0.82), foam * 0.86);
		rough = mix(rough, 0.62, foam);
	}

	// Running water smears what it mirrors along its way, and shows little of its ripples in it.
	vec3 calm = normalize(NORMAL + (TANGENT * lean.x + BINORMAL * lean.y) * mix(1.0, 0.22, film));
	NORMAL = normalize(NORMAL + TANGENT * lean.x + BINORMAL * lean.y);
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = metal;
	SPECULAR = 0.5;
	// Wet steel is darker and shinier, never bluer: it mirrors the room's windows, not the open sky.
	float indoors = 1.0 - smoothstep(0.42, 0.54, plate.b);
	METALLIC *= (1.0 - damp * 0.8) * (1.0 - indoors) * 0.3;
	// Scoured plate is dull. Only the water on it is a mirror.
	SPECULAR *= (1.0 - indoors * 0.85) * mix(0.45, 1.0, film);
	float skyward = dot(NORMAL, -fall) * 0.5 + 0.5;
	vec3 above = mix(sky_light, hall_light, indoors);
	EMISSION = col * (1.0 - metal * 0.6) * mix(ground_light, above, skyward) * shade_fill * open;
	vec3 spot = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 gi_val = baked_gi_sample(spot);
	EMISSION += col * (1.0 - metal * 0.6) * gi_val.rgb * (0.22 * open);
	EMISSION += col * (1.0 - metal * 0.6) * hall_firelight(spot, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	EMISSION += hall_mirror(spot, (INV_VIEW_MATRIX * vec4(calm, 0.0)).xyz,
		(INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz, max(ROUGHNESS, 0.16 * film)) * mix(1.0 + damp * 2.0, 0.35 + 1.1 * travel, film);
	AO = open * (1.0 - grime * 0.3) * mix(1.0, gi_val.a, 0.52);
	AO_LIGHT_AFFECT = mix(0.95, 0.25, smoothstep(0.35, 0.6, open));
}
