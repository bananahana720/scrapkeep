shader_type spatial;

#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"

uniform bool loose = false;
// Off for a model whose vertex colours are plain paint and no mask.
uniform bool painted = true;
// A standing post painted with the dark varnish of the desert. On granite only its lowest metres are dark, this many.
uniform float foot_m = 0.0;
global uniform float world_granite;
varying vec3 point;
varying vec3 bed_point;
varying float up_m;
varying vec3 face;
varying flat mat3 bed_basis;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
	up_m = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	bed_basis = mat3(1.0);
	bed_point = point;
	if (loose) {
		// Keep the scan in metres and the bedding attached to the block
		// even as it tips or rolls. The shore stays in the world.
		bed_basis = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
		mat3 local = transpose(bed_basis);
		bed_point = local * (mat3(MODEL_MATRIX) * VERTEX);
		// Each block broke from a bed of its own. Its size picks the bed,
		// because size is all that stays the same while a block rolls.
		bed_point += length(MODEL_MATRIX[0].xyz) * vec3(31.0, 713.0, 47.0);
		face = local * face;
	}
}

void fragment() {
	if (!IN_SHADOW_PASS && (lens_cut(VERTEX, FRAGCOORD.xy) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) { discard; }
	// Unpainted glTF vertices arrive white. A painted mask stores
	// dust on ledges, wet pockets and dark varnish, respectively.
	// Smoothed edges read the paint a little outside a thin triangle, where it runs far past 0 and 1.
	vec3 mask = all(greaterThan(COLOR.rgb, vec3(0.999))) ? vec3(0.0) : paint_in_range(COLOR).rgb;
	if (!painted) {
		mask = vec3(0.0);
	}
	Surface rock;
	vec3 varnish = vec3(0.35, 0.31, 0.34);
	vec3 world_to_cam = CAMERA_POSITION_WORLD - point;
	vec3 cam_bed = loose ? (bed_point + transpose(bed_basis) * world_to_cam) : CAMERA_POSITION_WORLD;
	if (world_granite > 0.5) {
		if (foot_m > 0.0) {
			mask.b = 0.6 * (1.0 - smoothstep(0.1, 1.0, up_m / foot_m + 0.5 * (world_patch(vec2(point.x + point.z, point.y * 0.4) * 0.8) - 0.5)));
		}
		// Turf holds on a ledge that stays where it is. On a loose block the same paint is dust, and a wall's joints
		// would be zebra stripes on it.
		rock = high_rock(bed_point, normalize(face), loose ? 0.0 : mask.r, mask.g, point);
		rock.albedo = mix(rock.albedo, mix(vec3(0.27, 0.268, 0.262), vec3(0.42, 0.40, 0.37), mask.r), loose ? 0.45 : 0.0);
		varnish = vec3(0.40, 0.40, 0.41);
	} else {
		rock = world_rock(bed_point, normalize(face), mask.r, mask.g, point, cam_bed);
	}
	vec3 world_out_n = normalize(bed_basis * rock.normal);
	float wet_level = max(mask.g, water_marks(point).x);
	float rock_rough = mix(rock.roughness, min(rock.roughness, 0.59), mask.b);
	ALBEDO = rock.albedo * mix(vec3(1.0), varnish, mask.b);
	NORMAL = normalize(mat3(VIEW_MATRIX) * world_out_n);
	ROUGHNESS = craft_specular_aa_roughness(world_out_n, rock_rough, 0.35, 0.18);
	SPECULAR = 0.28;
	vec2 wet_cc = craft_wet_clearcoat(wet_level, 0.45);
	CLEARCOAT = wet_cc.x;
	CLEARCOAT_ROUGHNESS = wet_cc.y;
	AO = rock.occlusion;
	AO_LIGHT_AFFECT = 0.38;
}
