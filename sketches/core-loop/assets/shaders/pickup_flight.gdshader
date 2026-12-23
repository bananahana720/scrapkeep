shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, shadows_disabled;

// Each entry holds a world-space offset from the ball and the elapsed seconds.
uniform vec4 flights[5];
uniform vec2 fans[5]; // Horizontal and vertical spread from the wreck.
uniform float delays[5]; // Offset a second stream between catches in the first.
uniform vec4 timing; // Throw, return, launch interval and catch interval.
uniform float ball_radius;
uniform vec2 finish; // Metal opacity and scale.

varying flat float cog_metal;

vec2 turn(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec3 flight_point(float t, float hang, vec3 start, vec3 arc, vec3 end) {
	float rise = min(t / hang, 1.0);
	float pull = clamp((t - hang) / timing.y, 0.0, 1.0);
	vec3 crest = start + arc * (rise * (2.0 - rise));
	// Out over each shoulder and back.
	float bow = 4.0 * pull * (1.0 - pull);
	crest.xy += vec2(arc.x * 0.34, 0.85 - 0.18 * abs(arc.x)) * bow;
	return mix(crest, end, pull * (0.32 + 0.68 * pull));
}

#include "res://assets/shaders/horde_effects.gdshaderinc"

void vertex() {
	vec4 flight = flights[int(INSTANCE_CUSTOM.y)];
	float rank = INSTANCE_CUSTOM.z;
	float side = INSTANCE_CUSTOM.w;
	float cog = mod(rank, 2.0);
	float age = max(0.0, flight.w - rank * timing.z);
	float hang = timing.x + rank * (timing.w - timing.z) + delays[int(INSTANCE_CUSTOM.y)];
	mat3 facing = mat3(MODEL_MATRIX);
	// The batch follows the shown centre even when there are no enemies.
	horde_ball_view = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	// Catch the metal on the upper shoulders. Leave the pilot's eyes and the hook
	// sight clear even as the camera pitches.
	vec2 shoulder = vec2(side < 0.0 ? -1.0 : 1.0, 1.0 - 0.45 * abs(side));
	vec3 end = vec3(normalize(shoulder) * 1.54, 0.08) * ball_radius;
	vec3 start = transpose(facing) * flight.xyz;
	vec2 fan = fans[int(INSTANCE_CUSTOM.y)];
	float spread = abs(side);
	// Alternate high and low crests. The spread varies by wreck so successive
	// handfuls don't stack at the top.
	float outboard = sign(side) * (1.85 + 4.95 * spread) * fan.x;
	float lift = 2.65 + 0.55 * cog + 1.35 * sin(11.0 * spread + 0.25 * rank + 0.65);
	vec3 arc = vec3(outboard - start.x * 0.65, lift * fan.y, (spread - 0.5) * 2.2);
	float pull = clamp((age - hang) / timing.y, 0.0, 1.0);
	vec3 at = facing * flight_point(min(age, hang + timing.y), hang, start, arc, end);
	float depth = -(horde_ball_view + mat3(VIEW_MATRIX) * at).z;
	float size = smoothstep(0.5, 5.0, depth);
	float spin = side * 4.7 + rank * 2.4 + age * (4.6 + cog * 2.0);
	vec3 stamp = VERTEX;
	vec3 face = NORMAL;
	stamp.xy = turn(stamp.xy, spin);
	face.xy = turn(face.xy, spin);
	stamp.yz = turn(stamp.yz, 0.30 * cos(spin));
	face.yz = turn(face.yz, 0.30 * cos(spin));
	stamp.xz = turn(stamp.xz, -0.76 * sin(spin * 1.65));
	face.xz = turn(face.xz, -0.76 * sin(spin * 1.65));
	float radius = (0.17 + cog * 0.03) * finish.y * smoothstep(0.0, 0.10, age) * (1.0 - 0.62 * pow(pull, 6.0));
	VERTEX = transpose(facing) * at + stamp * radius * size;
	NORMAL = face;
	cog_metal = cog;
}

void fragment() {
	float worn = clamp(UV2.x, 0.0, 1.0);
	vec3 steel = mix(vec3(0.13, 0.135, 0.14), vec3(0.46, 0.45, 0.43), worn * worn);
	vec3 brass = mix(vec3(0.20, 0.12, 0.030), vec3(0.60, 0.42, 0.13), worn);
	ALBEDO = mix(steel, brass, cog_metal);
	METALLIC = 0.65;
	ROUGHNESS = mix(0.55, 0.34, worn);
	float lens = smoothstep(1.35, 4.2, -VERTEX.z);
	ALPHA = finish.x * lens * rim_coverage(VERTEX, horde_ball_view, ball_radius * 1.10);
}
