shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec3 ink_colour : source_color = vec3(0.08, 0.09, 0.11);
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float alpha = 1.0;
instance uniform float heat = 0.0;
instance uniform float progress = 0.0;
varying vec3 glyph_view;

void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	glyph_view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Soft Fresnel-rimmed energy halo instead of a flat opaque circle over the ball.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fres = 1.0 - facing;
	float rim = smoothstep(0.56, 0.86, fres) * (1.0 - smoothstep(0.92, 1.0, fres));
	float ink = smoothstep(0.84, 0.96, fres);
	float core_wisp = pow(facing, 2.2) * (1.0 - smoothstep(0.0, 0.55, progress)) * 0.32;
	float wash = smoothstep(0.28, 0.65, fres) * 0.18;
	vec3 col = mix(tint.rgb * 1.24, vec3(1.52, 1.50, 1.42), rim * 0.72 + heat * 0.35);
	col = mix(col, ink_colour, ink * 0.65);
	float a = max(max(rim * 0.86, core_wisp), max(wash, ink * 0.48)) * (1.0 - progress * progress);
	float lens_fade = smoothstep(2.2, 5.2, -glyph_view.z);
	ALBEDO = col;
	ALPHA = clamp(alpha * a * lens_fade * horde_coverage(glyph_view, horde_ball_view), 0.0, 0.78);
}
