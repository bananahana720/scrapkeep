shader_type spatial;
render_mode cull_disabled;

// The round shell a pilot rolls in: enamel on pressed steel with the pilot's own bands, open toward the eye.
// The opening has a rolled steel rim; behind the pilot one looks at the lit inside of the far half.
// It takes the place of actor_ball_cutaway on the same surfaces and reads the same parameters.
#include "res://assets/shaders/character_surface.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 lift : source_color = vec4(1.0);
uniform vec4 paint_tint : source_color = vec4(1.0);
uniform vec4 roll_panel : source_color = vec4(0.0);
uniform vec3 enamel = vec3(1.0);
uniform float enamel_take = 0.0;
uniform float paint_take = 0.0;
uniform float metal = 0.0;
uniform float rough = 0.8;
uniform bool vertex_tint = false;
uniform bool inside = false;
uniform vec3 centre_local = vec3(0.0);

uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 dust : source_color = vec4(0.62, 0.43, 0.29, 0.10);
// The cabin lamps under the crown. They stay up there while the shell turns.
uniform float lamp_height = 0.80;
uniform vec3 lamp = vec3(0.0);
// A hard landing: the way out of the ground and how hard. A boost: how fresh. The dynamo feeds the lamps, so both show in the light.
uniform vec4 landing = vec4(0.0, 1.0, 0.0, 0.0);
uniform float boost = 0.0;
// What a pilot paints on, so that everybody sees the ball roll: three stripes of unequal width on a pale ground.
uniform vec3 ground : source_color = vec3(0.98, 0.91, 0.74);
uniform vec3 stripe : source_color = vec3(0.16, 0.52, 0.52);
uniform vec3 steel : source_color = vec3(0.075, 0.105, 0.135);
// Light of its own, so that the paint also stands off concrete in the shade.
uniform float lift_in_shade = 0.14;

const float SHELL_OUT = 0.965;
const vec3 BARE = vec3(0.43, 0.385, 0.33);
// The tone the paint leans to behind the pilot: darker than fur and white, lighter than the ears.
const vec3 BEHIND = vec3(0.13, 0.19, 0.20);

// x the broad stripe, y the two dark ones, z the rivets beside the broad one. No two stripes are alike or share an axis,
// so no turn of the ball looks like another.
vec3 bands(vec3 way) {
	const vec3 AXLE = vec3(-0.3205, 0.9213, -0.2203);
	float along = dot(way, AXLE);
	float broad = abs(along) - 0.240;
	float middling = abs(dot(way, vec3(0.8729, 0.3786, 0.3076)) - 0.30) - 0.185;
	float narrow = abs(dot(way, vec3(-0.4505, 0.3003, -0.8408)) + 0.42) - 0.075;
	vec3 soft = max(fwidth(vec3(broad, middling, narrow)) * 1.4, vec3(0.010));
	vec3 on = 1.0 - smoothstep(vec3(0.0), soft, vec3(broad, middling, narrow));
	vec3 side_a = normalize(cross(AXLE, vec3(0.0, 0.0, 1.0)));
	float round_it = atan(dot(way, cross(AXLE, side_a)), dot(way, side_a));
	float rivet = length(vec2(abs(along) - 0.287, sin(round_it * 11.0) / 11.0));
	return vec3(on.x, max(on.y, on.z), 1.0 - smoothstep(0.014, 0.020, rivet));
}

varying vec3 at;
varying vec3 facing;
varying vec3 from_middle;
varying vec3 world_normal;
varying flat vec3 eye_way;
varying flat vec3 light_way;

void vertex() {
	at = VERTEX - centre_local;
	facing = NORMAL;
	vec3 middle = (MODEL_MATRIX * vec4(centre_local, 1.0)).xyz;
	// The length comes from the shell itself: whatever bends or swells the node, the opening keeps its share of the ball.
	from_middle = normalize((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - middle) * length(at);
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	eye_way = normalize(CAMERA_POSITION_WORLD - middle);
	light_way = INV_VIEW_MATRIX[2].xyz;
}

void fragment() {
	if (!FRONT_FACING && !inside) {
		discard;
	}
	if (IN_SHADOW_PASS) {
		// Daylight falls through the opening onto the pilot, wherever the sun stands.
		if (dot(from_middle, light_way) > 0.0) {
			discard;
		}
	} else {
		float open = chr_facing(from_middle, eye_way, SHELL_OUT);
		if (open > CHR_OPENING) {
			discard;
		}
		// Whatever can be seen of the shell wears the paint of its near side, also the far wall behind the pilot.
		// So one pattern runs from edge to edge over the whole ball, in one direction, and the pilot stands before it.
		bool wall_side = !FRONT_FACING || dot(normalize(facing), normalize(at)) < -0.3;
		vec3 on = at;
		vec3 out_way = world_normal;
		if (wall_side) {
			vec3 here = mat3(MODEL_MATRIX) * at;
			vec3 ray = normalize((MODEL_MATRIX * vec4(at + centre_local, 1.0)).xyz - CAMERA_POSITION_WORLD);
			float size = length(MODEL_MATRIX[0].xyz);
			float back = dot(here, ray);
			vec3 near_side = here - ray * (back + sqrt(max(0.0, back * back - dot(here, here) + SHELL_OUT * SHELL_OUT * size * size)));
			on = near_side * mat3(MODEL_MATRIX) / (size * size);
			out_way = normalize(near_side);
			NORMAL = normalize((VIEW_MATRIX * vec4(out_way, 0.0)).xyz);
		}
		vec3 w = pow(abs(normalize(on)), vec3(5.0));
		w /= w.x + w.y + w.z;
		vec3 p = on * 1.15;
		vec3 d = texture(detail, p.zy).rgb * w.x + texture(detail, p.xz + 0.37).rgb * w.y + texture(detail, p.xy + 0.71).rgb * w.z;
		vec2 bump = (texture(detail_normal, p.zy).rg * w.x + texture(detail_normal, p.xz + 0.37).rg * w.y + texture(detail_normal, p.xy + 0.71).rg * w.z) * 2.0 - 1.0;
		vec3 side = normalize(cross(NORMAL, vec3(0.0, 1.0, 0.13)));
		vec3 up = cross(NORMAL, side);
		vec3 band = bands(normalize(on));
		vec3 coat = tint.rgb;
		if (vertex_tint) {
			float takes = step(0.05, COLOR.a);
			coat *= mix(mix(COLOR.rgb, enamel, enamel_take * takes) * lift.rgb, paint_tint.rgb, paint_take * takes);
		}
		float bright = clamp(metal * 1.4, 0.0, 1.0);
		float dark = 0.0;
		float lifted = 0.0;
		if (roll_panel.a > 0.0 || wall_side) {
			coat = mix(ground, stripe, band.x);
			coat = mix(coat, steel, max(band.y, band.z));
			dark = max(band.y, band.z);
			bright = 0.0;
			lifted = lift_in_shade;
		}
		float rubbed = smoothstep(0.70, 0.86, d.g * 0.75 + d.b * 0.35);
		vec3 c = coat * (0.86 + 0.28 * d.g);
		c = mix(c, BARE, rubbed * 0.45 * (1.0 - bright));
		float shine = max(max(bright * 0.9, rubbed * 0.5), dark * 0.6);
		float dull = mix(0.30 + 0.22 * d.b, 0.30, max(bright, dark));
		float pressed = smoothstep(0.20, 0.80, -dot(out_way, landing.xyz)) * landing.w;
		float worked = max(pressed, boost * dark) * 0.85;
		c = mix(c, vec3(0.86, 0.64, 0.32), worked);
		shine = mix(shine, 0.8, worked);
		dull = mix(dull, 0.25, worked);
		float settled = (1.0 - worked) * smoothstep(0.35, 1.0, out_way.y * 0.45 + d.b * 0.75) * dust.a;
		c = mix(c, dust.rgb, settled);
		if (wall_side) {
			// Calmer behind head and shoulders: half the contrast in the middle of the ball.
			vec3 across = from_middle - eye_way * dot(from_middle, eye_way);
			float middle = 1.0 - smoothstep(0.38, 0.58, length(across) / SHELL_OUT);
			c = mix(c, BEHIND, 0.5 * middle);
			shine *= 0.4;
			EMISSION = c * chr_lamp(from_middle, -normalize(FRONT_FACING ? -world_normal : world_normal), vec3(0.0, lamp_height, 0.0), lamp * middle * (0.30 + 0.20 * boost - 0.15 * landing.w));
		}
		NORMAL = normalize(NORMAL + (side * bump.x + up * bump.y) * 0.25);
		SPECULAR = 0.5;
		ALBEDO = c;
		EMISSION += c * lifted;
		METALLIC = shine * (1.0 - settled);
		ROUGHNESS = clamp(mix(dull, 0.9, settled), 0.06, 1.0);
	}
}
