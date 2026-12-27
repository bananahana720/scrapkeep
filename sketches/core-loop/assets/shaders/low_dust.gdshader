shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// The low dust along a line on the ground: the same puffs, without a look at the scene behind them.
#include "res://assets/shaders/blast_dust.gdshaderinc"
