# smoke: timeout=900s (six parks, each continued twice)
extends SceneTree

# Continue behind the moving cover does its work a piece a picture. In every park it must end in the very state that
# the same Continue in one go ends in, and it must really be divided.

const Continued := preload("res://tests/support/continued_run.gd")
const InPieces := preload("res://src/core/in_pieces.gd")
const T := preload("res://tests/support/t.gd")
const PIECES_MIN := 40

var _t := T.new("continue_in_pieces_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "continue_in_pieces_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	for stage in range(1, 7):
		await _park(stage)
	await _same_evening()
	_c.close()
	quit(_t.verdict())


func _park(stage: int) -> void:
	var game = _c.game
	if game.run.stage != stage:
		game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	game.run.add_scrap(20 + stage, game.player.ball_position())
	game.run.add_cogs(100 + stage)
	for id in ["hot_rivets", "long_barrel"]:
		game.run.add_part(id, "test")
	game.run.hp = game.run.max_hp * 0.61
	var opened := 0
	for s in game.world.activities.sites:
		if s.wall != null and not s.done and opened < 2:
			game.world.activities.carve_near(s.global_position, 0.5)
			opened += 1
	for cage in game.world.rescue.cages.slice(0, 1):
		game.world.rescue.complete(cage.quest)
		opened += 1
	await _c.ticks(3)
	_t.check("%d: something was opened" % stage, opened > 0, "%d" % opened)
	game.flow.keep_now()
	var before: Dictionary = _c.held()
	_t.check("%d: Continue in one go goes on" % stage, await _c.again())
	var whole: Dictionary = await _state()
	_t.eq("%d: and keeps the run" % stage, _c.difference(before, whole.held), "")
	var seen: Dictionary = await _continue_covered()
	_t.check("%d: Continue under the cover goes on" % stage, seen.rolls, str(seen))
	_t.check("%d: it is divided, and moves on while pictures are drawn" % stage, seen.pieces >= PIECES_MIN and seen.pictures >= 4, str(seen))
	_t.check("%d: what was prepared for the park stands until its last piece" % stage, seen.prepared != 0 and seen.kept, str(seen))
	_t.check("%d: the world stands still until everything is in its place" % stage, seen.held_still, str(seen))
	var divided: Dictionary = await _state()
	_t.check("%d: and is let go then" % stage, not _stands(seen.prepared))
	if T.plant_active("--plant-difference"):
		divided.at = Vector3.ZERO
	for key in whole:
		if key == "held":
			_t.eq("%d: the run is the same both ways" % stage, _c.difference(whole.held, divided.held), "")
		else:
			_t.eq("%d: %s the same both ways" % [stage, key], divided[key], whole[key])


# From the press on Continue up to the picture in which the ball is free.
func _continue_covered() -> Dictionary:
	_c.close()
	_c.boot()
	await _c.frames(2)
	return await _press_continue()


# Out to the title and on again without closing the game.
func _same_evening() -> void:
	# No key counts until the cover has opened.
	while _c.game.launch_take.busy():
		await process_frame
	_c.game.flow.show_title()
	await _c.frames(2)
	var here: int = _c.game.flow.waiting_stage()
	var seen: Dictionary = await _press_continue()
	_t.check("back at the title Continue goes on", seen.rolls and _c.game.run.stage == here, str(seen))


func _stands(id: int) -> bool:
	return is_instance_id_valid(id) and not instance_from_id(id).is_queued_for_deletion()


func _press_continue() -> Dictionary:
	var game = _c.game
	game.launch_take.force_live = not T.plant_active("--plant-one-go")
	game.continue_run()
	var seen := {"rolls": false, "pieces": InPieces.done if InPieces.is_open() else 0, "pictures": 0, "held_still": true, "prepared": 0, "kept": true}
	for i in 6000:
		if not InPieces.is_open() and game.flow.in_play():
			break
		await process_frame
		if InPieces.is_open():
			seen.pictures += 1
			seen.held_still = seen.held_still and paused
			if seen.prepared == 0 and game.has_node("ParkAhead"):
				seen.prepared = game.get_node("ParkAhead").get_instance_id()
			if T.plant_active("--plant-drop-early") and seen.pictures == 6 and _stands(seen.prepared):
				instance_from_id(seen.prepared).free()
			seen.kept = seen.kept and _stands(seen.prepared)
		if seen.pictures > 0:
			seen.pieces = InPieces.done
	seen.rolls = game.flow.in_play() and not InPieces.is_open()
	return seen


func _state() -> Dictionary:
	var game = _c.game
	var ctx = game.ctx
	var out := {
		"held": _c.held(),
		"stage": game.run.stage,
		"flow": game.flow.state_name(),
		"at": game.player.ball_position().snappedf(0.01),
		"yaw": snappedf(game.camera.yaw, 0.001),
		"hp": snappedf(game.run.hp, 0.01),
		"chance": ctx.rng.state,
		"companion": game.flow.profile_companion(),
	}
	# What the park goes on building in play, both ways.
	await _c.built()
	var pieces = ctx.destructibles
	out.merge({
		"jobs": game.world.activities.sites.map(func(s): return [s.given_id, s.done, s.global_position.snappedf(0.01)]),
		"cages": game.world.rescue.cages.map(func(c): return [c.quest, c.spent]),
		"devices": game.world.interact.devices.map(func(d): return [d.id, d.global_position.snappedf(0.01)]),
		"machines": game.world.contraptions.keys(),
		"breakables": pieces.ids().map(func(id): return [id, pieces.state_of(id), pieces.hp_of(id)]) if pieces != null else [],
		"beacon": game.beacon.global_position.snappedf(0.01),
	})
	return out
