extends SceneTree

# Two cards that lie side by side never show the same picture or the same emblem. The pairs come from
# the game's own offering code, walked through every world, every pick and every craft turn.

const CraftTurns := preload("res://src/core/craft_turns.gd")
const PartCard := preload("res://src/ui/part_card.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const TreeCard := preload("res://src/ui/tree_card.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const T := preload("res://tests/support/t.gd")

# Pairs that still look alike. Give one side another picture, then take it off this list.
const KNOWN := {"tarn": ["Crusher / Snap Back"]}
const WORLDS := 4
const DEALS := 200

var _t := T.new("offered_art_test")
var _faces := {}
var _pairs := {}
var _walked := {}


func _initialize() -> void:
	for pilot: String in UpgradeTree.TREES:
		_pairs = {}
		_walked = {}
		_walk(pilot, 1, false, [], [])
		var turns := CraftTurns.rows(pilot).map(func(row): return _names(row["pair"]))
		_t.check("%s: the walk meets every craft turn and picks of every depth" % pilot,
			turns.all(func(key): return _pairs.has(key)) and _depths() == range(1, UpgradeTree.DEPTHS + 1),
			"%d pairs, depths %s" % [_pairs.size(), _depths()])
		var twins := _offered_twins()
		var known: Array = KNOWN.get(pilot, [])
		_none("%s: cards offered together differ in picture and emblem" % pilot, twins.filter(func(pair): return not pair in known))
		for pair: String in known:
			_t.known_failure("%s: %s" % [pilot, pair], not pair in twins)
		_none("%s: no two craft turns share a picture or an emblem" % pilot, _turn_twins(pilot))
		_none("%s: the starters dealt together differ in picture and emblem" % pilot, _starter_twins(pilot))
	quit(_t.verdict())


func _none(label: String, twins: Array) -> void:
	_t.check(label, twins.is_empty(), "%d: %s" % [twins.size(), ", ".join(twins)])


# Every choice that can be open in this world with these picks and turns, and what follows from each side.
# How many picks a run has earned is up to the player, so a world can also end before the next one.
func _walk(pilot: String, world: int, at_door: bool, picks: Array, turns: Array) -> void:
	var state := [world, at_door, picks, turns]
	if _walked.has(state):
		return
	_walked[state] = true
	var tree := UpgradeTree.new()
	tree.reset(pilot)
	tree.max_depth = UpgradeTree.depth_cap(world)
	tree.world_one = world == 1
	tree.picks.assign(picks)
	tree.allowed = picks.size()
	tree.restore_turns(turns)
	tree.open_turns(world, at_door)
	if not tree.turn_pending():
		if not at_door:
			_walk(pilot, world, true, picks, turns)
		elif world < WORLDS:
			_walk(pilot, world + 1, false, picks, turns)
		tree.open_checkpoint()
	if not tree.pending():
		return
	var turn := tree.turn_pending()
	var pair := tree.offered(pilot, tree.next_depth())
	_pairs[_names(pair)] = {"ids": pair.map(func(node): return node["id"]), "depth": tree.next_depth()}
	for node: Dictionary in pair:
		var id: String = node["id"]
		if not _faces.has(id):
			var card := TreeCard.new(node)
			_faces[id] = card.emblem()
			card.free()
		if turn:
			_walk(pilot, world, at_door, picks, turns + [id])
		else:
			_walk(pilot, world, at_door, picks + [id], turns)


func _names(pair: Array) -> String:
	return " / ".join(pair.map(func(node): return node["name"]))


func _depths() -> Array:
	var out := {}
	for pair: Dictionary in _pairs.values():
		if pair["depth"] > 0:
			out[pair["depth"]] = true
	var depths := out.keys()
	depths.sort()
	return depths


func _offered_twins() -> Array:
	var out := []
	for key: String in _pairs:
		var ids: Array = _pairs[key]["ids"]
		if ids.size() != 2 or _twins(_faces[ids[0]], _faces[ids[1]]):
			out.append(key)
	return out


func _turn_twins(pilot: String) -> Array:
	var out := []
	var sides := []
	for row: Dictionary in CraftTurns.rows(pilot):
		sides.append_array(row["pair"])
	for i in sides.size():
		for j in i:
			if _twins(_faces[sides[i]["id"]], _faces[sides[j]["id"]]):
				out.append(_names([sides[j], sides[i]]))
	return out


func _starter_twins(pilot: String) -> Array:
	var out := {}
	for deal in DEALS:
		for roll in StartPicks.REROLLS + 1:
			var ids := StartPicks.draw(pilot, deal, roll)
			for i in ids.size():
				for j in i:
					var a := PartCard.face(StartPicks.row(pilot, ids[i]))
					var b := PartCard.face(StartPicks.row(pilot, ids[j]))
					if _twins({"picture": a["picture"], "texture": a["mark"]}, {"picture": b["picture"], "texture": b["mark"]}):
						out["%s / %s" % [ids[j], ids[i]]] = true
	return out.keys()


# A card without a picture counts as a twin: it shows nothing of its own.
func _twins(a: Dictionary, b: Dictionary) -> bool:
	return ["picture", "texture"].any(func(part): return a.get(part) == null or b.get(part) == null or _tile(a[part]) == _tile(b[part]))


func _tile(texture: Texture2D) -> Array:
	return [texture.atlas, texture.region] if texture is AtlasTexture else [texture]
