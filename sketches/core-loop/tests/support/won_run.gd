extends RefCounted

# The steps of a won run, taken through the game's own calls, for tests that need what follows one.

const WAIT_FRAMES := 60 * 30
const Harness := preload("res://tests/doubles/module_harness.gd")


static func final_world(game) -> int:
	return game.ctx.stages.world_of(game.ctx.stages.COUNT)


static func frames(game, n: int) -> void:
	for i in n:
		await game.get_tree().physics_frame


# False when it never happened.
static func until(game, done: Callable) -> bool:
	for i in WAIT_FRAMES:
		if done.call():
			return true
		await game.get_tree().physics_frame
	return false


# A Warden or a boss that has fallen, without the fight. The game takes a Warden's death for this Warden's only when it
# has no health left; without that a stage opens by the way out kept for a Warden that vanished.
static func fell(body) -> void:
	if "hp" in body:
		body.hp = 0.0
	body.died.emit(body.global_position, 0)
	body.queue_free()


# The world's arena, won by its Warden's death. The last world's win is left being told.
static func beat(game, world: int) -> void:
	Harness.enter_world(game, world)
	await frames(game, 30)
	fell(Harness.target(Harness.module(game, world)))
	await frames(game, 2)
	if world != final_world(game):
		await until(game, func(): return game.flow.state_name() != "victory")


static func skip_pictures(game) -> void:
	await frames(game, 120)
	if not is_instance_valid(game.screens.ending_sequence):
		return
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	game.screens._input(key)
	await frames(game, 5)


# From the last win through the pictures and the ride in the hole, left early, to the run's numbers.
static func ride_to_summary(game) -> bool:
	await until(game, func(): return game.flow.state_name() == "lap" or game.screens.ending_sequence != null)
	await skip_pictures(game)
	if not await until(game, func(): return game.flow.state_name() == "lap"):
		return false
	game.flow.lap.leave()
	return await until(game, func(): return game.flow.state_name() == "summary")
