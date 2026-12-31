extends SceneTree
# guards: src/dev/agent_play.gd _near
# guards: src/world/world.gd _on_stage_content_cleared

const Game := preload("res://src/game.gd")
const RunStore := preload("res://src/core/run_store.gd")
const DIR := "user://boss_entrance_continue_test/"
const PATH := DIR + "run.json"

var _failures := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_run.call_deferred()


func _run() -> void:
	var writer := Game.new()
	writer.test_mode = true
	root.add_child(writer)
	writer.flow.press_start()
	writer.flow.choose_class(0)
	writer.run.add_cogs(17)
	var stages = writer.ctx.stages
	var worlds: Array = stages.worlds()
	var cases := []
	for world in worlds:
		var last: int = stages.last_of(world)
		writer.flow.enter_stage(last, Vector3.FORWARD, false)
		if world == worlds.front():
			cases.append(_as_saved(writer.run.to_entrance_doc(writer.player.tree)))
		writer.run.landed = true
		cases.append(_as_saved(writer.run.to_cleared_doc(writer.player.tree, Vector3.FORWARD)))
	writer.free()
	for doc in cases:
		_check(doc)
		await process_frame
	print("boss_entrance_continue_test: %s" % ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)


# The game writes a save the moment it is made. Until then a document still follows the run into the next park,
# so one that is kept for later is copied here.
func _as_saved(doc: Dictionary) -> Dictionary:
	return doc.duplicate(true)


func _check(doc: Dictionary) -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	var written: bool = RunStore.new(PATH).save(doc) == ""
	# test_mode preloads Brindle. A player pressing Continue at a cold title has no boss yet.
	var game := Game.new()
	game.storage_dir = DIR
	game.run_store_path = PATH
	root.add_child(game)
	var offered: bool = game.flow.continue_ready
	# --plant-first-park-stays: the arena is told its park is loaded already, so the first one is not given up.
	if doc.get("cleared", false) and "--plant-first-park-stays" in OS.get_cmdline_user_args():
		game.ctx.terrain.stage = int(doc.stage)
	game.request_play("resume")
	var arena: bool = doc.get("cleared", false)
	var state: String = game.flow.state_name()
	var fighting: bool = game.ctx.boss != null and game.ctx.boss.active()
	var ok: bool = written and offered and game.run.stage == int(doc.stage) and game.run.cogs == int(doc.cogs) \
		and state == ("boss" if arena else "stage") and game.flow.in_arena == arena and fighting == arena
	print("[%s stage %d] offered %s, entered %s on %d, fighting %s -> %s" % [
		"boss" if arena else "park", doc.stage, offered, state, game.run.stage, fighting, "PASS" if ok else "FAIL"])
	if not ok:
		_failures += 1
	if arena and int(doc.stage) < game.ctx.stages.COUNT:
		_check_next_ground(game, int(doc.stage) + 1)
	game.free()
	DirAccess.remove_absolute(PATH)


# The park after the boss is drawn: its ground has one of the two pictures.
func _check_next_ground(game: Node3D, next: int) -> void:
	var terrain = game.ctx.terrain
	terrain.prepare(next)
	var drawn: bool = terrain.park_ground(next) != null and terrain.park_ground(next).terrain3d != null
	print("[after the boss, park %d] behind the arena park %d, ground drawn %s -> %s" % [
		next, terrain.stage, drawn, "PASS" if drawn else "FAIL"])
	if not drawn:
		_failures += 1
