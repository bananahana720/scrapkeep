extends SceneTree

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
			cases.append(writer.run.to_entrance_doc(writer.player.tree))
		writer.run.landed = true
		cases.append(writer.run.to_cleared_doc(writer.player.tree, Vector3.FORWARD))
	writer.free()
	for doc in cases:
		_check(doc)
		await process_frame
	print("boss_entrance_continue_test: %s" % ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)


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
	game.free()
	DirAccess.remove_absolute(PATH)
