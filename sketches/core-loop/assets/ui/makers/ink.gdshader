shader_type canvas_item;

// Ink that did not take everywhere. `wear` is how much is missing; a `tone` with alpha prints a whole
// picture in that one ink, its lights left to the paper.
uniform float wear : hint_range(0.0, 1.0) = 0.3;
// The printed block in canvas pixels; zero leaves the edge alone.
uniform vec2 block = vec2(0.0);
uniform vec4 tone : source_color = vec4(0.0);
varying vec2 at;

void vertex() {
	at = VERTEX;
}

float hash(vec2 cell) {
	vec2 p = fract(cell * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float patchy(vec2 p) {
	vec2 i = floor(p);
	vec2 j = floor(i + 1.5);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(vec2(j.x, i.y)), f.x), mix(hash(vec2(i.x, j.y)), hash(j), f.x), f.y);
}

void fragment() {
	float grain = patchy(at * 0.11) * 0.55 + patchy(at * 0.42) * 0.30 + patchy(at * 1.3) * 0.15;
	float took = smoothstep(wear - 0.16, wear + 0.10, grain);
	if (tone.a > 0.0) {
		float light = dot(COLOR.rgb, vec3(0.30, 0.59, 0.11));
		// The block's edge never prints straight.
		if (block.x > 0.0) {
			vec2 rim = min(at, block - at);
			took *= smoothstep(0.0, 3.0, min(rim.x, rim.y) - patchy(at * 0.23) * 11.0 + 2.0);
		}
		COLOR = vec4(tone.rgb, COLOR.a * (1.0 - smoothstep(0.10, 0.82, light)) * tone.a);
	}
	COLOR.a *= took;
}
