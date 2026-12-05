extends "res://tests/char_bot_test.gd"

const UpgradeTree := preload("res://src/core/upgrade_tree.gd")

var _offered: Array = []


func _seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			return int(arg.trim_prefix("--seed="))
	return 0


func _configure(driver) -> void:
	_game.tuning.set_option("world_one_builds", "off")
	driver.tree_picker.policy = "random"
	_game.events.tree_offered.connect(func(_c: String, depth: int, _ids: Array): _offered.append(depth))


func _extra_checks() -> void:
	var picks: Array[String] = _driver.tree_picker.picks
	var cid: String = _driver.class_id()
	var want_depths: Array = range(1, picks.size() + 1)
	var on_path: bool = picks.size() >= 2 and picks.size() <= UpgradeTree.DEPTHS and UpgradeTree.path_to(cid, picks[picks.size() - 1]) == picks
	_report("tree picks", on_path and _offered == want_depths and _game.player.tree.path() == picks,
		"offered depths %s; the bot took %s; tree path %s; tags %s"
			% [_offered, picks, _game.player.tree.path(), _game.player.tree.branch_tags()])
