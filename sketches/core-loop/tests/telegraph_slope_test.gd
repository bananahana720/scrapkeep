extends SceneTree

const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")

# A combat telegraph on a slope is drawn on the ground under each mark, so its drawn
# height band ends where contains() ends, uphill and downhill.

const SLOPE := 0.2
const TOLERANCE := 0.8
const T := preload("res://tests/support/t.gd")

class Slope:
	func height(_x: float, z: float) -> float:
		return SLOPE * z

var _t := T.new("telegraph_slope_test")


func _initialize() -> void:
	_run.call_deferred()


func _drawn_gap(painter, lane, z: float) -> float:
	var gap := -INF
	var layers: Dictionary = painter.drawn_layers()
	for layer in layers:
		var verts: PackedVector3Array = layers[layer]["vertices"]
		for v in verts:
			if absf(v.z - z) <= 1.0:
				var top := _contained_top(lane, v.z)
				if top > -INF:
					gap = maxf(gap, v.y - top)
	return gap


func _contained_top(lane, z: float) -> float:
	var top := -INF
	var y := -2.0
	while y < 12.0:
		if lane.contains(Vector3(0.0, y, z)):
			top = y
		y += 0.05
	return top


func _check(name: String, ok: bool, detail: String) -> void:
	_t.check(name, ok, detail)


func _run() -> void:
	# A floor mark is lit, not meshed: this reads the painter's, as for a mark it still draws.
	GroundLight.floor_light = false
	var world := Node3D.new()
	root.add_child(world)
	var lane = Telegraph.lane(world, Slope.new(), Threat.Type.LANE, Vector3.ZERO, Vector3(0, 0, 1), 20.0, 3.0, 3.5)
	var painter = lane.painter()
	for z in [0.0, 20.0]:
		var gap := _drawn_gap(painter, lane, z)
		_check("slope z=%.0f" % z, absf(gap) <= TOLERANCE, "highest drawn mark vs contains top: %.2f" % gap)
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
