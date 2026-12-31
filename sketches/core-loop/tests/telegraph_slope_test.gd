extends SceneTree
# guards: src/combat/telegraph.gd _build

const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Lit := preload("res://tests/support/lit.gd")

# A combat telegraph on a slope is seen where the ball stands: its ground light takes the floor
# all along it, uphill and downhill, wherever the ball there is hit.
# --plant-level-light holds the light level, so it leaves the floor as the slope climbs.

const SLOPE := 0.2
const T := preload("res://tests/support/t.gd")

class Slope:
	func height(_x: float, z: float) -> float:
		return SLOPE * z

var _t := T.new("telegraph_slope_test")


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, ok: bool, detail: String) -> void:
	_t.check(name, ok, detail)


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var terrain := Slope.new()
	var lane = Telegraph.lane(world, terrain, Threat.Type.LANE, Vector3(0.0, 0.0, -10.0), Vector3(0, 0, 1), 20.0, 3.0, 3.5)
	var light: GeometryInstance3D = lane.light()
	if T.plant_active("--plant-level-light"):
		light.set_instance_shader_parameter("slope", Vector2.ZERO)
	var ground := func(at: Vector3) -> float: return terrain.height(at.x, at.z)
	# Downhill of the lane's foot, level with it and uphill of it, then past the far end.
	for z in [-9.5, 0.0, 9.5]:
		for x in [-1.2, 0.0, 1.2]:
			var floor_at := Vector3(x, terrain.height(x, z), z)
			var hit: bool = lane.contains(floor_at + Vector3.UP * Tuning.RADIUS)
			var lit: bool = light.lit_box().has_point(floor_at) and Lit.takes(light, ground, floor_at)
			_check("slope x=%.1f z=%.1f: the ball is hit and stands in the light" % [x, z], hit and lit, "hit %s, lit %s" % [hit, lit])
	var past := Vector3(0.0, terrain.height(0.0, 12.0), 12.0)
	_check("past the far end the ball is neither hit nor lit",
		not lane.contains(past + Vector3.UP * Tuning.RADIUS) and not light.lit_box().has_point(past), "lit box %s" % light.lit_box())
	_dust_outlives_its_mark(world)
	quit(_t.verdict())


# The strike's dust is still drawn when the mark that asked for it is freed.
func _dust_outlives_its_mark(world: Node3D) -> void:
	var ring = Telegraph.ring(world, Slope.new(), Threat.Type.INSTANT, Vector3(0.0, 2.0, 10.0), 6.0)
	ring.land()
	var dust = world.get_child(-1)
	_check("a landed ring leaves its dust behind", dust != ring and dust is Threat.Flash, str(dust))
	ring.free()
	var knows: bool = dust.ground.is_valid()
	_check("dust still knows the ground once its mark is gone", knows and is_equal_approx(dust.ground.call(Vector3(0.0, 0.0, 10.0)), 2.0),
		"ground callable valid: %s" % knows)
