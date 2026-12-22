shader_type canvas_item;
// The launch take's comic swipe (launch_take.gd): a sand panel with amber speed lines that sweeps in
// from the bottom left and on out through the top right, ink on both edges, so the cut between the
// menu or camp and the dam happens under one continuous swipe. progress 0 to 1 covers, 1 to 2 uncovers.
uniform sampler2D destination : source_color, filter_linear;
uniform bool pictured = false;
uniform float progress = 0.0;
uniform float aspect = 1.7778;
uniform float spin = 0.0;
uniform float lines = 1.0;
uniform vec4 base : source_color = vec4(0.824, 0.773, 0.647, 1.0);
uniform vec4 streak : source_color = vec4(0.898, 0.627, 0.267, 1.0);
uniform vec4 ink : source_color = vec4(0.141, 0.165, 0.157, 1.0);
// How far past the screen each edge travels, so a full cover and a full reveal leave no sliver.
const float OVERSHOOT = 0.08;
const float EDGE = 0.012;

void fragment() {
	float d = (UV.x + 1.0 - UV.y) * 0.5;
	float front = clamp(progress, 0.0, 1.0) * (1.0 + 2.0 * OVERSHOOT + EDGE) - OVERSHOOT;
	float tail = clamp(progress - 1.0, 0.0, 1.0) * (1.0 + 2.0 * OVERSHOOT + EDGE) - OVERSHOOT;
	float covered = step(d, front) * step(tail, d);
	float edge = max(step(abs(d - front), EDGE) * step(0.001, front), step(abs(d - tail), EDGE) * step(0.001, tail));
	vec2 p = vec2((UV.x - 0.5) * aspect, UV.y - 0.5);
	float angle = atan(p.y, p.x) + spin;
	float ray = floor(angle * 9.0);
	float pick = fract(sin(ray * 91.37) * 437.58);
	float speed = step(0.62, pick) * smoothstep(0.12, 0.42, length(p)) * lines;
	vec4 fill = mix(base, streak, speed);
	if (pictured) {
		vec2 frame = vec2(min(1.0, aspect * 9.0 / 16.0), min(1.0, 16.0 / (9.0 * aspect)));
		float zoom = 1.0 - lines * (0.055 + 0.046 * sin(TIME * 1.4));
		vec2 uv = (UV - 0.5) * frame * zoom + 0.5;
		vec4 view = texture(destination, uv);
		float rim = smoothstep(0.28, 0.67, length(UV - 0.5));
		fill = mix(view, fill, rim * (0.12 + 0.48 * speed));
	}
	COLOR = mix(fill, ink, edge);
	COLOR.a = max(covered, edge);
}
