shader_type spatial;
render_mode unshaded, cull_front, blend_add, depth_draw_never, depth_test_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float soft_near_m = 0.0;
uniform sampler2D grit : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cracks : hint_normal, filter_linear_mipmap, repeat_enable;
varying flat vec4 tint;
varying flat vec3 centre;
varying flat float inverse_reach_squared;

void vertex() {
	centre = MODEL_MATRIX[3].xyz;
	tint = INSTANCE_CUSTOM;
	tint.a *= 1.0 - smoothstep(215.0, 245.0, distance(centre, CAMERA_POSITION_WORLD));
	if (tint.a == 0.0) {
		VERTEX = vec3(0.0);
	} else if (MODEL_MATRIX[0].y == 0.0 && MODEL_MATRIX[2].y == 0.0) {
		// Upright hoods only illuminate surfaces below them. Keep the whole
		// shell for the headlight when its carriage pitches with the track.
		VERTEX.y = min(0.0, VERTEX.y);
	}
	vec3 radius = MODEL_MATRIX[0].xyz;
	inverse_reach_squared = 1.0 / dot(radius, radius);
}

void fragment() {
	float z = texture(scene_depth, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(v.xyz / max(.00001, v.w), 1.0)).xyz;
	vec3 delta = centre - world;
	float range2 = dot(delta, delta) * inverse_reach_squared;
	vec3 slope = normalize(cross(dFdx(world), dFdy(world)));
	if (range2 > 1.0 || delta.y <= 0.0) {
		discard;
	}
	// Match the pit's 10 m cinder layer and its half-tile origin.
	vec2 uv = world.xz * .1 + .5;
	vec3 diffuse = texture(grit, uv).rgb;
	vec2 relief = texture(cracks, uv).rg * 2.0 - 1.0;
	vec3 n = normalize(slope * sign(slope.y) + vec3(relief.x, 0.0, -relief.y) * 1.25);
	float fall = 1.0 - range2 * range2;
	// Dust scatters light onto the bank between the directly lit facets.
	float floor_weight = .12 + .88 * smoothstep(.02, .87, abs(slope.y));
	float weight = mix(delta.y * .61, max(dot(n, delta), 0.0), .66) / max(30.0, dot(delta, delta));
	ALBEDO = tint.rgb * tint.w * diffuse * weight;
	// A broad pool is bounce on the ground. Keep it off the pilot and the near face of a wall.
	float d2 = dot(v.xyz, v.xyz);
	float near = soft_near_m * v.w;
	float deep = d2 / max(d2 + near * near, .000001);
	ALPHA = deep * floor_weight * fall * fall * smoothstep(0.0, 2.5, delta.y);
}
