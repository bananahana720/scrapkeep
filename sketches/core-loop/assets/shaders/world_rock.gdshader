shader_type spatial;

#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform bool loose = false;
varying vec3 point;
varying vec3 bed_point;
varying vec3 face;
varying flat mat3 bed_basis;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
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
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	// Unpainted glTF vertices arrive white. A painted mask stores
	// dust on ledges, wet pockets and dark varnish, respectively.
	vec3 mask = all(greaterThan(COLOR.rgb, vec3(0.999))) ? vec3(0.0) : COLOR.rgb;
	Surface rock = world_rock(bed_point, normalize(face), mask.r, mask.g, point);
	ALBEDO = rock.albedo * mix(vec3(1.0), vec3(0.35, 0.31, 0.34), mask.b);
	NORMAL = normalize(mat3(VIEW_MATRIX) * bed_basis * rock.normal);
	ROUGHNESS = mix(rock.roughness, min(rock.roughness, 0.59), mask.b);
	SPECULAR = 0.28;
	AO = rock.occlusion;
	AO_LIGHT_AFFECT = 0.38;
}
