extends SceneTree

# The two headlights that warn of a hit from out of view lie flat on whatever the camera looks at, also on a wall that
# runs along the view.
const StopWarning := preload("res://src/presentation/stop_warning.gd")
const T := preload("res://tests/support/t.gd")

const TURNS: Array[float] = [0.0, 1.0, 45.0, 90.0, 180.0, 235.0, 270.0]
const TILTS: Array[float] = [0.0, 25.0, 60.0]


func _initialize() -> void:
	var t := T.new("stop_warning_light_test")
	for turn in TURNS:
		for tilt in TILTS:
			var view := Basis(Vector3.UP, deg_to_rad(turn)) * Basis(Vector3.RIGHT, -deg_to_rad(tilt))
			for ground: Array in [["the floor", Vector3.UP], ["a wall to the left", view.x], ["a wall to the right", -view.x],
				["a wall ahead", Vector3(view.z.x, 0.0, view.z.z).normalized()], ["a wall across the world", Vector3.RIGHT]]:
				var lies := StopWarning.lying_on(ground[1], view)
				t.check("a light lies flat on %s, view turned %.0f and tilted %.0f degrees" % [ground[0], turn, tilt],
					lies.is_equal_approx(lies.orthonormalized()) and is_equal_approx(lies.determinant(), 1.0) and lies.y.is_equal_approx(ground[1]), str(lies))
	quit(t.verdict())
