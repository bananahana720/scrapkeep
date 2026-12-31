extends RefCounted

# Where the screen's cards are. Whoever draws a card joins GROUP and answers card_rects() in
# screen pixels, so that a sign in the world can stay out from under them.
const GROUP := "screen_card"
# The one owner of the card slot joins this, for a drawer that has no game context to ask.
const OWNER := "screen_owner"
# A big enemy's fall joins this and answers falling() until it lies still.
const FALLING := "big_fall"
# The words of a choice in the world (a gate's or a rack's name) join this and answer keep_clear_rects().
const CHOICE := "speech_keep_clear"


static func rects(tree: SceneTree) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for node in tree.get_nodes_in_group(GROUP):
		out.append_array(node.card_rects())
	return out


# Whether a big enemy is still on its way down: nothing new stands before it.
static func falls(tree: SceneTree) -> bool:
	return tree.get_nodes_in_group(FALLING).any(func(node: Node) -> bool: return node.falling())


static func over_choice(tree: SceneTree, box: Rect2) -> bool:
	return tree.get_nodes_in_group(CHOICE).any(func(node) -> bool:
		return node.keep_clear_rects().any(func(words: Rect2) -> bool: return box.intersects(words)))


# The player is on a ride, thrown or just hit: no comic word goes up.
static func quiet(tree: SceneTree) -> bool:
	var owner := tree.get_first_node_in_group(OWNER)
	return owner != null and (owner.riding() or owner.settling())
