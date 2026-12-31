extends RefCounted

# Where an upgrade leads: the pair that the next choice holds if it is taken now, in this world or the one after it.

const UpgradeTree := preload("res://src/core/upgrade_tree.gd")


# Empty behind the last one and for a turn. A turn taken in between can still change a side that it makes useless.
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
	return ahead.offered(tree.class_id, depth)


# One for each of the upgrades on offer.
static func pairs(tree: UpgradeTree, nodes: Array) -> Array:
	return nodes.map(func(node: Dictionary) -> Array: return of(tree, str(node["id"])))
