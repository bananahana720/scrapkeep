extends RefCounted

# The game as the ready check plays it (tests/support/ready_play.gd): main.tscn itself, on the run the player gets, with one seed.
# Every line the check reads begins with READY; the last one is `READY end`, and a run without it ended early.

const Intent := preload("res://src/movement/intent.gd")

const SCENE := "res://main.tscn"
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


func boot() -> bool:
	seed(SEED)
	var scene := load(SCENE) as PackedScene
	if not check("%s loads" % SCENE, scene != null):
		return false
	game = scene.instantiate()
	game.test_mode = true
	game.table = TABLE
	tree.root.add_child(game)
	for i in READY_TICKS:
		if game.flow != null:
			break
		await tree.process_frame
	if not check("the game stands", game.flow != null):
		return false
	game.screens.prologue_enabled = false
	return true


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
