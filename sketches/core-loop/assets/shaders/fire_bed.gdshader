shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;

// Coals. In a built hearth they lie under its bars, in rooms of brick beside each other (hearths.gd): fresh and black where they
// are fed, then alight, then under a skin of ash. Thrown on open ground they end in an edge that breathes.
#include "res://assets/shaders/world_surface.gdshaderinc"

// Half of what burns, across and along, in the bed's own metres.
uniform vec2 half_m = vec2(8.0);
// How many rooms it has each way, and 0 where nobody built any. One row is fed from its low side, more from both.
uniform vec2 rooms = vec2(0.0);
uniform vec3 hot = vec3(1.5, 0.46, 0.07);
uniform vec3 straw = vec3(2.3, 1.78, 1.0);
uniform vec3 cool = vec3(0.024, 0.023, 0.027);
uniform vec3 grey = vec3(0.255, 0.255, 0.275);
uniform float motion = 1.0;

const float DEEP_M = 0.5;
// Half of the brick between two rooms.
const float RIB_M = 0.3;
const float LUMP_M = 0.8;

varying vec3 own;
varying vec3 at;
varying vec3 eye;

void vertex() {
	own = VERTEX;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

// How near a place is to the gap between two lumps (x, 0 in it), which lump it is on (y, 0 to 1), and the way out from its middle.
vec4 lump(vec2 p) {
	vec2 cell = floor(p);
	float near = 8.0;
	float next = 8.0;
	float which = 0.0;
	vec2 way = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = cell + vec2(float(i), float(j));
			vec2 off = p - o - vec2(world_grain(o), world_grain(o + 17.3));
			float d = length(off);
			if (d < near) {
				next = near;
				near = d;
				which = world_grain(o + 41.7);
				way = off;
			} else if (d < next) {
				next = d;
			}
		}
	}
	return vec4(next - near, which, way);
}

void fragment() {
	float t = TIME * motion;
	vec3 look = own - eye;
	vec2 slide = look.xz / max(-look.y, 0.22 * length(look));
	vec2 p = own.xz;
	float wall = 1.0;
	float feed = 0.0;
	float rib = 0.0;
	if (rooms.x > 0.0) {
		vec2 size = 2.0 * half_m / rooms;
		vec2 room = clamp(floor((p + half_m) / size), vec2(0.0), rooms - 1.0);
		vec2 low = room * size - half_m;
		vec2 high = low + size - RIB_M * (1.0 - step(rooms - 1.5, room));
		low += RIB_M * step(0.5, room);
		rib = 1.0 - step(low.x, p.x) * step(p.x, high.x) * step(low.y, p.y) * step(p.y, high.y);
		// Down past the bars the eye meets coal, or the brick of the wall before it.
		vec2 stop = mix(low, high, step(0.0, slide));
		vec2 far = abs(stop - p) / max(abs(slide) * DEEP_M, vec2(0.001));
		wall = min(min(far.x, far.y), 1.0);
		p += slide * DEEP_M * wall;
		float side = room.y + 0.5 < rooms.y * 0.5 + 0.1 ? -1.0 : 1.0;
		vec2 in_room = (p - (low + high) * 0.5) / (high - low);
		feed = in_room.y * side * 1.5 - 1.1 * in_room.x * in_room.x + 0.45 * (world_patch(p * 0.55) - 0.5);
	}
	float fresh = smoothstep(0.16, 0.46, feed);
	// The fire is awake here and asleep there, and it wanders.
	float breath = 0.6 * world_patch(at.xz * 0.24 + vec2(-t * 0.16, t * 0.21)) + 0.4 * world_patch(at.xz * 0.8 - t * 0.3);
	float awake = smoothstep(0.3, 0.68, breath + 0.35 * feed);
	vec2 q = p / LUMP_M;
	q += 0.35 * vec2(world_patch(q * 1.7), world_patch(q * 1.7 + 3.0));
	vec4 l = lump(q);
	// A broken lump: a flat top, and four or five flat flanks round it, each turned its own way.
	float round_it = atan(l.w, l.z) / TAU + l.y;
	float flanks = 4.0 + step(0.5, l.y);
	float flank = floor(fract(round_it) * flanks);
	float out_there = length(l.zw);
	float top = 1.0 - smoothstep(0.26, 0.38, out_there + 0.12 * (world_grain(vec2(flank, l.y * 97.0)) - 0.5));
	float turned = (flank + 0.5) / flanks * TAU - l.y * TAU;
	vec3 up = normalize(mix(vec3(cos(turned) * 1.2, 0.6, sin(turned) * 1.2), vec3(0.25 * (l.y - 0.5), 1.0, 0.2), top));
	float sky = 0.3 + 0.9 * clamp(dot(up, vec3(-0.42, 0.74, 0.52)), 0.0, 1.0);
	// Each lump has burnt so far: black still, glowing through, or gone grey on top with the glow left on its flanks.
	float heat = clamp(awake * 0.9 + 0.75 * (l.y - 0.5), 0.0, 1.0) * (1.0 - 0.85 * fresh);
	float skin = clamp(0.42 + 0.45 * top + 0.5 * (world_patch(q * 2.6) - 0.5) - 0.35 * heat, 0.0, 1.0) * (1.0 - fresh);
	vec3 lying = mix(cool * 1.6, grey * (0.8 + 0.7 * l.y), skin) * sky;
	float glow = smoothstep(0.35, 0.95, heat) * (1.0 - 0.8 * skin);
	// Between two lumps it is dark, and only where air comes up it is straw.
	float gap = 1.0 - smoothstep(0.02, mix(0.09, 0.16, l.y), l.x);
	float air = smoothstep(0.45, 0.85, awake) * smoothstep(0.42, 0.62, world_patch(p * 0.7 + 5.0)) * (1.0 - 0.6 * fresh);
	float rim = (1.0 - smoothstep(0.05, 0.30, l.x)) * smoothstep(0.3, 0.8, awake);
	vec3 seen = lying * (1.0 - 0.75 * gap) + hot * (0.62 * glow + 0.32 * rim * rim) * (0.75 + 0.4 * sky);
	seen = mix(seen, mix(cool * 0.6 + hot * 0.22 * awake, straw * 0.8, air), gap);
	// So far off that the lumps are finer than the picture, they are one glow with darker places.
	vec3 one = mix(lying, mix(hot, straw, 0.35 * air) * 0.6, mix(0.25, 0.7, awake) * mix(1.0, 0.5, fresh));
	seen = mix(seen, one, smoothstep(0.3, 1.0, length(fwidth(at.xz))));
	if (rooms.x > 0.0) {
		float deep = wall * DEEP_M;
		vec3 brick = vec3(0.17, 0.085, 0.055) * (0.7 + 0.5 * world_grain(floor(vec2((p.x + p.y) * 4.0, deep * 9.0))));
		brick *= 0.35 + 0.65 * step(0.12, fract(deep * 9.0));
		brick = brick * 0.6 + hot * 0.45 * pow(wall, 3.0) * mix(0.5, 1.0, awake);
		seen = mix(seen, brick, step(wall, 0.999));
		vec2 set = own.xz * 1.6;
		float joint = step(0.1, fract(set.x)) * step(0.1, fract(set.y));
		seen = mix(seen, vec3(0.105, 0.066, 0.056) * (0.75 + 0.5 * world_grain(floor(set))) * mix(0.5, 1.0, joint), rib);
		// Hard against the brick no air gets through.
		vec2 in_m = half_m - abs(own.xz);
		seen *= mix(0.55, 1.0, smoothstep(0.0, 0.5, min(in_m.x, in_m.y)));
		ALPHA = 1.0;
	} else {
		vec2 in_m = half_m - abs(own.xz);
		float soft = 0.5 + 1.6 * world_patch(at.xz * 0.5 + vec2(t * 0.3, -t * 0.2)) + 0.5 * world_patch(at.xz * 1.9 - t * 0.6);
		soft = min(soft, 0.45 * min(half_m.x, half_m.y));
		ALPHA = smoothstep(0.0, soft, min(in_m.x, in_m.y));
	}
	ALBEDO = seen;
}
