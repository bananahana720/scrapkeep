shader_type spatial;
// The front skin of the big drum. It gives way where it is struck and swings until it is still. Cream: you can use it.
render_mode cull_disabled, diffuse_burley;
#include "res://assets/shaders/world_patch.gdshaderinc"

// How far the middle stands out, in metres. Below 0 it is pushed in.
uniform float bulge = 0.0;
// Where it was struck, on a disc of radius 1. The rim never moves.
uniform vec2 struck = vec2(0.0);
// 1 while a jump still takes the throw.
uniform float ready = 0.0;

varying vec2 spot;

// Straight from the rim to the place struck, with a round tip as wide as the ball.
float give(vec2 at) {
	vec2 way = at - struck;
	float far = length(way) + 0.0001;
	way /= far;
	float side = dot(struck, way);
	float rim = -side + sqrt(max(side * side + 1.0 - dot(struck, struck), 0.0001));
	return 1.0 - min(sqrt(far * far + 0.05) - 0.2236, rim) / rim;
}

void vertex() {
	spot = UV;
	float here = give(UV);
	VERTEX.z += bulge * here;
	NORMAL = normalize(vec3((here - give(UV + vec2(0.05, 0.0))) * bulge / 0.05, (here - give(UV + vec2(0.0, 0.05))) * bulge / 0.05, 1.0));
}

void fragment() {
	float out_there = length(spot);
	float hide = 0.6 * world_patch(spot * 5.0) + 0.4 * world_patch(spot * 17.0);
	vec3 tone = mix(vec3(0.82, 0.73, 0.57), vec3(0.94, 0.88, 0.75), hide);
	// Worn pale and smooth where it is struck, dark with years at the edge.
	tone = mix(tone, vec3(0.97, 0.93, 0.84), 0.6 * (1.0 - smoothstep(0.0, 0.45, out_there)));
	tone *= mix(1.0, 0.55, smoothstep(0.78, 1.0, out_there));
	// The band that is painted round the place to strike.
	float band = smoothstep(0.50, 0.52, out_there) * (1.0 - smoothstep(0.60, 0.62, out_there));
	tone = mix(tone, vec3(0.12, 0.14, 0.17), band * (0.75 + 0.25 * hide));
	ALBEDO = tone;
	EMISSION = vec3(0.95, 0.90, 0.78) * ready * (0.35 + 0.65 * band);
	ROUGHNESS = 0.72;
	// The sun shines through a skin.
	BACKLIGHT = tone * 0.55;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
