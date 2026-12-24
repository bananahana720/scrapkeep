shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

// The player's own marks on the ground: thin lines that whatever stands in front hides, and that never touch the ball.

// How far a line is pulled towards the lens in depth only, so a bump of the ground does not swallow it.
uniform float pull = 0.5;
uniform vec3 ball = vec3(0.0);
// The ball with its tools and its pilot. 0 draws everywhere.
uniform float hull = 0.0;
// What lies behind the ball is cut only this close to it. Its tools hide the rest themselves.
uniform float behind = 0.0;
// Gone nearer to the lens than x, whole from y on.
uniform vec2 lens = vec2(0.0);

varying vec3 at;

void vertex() {
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(seen, 1.0);
	float deep = length(seen);
	// Beside the ball a line is not pulled, or it would come out in front of the tools it lies behind.
	float drawn = pull * (behind < hull ? smoothstep(hull, hull + 1.5, distance(at, ball)) : 1.0);
	vec4 nearer = PROJECTION_MATRIX * vec4(seen * (1.0 - min(drawn, deep * 0.5) / max(deep, 0.001)), 1.0);
	if (POSITION.w > 0.0 && nearer.w > 0.0) {
		POSITION.z = nearer.z / nearer.w * POSITION.w;
	}
}

void fragment() {
	vec3 sight = at - CAMERA_POSITION_WORLD;
	vec3 way = normalize(sight);
	vec3 to_ball = ball - CAMERA_POSITION_WORLD;
	float along = dot(to_ball, way);
	float room = length(sight) > along ? behind : hull;
	if (hull > 0.0 && (along > 0.0 && length(to_ball - way * along) < room || length(at - ball) < hull)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * (lens.y > 0.0 ? smoothstep(lens.x, lens.y, length(sight)) : 1.0);
}
