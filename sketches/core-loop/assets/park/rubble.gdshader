shader_type spatial;
// No mark is lit on this: it is not ground a ball rides (ground_light.gdshader).
stencil_mode write, 128;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/wall_carries.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"

varying vec3 v_world;
varying flat float v_gone;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_gone = float(wall_carries(MODEL_MATRIX[3].xyz));
}

void fragment() {
	if (!IN_SHADOW_PASS && (v_gone > 0.5 || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) {
		discard;
	}
	// The stones have the colour of the wall they fell from. Red marks the dust that settled on them.
	Surface rock = world_rock(v_world, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), 0.3 + 0.6 * paint_in_range(COLOR).r, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(rock.normal, 0.0)).xyz);
	ALBEDO = rock.albedo;
	AO = rock.occlusion;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
