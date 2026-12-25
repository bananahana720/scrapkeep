extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const T := preload("res://tests/support/t.gd")

# The run is closed at the worst moments: with cards open, in the air, in the middle of a Warden fight. Then the file is
# damaged, and in the end the run dies.

var _t := T.new("run_continue_moments_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_moments_test")
	_run.call_deferred()


func _offers(game) -> Array:
	var tree = game.player.tree
	return tree.offered(tree.class_id, tree.picks.size() + 1).map(func(node): return node.id)


func _at_gate(game) -> bool:
	var ball: Vector3 = game.player.ball_position()
	return LockRows.before_warden(game.ctx.terrain.map().title).distance_to(Vector2(ball.x, ball.z)) < 3.0


func _run() -> void:
	await _c.start(1)
	var game = _c.game
	game.run.add_cogs(1756)
	game.run.add_part("boost_coil", "test")
	var entrance: Vector3 = game.run.snapshot_value("entry_position")

	# Cards open: the pilot's first pair and the start pick.
	if not game.player.tree.pending():
		game.player.tree.open_checkpoint()
	var cards := _offers(game)
	var picks: Array = game.run.start_pick_options()
	_t.check("cards are open", game.player.tree.pending() and cards.size() == 2, str(cards))
	game.flow.keep_now()
	var before: Dictionary = _c.held()
	_t.check("Continue with cards open", await _c.again())
	game = _c.game
	_t.eq("the run with cards open is as it was", _c.difference(before, _c.held()), "")
	_t.check("the same cards are offered", game.player.tree.pending() and _offers(game) == cards, "%s, were %s" % [_offers(game), cards])
	_t.eq("the same start picks are offered", game.run.start_pick_options(), picks)

	# Leaving in an orderly way writes at once: by closing the window, by the pause menu, by going to the title.
	for way in ["window", "pause", "title"]:
		game.run.add_cogs(10)
		var cogs: int = game.run.cogs
		_c.leave(way)
		_t.check("Continue after leaving by the %s" % way, await _c.again())
		game = _c.game
		_t.eq("the last cogs were written by the %s" % way, game.run.cogs, cogs)

	# Opening the pause menu asks for the file and does not wait for the disk, not even behind a write that is under way.
	# The file comes while the game stands still.
	game.ctx.given.keep("a_long_list", func() -> Array: return range(1000000))
	game.flow.keep_soon()
	game.ctx.given.keep("a_long_list", func() -> int: return 0)
	game.run.add_cogs(10)
	game.get_node("PauseMenu").open()
	_t.check("the pause menu is open and has not waited", paused and game.get_node("PauseMenu").is_open() and game.flow.keeping())
	for i in 6000:
		if not game.flow.keeping():
			break
		await process_frame
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_c.path + ".park"))
	_t.check("the file holds the last cogs while the game is paused", paused and int(file.now.run.cogs) == game.run.cogs, "%d of %d" % [file.now.run.cogs, game.run.cogs])
	game.get_node("PauseMenu").close()

	# In the air, badly hurt.
	game.player.reset_to(entrance + Vector3.UP * 60.0, Vector3(20.0, 5.0, 0.0))
	game.run.hp = 3.0
	game.flow.keep_now()
	before = _c.held()
	_t.check("Continue from the air", await _c.again())
	game = _c.game
	_t.eq("the run in the air is as it was", _c.difference(before, _c.held()), "")
	_t.near("health is a third of the most", game.run.hp, game.run.max_hp * 0.3, 0.5)
	_t.check("the ball is back at the entrance", game.player.ball_position().distance_to(entrance) < 3.0, "%s, entrance %s" % [game.player.ball_position(), entrance])

	# A forge was used: that is the place now, until a Warden's fight begins.
	await _c.built()
	var forge := entrance + Vector3(0.0, 1.0, -25.0)
	forge = game.ctx.terrain.drop_point(forge.x, forge.z, 1.0)
	game.player.reset_to(forge)
	game.events.world_fact.emit("forge_sold", forge)
	game.flow.keep_now()
	_t.check("Continue after a forge", await _c.again())
	game = _c.game
	_t.check("the ball stands at the forge", game.player.ball_position().distance_to(forge) < 3.0, "%s, forge %s" % [game.player.ball_position(), forge])

	# In the middle of the Warden fight.
	game.events.enemy_struck.emit(game.flow.warden, "ram", 10.0)
	game.run.add_cogs(100)
	game.flow.warden.hp *= 0.5
	_t.check("the Warden is awake and hurt", game.flow.engaged() and game.flow.warden_integrity() < 0.999, "%.3f" % game.flow.warden_integrity())
	game.flow.keep_now()
	before = _c.held()
	_t.check("Continue from a Warden fight", await _c.again())
	game = _c.game
	_t.eq("the run in a fight is as it was", _c.difference(before, _c.held()), "")
	_t.check("the Warden is whole and asleep", game.flow.sealed and not game.flow.engaged() and is_equal_approx(game.flow.warden_integrity(), 1.0) and game.flow.state_name() == "stage")
	_t.check("the ball stands before the Warden's ground", _at_gate(game), str(game.player.ball_position()))

	# Every orderly way out of the fight leads to the same place.
	for way in ["window", "pause", "title"]:
		game.events.enemy_struck.emit(game.flow.warden, "ram", 10.0)
		_t.check("the fight goes on before the %s" % way, game.flow.engaged())
		_c.leave(way)
		_t.check("Continue from the fight after the %s" % way, await _c.again())
		game = _c.game
		_t.check("the ball stands there after the %s" % way, _at_gate(game) and not game.flow.engaged(), str(game.player.ball_position()))

	# A damaged file costs the park's progress, never the run.
	game.run.add_cogs(5)
	game.flow.keep_now()
	var kept: PackedByteArray = FileAccess.get_file_as_bytes(_c.path + ".park")
	_t.check("the progress has a file of its own", not kept.is_empty())
	_c.close()
	_c.put_file(_c.path + ".park", kept.slice(0, kept.size() / 2))
	_c.boot()
	await _c.frames(2)
	game = _c.game
	_t.check("a damaged file does not refuse the run", game.flow.resume_run() and game.run.cogs == 0, "%d cogs" % game.run.cogs)

	# So does one where a value has the wrong kind but the text still reads.
	_c.close()
	var text := kept.get_string_from_utf8()
	_t.check("the file says what is lying about", text.contains("\"lying\":["))
	_c.put_file(_c.path + ".park", text.replace("\"lying\":[", "\"lying\":[7,").to_utf8_buffer())
	_c.boot()
	await _c.frames(2)
	game = _c.game
	_t.check("a wrong kind of value does not refuse the run", game.flow.resume_run() and game.run.cogs == 0, "%d cogs" % game.run.cogs)

	# A retry gives up what the park gave, on the disk as well.
	game.run.add_cogs(77)
	game.flow.keep_now()
	game.flow.retry_stage()
	_t.eq("a retry gives the cogs up", game.run.cogs, 0)
	_t.check("Continue right after a retry", await _c.again())
	game = _c.game
	_t.eq("they do not come back", game.run.cogs, 0)

	# Death ends it, whatever lies on the disk.
	var alive: PackedByteArray = FileAccess.get_file_as_bytes(_c.path)
	game.run.damage(99999.0, "test")
	await _c.frames(2)
	_t.check("the end takes the progress away", not FileAccess.file_exists(_c.path + ".park"))
	_c.close()
	_c.put_file(_c.path + ".park", kept)
	if T.plant_active("--plant-lost-end"):
		_c.put_file(_c.path, alive)
	_c.boot()
	await _c.frames(2)
	_t.check("a dead run is not continued", not _c.game.flow.continue_ready and not _c.game.flow.resume_run())
	_c.close()
	quit(_t.verdict())
