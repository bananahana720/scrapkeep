extends RefCounted

const GAME_PATH := "res://src/game.gd"
const CLEAR_SCREEN_PATH := "res://tests/support/clear_screen.gd"
const DEFAULT_TABLE := "park"
const LEGACY_TABLES := ["default", "alpha", "slice"]
const MAX_BOOT_FRAMES := 600


static func validate_options(options: Dictionary) -> String:
	if options.has("table"):
		var table_name: String = String(options["table"]).strip_edges()
		if table_name == "":
			return "table must be non-empty"
		if LEGACY_TABLES.has(table_name):
			return "legacy table '%s' is disallowed in GameFixture" % table_name
	if options.has("settle_frames") and int(options["settle_frames"]) < 0:
		return "settle_frames must be >= 0"
	return ""


static func spawn(tree: SceneTree, options: Dictionary = {}) -> Node:
	var problem: String = validate_options(options)
	assert(problem == "", "GameFixture.spawn: %s" % problem)
	var game_script: GDScript = load(GAME_PATH) as GDScript
	assert(game_script != null, "GameFixture.spawn failed to load %s" % GAME_PATH)
	var raw_game: Variant = game_script.new()
	assert(raw_game is Node, "GameFixture.spawn expected %s to instantiate a Node" % GAME_PATH)
	var game: Node = raw_game
	game.set("table", String(options.get("table", DEFAULT_TABLE)))
	return await boot_node(tree, game, options)


static func boot_node(tree: SceneTree, game: Node, options: Dictionary = {}) -> Node:
	var problem: String = validate_options(options)
	assert(problem == "", "GameFixture.boot_node: %s" % problem)
	game.set("test_mode", bool(options.get("test_mode", true)))
	if options.has("table"):
		game.set("table", String(options["table"]))
	if options.has("music_leads"):
		game.set("music_leads", bool(options["music_leads"]))
	tree.root.add_child(game)
	var waited: int = 0
	while game.get("flow") == null and waited < MAX_BOOT_FRAMES:
		await tree.process_frame
		waited += 1
	assert(game.get("flow") != null, "GameFixture.boot_node timed out waiting for game.flow")
	await step_frames(tree, int(options.get("settle_frames", 2)))
	if options.has("bot_driven"):
		game.set("bot_driven", bool(options["bot_driven"]))
	var raw_ctx: Variant = game.get("ctx")
	if options.has("calm") and raw_ctx is Object:
		var ctx_obj: Object = raw_ctx
		ctx_obj.set("calm", bool(options["calm"]))
	if options.has("class_index"):
		await start_run(tree, game, int(options["class_index"]), bool(options.get("clear_screen", false)))
	return game


static func start_run(tree: SceneTree, game: Node, class_index: int = 0, clear_screen: bool = false) -> void:
	var raw_flow: Variant = game.get("flow")
	assert(raw_flow is Object, "GameFixture.start_run requires booted game.flow")
	var flow_obj: Object = raw_flow
	@warning_ignore("return_value_discarded")
	flow_obj.call("press_start")
	@warning_ignore("return_value_discarded")
	flow_obj.call("choose_class", class_index)
	await step_frames(tree, 2)
	if clear_screen:
		var clear_script: GDScript = load(CLEAR_SCREEN_PATH) as GDScript
		assert(clear_script != null, "GameFixture.start_run failed to load %s" % CLEAR_SCREEN_PATH)
		@warning_ignore("return_value_discarded")
		clear_script.call("now", game)


static func step_frames(tree: SceneTree, count: int) -> void:
	for _i: int in range(maxi(0, count)):
		await tree.process_frame


static func teardown(tree: SceneTree, game: Node) -> void:
	if game == null or not is_instance_valid(game):
		return
	game.set("bot_driven", true)
	if game.get_parent() != null:
		game.get_parent().remove_child(game)
	game.free()
	await tree.process_frame
