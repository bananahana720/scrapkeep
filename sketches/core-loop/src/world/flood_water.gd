extends RefCounted

# The water of a flood that fills a rectangle of the park: it runs along the longer side, frays at the edges and
# hides or shows its bed by its own depth.

const WATER := preload("res://assets/shaders/pool_water.gdshader")

# Metres a second a flood runs, and how fast one that only fills a basin turns over.
const RUNS_MPS := 9.0
const FILLS_MPS := 0.5


# `half` is the rectangle's half size in metres, `yaw` its turn as park rows write it, in radians. `downhill` is +1 or -1
# along the longer side, or 0 for water that only stands there.
static func material(centre: Vector2, half: Vector2, yaw: float, downhill: float) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = WATER
	var along := (Vector2.RIGHT if half.x >= half.y else Vector2.DOWN).rotated(-yaw)
	out.set_shader_parameter("flow", along * (downhill * RUNS_MPS if downhill != 0.0 else FILLS_MPS))
	out.set_shader_parameter("basin", Vector4(centre.x, centre.y, half.x, half.y))
	out.set_shader_parameter("basin_turn", yaw)
	if downhill != 0.0:
		out.set_shader_parameter("choppy", 0.9)
		out.set_shader_parameter("foam_share", 0.34)
		out.set_shader_parameter("stirred", 0.75)
		out.set_shader_parameter("swallows", 1.3)
	return out
