extends SceneTree
# A machine the ball wrecks folds against the ball, and what is left of it lies on the ground: on its metal, on a side.
# guards: src/presentation/enemy_motion.gd fling_parts
# guards: src/presentation/enemy_clips.gd squeezed

@warning_ignore_start("return_value_discarded")

const T := preload("res://tests/support/t.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const Thunder := preload("res://src/core/thunder.gd")

var _t := T.new("wreck_falls_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	EnemyMotion.headless_idle = true
	_folds()
	for hz: int in [60, 90, 120]:
		_falls(hz, "a tall box", _box(Vector3(1.4, 2.4, 1.8)))
		var barrel := CylinderMesh.new()
		barrel.height = 2.0
		barrel.top_radius = 0.7
		barrel.bottom_radius = 0.7
		_falls(hz, "a barrel", barrel)
	quit(_t.verdict())


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


# The side the ball struck is always where the blow has got to, so the ball never stands inside the machine.
func _folds() -> void:
	var way := Vector3(0.6, 0.0, 0.8)
	var inside := 0.0
	var shortest := 1.0
	for step in 40:
		var near := step * 0.05
		var fold := Thunder.fold(near, 0.0, 2.0)
		var short := 1.0 - fold / 2.0
		var shape: Basis = EnemyClips.squeezed(way, short, 0.0)
		shortest = minf(shortest, (shape * way).dot(way))
		var struck := near - fold * 0.5 - (shape * way).dot(way)
		if fold < 2.0 * float(Thunder.FOLDS["most"]):
			inside = maxf(inside, near - 1.0 - struck)
	_t.check("the struck side goes with the ball", inside < 0.001, "%.3f m inside" % inside)
	_t.check("and it gives way no more than it may", is_equal_approx(shortest, 1.0 - float(Thunder.FOLDS["most"])), "%.2f" % shortest)
	Thunder.on = false
	_t.check("the old feel folds nothing", Thunder.fold(1.0, 0.0, 2.0) == 0.0)
	Thunder.reset_for_tests()


func _falls(hz: int, what: String, mesh: Mesh) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	body.position = Vector3(0.0, 1.6, 0.0)
	var rows := [{"node": body, "weight": 1.6, "rolls": false}]
	var wreck := EnemyMotion.fling_parts(rows, stage, Vector3.RIGHT, func(_x: float, _z: float) -> float: return 0.0, 18.0)
	var piece := wreck.get_child(0) as MeshInstance3D
	var lies_at := -1.0
	var lowest := INF
	var stands := 1.0
	# Before it begins to shrink.
	var ticks := roundi((EnemyMotion.SECONDS_MAX + EnemyMotion.LAND_REST - EnemyMotion.SECONDS_MAX * EnemyMotion.SHRINK) * hz)
	var was := Transform3D.IDENTITY
	for tick in ticks:
		wreck.call("_physics_process", 1.0 / hz)
		lowest = minf(lowest, _under(body))
		if lies_at < 0.0 and piece.global_transform == was:
			lies_at = float(tick) / hz
		was = piece.global_transform
	stands = absf(piece.global_basis.y.normalized().y)
	_t.check("%s comes to rest at %d Hz" % [what, hz], lies_at > 0.0, "%.2f s" % lies_at)
	_t.check("%s lies on its side at %d Hz" % [what, hz], stands < 0.05, "%.2f upright" % stands)
	_t.check("%s touches the ground with its metal at %d Hz" % [what, hz], absf(_under(body)) < 0.06, "%.3f m" % _under(body))
	_t.check("%s never sinks in at %d Hz" % [what, hz], lowest > -0.06, "%.3f m" % lowest)
	_t.check("%s has its shadow at %d Hz" % [what, hz], body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	stage.free()


# The height of its lowest point over flat ground.
static func _under(view: MeshInstance3D) -> float:
	var low := INF
	for point: Vector3 in view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		low = minf(low, (view.global_transform * point).y)
	return low
