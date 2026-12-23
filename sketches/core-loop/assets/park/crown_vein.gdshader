shader_type spatial;
render_mode cull_disabled;
// The vein in the torn side of each half of the spire: thick at the foot, thin and broken towards the top.
#include "res://assets/park/crown_glass.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// 1 when the spire has just split, 0 when the glass is cold. The thin places go dark first.
uniform float glow = 0.0;

const float TALL_M = 40.0;
const float ENERGY = 2.0;
// tools/far_spire_halves.py lays the strip this far to both sides of the crack's middle, at the foot and at the top.
const vec2 STRIP_M = vec2(0.60, 0.30);
const float SCORCH_M = 0.10;

varying vec3 across_way;
varying vec3 up_way;

void vertex() {
	across_way = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	up_way = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	float share = 1.0 - UV.y;
	float up = share * TALL_M;
	float across = (UV.x * 2.0 - 1.0) * mix(STRIP_M.x, STRIP_M.y, share);
	float strip = across;
	across += 0.20 * (glass_lumps(up / 1.3 + 3.0) - 0.5) + 0.07 * (glass_lumps(up / 0.31) - 0.5);
	float wide = mix(0.36, 0.09, smoothstep(0.0, 0.85, share)) * (0.55 + 0.7 * glass_lumps(up / 1.1 + 11.0) + 0.3 * glass_lumps(up / 0.27 + 31.0));
	// Higher up the glass did not reach every place.
	wide *= 1.0 - smoothstep(0.30, 0.75, share) * smoothstep(0.42, 0.55, glass_lumps(up / 1.6 + 23.0));
	float in_m = wide - abs(across);
	// Beside the glass the stone is burnt, then the crack's own stone shows.
	float ragged = 0.3 + 0.8 * glass_lumps(up / 0.37 + 5.0 + 9.0 * step(0.0, across)) + 0.5 * glass_lumps(up / 0.07 + 90.0 * step(0.0, across));
	if (in_m < -SCORCH_M * ragged || wide < 0.012) { discard; }
	GlassScan scan = glass_scan(vec2(strip, up), WORLD_Z);
	float soft = max(fwidth(across), 0.004);
	float glass = smoothstep(-soft, soft, in_m);
	float round_off = clamp(across / max(wide, 0.01), -1.0, 1.0);
	ALBEDO = mix(vec3(0.020, 0.017, 0.014), vec3(0.008, 0.012, 0.008) * scan.body, glass);
	METALLIC = 0.0;
	SPECULAR = mix(0.2, 0.7, glass);
	ROUGHNESS = mix(0.95, mix(0.7, 0.14, smoothstep(0.3, 0.9, scan.body)), glass);
	NORMAL = normalize(NORMAL + (across_way * (round_off * 0.5 + scan.slope.z) + up_way * scan.slope.y) * glass);
	float middle = smoothstep(0.0, 1.0, in_m / max(wide, 0.01));
	float heat = clamp(wide / 0.36, 0.0, 1.0) * (0.6 + 0.4 * middle);
	float left = smoothstep(0.0, 1.0, glow * 2.0 - 1.0 + heat) * smoothstep(0.0, 0.2, glow);
	EMISSION = glass_light(up, middle, scan) * glass * mix(left, 1.0, smoothstep(0.7, 1.0, glow)) * mix(1.0, 0.6, share) * ENERGY;
}
