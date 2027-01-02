extends RefCounted

# Where an upgrade leads: the pair that the next choice holds if it is taken now, in this world or the one after it.

const CraftTurns := preload("res://src/core/craft_turns.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")


# Empty behind the last one and for a turn. A turn of the craft taken in between makes some upgrades useless, and another one
# then stands in their place. So there are more than two here when it depends on that turn: the next choice holds two of them.
static func of(tree: UpgradeTree, node_id: String) -> Array:
	var depth := tree.picks.size() + 2
	if tree.turn_pending() or not tree.pending() or depth > UpgradeTree.DEPTHS:
		return []
	var ahead := UpgradeTree.new()
	ahead.class_id = tree.class_id
	ahead.world_one = tree.world_one and depth <= UpgradeTree.WORLD_ONE_DEPTHS
	ahead.turns = tree.turns.duplicate()
	ahead.picks = tree.picks.duplicate()
	ahead.picks.append(node_id)
	var out := []
	for turns: Array in _turns_by_then(tree, depth):
		ahead.turns.assign(turns)
		for node: Dictionary in ahead.offered(tree.class_id, depth):
			if node not in out:
				out.append(node)
	return out


# Every way the turns can have gone when the upgrade of this depth is offered. One that this world still holds comes before
# the next turn; a later one comes behind the turns of its own world (UpgradeTree.depth_cap).
static func _turns_by_then(tree: UpgradeTree, depth: int) -> Array:
	var ways := [tree.turns]
	if depth <= tree.max_depth:
		return ways
	for number: int in range(tree.turns.size() + 1, CraftTurns.due(tree.class_id, depth - 1) + 1):
		var longer := []
		for way: Array in ways:
			for side: Dictionary in CraftTurns.pair(tree.class_id, number):
				longer.append(way + [str(side["id"])])
		ways = longer
	return ways


# One for each of the upgrades on offer.
static func pairs(tree: UpgradeTree, nodes: Array) -> Array:
	return nodes.map(func(node: Dictionary) -> Array: return of(tree, str(node["id"])))
