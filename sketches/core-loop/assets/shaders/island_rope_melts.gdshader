shader_type spatial;
render_mode blend_mix, depth_draw_never;

// The part of a great rope that melts away before the lens or the ball, lit as the rest of it.
#define ROPE_MELTS
#include "res://assets/shaders/island_rope.gdshaderinc"
