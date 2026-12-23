shader_type canvas_item;
render_mode unshaded;

// The picture of the last hit. What did it keeps its colours; everything else turns dark and nearly grey.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
// What did it, seen alone through the same lens. Or the ball, where it lies on the ground that did it.
uniform sampler2D cut : repeat_disable, filter_linear, hint_default_transparent;
uniform bool cut_steps_back = false;
uniform float on = 0.0;
uniform float grey = 0.8;
uniform float dark = 0.4;
// A place on the ground that did it: its middle from the lens, and how far it goes. 0 for none.
uniform vec3 spot = vec3(0.0);
uniform float reach = 0.0;
uniform mat3 lens = mat3(1.0);
uniform vec2 opening = vec2(1.0);

float on_the_spot(vec2 uv) {
	vec3 ray = lens * vec3((uv.x * 2.0 - 1.0) * opening.x, (1.0 - uv.y * 2.0) * opening.y, -1.0);
	float way = spot.y / (abs(ray.y) < 0.0001 ? 0.0001 : ray.y);
	return way > 0.0 ? 1.0 - smoothstep(reach, reach * 1.05, length(ray.xz * way - spot.xz)) : 0.0;
}

void fragment() {
	vec3 was = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec3 back = mix(was, vec3(dot(was, vec3(0.299, 0.587, 0.114))), grey) * dark;
	// A see-through viewport hands out colours already multiplied by their share.
	vec4 own = texture(cut, SCREEN_UV);
	vec3 shown = cut_steps_back ? back : back * (1.0 - own.a) + own.rgb;
	if (reach > 0.0) {
		shown = mix(shown, was, on_the_spot(SCREEN_UV) * (cut_steps_back ? 1.0 - own.a : 1.0));
	}
	COLOR = vec4(mix(was, shown, on), 1.0);
}
