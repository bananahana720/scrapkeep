shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back;

// The same rope while it passes close by the lens: the part between the lens and the ball fades out. Only a rope that is
// near wears this (steel_rope.gd), so all others stay in the opaque pass.
#define ROPE_NEAR_LENS
#include "res://src/world/steel_rope.gdshaderinc"
