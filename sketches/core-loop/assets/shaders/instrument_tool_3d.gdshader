shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_test_disabled;
// One tool on the ball: a lit tube whose column of light says how much of it is there.
#include "res://assets/shaders/instrument_light.gdshaderinc"
uniform sampler2D body : filter_linear_mipmap;
uniform sampler2D glass : filter_linear_mipmap;
uniform sampler2D sign : filter_linear_mipmap;
// Where on its sheet the sign stands: corner and size, from 0 to 1.
uniform vec4 sign_part = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 phosphor = vec3(0.10, 1.0, 0.66);
uniform vec3 cold = vec3(0.012, 0.10, 0.075);
// Up to four uses in one tube: how much is in each, and whether it can be used.
uniform float parts = 1.0;
uniform vec4 levels = vec4(1.0);
uniform vec4 whole = vec4(1.0);
// How bright it burns, 0 for any tool that cannot be used now. The dash is told the same number.
uniform float burns = 1.0;
uniform float pulse = 0.0;
// 1 to 0 after a good blow gave it time back: the cold column burns for a moment.
uniform float given = 0.0;
uniform float there = 1.0;
// 1 while the world asks for this tool: the sign fills the tube and the column of light gives way to it.
uniform float called = 0.0;

void fragment() {
	vec4 c = lit(body, UV * 0.5, burns);
	vec2 p = vec2((UV.x - 0.5), (0.5 - UV.y) * 1.9);
	vec2 at = (p - vec2(0.0, mix(0.26, 0.04, called))) / mix(0.60, 0.80, called) + 0.5;
	vec4 mark = at == clamp(at, 0.0, 1.0) ? texture(sign, sign_part.xy + vec2(at.x, 1.0 - at.y) * sign_part.zw) : vec4(0.0);
	float wire = mark.a * mix(0.12, 1.0, max(mark.r, max(mark.g, mark.b)));
	float up = (p.y + 0.52) / 0.40;
	float across = (p.x + 0.22) / 0.44 * parts;
	int part = int(clamp(floor(across), 0.0, parts - 1.0));
	float gap = step(0.06 * parts, min(fract(across), 1.0 - fract(across)) * 2.0 + step(parts, 1.5));
	float bar = step(abs(p.x), 0.22) * step(0.0, up) * step(up, 1.0) * gap * (1.0 - called);
	float full = bar * step(up, levels[part]);
	// What refills climbs as a cold column.
	vec3 burn = phosphor * wire * mix(0.03, 2.2, burns) + phosphor * bar * 0.03;
	burn += full * mix(cold, phosphor * 1.8, max(whole[part], given));
	burn += phosphor * burns * (0.12 + pulse) * exp(-dot(p, p) * 5.0);
	vec3 screen = to_screen(c.rgb + lit(glass, UV * 0.5, 0.0).rgb);
	ALBEDO = to_light(screen) + burn;
	ALPHA = c.a * there;
}
