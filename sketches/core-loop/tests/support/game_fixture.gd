extends RefCounted

const Game := preload("res://src/game.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

const MAX_BOOT_FRAMES := 600


static func spawn(tree: SceneTree, options: Dictionary = {}) -> Node:
	var game := Game.new()
	game.test_mode = bool(options.get("test_mode", true))
	if options.has("table"):
		game.table = String(options["table"])
	if options.has("music_leads"):
		game.music_leads = bool(options["music_leads"])
	tree.root.add_child(game)
	var waited := 0
	while game.flow == null and waited < MAX_BOOT_FRAMES:
		await tree.process_frame
		waited += 1
	await step_frames(tree, int(options.get("settle_frames", 2)))
	if options.has("bot_driven"):
		game.bot_driven = bool(options["bot_driven"])
	if options.has("calm") and game.ctx != null:
		game.ctx.calm = bool(options["calm"])
	if options.has("class_index"):
		await start_run(tree, game, int(options["class_index"]), bool(options.get("clear_screen", false)))
	return game


static func start_run(tree: SceneTree, game: Node, class_index: int = 0, clear_screen: bool = false) -> void:
	game.flow.press_start()
	game.flow.choose_class(class_index)
	await step_frames(tree, 2)
	if clear_screen:
		ClearScreen.now(game)


static func step_frames(tree: SceneTree, count: int) -> void:
	for _i in range(maxi(0, count)):
		await tree.process_frame


static func teardown(tree: SceneTree, game: Node) -> void:
	if game == null or not is_instance_valid(game):
		return
	game.bot_driven = true
	if game.get_parent() != null:
		game.get_parent().remove_child(game)
	game.free()
	await tree.process_frame
