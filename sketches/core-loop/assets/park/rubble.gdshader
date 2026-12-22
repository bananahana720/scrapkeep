shader_type spatial;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"

uniform sampler2D fine : hint_normal, filter_linear_mipmap, repeat_disable;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec2 tilt = texture(fine, UV).rg * 2.0 - 1.0;
	vec3 lie = normalize(NORMAL + TANGENT * tilt.x + BINORMAL * tilt.y);
	// The stones have the colour of the wall they fell from.
	Surface rock = world_rock(v_world, normalize((INV_VIEW_MATRIX * vec4(lie, 0.0)).xyz), 0.35, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(rock.normal, 0.0)).xyz);
	ALBEDO = rock.albedo;
	AO = rock.occlusion;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
