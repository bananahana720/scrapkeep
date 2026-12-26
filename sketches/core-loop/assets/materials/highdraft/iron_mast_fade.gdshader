shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley;

// The same iron, thinned as one piece. A mast wears it only while it stands before the ball or at the lens.
#define MAST_THINS
#include "res://assets/materials/highdraft/iron_mast.gdshaderinc"
