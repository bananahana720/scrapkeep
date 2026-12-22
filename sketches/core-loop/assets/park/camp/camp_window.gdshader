shader_type spatial;
render_mode unshaded, shadows_disabled;

// The lit window of the old wagon: a small room traced behind one flat pane, so that it moves behind the
// frame as you roll by. An oil lamp hangs in it, a shelf runs along its back wall, a curtain is half drawn.
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"
// Width and height of the pane, and the depth of the room, in metres.
uniform vec3 room = vec3(1.8, 1.24, 2.6);
uniform float strength = 1.0;

varying vec3 at;
varying vec3 eye;

void vertex() {
	at = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float inside(vec2 p, vec2 low, vec2 high, float soft) {
	vec2 a = smoothstep(low - soft, low + soft, p) * smoothstep(high + soft, high - soft, p);
	return a.x * a.y;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 way = normalize(at - eye);
	// The room is wider and higher than its window.
	vec3 half_room = vec3(room.x * 0.95, room.y * 0.95, room.z);
	vec3 side = (sign(way) * half_room - at) / (way + vec3(1e-5));
	float deep = min(min(side.x, side.y), (-room.z - at.z) / min(way.z, -1e-4));
	vec3 hit = at + way * deep;
	const vec3 LAMP = vec3(0.34, 0.26, -1.0);
	vec3 to = LAMP - hit;
	float light = 1.0 / (0.35 + dot(to, to) * 1.5);
	bool back = hit.z < -room.z + 0.02;
	float board = back ? hit.x : hit.z;
	vec3 wood = mix(vec3(0.36, 0.19, 0.09), vec3(0.62, 0.36, 0.17), world_grain(vec2(floor(board * 5.5), 4.0)));
	wood *= 0.65 + 0.35 * smoothstep(0.0, 0.06, abs(fract(board * 5.5) - 0.5) * 2.0 - 0.04);
	if (back) {
		// A shelf with tins and a coat on its nail.
		float tin = floor(hit.x * 6.0);
		float high = 0.10 + 0.16 * world_grain(vec2(tin, 9.0));
		float tins = step(0.12, fract(hit.x * 6.0)) * inside(hit.xy, vec2(-1.2, 0.02), vec2(0.6, 0.02 + high), 0.008);
		wood *= 1.0 - 0.75 * max(inside(hit.xy, vec2(-1.3, -0.04), vec2(0.7, 0.02), 0.008), tins);
		wood *= 1.0 - 0.8 * inside(hit.xy + vec2(0.06 * hit.y, 0.0), vec2(0.86, -0.8), vec2(1.22, 0.30), 0.03);
	}
	vec3 seen = wood * vec3(1.0, 0.62, 0.30) * light * 2.1;
	// The lamp itself, and the bloom around it on dusty glass.
	vec3 closest = at + way * max(dot(LAMP - at, way), 0.0) - LAMP;
	float off = length(closest * vec3(1.0, 0.7, 1.0));
	float flicker = 0.96 + 0.04 * sin(TIME * 7.0) * sin(TIME * 3.1);
	seen += vec3(1.0, 0.60, 0.22) * (3.2 * smoothstep(0.085, 0.05, off) + 0.30 * exp(-off * 5.0)) * flicker;
	// A curtain just behind the glass, lit through from the lamp.
	vec2 cloth_at = at.xy + way.xy / max(-way.z, 0.15) * 0.08;
	float hem = -room.x * 0.5 + 0.40 + 0.05 * sin(cloth_at.y * 5.0);
	float cloth = smoothstep(hem + 0.015, hem - 0.015, cloth_at.x);
	float fold = 0.55 + 0.45 * sin(cloth_at.x * 58.0 + 1.5 * sin(cloth_at.y * 3.0));
	seen = mix(seen, vec3(0.50, 0.20, 0.09) * (0.35 + 0.55 * fold), cloth);
	// Years of dust in the corners of every pane.
	vec2 pane = abs(fract(at.xy / room.xy * 2.0) - 0.5) * 2.0;
	float dust = smoothstep(0.62, 1.1, max(pane.x, pane.y) + 0.35 * (world_patch(at.xy * 7.0) - 0.4));
	seen = mix(seen, vec3(0.42, 0.21, 0.10) * 0.55, dust * 0.7);
	ALBEDO = seen * strength;
}
