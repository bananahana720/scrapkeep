extends RefCounted

# Gives the ball what a player usually has when a park or a world boss begins: one row each in
# carry_rows.json. self_play.gd calls it with --self-play-carry and records what arrived.

const Parts := preload("res://src/build/parts.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const ROWS := "res://tools/carry_rows.json"
const SOURCE := "carried"


static func apply(game, key: String) -> Dictionary:
	var row: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROWS))[key]
	var run = game.run
	var tree = game.player.tree
	var missing := []
	run.grant_start_mass(float(row["mass"]))
	run.class_rewarded = run.heft_class()
	run.add_cogs(int(row["cogs"]))
	if row["start_pick"] and not _start_pick(run):
		missing.append("start pick")
	for id in row["parts"]:
		if Parts.has(id):
			run.add_part(id, SOURCE)
		else:
			missing.append(id)
	run.class_rewarded = run.heft_class()
	# The bot answers an offer the moment it is made. Silent offers keep the carried choices the first ones.
	var heard = tree.events
	tree.events = null
	_upgrades(game, tree, int(row["picks"]))
	tree.events = heard
	if not tree.picks.is_empty():
		heard.tree_picked.emit(run.class_id(), tree.picks.back(), tree.picks.size())
	var turns: int = tree.turns.size() if "turns" in tree else 0
	if tree.picks.size() < int(row["picks"]):
		missing.append("upgrade picks")
	if turns < int(row["turns"]):
		missing.append("craft turn")
	if not is_equal_approx(run.mass, float(row["mass"])):
		missing.append("mass")
	# A retry goes back to the park's entry, so the entry has to hold the carried ball.
	run.snapshot(run.snapshot_value("entry_position"), run.snapshot_value("entry_velocity"), run.snapshot_value("camera_yaw"))
	var pilot := String(run.class_def.display_name)
	return {"row": "carry", "key": key, "stage": run.stage, "pilot": pilot, "parts": Array(run.parts), "mass": run.mass, "cogs": run.cogs,
		"max": run.max_hp, "table": row["health"].get(pilot, 0), "class": run.heft_class(), "picks": tree.picks.size(), "turns": turns,
		"missing": missing}


# The game offers the start pick in the first park only; a ball entering later gets the same first offer here.
static func _start_pick(run) -> bool:
	if run.start_pick_pending():
		return run.take_start_pick(0)
	var options: Array = run.start_pick_options()
	return not options.is_empty() and StartPicks.apply(run, run.class_id(), String(options[0]))


static func _upgrades(game, tree, picks: int) -> void:
	var world: int = game.ctx.stages.world_of(game.run.stage)
	var world_one: bool = game.ctx.tuning.world_one()
	tree.world_one = world_one and world == 1
	tree.max_depth = UpgradeTree.depth_cap(world) if world_one else UpgradeTree.DEPTHS
	if tree.has_method("open_turns"):
		tree.open_turns(world)
		while tree.turn_pending() and _take_first(game, tree):
			pass
	while tree.picks.size() < picks:
		if not tree.pending():
			tree.open_checkpoint()
		if not _take_first(game, tree):
			return


static func _take_first(game, tree) -> bool:
	var depth: int = tree.next_depth() if tree.has_method("next_depth") else tree.picks.size() + 1
	var offer: Array = tree.offered(game.run.class_id(), depth)
	return not offer.is_empty() and tree.pick(offer[0]["id"])
