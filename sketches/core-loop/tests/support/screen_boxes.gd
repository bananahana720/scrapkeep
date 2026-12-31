extends RefCounted

# Every box with words, a sign or a picture that can stand on the screen while a park is played, and who gives way where
# two would lie on each other: danger, then a choice the player must read, then the goal, then hints, then talk.

const RewardView := preload("res://src/ui/reward_view.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")

enum Rank { DANGER, CHOICE, GOAL, GAUGE, HINT, TALK }

const SEEN := 0.05
# A shared edge is no cover.
const TOUCH_PX := 2.0
const PIPE_MARGIN := 12.0
const STORY := ["card", "caption", "panels", "stamp"]


# {"name", "rank", "rect", "node"} of each one that shows now.
static func of(game) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hud = game.hud
	var show = game.presentation
	var put := func(name: String, rank: Rank, node: CanvasItem, rects: Array) -> void:
		if node == null or alpha(node) <= SEEN:
			return
		for rect: Rect2 in rects:
			if rect.has_area():
				out.append({"name": name, "rank": rank, "rect": rect, "node": node})
	put.call("danger mark", Rank.DANGER, hud.danger_mark, [hud.danger_mark.rect()])
	put.call("hurt mark", Rank.DANGER, hud.hurt_mark, [hud.hurt_mark.rect()])
	for sign in game.build.gates.find_children("*", "Label", true, false):
		put.call("gate name", Rank.CHOICE, sign, [box(sign)])
	put.call("rack name", Rank.CHOICE, hud.rack_name.plate, [hud.rack_name.rect()])
	for prompt in game.get_tree().get_nodes_in_group(ScreenRegions.PROMPT_GROUP):
		# A gate's name is one of these too, and is known already.
		if game.build.gates.is_ancestor_of(prompt):
			continue
		put.call("price" if prompt.has_method("sells") and prompt.sells() else "sign in the world", Rank.CHOICE, prompt, [box(prompt)])
	put.call("job line", Rank.GOAL, hud.card_nodes()["job line"], [hud.objective_rect()])
	put.call("goal mark", Rank.GOAL, hud.edge_markers, hud.edge_markers.tag_rects())
	if hud.launch_card.showing():
		put.call("stage card", Rank.GOAL, hud.launch_card, [box(hud.launch_card)])
	put.call("boss bar", Rank.GOAL, hud.boss_plate, [box(hud.boss_plate)] if hud.boss_plate != null else [])
	# The instruments draw health and tools, with the keys under them. The count sits on the tools' pipe, inside the
	# margin that signs keep from it.
	var display = hud.instrument_display
	var shown: bool = display.is_visible_in_tree()
	if shown:
		put.call("health", Rank.GAUGE, display, display.corners().slice(0, 1))
		put.call("tools", Rank.GAUGE, display, [display.tools_rect().grow_individual(0.0, -PIPE_MARGIN, 0.0, 0.0)])
	for name in ["count", "friend"] if shown else ["health", "count", "tools", "friend"]:
		put.call(name, Rank.GAUGE, hud.card_nodes()[name], [box(hud.card_nodes()[name])])
	if hud.nixie_rail.showing():
		put.call("boosts", Rank.GAUGE, hud.nixie_rail, [hud.nixie_rail.piece_rect()])
	if hud.consumable_slot.showing():
		put.call("spare", Rank.GAUGE, hud.consumable_slot, [hud.consumable_slot.piece_rect()])
	put.call("chain count", Rank.GAUGE, hud.chain_counter, [box(hud.chain_counter)])
	put.call("lesson key", Rank.HINT, hud.first_steps, hud.first_steps.word_rects())
	put.call("key", Rank.HINT, hud.key_glyphs, hud.key_glyphs.word_rects())
	put.call("way picture", Rank.HINT, hud.way_picture, [hud.way_picture.rect()])
	put.call("miss", Rank.HINT, hud.miss_sign, [hud.miss_sign.rect()])
	if hud.toast_on_screen() != "":
		put.call("message", Rank.HINT, hud.card_nodes()["message"], [box(hud.card_nodes()["message"])])
	for name in ["unlock note", "note pill"]:
		put.call(name, Rank.HINT, hud.card_nodes()[name], [box(hud.card_nodes()[name])])
	for piece in hud.why_callout.callouts():
		put.call("symbol card", Rank.HINT, piece, [box(piece)])
	put.call("pickup names", Rank.HINT, hud.pickup_lines, [hud.pickup_lines.rect()])
	put.call("part name", Rank.HINT, hud.part_name, [hud.part_name.rect()])
	put.call("side card", Rank.HINT, show.banner, [show.banner.card_rect()])
	var view = show.ceremony.view
	if not show.ceremony.active() and not view.card.is_empty() and view.card_alpha() > SEEN:
		put.call("find card", Rank.HINT, view, [Rect2(view.card_rest(view.get_viewport_rect().size), view.CARD)])
	for node in show.flourish.live_nodes():
		if is_instance_valid(node) and node is Control and String(node.get_meta("flourish_kind", "")) in STORY:
			put.call("story card", Rank.TALK, node, [box(node)])
	var shop = game.get_node_or_null("Workshop")
	if shop != null and shop.bubble.visible:
		put.call("talk", Rank.TALK, shop.bubble, [box(shop.bubble)])
	put.call("radio chip", Rank.TALK, hud.card_nodes()["radio chip"], [box(hud.card_nodes()["radio chip"])] if hud.card_nodes()["radio chip"] != null else [])
	return out


# The pairs that lie on each other now: [upper, lower, covered], the one that matters more first.
static func covers(boxes: Array[Dictionary]) -> Array:
	var out := []
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			var a := boxes[i]
			var b := boxes[j]
			if a.node == b.node or a.node.is_ancestor_of(b.node) or b.node.is_ancestor_of(a.node):
				continue
			var both: Rect2 = a.rect.intersection(b.rect)
			if minf(both.size.x, both.size.y) > TOUCH_PX:
				out.append([a, b, both] if a.rank <= b.rank else [b, a, both])
	return out


# Words on the screen that of() does not know.
static func strangers(game, boxes: Array[Dictionary]) -> Array[String]:
	var known := boxes.map(func(one: Dictionary) -> Node: return one.node)
	# These two name their words a frame before they have a place for them.
	known.append_array([game.hud.key_glyphs, game.hud.first_steps])
	# The instruments draw what these two hold.
	known.append_array([game.hud.card_nodes()["health"], game.hud.card_nodes()["tools"]])
	# A find's card still names its words in the last frames of its fade, when nobody can see it.
	var find: RewardView = game.presentation.ceremony.view
	if find.card_alpha() <= SEEN:
		known.append(find)
	var out: Array[String] = []
	_search(game, known, out)
	return out


static func _search(node: Node, known: Array, out: Array[String]) -> void:
	if node in known or node is CanvasLayer and not node.visible or node is CanvasItem and not node.visible:
		return
	var words := ""
	if node is Label or node is RichTextLabel or node is Button:
		words = node.text
	elif node is CanvasItem and node.has_method("drawn_words"):
		words = " ".join(node.drawn_words())
	if words.strip_edges() != "" and alpha(node) > SEEN:
		out.append("%s: %s" % [node.get_path(), words])
	for child in node.get_children():
		_search(child, known, out)


static func box(item: Control) -> Rect2:
	return item.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, item.size)


static func alpha(item: CanvasItem) -> float:
	if not item.is_visible_in_tree():
		return 0.0
	var out := item.self_modulate.a
	var node: Node = item
	while node != null:
		if node is CanvasItem:
			out *= node.modulate.a
		elif node is CanvasLayer and not node.visible:
			return 0.0
		node = node.get_parent()
	return out
