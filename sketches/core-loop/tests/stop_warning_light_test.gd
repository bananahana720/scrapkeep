extends SceneTree

# The two headlights that warn of a hit from out of view lie flat on whatever the camera looks at, also on a wall that
# runs along the view.
const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

const ROOM_AT := Vector3(0.0, 900.0, 0.0)
const WALL_M := Vector3(0.5, 40.0, 80.0)
const WALL_BESIDE_M := 1.5
const TURNS: Array[float] = [0.0, 1.0, 90.0, 180.0, 235.0, 270.0]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("stop_warning_light_test")
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.set_frozen(true)
	game.player.reset_to(ROOM_AT)
	var signs: Node3D = game.hud.stop_warning
	var cam := Camera3D.new()
	root.add_child(cam)
	for turn in TURNS:
		for side: float in [-1.0, 1.0]:
			var turned := Transform3D(Basis(Vector3.UP, deg_to_rad(turn)), ROOM_AT)
			var wall := StaticBody3D.new()
			var solid := CollisionShape3D.new()
			solid.shape = BoxShape3D.new()
			solid.shape.size = WALL_M
			wall.add_child(solid)
			wall.transform = turned * Transform3D(Basis.IDENTITY, Vector3(side * (WALL_BESIDE_M + WALL_M.x * 0.5), 0.0, 0.0))
			root.add_child(wall)
			cam.global_transform = turned
			for i in 2:
				await physics_frame
			var from: Vector3 = turned * Vector3(side * 20.0, 0.0, 0.0)
			var shown: bool = signs._place_pair(signs._pairs[0], cam, from, 0.5)
			var off: Vector3 = -side * turned.basis.x
			var flat := shown
			var apart := 0.0
			if shown:
				for light in signs._pairs[0]:
					var on: Basis = light[0].global_basis
					flat = flat and is_equal_approx(on.determinant(), 1.0) and on.y.dot(off) > 0.999
				apart = signs._pairs[0][0][0].global_position.distance_to(signs._pairs[0][1][0].global_position)
			t.check("both lights lie on a wall to the %s, view turned %.0f degrees" % ["left" if side < 0.0 else "right", turn],
				flat and apart > 1.0, "shown %s, flat %s, %.2f m apart" % [shown, flat, apart])
			wall.free()
	quit(t.verdict())
