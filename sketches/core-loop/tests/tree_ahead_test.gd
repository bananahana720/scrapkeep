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
			_walk(pilot, ways)
	await _shown()
	quit(_t.verdict())


# The first two choices are made in the first world, the third in the second and the last in the third, without a turn.
func _walk(pilot: String, ways: int) -> void:
	var tree := UpgradeTree.new()
	tree.world_one = true
	tree.reset(pilot)
	var said: Array = []
	var held: Array = []
	for depth: int in range(1, UpgradeTree.DEPTHS + 1):
		tree.world_one = depth <= UpgradeTree.WORLD_ONE_DEPTHS
		tree.max_depth = UpgradeTree.DEPTHS
		tree.open_checkpoint()
		var now := tree.offered(pilot, depth)
		if depth > 1:
			held.append(_ids(now))
		var taken := str(now[ways >> (depth - 1) & 1]["id"])
		if depth < UpgradeTree.DEPTHS:
			said.append(_ids(TreeAhead.of(tree, taken)))
		else:
			_t.check("%s %d: the last one leads nowhere" % [pilot, ways], TreeAhead.of(tree, taken).is_empty())
		tree.pick(taken)
	_t.eq("%s %d: it holds what was said" % [pilot, ways], held, said)
	_t.check("%s %d: and each is a pair" % [pilot, ways], said.all(func(pair: Array) -> bool: return pair.size() == 2))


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
	root.size = Vector2i(1280, 720)
	root.content_scale_factor = 1.3
	for i in 6:
		await process_frame
	var last := pick.later_button().get_global_rect().end.y
	_t.check("with the largest words Later stands inside the picture", last <= root.get_visible_rect().size.y, "%.0f of %.0f, words %.2f" % [last, root.get_visible_rect().size.y, root.content_scale_factor])
	pick.close()
	for i in 600:
		if not pick.visible:
			break
		await process_frame
	_t.near("and after the choice the words have their size again", root.content_scale_factor, 1.3)
	root.content_scale_factor = 1.0
	pick.open("runner_gunner", -1, CraftTurns.pair("runner_gunner", 1), [], Color.ORANGE, UpgradeTree.OFFER_PAIR, [[], []])
	_t.check("a turn has none", not row.visible and row.said.is_empty())
	pick.free()


static func _ids(pair: Array) -> Array:
	return pair.map(func(node: Dictionary) -> String: return str(node["id"]))
