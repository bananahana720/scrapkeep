extends SceneTree
# guards: src/presentation/enemy_clips.gd squeezed

@warning_ignore_start("return_value_discarded")

const T := preload("res://tests/support/t.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const Thunder := preload("res://src/core/thunder.gd")

var _t := T.new("wreck_folds_test")


# The side the ball struck is always where the blow has got to, so the ball never stands inside the machine.
func _initialize() -> void:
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
	quit(_t.verdict())
