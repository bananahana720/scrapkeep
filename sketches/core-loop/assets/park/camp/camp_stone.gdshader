shader_type spatial;

// Loose stones in Camp: assets/park/rubble.gdshader with Camp's own place, its red dust and its last sun.
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/park/camp/camp_light.gdshaderinc"

uniform vec3 rock_tint = vec3(0.98, 0.84, 0.76);

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - home;
}

void fragment() {
	Surface rock = world_rock(place, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), 0.45 + 0.55 * paint_in_range(COLOR).r, 0.0);
	rock.albedo *= rock_tint;
	NORMAL = normalize((VIEW_MATRIX * vec4(rock.normal, 0.0)).xyz);
	ALBEDO = rock.albedo;
	AO = rock.occlusion;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
	EMISSION = rock.albedo * last_sun(place, rock.normal, 1.0);
}
