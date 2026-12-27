shader_type spatial;
render_mode blend_mix, depth_draw_always, unshaded;

// Only the depth of the part that melts, so that no strand shows through another one.
#define ROPE_MELTS
#define ROPE_DEPTH
#include "res://assets/shaders/island_rope.gdshaderinc"
