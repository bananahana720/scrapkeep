// A cable's mast as the people of the winches build it: a lattice of worn iron on a foot of the park's granite, with an
// ash board under the arrow that points along the cable. The model is the one all parks share. Its own paint only says
// what each part is, and its second UV how deep in shadow (x) and how much on an edge (1 - y) a place lies.
// It never opens by itself: where it stands before the ball or at the lens, hoop_fade.gd gives it the paint that thins.
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/park/highdraft_surface.gdshaderinc"

uniform sampler2D cast : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cast_bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D board_wood : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D board_bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

#ifdef MAST_THINS
instance uniform float hoop_alpha = 1.0;
#endif

const vec3 LUMA = vec3(0.299, 0.587, 0.114);
// How bright the picture of the bronze is on the whole. Worn iron keeps its pits, not its colour.
const float PIT_MEAN = 0.206;
// The irons of the winches' rims and bolts, a little lighter: a lattice shows more shade than a rim.
const vec3 IRON = vec3(0.066, 0.067, 0.071);
const vec3 IRON_LIGHT = vec3(0.115, 0.117, 0.122);
const vec3 RUST = vec3(0.098, 0.066, 0.047);
const vec3 CREAM = vec3(0.62, 0.55, 0.40);
const float IRON_PER_M = 0.42;
const float ASH_PER_M = 0.6;
// In the model's own metres: the top of the foot, and where the board hangs.
const float FOOT_TOP = 1.01;
const vec2 BOARD = vec2(1.9, 3.0);

varying vec3 at;
varying vec3 at_m;
varying vec3 facing;
varying vec3 world_at;
varying vec3 world_facing;

void vertex() {
	at = VERTEX;
	at_m = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	facing = NORMAL;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// The calm face of the park's granite. The walls' tall joints would be as wide as this whole foot.
Surface foot_stone(vec3 p, vec3 n) {
	vec3 w = max(pow(abs(world_facet(p, n)), vec3(7.0)) - 0.002, vec3(0.0));
	w /= dot(w, vec3(1.0));
	vec3 q = vec3(p.x, -p.y, p.z);
	vec3 dx = dFdx(q);
	vec3 dy = dFdy(q);
	WorldScan s = world_stone(HIGH_FACE, q, dx, dy, w, 9.0, 0.0);
	s.ah.rgb = HIGH_GREY * 1.12 * high_tone(s.ah.rgb, vec3(0.305, 0.276, 0.239), 0.4);
	WorldScan grain = world_stone(HIGH_GRAIN, q, dx, dy, w, 2.0, 0.0);
	s.ah.rgb *= mix(vec3(1.0), high_tone(grain.ah.rgb, vec3(0.150, 0.111, 0.077), 0.35), 0.6);
	s.slope = s.slope * 0.7 + grain.slope * 0.4;
	return world_finish(s, p, n, max(length(dx), length(dy)), 0.0);
}

void fragment() {
	float turned = FRONT_FACING ? 1.0 : -1.0;
	float shade = UV2.x;
	float edge = smoothstep(0.52, 0.72, 1.0 - UV2.y);
	bool warm = COLOR.r > COLOR.b * 1.5;
	bool hangs = at.y > BOARD.x && at.y < BOARD.y;

	// Seen from its nearest side, so the picture never smears along a beam.
	vec3 side = abs(facing);
	bool from_x = side.x > side.y && side.x > side.z;
	bool from_y = !from_x && side.y > side.z;
	vec2 flat_at = from_x ? vec2(at_m.z, -at_m.y) : (from_y ? at_m.xz : vec2(at_m.x, -at_m.y));
	vec3 dx = dFdx(at_m);
	vec3 dy = dFdy(at_m);
	vec2 flat_dx = from_x ? vec2(dx.z, -dx.y) : (from_y ? dx.xz : vec2(dx.x, -dx.y));
	vec2 flat_dy = from_x ? vec2(dy.z, -dy.y) : (from_y ? dy.xz : vec2(dy.x, -dy.y));
	mat3 to_eye = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	NORMAL *= turned;

	if (warm && at.y < FOOT_TOP) {
		Surface rock = foot_stone(world_at, normalize(world_facing) * turned);
		ALBEDO = rock.albedo * mix(0.6, 1.0, shade) * mix(1.0, 1.12, edge);
		NORMAL = normalize(mat3(VIEW_MATRIX) * rock.normal);
		ROUGHNESS = rock.roughness;
		METALLIC = 0.0;
		SPECULAR = 0.26;
		AO = rock.occlusion;
		AO_LIGHT_AFFECT = 0.38;
	} else {
		TANGENT = normalize(to_eye * (from_x ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)));
		BINORMAL = normalize(to_eye * (from_y ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0)));
		bool board = warm && hangs && COLOR.g < COLOR.r * 0.4;
		bool arrow = warm && hangs && COLOR.b > COLOR.r * 0.45;
		if (board || arrow) {
			vec2 spot = flat_at * ASH_PER_M;
			vec3 wood = textureGrad(board_wood, spot, flat_dx * ASH_PER_M, flat_dy * ASH_PER_M).rgb;
			float worn = smoothstep(0.36, 0.56, dot(wood, LUMA));
			ALBEDO = (arrow ? mix(wood * vec3(0.42, 0.36, 0.28), CREAM, worn) : wood * vec3(0.42, 0.36, 0.28)) * mix(0.6, 1.0, shade);
			NORMAL_MAP = textureGrad(board_bumps, spot, flat_dx * ASH_PER_M, flat_dy * ASH_PER_M).rgb;
			ROUGHNESS = 0.9;
			METALLIC = 0.0;
			SPECULAR = 0.25;
		} else {
			vec2 spot = flat_at * IRON_PER_M;
			float light = dot(textureGrad(cast, spot, flat_dx * IRON_PER_M, flat_dy * IRON_PER_M).rgb, LUMA);
			float broad = dot(textureGrad(cast, spot * 0.23 + 0.37, flat_dx * IRON_PER_M * 0.23, flat_dy * IRON_PER_M * 0.23).rgb, LUMA);
			float pits = mix(1.0, clamp(light / PIT_MEAN, 0.4, 1.7), 0.6);
			float cloud = clamp(broad / PIT_MEAN, 0.5, 1.5);
			// Bands, saddle, plates and bolts are the lighter iron, so the mast's joints still show from afar.
			vec3 metal = mix(IRON, IRON_LIGHT, warm ? 1.0 : smoothstep(0.05, 0.12, COLOR.b)) * pits * mix(0.75, 1.25, cloud - 0.5);
			metal *= mix(0.5, 1.0, shade) * mix(1.0, 1.6, edge * smoothstep(0.7, 1.2, pits));
			// Rust sits in the joints and wherever water stands.
			float rust = smoothstep(0.75, 0.45, shade) * smoothstep(0.85, 1.3, cloud) * 0.7;
			rust *= (1.0 - 0.7 * edge) * smoothstep(0.55, 1.0, pits);
			ALBEDO = mix(metal, RUST * pits, rust);
			NORMAL_MAP = textureGrad(cast_bumps, spot, flat_dx * IRON_PER_M, flat_dy * IRON_PER_M).rgb;
			NORMAL_MAP_DEPTH = 0.8;
			ROUGHNESS = mix(0.66, 0.92, rust) - edge * 0.12;
			METALLIC = mix(0.45, 0.0, rust);
			SPECULAR = 0.5;
			// As much light of its own as the winches have.
			EMISSION = ALBEDO * 0.08;
		}
	}
#ifdef MAST_THINS
	ALPHA = clamp(hoop_alpha, 0.0, 1.0);
#endif
}
