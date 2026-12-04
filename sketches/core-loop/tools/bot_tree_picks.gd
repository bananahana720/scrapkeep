extends RefCounted

const ClassDef := preload("res://src/core/class_def.gd")

var policy := "world_one"
var picks: Array[String] = []
var late_offer_policy := ""
var late_offer_counts := {"offered": 0, "taken": 0, "declined": 0}
var rng := RandomNumberGenerator.new()
var game
var seed_value := 1
var _traversal := false


func _init(game_ref, bot_policy: String, seed_number: int) -> void:
	game = game_ref
	seed_value = seed_number
	_traversal = bot_policy == "traversal"
	rng.seed = hash(["tree", seed_number])


func wire() -> void:
	if policy == "random":
		if game.events.has_signal("tree_offered"):
			game.events.connect("tree_offered", on_offered)
		answer_pending()
	elif policy == "world_one" and not _traversal:
		if game.events.has_signal("tree_offered"):
			game.events.connect("tree_offered", _on_world_one_offered)
		answer_pending()


func _on_world_one_offered(for_class: String, depth: int, choices: Array) -> void:
	if game.player != null and game.player.tree != null and game.player.tree.world_one:
		on_offered(for_class, depth, choices)


func on_offered(_class_id: String, depth: int, choices: Array) -> void:
	if choices.is_empty():
		return
	var tree = game.player.tree
	if late_offer_policy != "" and tree.offer_kind(depth) == tree.OFFER_TAKE_OR_SKIP:
		late_offer_counts["offered"] += 1
		if late_offer_policy == "skip":
			if tree.skip():
				late_offer_counts["declined"] += 1
			return
		if tree.pick(String(choices[0])):
			picks.append(String(choices[0]))
			late_offer_counts["taken"] += 1
		return
	var choice := ""
	if tree.world_one and depth == 1 and choices.size() == 2:
		var roster_n := maxi(ClassDef.all().size(), 1)
		choice = String(choices[posmod(seed_value + floori(float(seed_value) / float(roster_n)), choices.size())])
	else:
		choice = String(choices[rng.randi() % choices.size()])
	if tree.pick(choice):
		picks.append(choice)


func answer_pending() -> void:
	if policy not in ["random", "world_one"] or (policy == "world_one" and _traversal):
		return
	var player = game.get("player") if game != null else null
	var tree = player.get("tree") if player != null else null
	if tree == null or not tree.pending():
		return
	if policy == "world_one" and not tree.world_one:
		return
	var guard := 0
	while tree.pending() and guard < 8:
		guard += 1
		var depth: int = tree.picks.size() + 1
		var offered: Array = tree.offered(tree.class_id, depth)
		if offered.is_empty():
			break
		var ids: Array = offered.map(func(n): return String(n["id"]))
		var before: int = tree.picks.size()
		on_offered(tree.class_id, depth, ids)
		if tree.picks.size() == before:
			break
