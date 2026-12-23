extends SceneTree

# Whoever asks for Camp before the title has put it up waits a moment on the title, sees how far it is, and no
# single frame has to make all of it.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("camp_wait_test")
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or not game.gameplay_ready():
		await process_frame
	await process_frame
	var hub = game.camp_hub
	game.staged_boot_override = true
	game.screen_key(KEY_K)
	t.check("Camp is not made in the frame that asks for it", not hub.built and not hub.walking)
	t.check("the title says that something is on its way", game.play_pending())
	var frames := 0
	var last := 0.0
	var falls := 0
	while not hub.walking and frames < 600:
		await process_frame
		frames += 1
		falls += int(hub.how_built() < last)
		last = hub.how_built()
	t.check("then the walk begins by itself", hub.built and hub.walking and not game.play_pending(), "%d frames" % frames)
	var far = hub.root.get_node("FarLand")
	t.check("the first frame of it has the far land, which brings the sky", far.is_ready() and far.is_visible_in_tree(),
		"ready %s, shown %s" % [far.is_ready(), far.is_visible_in_tree()])
	t.check("over several frames, and the bar never falls back", frames > 3 and falls == 0, "%d frames, %d falls" % [frames, falls])
	game.screen_key(KEY_K)
	await process_frame
	t.check("K leads out again", not hub.walking)
	game.queue_free()
	await process_frame
	quit(t.verdict())
