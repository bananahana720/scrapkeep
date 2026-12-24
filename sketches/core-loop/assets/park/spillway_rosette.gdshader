shader_type spatial;
render_mode cull_disabled;

// The reeds and vines the Spillway's banks are modelled with, as they stand in December:
// dry straw, no light of their own. The same models carry succulent pads and ground mats,
// which nothing here grows; they are not drawn.
#include "res://assets/shaders/plant_lens.gdshaderinc"

global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 point;

void vertex() {
	if (COLOR.a < 0.5 || UV.x > 1.5) {
		VERTEX = vec3(0.0);
	} else {
		point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float gust = TIME * water_flow_scale * 2.2 + point.x * 0.56 + point.z * 0.33;
		VERTEX.xz += UV.y * UV.y * vec2(0.089 * sin(gust), 0.056 * cos(gust * 1.57));
	}
}

void fragment() {
	if (plant_in_the_way(VERTEX, VIEW_MATRIX, FRAGCOORD.xy, IN_SHADOW_PASS)) {
		discard;
	}
	vec3 speckle = texture(erosion, vec2(point.x + 0.8 * point.z, point.y + 0.23 * point.z) * 0.65).rgb;
	float tone = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
	// Dead brown at the root, bleached toward the tip.
	vec3 straw = mix(vec3(0.11, 0.072, 0.038), vec3(0.36, 0.27, 0.13), UV.y) * (0.7 + 0.8 * tone) * (0.55 + 0.9 * speckle.g);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = straw;
	BACKLIGHT = straw * 0.5;
	ROUGHNESS = 0.92;
	SPECULAR = 0.05;
}
