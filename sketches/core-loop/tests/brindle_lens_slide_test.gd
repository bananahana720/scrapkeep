extends SceneTree
# The lens beside Brindle's hull and at the rim: from one picture to the next it slides and never jumps.
# Balls roll about the bowl and past his hull while the player turns the view, at 60, 90 and 120 pictures a second.
# What counts is how the sightline moves the lens beside the place the camera gave it.
#
# Evidence limit: the sightline rule on the standing ship, with a camera that keeps one distance.
# PLANT --plant-instant -> [the lens slides past his hull and along the rim]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const View := preload("res://src/boss/brindle_view.gd")
const T := preload("res://tests/support/t.gd")

const RIDES := 120
const RIDE_S := 1.5
# The farthest it may move the lens in a sixtieth of a second.
const STEP_M := 0.8

var _t := T.new("brindle_lens_slide_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	await physics_frame
	for hz: int in [60, 90, 120]:
		_rides(hz)
	_game.free()
	quit(_t.verdict())


func _rides(hz: int) -> void:
	var view = _boss.works.get_node("Sightline")
	view.set_process(false)
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var arena = _boss.arena
	var hull: Transform3D = _boss.ship.global_transform.orthonormalized().affine_inverse()
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var steps := 0
	var most := 0.0
	var low := 0
	var stays := 0
	for ride in RIDES:
		# Every other ball passes close by his hull, the rest roll high on the bank.
		var by_hull := ride % 2 == 0
		var at: Vector3 = _boss.ship.global_position if by_hull else arena.global_position
		at += Vector3.BACK.rotated(Vector3.UP, dice.randf() * TAU) * (dice.randf_range(9.0, 14.0) if by_hull else dice.randf_range(44.0, 54.0))
		var rolls := Vector3.BACK.rotated(Vector3.UP, dice.randf() * TAU) * dice.randf_range(4.0, 20.0)
		var yaw := dice.randf() * TAU
		var turn := dice.randf_range(-2.0, 2.0)
		var last := Vector3.INF
		var pictures := int(hz * RIDE_S)
		for k in pictures + hz:
			# At last ball and view stand still, and the lens gets where it is going.
			if k < pictures:
				at += rolls / hz
				yaw += turn / hz
				if arena.radius_of(at) > 56.0:
					at = arena.global_position + (at - arena.global_position).slide(Vector3.UP).limit_length(56.0)
			var ball := Vector3(at.x, arena.ground(at) + 1.05, at.z)
			lens.global_basis = Basis.from_euler(Vector3(-0.2, yaw, 0.0))
			var given := ball + lens.global_basis.z * 8.5
			lens.global_position = given
			if T.plant_active("--plant-instant"):
				view.clear_view(lens, ball)
			else:
				view.clear_view(lens, ball, 1.0 / hz)
			var moved := (lens.global_position - given) * lens.global_basis
			if last.is_finite() and k > 0:
				most = maxf(most, moved.distance_to(last))
				steps += int(moved.distance_to(last) > STEP_M)
			last = moved
			low += int(lens.global_position.y < arena.ground(lens.global_position) + 0.3)
		stays += int(View.CHASSIS.grow(-0.05).has_point(hull * lens.global_position))
		view.forget_lens()
	_t.check("the lens slides past his hull and along the rim", steps == 0,
		"%d steps over %.1f m at %d pictures a second, the longest %.2f m" % [steps, STEP_M, hz, most])
	_t.check("on its way it stays over the bowl", low == 0, "%d pictures" % low)
	_t.check("it never rests inside his hull", stays == 0, "%d of %d" % [stays, RIDES])
	lens.free()
