extends SceneTree

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("jukebox_show_test")
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.screen_key(KEY_K)
	await process_frame
	var cabinet: Node3D = game.camp_hub.piece("moss_jukebox")
	t.check("camp jukebox is visible", cabinet != null and cabinet.is_visible_in_tree())
	t.check("cabinet has a mesh", not cabinet.find_children("*", "MeshInstance3D", true, false).is_empty())
	t.check("jukebox has a separate walk-up prompt", "jukebox" in game.camp_hub.zone_ids() and "spil9" in game.camp_hub.zone_ids())
	game.free()
	quit(t.verdict())
