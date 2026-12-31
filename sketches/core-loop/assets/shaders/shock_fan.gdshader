shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

// The front of a pulse that runs out over the ground: a thin torn lip, current crackling back from it, and air that
// thins out behind. UV.x runs along the front from side to side, UV.y from the tail (0) to the lip (1).
uniform vec4 tint : source_color = vec4(1.0);
uniform float age = 0.0;
uniform float white = 1.0;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

float jag(float x) {
	return mix(hash(floor(x)), hash(floor(x) + 1.0), fract(x)) - 0.5;
}

void fragment() {
	float stroke = floor(age * 4.0) * 17.0;
	float lip_at = 0.90 + 0.10 * jag(UV.x * 22.0) + 0.05 * jag(UV.x * 61.0 + stroke);
	float off = abs(UV.y - lip_at);
	float lip = 1.0 - smoothstep(0.012, 0.035, off);
	float sheath = pow(max(0.0, 1.0 - off / 0.16), 1.5);
	// Forks leave the lip at its corners and die on the way back.
	float lane = UV.x * 13.0 + 0.9 * jag(UV.y * 9.0 + stroke) + 0.4 * jag(UV.y * 23.0);
	float own = hash(floor(lane) + stroke);
	float reach = mix(0.15, 0.75, own * own);
	float back = (lip_at - UV.y) / reach;
	float fork = (1.0 - smoothstep(0.02, 0.09, abs(fract(lane) - 0.5))) * step(0.0, back) * max(0.0, 1.0 - back);
	float air = smoothstep(0.0, lip_at, UV.y) * step(UV.y, lip_at);
	float ends = smoothstep(0.0, 0.10, UV.x) * smoothstep(0.0, 0.10, 1.0 - UV.x);
	float hot = max(lip, fork * 0.8);
	ALBEDO = mix(tint.rgb * 1.2, tint.rgb * 0.6 + vec3(1.2), hot * 0.85 * white);
	ALPHA = tint.a * ends * (1.0 - age * age) * max(max(hot, sheath * 0.55), air * air * 0.22);
}
