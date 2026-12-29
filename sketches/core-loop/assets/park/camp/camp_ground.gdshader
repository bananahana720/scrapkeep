shader_type spatial;
render_mode cull_back;

// Camp's ground (tools/camp_land.py): the canyon's red soil, with what the crew, the ball and the water did to it.
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/park/camp/camp_light.gdshaderinc"

// Packed by rolling, gravel, damp, and the relief of the ruts, for 256 m round the middle.
uniform sampler2D marks : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D cliff_mask : filter_linear, repeat_disable, hint_default_black;
uniform vec3 soil_tint = vec3(1.25, 1.36, 1.60);
uniform vec3 dust_tint = vec3(1.55, 1.40, 1.40);
uniform vec3 stone_tint = vec3(1.35, 1.02, 0.98);
uniform float rut_relief = 0.9;
const float MARKS_M = 256.0;
const float RUT_M = 9.0;

varying vec3 place;
// How far the ground is drawn back behind the canyon wall, in metres.
varying float sunk;

float under_cliff(vec2 p) {
	return texture(cliff_mask, (p + 801.0) / 1602.0).r * 255.0;
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - home;
	// The wall opens for the lens when the ball hugs it (chase_cut). Without this there is sky behind it.
	// Steep ground goes back further: a block that stands deep in the wall would let it through.
	sunk = mix(1.8, 2.7, smoothstep(0.8, 0.45, NORMAL.y)) * smoothstep(225.0, 252.0, under_cliff(place.xz));
	VERTEX -= NORMAL * sunk;
}

void fragment() {
	// Steep rock is drawn by the cliffs, see CliffShape.Ground.mask(); what lies deep enough behind them stays.
	if (sunk < 1.2 && under_cliff(place.xz) > 220.0) {
		discard;
	}
	vec3 normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 p = place.xz;
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	float pixel = max(length(dx), length(dy));
	vec4 field = world_deposit_at(place);
	vec2 at = p / MARKS_M + 0.5;
	vec4 mark = texture(marks, at);
	float inside = smoothstep(0.5, 0.47, max(abs(at.x - 0.5), abs(at.y - 0.5)));
	float wide = world_patch(p / 29.0);
	float mid = world_patch(p / 5.7 + 4.1);
	float grit = world_patch(p * 1.45) - 0.5;
	float steep = smoothstep(0.10, 0.42, field.b + 0.10 * (mid - 0.5));

	// Soil, then thin drifts of pale dust that lie where nobody goes.
	WorldScan s = world_scatter(world_floor_layers.x, p, dx, dy, 1.9);
	s.ah.rgb *= soil_tint;
	float dust = smoothstep(0.52, 0.80, 0.6 * wide + 0.4 * mid + 0.16 * grit) * 0.62;
	float packed = mark.r * inside;
	float crumbs = world_patch(p * 6.1) - 0.5;
	float bed = max(dust, smoothstep(0.16, 0.78, packed + 0.34 * grit + 0.22 * crumbs)) * (1.0 - steep);
	// Below this world_blend() lets nothing of it through.
	if (bed > 0.012) {
		WorldScan sand = world_scatter(world_floor_layers.y, p + 31.0, dx, dy, 2.53);
		sand.ah.rgb *= dust_tint * mix(0.80, 1.28, packed);
		s = world_blend(s, sand, bed * 0.78);
	}
	// Broken stone on every slope, gravel where water or people put it.
	float loose = max(mark.g * inside, steep * (0.20 + 0.55 * smoothstep(0.35, 0.75, mid + 0.4 * grit)));
	if (loose > 0.02) {
		// Coarse on the slopes and fine in the wash. A size that slid between them would smear the scan.
		WorldScan stones = world_scatter(world_floor_layers.z, p, dx, dy, steep < 0.5 ? 0.75 : 1.7);
		float edge = smoothstep(0.5, 0.0, abs(steep - 0.5));
		if (edge > 0.02) {
			stones = world_blend(stones, world_scatter(world_floor_layers.z, p + 17.0, dx, dy, steep < 0.5 ? 1.7 : 0.75), edge * 0.5);
		}
		stones.ah.rgb *= stone_tint;
		s = world_blend(s, stones, loose * (0.42 + 0.9 * stones.ah.a));
	}
	float damp = clamp(mark.b * inside + 0.10 * grit * step(0.3, mark.b), 0.0, 1.0);
	float water = smoothstep(0.80, 0.85, damp);
	float wet = smoothstep(0.50, 0.78, damp);
	if (damp > 0.02) {
		WorldScan mud = world_flat(world_floor_layers.w, p, dx, dy, 2.0);
		// Where it dried it is nearly the soil's own colour, and its edge crumbles away.
		mud.ah.rgb *= dust_tint * mix(vec3(0.86, 0.64, 0.54), vec3(1.0), wet);
		float skin = smoothstep(0.12, 0.44, damp - 0.30 * (mid - 0.35) + 0.22 * crumbs);
		s = world_blend(s, mud, skin * mix(0.62, 0.86, wet));
	}
	// A rut is a smooth dish with a little soil pushed out on both sides.
	vec2 texel = vec2(1.0 / 2048.0, 0.0);
	vec2 dip = vec2(texture(marks, at + texel).a - texture(marks, at - texel).a, texture(marks, at + texel.yx).a - texture(marks, at - texel.yx).a);
	normal = normalize(normal + vec3(dip.x, 0.0, dip.y) * inside * rut_relief / (RUT_M * 0.25));
	float rut = clamp((mark.a - 0.25) / 0.6, 0.0, 1.0) * inside;
	s.slope *= 1.0 - 0.45 * rut;
	// Little sky gets down into a rut, and the loose soil on its shoulders is the palest there is.
	float shoulder = clamp((0.25 - mark.a) / 0.16, 0.0, 1.0) * inside;
	s.ah.rgb *= (0.76 + 0.42 * wide) * (0.90 + 0.20 * mid) * (1.0 - 0.50 * rut) * (1.0 + 0.40 * shoulder);
	Surface soil = world_finish(s, place, normal, pixel, 0.75 * wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(soil.normal, 0.0)).xyz);
	ALBEDO = soil.albedo;
	AO = soil.occlusion;
	// The wet rim is dark, and takes no shine from the lamps.
	ROUGHNESS = mix(soil.roughness, max(soil.roughness, 0.62), wet);
	SPECULAR = mix(0.3, 0.12, wet);
	EMISSION = soil.albedo * last_sun(place, soil.normal, 1.0);
	if (water > 0.0) {
		// Standing water: a hand deep, brown below and the evening on top of it.
		vec3 toward = normalize(place - (CAMERA_POSITION_WORLD - home));
		float shiver = 0.010 * (world_patch(place.xz * 2.1 + TIME * vec2(0.16, 0.11)) - 0.5);
		vec3 face = normalize(vec3(shiver, 1.0, shiver * 0.7));
		vec3 back = reflect(toward, face);
		float mirror = 0.02 + 0.98 * pow(1.0 - max(dot(-toward, face), 0.0), 5.0);
		NORMAL = normalize((VIEW_MATRIX * vec4(mix(soil.normal, face, water), 0.0)).xyz);
		// Fine silt has settled over the cracks of the bed.
		ALBEDO = mix(ALBEDO, mix(vec3(0.105, 0.064, 0.044), soil.albedo * vec3(0.62, 0.56, 0.52), 0.25), water);
		ROUGHNESS = water > 0.6 ? 0.05 : ROUGHNESS;
		AO = mix(AO, 1.0, water);
		vec3 refl = evening(place, back);
		if (planar_mirror_active > 0.001) {
			vec4 live = planar_mirror_sample(place + home, back, 16.0);
			refl = mix(refl, live.rgb, planar_mirror_active * live.a);
		}
		EMISSION = mix(EMISSION, refl * mirror, water);
	}
}
