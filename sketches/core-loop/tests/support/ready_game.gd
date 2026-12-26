extends RefCounted

# The game as the ready check plays it (tests/support/ready_play.gd): the scene the project names as its first, which
# starts the game as it does for the player, on the run the player gets, with one seed. Only the save folder and what
# test_mode leaves out differ.
# Every line the check reads begins with READY; the last one is `READY end`, and a run without it ended early.

const SimClock := preload("res://src/core/sim_clock.gd")
const Intent := preload("res://src/movement/intent.gd")

const FIRST_SCENE := "application/run/main_scene"
const GAME_SCRIPT := "res://src/game.gd"
const TABLE := "park"
const SEED := 7
const READY_TICKS := 4000
const LEAST_TICKS := 45

var tree: SceneTree
var game
var source := Intent.Scripted.new()
var failed := 0


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree


func check(label: String, ok: bool, detail := "") -> bool:
	if not ok:
		failed += 1
	print("READY %s %s%s" % ["ok" if ok else "FAIL", label, " (%s)" % detail if detail else ""])
	return ok


# Says nothing when all is well, for checks made thousands of times.
func check_quiet(label: String, ok: bool) -> void:
	if not ok:
		check(label, false)


static func words(flag: String, usual: String) -> PackedStringArray:
	for word in OS.get_cmdline_user_args():
		if word.begins_with(flag):
			return word.trim_prefix(flag).split(",", false)
	return usual.split(",", false)


# With `same` the game's clock is the count of its ticks and nothing is built on the side, so that two runs are alike.
func boot(same: bool) -> bool:
	seed(SEED)
	SimClock.ticks = same
	var first := str(ProjectSettings.get_setting(FIRST_SCENE))
	var scene := load(first) as PackedScene
	if not check("the first scene %s loads" % first, scene != null):
		return false
	tree.node_added.connect(_meet)
	tree.root.add_child(scene.instantiate())
	for i in READY_TICKS:
		if game != null and game.flow != null and tree.current_scene == game:
			break
		await tree.process_frame
	tree.node_added.disconnect(_meet)
	if not check("the first scene hands over to the game", game != null and tree.current_scene == game):
		return false
	if not check("the game stands", game.flow != null):
		return false
	game.screens.prologue_enabled = false
	return true


# The first scene adds the game by itself; this is told before the game sets itself up.
func _meet(node: Node) -> void:
	var script := node.get_script() as Script
	if game == null and script != null and script.resource_path == GAME_SCRIPT:
		game = node
		game.test_mode = true
		game.table = TABLE


func start_run() -> void:
	game.run.run_seed_override = SEED
	game.flow.show_title()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.source = source


func enter(stage: int) -> bool:
	if game.flow.stage() != stage or not game.flow.in_stage():
		game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in READY_TICKS:
		await tree.physics_frame
		if i >= LEAST_TICKS and game.ctx.terrain.is_ready(stage):
			break
	# The table the player gets names its parks "park_...": the retired one does not.
	var place := str(game.ctx.stages.of(stage).get("map", ""))
	return check("stage %d stands" % stage, game.ctx.terrain.is_ready(stage) and place.begins_with("park_"), place)


func end() -> void:
	if is_instance_valid(game):
		game.free()
		await tree.process_frame
	print("READY end, %d failed" % failed)
	tree.quit(1 if failed else 0)
