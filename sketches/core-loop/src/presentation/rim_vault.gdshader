shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// The underside is in the shadow of the quarry. Both channels of raking light
// are baked against the actual stone, so a distant lamp survives shadow LODs.
uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_enable;
uniform float dry_rock = 0.0;
varying vec3 bed;
varying vec3 point;
varying vec3 face;

void vertex() {
	bed = VERTEX;
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(NORMAL);
	float edge = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float dist = length(VERTEX);
	vec3 lit;
	if (world_column_m > 0.0) {
		Surface basalt = world_rock(point, normalize(face), 0.08, 0.0);
		vec3 vein = normalize(mat3(VIEW_MATRIX) * basalt.normal);
		float rake = 0.42 + 0.58 * max(dot(vein, vec3(-0.66, -0.59, 0.42)), 0.0);
		vec3 lamps = vec3(2.6, 1.48, 0.69) * UV.x + vec3(1.07, 0.93, 0.82) * UV.y;
		lit = basalt.albedo * (vec3(0.275, 0.251, 0.22) + lamps) * rake * basalt.occlusion;
	} else if (COLOR.a < .5) {
		if (dry_rock > 0.5) {
			// Dark basalt pendants catch a little warm bounce from the lamps.
			float tip = 1.0 - smoothstep(.0, .43, COLOR.a);
			float glint = pow(edge, 2.2) + .35 * max(n.x, .0);
			lit = vec3(.042, .038, .040) + vec3(.09, .062, .040) * glint * (0.25 + 0.45 * tip);
		} else {
			// Light travels out along the growth axis and catches the thin edges.
			float tip = 1.0 - smoothstep(.0, .43, COLOR.a);
			float glint = pow(edge, 2.6) + .45 * max(n.x, .0);
			lit = COLOR.rgb * (.048 + tip * tip * (1.42 + glint * 4.1));
			lit += vec3(.16, .78, .98) * glint * (1.0 - smoothstep(.0, .18, COLOR.a));
		}
	} else {
		vec2 seam = bed.xz + bed.y * vec2(.42, -.69);
		float grain = texture(stone, seam / 18.0).r;
		float layer = bed.y + dot(bed.xz, vec2(.16, -.07)) + 1.7 * grain;
		float bands = texture(stone, vec2((seam.x + seam.y) / 38.0, layer / 12.0)).r;
		vec3 crust = COLOR.rgb * (.62 + grain + .84 * bands);
		float rim = .28 + .72 * max(dot(n, vec3(-.66, -.59, .42)), 0.0);
		if (dry_rock > 0.5) {
			vec3 cool = vec3(.036, .038, .046) * (.42 + .58 * rim) + vec3(.028, .018, .012) * max(-n.y, 0.0);
			vec3 warm_pools = vec3(.52, .30, .14) * UV.x + vec3(.22, .20, .18) * UV.y;
			lit = crust * (cool + warm_pools) + vec3(.018, .016, .016) * rim;
		} else {
			vec3 cool = vec3(.030, .082, .152) * (.22 + .78 * rim) + vec3(.022, .013, .009) * max(-n.y, 0.0);
			vec3 pools = vec3(1.72, .80, .28) * UV.x + vec3(.08, 1.75, 2.65) * UV.y;
			lit = crust * (cool + pools) + vec3(.002, .004, .007) * rim;
		}
	}
	float haze = smoothstep(42.0, 443.0, dist);
	vec3 fog_col = mix(vec3(.018, .020, .036), vec3(.028, .025, .026), dry_rock);
	ALBEDO = mix(lit, fog_col, haze * mix(.68, .48, dry_rock));
}
