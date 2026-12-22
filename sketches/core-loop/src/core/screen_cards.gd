extends RefCounted

# Where the screen's cards are. Whoever draws a card joins GROUP and answers card_rects() in
# screen pixels, so that a sign in the world can stay out from under them.
const GROUP := "screen_card"


static func rects(tree: SceneTree) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for node in tree.get_nodes_in_group(GROUP):
		out.append_array(node.card_rects())
	return out
