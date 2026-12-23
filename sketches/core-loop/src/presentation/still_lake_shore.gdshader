shader_type spatial;
render_mode unshaded, cull_disabled;

// Posts and stones at the edge of the still lake, lit by the one lamp that hangs over them. CUSTOM0 is where it hangs.
uniform float level = 0.0;
uniform vec3 flame : source_color = vec3(1.0, 0.62, 0.30);
uniform float burn = 0.75;
// The trace of light the cave leaves on a side turned away from its lamp, so that it still reads as wood.
uniform vec3 cave = vec3(0.030, 0.023, 0.017);
varying vec3 place;
varying flat vec3 lamp;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lamp = CUSTOM0.xyz;
}

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 far = vec4(0.0, 1.0, 57.0, 58.0);
	vec4 low = fract(sin(dot(i, vec3(1.0, 57.0, 113.0)) + far) * 43758.5);
	vec4 high = fract(sin(dot(i, vec3(1.0, 57.0, 113.0)) + 113.0 + far) * 43758.5);
	vec4 mid = mix(low, high, f.z);
	return mix(mix(mid.x, mid.y, f.x), mix(mid.z, mid.w, f.x), f.y);
}

void fragment() {
	// The mirror looks up from below, so what stands under the surface must not hang in its picture.
	if (place.y < level - 0.03) {
		discard;
	}
	vec3 up = normalize(cross(dFdy(place), dFdx(place)));
	vec3 eye = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	up *= sign(dot(up, eye - place));
	vec3 way = lamp - place;
	float far = length(way);
	float lit = max(dot(up, way / far) * 0.85 + 0.15, 0.0) / (0.25 + far * far);
	float rough = 0.55 + 0.6 * grain(place * 7.0) * grain(place * 23.0 + 4.0) + 0.2 * grain(place * 2.3);
	// Wet and dark just above the water.
	float dry = mix(0.35, 1.0, smoothstep(0.02, 0.22, place.y - level));
	ALBEDO = COLOR.rgb * rough * dry * (flame * lit * burn + cave * (0.8 + 0.2 * up.y));
}
