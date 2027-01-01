extends SceneTree

@warning_ignore_start("return_value_discarded")
@warning_ignore_start("unsafe_method_access")

# The pair named under the first upgrade is still the pair when the second is taken a world later, and a save that took the old pair still loads.

const CraftTurns := preload("res://src/core/craft_turns.gd")
const TreeAhead := preload("res://src/core/tree_ahead.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("tree_kept_pair_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for pilot: String in UpgradeTree.TREES:
		var refused := 0
		for first: int in 2:
			var sides: Array = [""]
			sides.append_array(_ids(CraftTurns.pair(pilot, 1)))
			for side: String in sides:
				_later(pilot, first, side)
				refused += _old_save(pilot, first, side)
		_t.check("%s: some of the old pair is no longer on offer in play" % pilot, refused > 0, str(refused))
	var sable := _taken_up("pylon_engineer", "s_static_flutter", "")
	_replay(sable, "s_face_runner")
	_t.eq("a saved Face Runner from the first world loads with the kick it had", sable.knob("vault_lock"), UpgradeTree.KNOBS["vault_lock"]["default"])
	quit(_t.verdict())


# The first upgrade taken in the first world.
func _begin(pilot: String, first: int) -> UpgradeTree:
	var tree := UpgradeTree.new()
	tree.world_one = true
	tree.max_depth = UpgradeTree.depth_cap(1)
	tree.reset(pilot)
	tree.open_checkpoint()
	tree.pick(str(tree.offered(pilot, 1)[first]["id"]))
	return tree


# The second world, with `side` of the first turn taken there, or no turn taken.
func _second_world(tree: UpgradeTree, side: String) -> void:
	tree.world_one = false
	tree.max_depth = UpgradeTree.depth_cap(2)
	if side != "":
		tree.open_turns(2)
		tree.pick(side)
	tree.open_checkpoint()


func _later(pilot: String, first: int, side: String) -> void:
	var start := UpgradeTree.new()
	start.world_one = true
	start.max_depth = UpgradeTree.depth_cap(1)
	start.reset(pilot)
	start.open_checkpoint()
	var said := _ids(TreeAhead.of(start, str(start.offered(pilot, 1)[first]["id"])))
	var tree := _begin(pilot, first)
	_second_world(tree, side)
	var what := "%s %d %s" % [pilot, first, side if side != "" else "no turn"]
	var held := _ids(tree.offered(pilot, 2))
	var detail := "said %s, offered %s" % [said, held]
	var dead := CraftTurns.dead(pilot, tree.turns)
	_t.check("%s: two were said" % what, said.size() == 2, detail)
	if side == "":
		_t.check("%s: what was said is offered" % what, held == said, detail)
	else:
		_t.check("%s: the turn is taken" % what, tree.turns.size() == 1 and tree.turns[0] == side)
		_t.check("%s: every said one the turn left alive is offered" % what,
			said.all(func(id: String) -> bool: return id in dead or id in held), detail)
	_t.check("%s: two different ones, none dead" % what,
		held.size() == 2 and held[0] != held[1] and not held.any(func(id: String) -> bool: return id in dead), detail)
	for id: String in held:
		var taking := _begin(pilot, first)
		_second_world(taking, side)
		var rows: Array = []
		taking.picked.connect(func(row: Dictionary) -> void: rows.append(row))
		var took := taking.pick(id)
		_t.check("%s: %s can be picked" % [what, id], took and taking.picks.size() == 2 and taking.picks[1] == id)
		_t.check("%s: %s is told with its row" % [what, id], rows.size() == 1 and str(rows[0].get("id", "")) == id, str(rows))
		var third := _ids(taking.offered(pilot, 3))
		var back := _taken_up(pilot, taking.picks[0], side)
		_t.check("%s: a save with %s loads" % [what, id], _replay(back, id) and back.picks == taking.picks, str(back.picks))
		_t.check("%s: behind %s two that are not held" % [what, id],
			third.size() == 2 and third[0] != third[1] and not third.any(func(it: String) -> bool: return it in taking.picks),
			"third %s, held %s" % [third, taking.picks])


# What the second world offered before the repair: in the table of the later worlds, the two behind the first upgrade's
# place, and for one a turn had made useless the nearest living one of the same depth.
func _old_pair(pilot: String, first: String, turns: Array) -> Array:
	var list := UpgradeTree.nodes(pilot)
	var at := UpgradeTree.index_of(pilot, first)
	if at < 0:
		at = UpgradeTree.index_of(pilot, first, true)
	var pair: Array = UpgradeTree.children_of(at)
	var dead := CraftTurns.dead(pilot, turns)
	for side: int in 2:
		if not list[pair[side]]["id"] in dead:
			continue
		var best := -1
		for i: int in list.size():
			var id: String = list[i]["id"]
			if UpgradeTree.depth_of(i) != 2 or i in pair or id in dead or id == first:
				continue
			if best < 0 or absi(i - int(pair[side])) < absi(best - int(pair[side])):
				best = i
		if best >= 0:
			pair[side] = best
	return pair.map(func(i: int) -> String: return str(list[i]["id"]))


# A saved run as it is taken up in the second world: the turns first, then the picks replayed.
func _taken_up(pilot: String, first: String, side: String) -> UpgradeTree:
	var tree := UpgradeTree.new()
	tree.max_depth = UpgradeTree.depth_cap(2)
	tree.reset(pilot)
	tree.allowed = 2
	if side != "":
		tree.restore_turns([side])
	tree.replaying = true
	_replay(tree, first)
	return tree


# As flow.gd does it: what the later worlds' table does not hold is asked of the first world's.
func _replay(tree: UpgradeTree, id: String) -> bool:
	if tree.pick(id):
		return true
	tree.world_one = true
	var took := tree.pick(id)
	tree.world_one = false
	return took


# Returns how many of the old ones a run in play was refused.
func _old_save(pilot: String, first: int, side: String) -> int:
	var taken: String = _begin(pilot, first).picks[0]
	var what := "%s %d %s, old save" % [pilot, first, side if side != "" else "no turn"]
	# A pick made before the turn came from the pair without it.
	var old := _old_pair(pilot, taken, [])
	if side != "":
		for id: String in _old_pair(pilot, taken, [side]):
			if id not in old:
				old.append(id)
	var refused := 0
	for id: String in old:
		var tree := _taken_up(pilot, taken, side)
		var took := tree.pick(id)
		_t.check("%s: %s is taken up" % [what, id], took and tree.picks.size() == 2 and tree.picks[0] == taken and tree.picks[1] == id,
			"held %s, turns %s" % [tree.picks, tree.turns])
		var playing := _taken_up(pilot, taken, side)
		playing.replaying = false
		if id in _ids(playing.offered(pilot, 2)):
			continue
		refused += 1
		_t.check("%s: %s is refused in play" % [what, id], not playing.pick(id) and playing.picks.size() == 1, str(playing.picks))
	return refused


static func _ids(pair: Array) -> Array:
	return pair.map(func(node: Dictionary) -> String: return str(node["id"]))
