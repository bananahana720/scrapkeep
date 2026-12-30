shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, depth_test_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
instance uniform float opacity;
instance uniform vec4 bounce;
instance uniform bool water;
instance uniform vec4 spray; // Downstream tangent and scrape strength.
instance uniform vec2 swath; // Metres of recent contact and grain phase.
instance uniform float loft; // 0 at the ground, 1 from a high ball: a soft patch that lies over steps.
varying flat vec3 centre;
varying flat vec3 up;
varying flat float inverse_radius_sq;
varying flat vec3 behind;

void vertex() {
	centre = MODELVIEW_MATRIX[3].xyz;
	up = MODELVIEW_MATRIX[1].xyz;
	vec3 radius = MODELVIEW_MATRIX[0].xyz;
	inverse_radius_sq = 1.0 / dot(radius, radius);
	behind = mat3(VIEW_MATRIX) * spray.xyz;
	VERTEX.y *= 1.0 + 4.5 * loft;
	if (spray.w > 0.0) {
		// Turn just the projection box. Keep the contact patch round and
		// extend only its trailing face to contain the low sand spray.
		float r = length(radius);
		MODELVIEW_MATRIX = mat4(vec4(cross(up, behind) * r, 0.0), vec4(up, 0.0),
			vec4(behind * r, 0.0), vec4(centre, 1.0));
		VERTEX.z = VERTEX.z > 0.0 ? max(1.0, swath.x / r) : VERTEX.z;
		VERTEX.y *= 1.65;
	}
}

void fragment() {
	// Shade the visible ground in the contact box, including ridges between triangles.
	float z = texture(scene_depth, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = z * 2.0 - 1.0;
#endif
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 ground = hit.xyz / max(0.00001, hit.w);
	if (water) {
		float level = dot(centre, up) / min(-0.00001, dot(ground, up));
		if (level <= 0.0 || level > 1.002) {
			discard;
		}
		ground *= level;
	}
	vec3 gap = ground - centre;
	float height = dot(gap, up);
	float r2 = (dot(gap, gap) - height * height) * inverse_radius_sq;
	vec3 shade = vec3(0.004, 0.002, 0.002) + bounce.rgb * (water ? 0.12 : 0.014);
	// On dry ground the contact patch is a neutral dark: it keeps the brightness
	// the ground bounces into it and none of the colour.
	if (!water) {
		shade = vec3(dot(shade, vec3(0.2126, 0.7152, 0.0722)));
	}
	float height_mask = 1.0 - smoothstep(mix(0.08, 0.9, loft), mix(0.30, 1.6, loft), abs(height));
	// Crisp dark grounded shadow core anchors weight directly under the shell, like a
	// physical marble pressing into the track, with a tight soft penumbra around it.
	float core = opacity * (1.0 - smoothstep(0.30, 0.68, r2)) * height_mask;
	float penumbra = opacity * 0.72 * (1.0 - smoothstep(0.55, 1.04, r2)) * height_mask;
	float contact = mix(max(core, penumbra), opacity * (1.0 - smoothstep(0.0, 1.0, r2)) * height_mask, loft);
	if (spray.w > 0.0) {
		float s = dot(gap, behind);
		float across = dot(gap, cross(up, behind));
		float age = clamp(s / max(swath.x, 0.01), 0.0, 1.0);
		// Carry the grain with the ground. The core leaves the foot in one
		// piece, opens into two curls and dissolves into the airborne grains.
		// Broad lumps from far down the picture's chain, never the hard cells of its top level.
		float grain = texture(erosion, vec2(across * 0.71, swath.y - s * 0.25), 4.0).r;
		float width = 0.18 + age * (0.62 + 0.34 * grain);
		float side = abs(across + age * (grain - 0.5) * 0.34) / width;
		float veil = 1.0 - smoothstep(0.10, 1.0, side);
		float curl = 1.0 - smoothstep(0.04, 0.42, abs(side - 0.68));
		float fade = smoothstep(0.08, 0.44, s) * (1.0 - smoothstep(0.32, 1.0, age));
		fade *= 1.0 - smoothstep(0.14, 0.48, abs(height));
		float dust = (veil + curl * 0.48) * mix(0.72, grain, age) * fade * spray.w * 0.3;
		// Keep the dark contact shadow crisp underneath without cutting a gap in the plume.
		dust *= 1.0 - 0.94 * core;
		float alpha = dust + contact * (1.0 - dust);
		shade = mix(shade, bounce.rgb * 0.55, dust / max(0.001, alpha));
		contact = alpha;
	}
	ALBEDO = shade;
	ALPHA = contact;
}
