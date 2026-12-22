// The cut faces of the high decks: the same red sandstone as the mesas out over the clouds.
// A deck's edge drops its whole height inside one cell, where the smoothed normal still says the
// upper half of the wall is flat. The drawn face knows better.
vec3 cut = normalize(cross(base_ddy, base_ddx));
if (cut.y < w_normal.y - .2) {
	w_normal = cut;
	NORMAL = mat3(VIEW_MATRIX) * cut;
}
vec3 dip = vec3(.022, 1.0, -.016);
vec3 shale = vec3(.27, .075, .045);
vec3 ore = vec3(.66, .235, .095);
vec3 patina = vec3(.93, .60, .34);
vec3 mineral = vec3(.0);
vec3 cavern_glow = vec3(.0);
float cavern = 0.0;
#include "res://assets/park/quarry_beds.gdshaderinc"
// Red ground throws its own light back into the shade, which the blue sky alone would turn green.
EMISSION += ALBEDO * vec3(.21, .115, .05);
