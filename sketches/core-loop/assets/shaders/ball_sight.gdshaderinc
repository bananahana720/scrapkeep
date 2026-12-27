// The ball stays in view: armour opens in front of it, flying scrap opens around it.
global uniform vec4 horde_sight_ball;
global uniform bool horde_clear_effects;
uniform vec2 lens_fade = vec2(2.75, 4.5);
uniform bool loose_scrap = false;
// How much stays of a machine that goes near the lens, and whether it is about to strike.
instance uniform vec2 near_kept : instance_index(8) = vec2(1.0, 0.0);

// p and look are in view space, kept is near_kept and edge is 1 on what stays lit while it is about to strike. True where the pixel must be left out.
bool sight_open(vec3 p, vec3 look, vec3 ball, vec2 pixel, vec2 kept, float edge) {
	float coverage = max(smoothstep(lens_fade.x, lens_fade.y, length(p)) * kept.x, kept.y * edge);
	bool occludes = loose_scrap ? horde_clear_effects : p.z > ball.z;
	if (horde_sight_ball.w > 0.0 && occludes) {
		vec3 offset = p - ball;
		vec3 across = offset - look * dot(offset, look);
		float radius_sq = horde_sight_ball.w * horde_sight_ball.w;
		coverage = min(coverage, smoothstep(radius_sq, 2.25 * radius_sq, dot(across, across)));
	}
	return coverage < 1.0 && coverage <= fract(52.982 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}
