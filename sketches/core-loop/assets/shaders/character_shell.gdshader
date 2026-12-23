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
uniform vec4 dust : source_color = vec4(0.62, 0.43, 0.29, 0.22);
uniform vec3 lining : source_color = vec3(0.80, 0.88, 0.85);
uniform vec3 lining_rib : source_color = vec3(0.50, 0.62, 0.60);
// The cabin lamps under the crown. They stay up there while the shell turns.
uniform float lamp_height = 0.80;
uniform vec3 lamp = vec3(0.0);
// A hard landing: the way out of the ground and how hard. A boost: how fresh. The dynamo feeds the lamps, so both show in the light.
uniform vec4 landing = vec4(0.0, 1.0, 0.0, 0.0);
uniform float boost = 0.0;
// The steel round the opening glows with the game's heat, 0 cold to 1.
uniform float heat = 0.0;
uniform vec3 heat_colour : source_color = vec3(0.0);
// What a pilot paints on, so that everybody sees the ball roll. The stripe is darker than the wall and paler than the pilot's own coat.
uniform vec3 ground : source_color = vec3(0.90, 0.82, 0.64);
uniform vec3 stripe : source_color = vec3(0.36, 0.55, 0.54);

const float SHELL_OUT = 0.965;
const float RIM_WIDE = 0.085;
const vec3 BARE = vec3(0.43, 0.385, 0.33);

// Two painted stripes run round the shell, x the broad one and y the narrow one. They differ in width and lie across each other,
// so that no turn of the ball looks like another, and at least one of them crosses the way it rolls.
vec2 bands(vec3 way) {
	float broad = abs(dot(way, vec3(-0.3205, 0.9213, -0.2203)));
	float narrow = abs(dot(way, vec3(0.8729, 0.3786, 0.3076)) - 0.26);
	return 1.0 - vec2(smoothstep(0.0, max(fwidth(broad) * 1.4, 0.012), broad - 0.200), smoothstep(0.0, max(fwidth(narrow) * 1.4, 0.012), narrow - 0.065));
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
		vec3 w = pow(abs(facing), vec3(5.0));
		w /= w.x + w.y + w.z;
		vec3 p = at * 1.15;
		vec3 d = texture(detail, p.zy).rgb * w.x + texture(detail, p.xz + 0.37).rgb * w.y + texture(detail, p.xy + 0.71).rgb * w.z;
		vec2 bump = (texture(detail_normal, p.zy).rg * w.x + texture(detail_normal, p.xz + 0.37).rg * w.y + texture(detail_normal, p.xy + 0.71).rg * w.z) * 2.0 - 1.0;
		vec3 side = normalize(dFdx(VERTEX));
		vec3 up = cross(NORMAL, side);
		SPECULAR = 0.5;
		// The back of a hatch that lies over a hole in the shell looks inward, like the lining round it.
		bool wall_side = !FRONT_FACING || dot(normalize(facing), normalize(at)) < -0.3;
		vec2 band = bands(normalize(at));
		float painted = max(band.x, band.y);
		if (!wall_side) {
			vec3 coat = tint.rgb;
			if (vertex_tint) {
				float takes = step(0.05, COLOR.a);
				coat *= mix(mix(COLOR.rgb, enamel, enamel_take * takes) * lift.rgb, paint_tint.rgb, paint_take * takes);
			}
			if (roll_panel.a > 0.0) {
				vec3 own = mix(enamel * lift.rgb, paint_tint.rgb, paint_take);
				coat = mix(mix(mix(coat, own, 0.56), ground, 0.80), stripe, painted);
			}
			float bright = clamp(metal * 1.4, 0.0, 1.0);
			float rubbed = smoothstep(0.70, 0.86, d.g * 0.75 + d.b * 0.35);
			vec3 c = coat * (0.86 + 0.28 * d.g);
			c = mix(c, BARE, rubbed * 0.55 * (1.0 - bright));
			float shine = max(bright * 0.9, rubbed * 0.5);
			float dull = mix(mix(0.34 + 0.26 * d.b, 0.80, step(0.75, rough) * (1.0 - bright) * (1.0 - step(0.001, enamel_take))), 0.30, bright);
			float pressed = smoothstep(0.20, 0.80, -dot(world_normal, landing.xyz)) * landing.w;
			float worked = max(pressed, boost * band.y) * 0.85;
			c = mix(c, vec3(0.86, 0.64, 0.32), worked);
			shine = mix(shine, 0.8, worked);
			dull = mix(dull, 0.25, worked);
			float settled = (1.0 - worked) * smoothstep(0.35, 1.0, world_normal.y * 0.45 + d.b * 0.75) * dust.a;
			c = mix(c, dust.rgb, settled);
			// The rim: sheet steel rolled over a wire. Its roundness is only in the light it catches.
			float across = (open - (CHR_OPENING - RIM_WIDE)) / RIM_WIDE;
			if (across > 0.0) {
				vec3 inward = normalize((VIEW_MATRIX * vec4(eye_way * dot(from_middle, eye_way) - from_middle, 0.0)).xyz);
				float turn = mix(-1.25, 1.45, across);
				NORMAL = normalize(NORMAL * cos(turn) + inward * sin(turn));
				c = BARE * (1.15 + 0.5 * d.g);
				c = mix(c, vec3(0.115, 0.045, 0.018), smoothstep(0.55, 0.8, d.r) * 0.5);
				shine = 0.85;
				dull = 0.28 + 0.22 * d.b;
				AO = smoothstep(0.0, 0.16, across);
				AO_LIGHT_AFFECT = 0.7;
				EMISSION = heat_colour * heat * (0.8 + 2.6 * sin(clamp(across, 0.0, 1.0) * PI));
			} else {
				c *= mix(0.55, 1.0, smoothstep(0.0, -0.05, open - (CHR_OPENING - RIM_WIDE)));
				NORMAL = normalize(NORMAL + (side * bump.x + up * bump.y) * 0.30);
				EMISSION = c * heat_colour * heat * 1.4 * smoothstep(-0.16, 0.0, open - (CHR_OPENING - RIM_WIDE));
			}
			ALBEDO = c;
			METALLIC = shine * (1.0 - settled);
			ROUGHNESS = clamp(mix(dull, 0.9, settled), 0.06, 1.0);
		} else {
			vec3 n = normalize(at);
			// Six ribs over the axle and two frames round it. They fade behind the pilot, so face and hands stand on quiet enamel.
			vec2 section = abs(n.yz);
			float along = min(section.y, abs(dot(section, vec2(0.8660254, -0.5)))) / max(length(section), 0.001);
			float across = min(abs(abs(n.x) - 0.42), abs(n.x));
			float rib = 1.0 - smoothstep(0.70, 1.0, min(along / 0.048, across / 0.029));
			float shoulder = 1.0 - smoothstep(0.28, 0.80, -open);
			vec3 wall = mix(lining, lining_rib, rib * mix(0.12, 1.0, shoulder));
			// The same two stripes from the inside, a little quieter right behind the pilot's head.
			wall = mix(wall, stripe, painted * mix(0.72, 0.96, 1.0 - smoothstep(0.86, 0.98, -open)));
			wall *= 0.90 + 0.20 * d.g;
			NORMAL = normalize(NORMAL + (side * bump.x + up * bump.y) * 0.18);
			ALBEDO = wall;
			EMISSION = wall * chr_lamp(from_middle, -normalize(FRONT_FACING ? -world_normal : world_normal), vec3(0.0, lamp_height, 0.0), lamp * (1.0 + 0.45 * boost - 0.45 * landing.w));
			METALLIC = 0.0;
			ROUGHNESS = 0.55 + 0.25 * d.b;
		}
	}
}
