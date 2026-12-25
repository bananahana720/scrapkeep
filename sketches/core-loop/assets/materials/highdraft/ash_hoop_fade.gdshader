shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley;

// The same ash and iron, thinned as one piece. A hoop wears it only while it stands before the ball or at the lens.
#define HOOP_THINS
#include "res://assets/materials/highdraft/ash_hoop.gdshaderinc"
