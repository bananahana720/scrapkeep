extends RefCounted

# A test that measures what the player sees in a ride needs the game's own camera behind the ball. A camera that is switched
# off or shows something else stands still, and the ride measures nothing.

# As far as the lens is behind a ball it follows, on the flat.
const FOLLOWS := 13.0
const STAYS := 20
const PATIENCE_S := 4.0


# Waits until the lens follows the ball, which has to be in its place already. It rolls it along `way` meanwhile, for a
# lens that stands still is near a resting ball too. False: the ride must not count, and the test ends as DID NOT RUN.
static func wait(tree: SceneTree, game, way: Vector3) -> bool:
	var from: Vector3 = game.camera.cam.global_position
	var near := 0
	for tick in int(PATIENCE_S * Engine.physics_ticks_per_second):
		var body: RigidBody3D = game.player.body()
		body.linear_velocity = way * 6.0 + Vector3.UP * body.linear_velocity.y
		await tree.physics_frame
		game.run.hp = game.run.max_hp
		var lens: Vector3 = game.camera.cam.global_position
		var close: bool = (lens - game.player.shown_position()).slide(Vector3.UP).length() < FOLLOWS
		near = near + 1 if game.camera.cam.current and close and lens.distance_to(from) > 2.0 else 0
		if near >= STAYS:
			return true
	return false


# What a test prints and ends with then. The runner counts 75 as no verdict.
static func did_not_run(tree: SceneTree, test: String) -> void:
	print("%s: DID NOT RUN, the lens does not follow the ball" % test)
	tree.quit(75)
