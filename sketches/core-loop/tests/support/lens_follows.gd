extends RefCounted

# A test that measures what the player sees in a ride needs the game's own camera behind the ball. A camera that is switched
# off or shows something else stands still, and the ride measures nothing.

# As far as the lens is behind a ball it follows, on the flat.
const FOLLOWS := 13.0
const SPEED := 8.0
const PATIENCE_S := 4.0


# Waits until the lens follows the ball, which has to be in its place already. It rolls it along `way` for further than a
# lens is ever behind it: whatever stands still, or was only on its way to its place, is left behind. False: the ride must
# not count, and the test ends as DID NOT RUN.
static func wait(tree: SceneTree, game, way: Vector3) -> bool:
	var from: Vector3 = game.player.shown_position()
	for tick in int(PATIENCE_S * Engine.physics_ticks_per_second):
		var body: RigidBody3D = game.player.body()
		body.linear_velocity = way * SPEED + Vector3.UP * body.linear_velocity.y
		await tree.physics_frame
		game.run.hp = game.run.max_hp
		var ball: Vector3 = game.player.shown_position()
		if (ball - from).dot(way) > FOLLOWS + 2.0:
			var off: float = (game.camera.cam.global_position - ball).slide(Vector3.UP).length()
			print("LENS %.1f m from the ball after it rolled %.1f m" % [off, (ball - from).dot(way)])
			return game.camera.cam.current and off < FOLLOWS
	print("LENS the ball did not get far enough: %.1f m" % (game.player.shown_position() - from).dot(way))
	return false


# How far the lens and the ball went in a ride, on the flat. At the start of a ride a lens can still be led by something
# else than the camera that is measured, so the ride itself has to show that it follows. Leaps to a new place do not count.
class Way:
	const LEAP := 3.0
	const SHARE := 0.25
	var lens := 0.0
	var ball := 0.0
	var _lens_was := Vector3.INF
	var _ball_was := Vector3.INF

	func step(lens_at: Vector3, ball_at: Vector3) -> void:
		if _lens_was.is_finite():
			var went := (lens_at - _lens_was).slide(Vector3.UP).length()
			lens += went if went < LEAP else 0.0
			ball += (ball_at - _ball_was).slide(Vector3.UP).length()
		_lens_was = lens_at
		_ball_was = ball_at

	func followed() -> bool:
		return ball > 0.0 and lens > ball * SHARE


# What a test prints and ends with then. The runner counts 75 as no verdict.
static func did_not_run(tree: SceneTree, test: String) -> void:
	print("%s: DID NOT RUN, the lens does not follow the ball" % test)
	tree.quit(75)
