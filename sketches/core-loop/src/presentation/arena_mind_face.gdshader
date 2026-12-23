shader_type spatial;
render_mode diffuse_burley;

// The enamel of the clock face, in metres from the hub: twelve plates between the hours, riveted along their seams,
// chipped to rust at the edges and worn to bare metal where the machine walks.

uniform sampler2D tex_tone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_grain : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 enamel : source_color;
uniform vec4 chapter : source_color;
uniform vec4 bare : source_color;
uniform vec4 rust : source_color;
uniform float lane = 14.0;
uniform float lane_half = 2.1;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 p = at.xz;
	float r = length(p);
	float turn = atan(p.y, p.x);
	float tone = texture(tex_tone, p * 0.055).r;
	float tone_wide = texture(tex_tone, p * 0.017 + 0.37).r;
	// Two scales at odd angles, so the brush strokes never line up into ribs.
	float grain = 0.5 * (texture(tex_grain, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 0.17).r + texture(tex_grain, mat2(vec2(0.3, 0.954), vec2(-0.954, 0.3)) * p * 0.071).r);

	// Seams halfway between the hours, and across each plate at 18 m.
	float hour = (turn - PI / 12.0) / (TAU / 12.0);
	float along = abs(fract(hour + 0.5) - 0.5) * (TAU / 12.0) * r;
	float across = abs(r - 18.0);
	float plate = step(6.8, r) * step(r, 30.0);
	float edge = mix(9.0, min(along, across), plate);
	float aa = max(fwidth(r), 0.02);
	float seam = 1.0 - smoothstep(0.05, 0.09 + aa, edge);
	float lip = (1.0 - smoothstep(0.0, 0.07 + aa, abs(edge - 0.16))) * plate;
	float rivet_at = along < across ? fract(r / 1.25) * 1.25 - 0.625 : (fract(hour * 6.0) - 0.5) * (TAU / 72.0) * r;
	float rivet = (1.0 - smoothstep(0.09, 0.13 + aa, length(vec2(edge - 0.42, rivet_at)))) * plate;

	float shade = fract(sin(floor(hour + 0.5) * 12.9 + step(18.0, r) * 4.1) * 43.7);
	vec3 paint = mix(enamel.rgb, chapter.rgb, step(30.0, r));
	paint *= 0.80 + 0.22 * shade * plate + 0.34 * tone_wide + 0.16 * grain;

	// Chips: the enamel has gone where the plates are handled, along seams and at the rims.
	float handled = max(1.0 - smoothstep(0.1, 1.5, edge), 1.0 - smoothstep(0.0, 1.4, abs(r - 30.0)));
	float chip = smoothstep(0.60, 0.66, tone + 0.22 * handled + 0.10 * (grain - 0.5));
	vec3 col = mix(paint, rust.rgb * (0.65 + 0.6 * grain), chip * (0.35 + 0.65 * handled));

	// The lane: two treads scraped bright, stained between and beside them.
	float off = r - lane + (tone - 0.5) * 1.3;
	float worn = 1.0 - smoothstep(lane_half * 0.72, lane_half * 1.25, abs(off));
	float tread = 1.0 - smoothstep(0.42, 0.86, abs(abs(off) - 1.15));
	// Whole turns of the texture round the hub with real screen-space derivatives (unwrapped across atan seam)
	// so wear stays crisp at grazing angles with full mipmaps and zero radial blur or seam line.
	vec2 drag = vec2(turn / TAU * 32.0, r * 1.9);
	vec2 ddx = dFdx(drag);
	vec2 ddy = dFdy(drag);
	ddx.x -= 32.0 * round(ddx.x / 32.0);
	ddy.x -= 32.0 * round(ddy.x / 32.0);
	float scrape = textureGrad(tex_grain, drag, ddx, ddy).r;
	vec3 steel = bare.rgb * (0.62 + 0.62 * scrape);
	col = mix(col, mix(rust.rgb * 0.62, steel, tread), worn * (0.62 + 0.38 * smoothstep(0.3, 0.6, tone)));
	// Where each foot comes down.
	float step_at = fract(turn / TAU * 26.0) - 0.5;
	float side = step(0.0, sin(turn * 13.0));
	float print_ = (1.0 - smoothstep(0.20, 0.26, abs(step_at))) * (1.0 - smoothstep(0.62, 0.74, abs(r - lane - mix(-1.15, 1.15, side))));
	col = mix(col, col * 0.52, print_ * 0.75);

	// Soot and oil round the axle.
	float oil = 1.0 - smoothstep(4.0, 9.5, r + 3.0 * (tone_wide - 0.5));
	col *= 1.0 - 0.55 * oil;

	col = mix(col, col * 1.55 + 0.02, max(lip * 0.7, rivet));
	col = mix(col, vec3(0.03, 0.035, 0.04), seam);
	ALBEDO = col;
	float metal = clamp(worn * tread + rivet + lip * 0.5, 0.0, 1.0);
	ROUGHNESS = clamp(mix(0.46 + 0.22 * grain, 0.36 + 0.3 * scrape, metal) + 0.3 * chip + 0.3 * seam - 0.12 * oil, 0.2, 1.0);
	METALLIC = 0.7 * metal;
	SPECULAR = 0.45;
}
