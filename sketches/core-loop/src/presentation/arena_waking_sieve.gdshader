shader_type spatial;
render_mode diffuse_burley, cull_disabled;
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D surface_normal : hint_normal, repeat_enable;
uniform sampler2D rough : repeat_enable;
uniform vec3 tint : source_color;
uniform float tile;
uniform float metal;
uniform float pitch;
uniform float gauge;
uniform int pattern;
uniform int seam;
uniform vec2 impact;
uniform float strength;
uniform vec2 crown = vec2(100.0);
uniform vec2 brush = vec2(0.0);
varying vec3 pos;

void vertex() {
	pos = VERTEX;
	VERTEX.y += 1.78 * (1.0 - smoothstep(1.5, 9.5, distance(pos.xz, crown)));
}

float line(float d, float width) {
	return 1.0 - smoothstep(width, width + max(0.016, fwidth(d)), d);
}

void fragment() {
	vec2 p = pos.xz;
	vec2 uv = p / tile;
	vec3 albedo = texture(stone, uv).rgb * tint;
	float rad = length(p);
	float spoke = 0.5 * p.y - 0.8660254 * abs(p.x);
	float rim = min(spoke, 30.0 - rad);
	vec2 grid = pattern == 2 ? vec2(p.x, p.y * 0.24) : p;
	if (pattern == 3) {
		grid = vec2(p.x + p.y, p.y - p.x) * 0.7071;
	}
	vec2 cell = abs(fract(grid / pitch) - 0.5) * pitch;
	float web = min(cell.x, cell.y);
	float rib = min(abs(mod(rad + 3.0, 6.0) - 3.0), rim);
	float aperture = min(web - gauge, rib - 0.37);
	float wear = texture(rough, uv).r;
	float dark = smoothstep(-0.08, 0.08, aperture);
	if (aperture > 0.03 && pos.y > -0.05) { discard; }
	vec2 delta = p - impact;
	float theta = atan(delta.y, delta.x);
	float dist = length(delta);
	float jag = sin(dist * 4.5 + theta) * 0.22 + (wear - 0.5) * 0.6;
	float split = abs(sin(theta * 3.0 + 0.7)) * dist * 0.33 + jag;
	float fissure = seam > 0 ? line(split, 0.16) * (1.0 - smoothstep(4.0, 10.0, dist)) : 0.0;
	// The torn mesh exposes the crossbars below it. A patch leaves a riveted scar.
	if (seam == 2 && dist < 3.3 + jag && rib > 0.18 && web > 0.075) {
		discard;
	}
	if (seam == 3 && max(abs(delta.x), abs(delta.y)) < 3.1) {
		albedo = mix(vec3(0.09, 0.17, 0.19), vec3(0.5, 0.72, 0.62), wear);
		dark = 0.0;
		fissure = 0.0;
	}
	vec3 iron = vec3(0.16, 0.20, 0.22) * (0.55 + wear);
	albedo = mix(albedo, iron, line(rib, 0.28));
	albedo = mix(albedo, vec3(0.8, 0.39, 0.09), line(abs(rim - 0.46), 0.09));
	albedo *= 1.0 - 0.85 * dark;
	albedo += line(abs(aperture), 0.024) * 0.075;
	float hot = line(abs(split - 0.23), 0.07) * fissure;
	vec2 blade = p - vec2(0.32, -0.35);
	float shade = 1.0 - smoothstep(0.85, 2.05, length(blade - brush * clamp(dot(blade, brush), 0.0, 27.0)));
	ALBEDO = mix(albedo, vec3(0.018, 0.009, 0.005), fissure) * (1.0 - 0.76 * shade);
	NORMAL_MAP = texture(surface_normal, uv).rgb;
	NORMAL_MAP_DEPTH = 0.86;
	ROUGHNESS = clamp(wear, 0.43, 0.95);
	METALLIC = max(metal, 0.54 * line(rib, 0.29));
	float shine = 1.0 - smoothstep(2.0, 9.0, distance(p, crown));
	EMISSION = strength * (vec3(1.0, 0.33, 0.045) * shine * (0.32 + 0.82 * dark) + vec3(0.97, 0.24, 0.035) * hot + vec3(0.18,0.09,0.023) * line(abs(rim - 0.46), 0.09));
}
