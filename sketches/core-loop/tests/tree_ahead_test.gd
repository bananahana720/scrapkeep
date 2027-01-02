extends SceneTree

@warning_ignore_start("return_value_discarded")
@warning_ignore_start("unsafe_method_access")

# What stands under a card to choose from is what the next choice then holds, for every pilot and every way through the tree.

const AheadRow := preload("res://src/ui/ahead_row.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const TreeAhead := preload("res://src/core/tree_ahead.gd")
const TreePick := preload("res://src/ui/tree_pick.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("tree_ahead_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for pilot: String in UpgradeTree.TREES:
		for ways: int in 1 << (UpgradeTree.DEPTHS - 1):
			for sides: int in 1 << CraftTurns.rows(pilot).size():
				_walk(pilot, ways, sides)
	await _shown()
	quit(_t.verdict())


# As a run goes: two choices in the first world, then one in each, and on reaching a world first the turns due there.
# `sides` holds which side of each turn was taken.
func _walk(pilot: String, ways: int, sides: int) -> void:
	var tree := UpgradeTree.new()
	tree.reset(pilot)
	var said: Array = []
	var kept := true
	var exact := true
	var what := "%s %d %d" % [pilot, ways, sides]
	for depth: int in range(1, UpgradeTree.DEPTHS + 1):
		var world := maxi(1, depth - UpgradeTree.WORLD_ONE_DEPTHS + 1)
		tree.world_one = world == 1
		tree.max_depth = UpgradeTree.depth_cap(world)
		tree.open_turns(world)
		while tree.turn_pending():
			tree.pick(str(tree.offered(pilot, tree.next_depth())[sides >> tree.turns.size() & 1]["id"]))
		tree.open_checkpoint()
		var now := tree.offered(pilot, depth)
		if depth > 1:
			var held := _ids(now)
			kept = held.all(func(id: String) -> bool: return id in said) and kept
			exact = (said == held or said.size() == 3) and exact
		var taken := str(now[ways >> (depth - 1) & 1]["id"])
		said = _ids(TreeAhead.of(tree, taken))
		tree.pick(taken)
	_t.check("%s: it holds what was said" % what, kept)
	_t.check("%s: which is the pair, or three when a turn comes first and decides" % what, exact)
	_t.check("%s: the last one leads nowhere" % what, said.is_empty())


func _shown() -> void:
	var tree := UpgradeTree.new()
	tree.world_one = true
	tree.reset("runner_gunner")
	tree.open_checkpoint()
	var pick := TreePick.new()
	root.add_child(pick)
	await process_frame
	var nodes := tree.offered("runner_gunner", 1)
	pick.open("runner_gunner", 1, nodes, [], Color.ORANGE, UpgradeTree.OFFER_PAIR, TreeAhead.pairs(tree, nodes))
	await process_frame
	var row: AheadRow = pick.find_children("*", "HBoxContainer", true, false).filter(func(it: Node) -> bool: return it is AheadRow)[0]
	var ahead := TreeAhead.of(tree, str(nodes[0]["id"]))
	_t.eq("under the first card the two it leads to", row.said[0], "Then %s or %s" % [ahead[0]["name"], ahead[1]["name"]])
	_t.check("and as many as there are cards", row.visible and row.get_child_count() == nodes.size())
	_t.eq("on opening only the first card's line shows", _shows(row), [true, false])
	pick.step_focus(1)
	await process_frame
	_t.eq("on the second card only its line shows", _shows(row), [false, true])
	var places := _places(pick)
	pick.step_focus(-1)
	await process_frame
	_t.eq("and no card moves when the line changes sides", _places(pick), places)
	pick.step_focus(1)
	pick.later_button().grab_focus()
	await process_frame
	_t.check("Later takes the focus", pick.later_button().has_focus())
	_t.eq("and the last card's line stays", _shows(row), [false, true])
	root.size = Vector2i(1280, 720)
	root.content_scale_factor = 1.3
	for i in 6:
		await process_frame
	var last := pick.later_button().get_global_rect().end.y
	_t.check("with the largest words Later stands inside the picture", last <= root.get_visible_rect().size.y, "%.0f of %.0f, words %.2f" % [last, root.get_visible_rect().size.y, root.content_scale_factor])
	pick.close()
	while pick.visible:
		await process_frame
	_t.near("and after the choice the words have their size again", root.content_scale_factor, 1.3)
	root.content_scale_factor = 1.0
	pick.open("runner_gunner", -1, CraftTurns.pair("runner_gunner", 1), [], Color.ORANGE, UpgradeTree.OFFER_PAIR, [[], []])
	_t.check("a turn has none", not row.visible and row.said.is_empty())
	_three(pick)
	pick.free()


# Where a turn decides, all three stand there, and the row is no wider than its cards.
func _three(pick: TreePick) -> void:
	var most := 0
	for pilot: String in UpgradeTree.TREES:
		for first: int in 2:
			var tree := UpgradeTree.new()
			tree.world_one = true
			tree.max_depth = UpgradeTree.depth_cap(1)
			tree.reset(pilot)
			tree.open_checkpoint()
			tree.pick(str(tree.offered(pilot, 1)[first]["id"]))
			tree.open_checkpoint()
			var nodes := tree.offered(pilot, 2)
			var ahead := TreeAhead.pairs(tree, nodes)
			pick.open(pilot, 2, nodes, [], Color.ORANGE, UpgradeTree.OFFER_PAIR, ahead)
			var row: AheadRow = pick.find_children("*", "HBoxContainer", true, false).filter(func(it: Node) -> bool: return it is AheadRow)[0]
			for i: int in ahead.size():
				var three: Array = ahead[i]
				if three.size() != 3:
					continue
				most += 1
				_t.eq("%s: three, and two of them come" % nodes[i]["id"], row.said[i],
					"Then two of %s, %s, %s" % three.map(func(node: Dictionary) -> String: return str(node["name"])))
				var under: Control = row.get_child(i)
				_t.check("%s: as wide as its card" % nodes[i]["id"], under.get_combined_minimum_size().x <= under.custom_minimum_size.x,
					"%.0f of %.0f" % [under.get_combined_minimum_size().x, under.custom_minimum_size.x])
	_t.check("some cards have three", most > 0)


static func _shows(row: AheadRow) -> Array:
	return row.get_children().map(func(under: Control) -> bool: return under.modulate.a > 0.0)


static func _places(pick: TreePick) -> Array:
	return pick.cards().map(func(card: Control) -> Vector2: return card.global_position)


static func _ids(pair: Array) -> Array:
	return pair.map(func(node: Dictionary) -> String: return str(node["id"]))
