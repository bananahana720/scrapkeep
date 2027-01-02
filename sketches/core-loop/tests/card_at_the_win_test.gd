extends "res://tests/support/choice_play.gd"
# smoke: timeout=600s fixed-fps=60
# slow: four endings of a won world are played tick by tick, up to 45 s each
# guards: src/ui/workshop.gd hold_ride

const TreeAhead := preload("res://src/core/tree_ahead.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")

# An upgrade that found no calm moment in the whole first world opens behind its fallen boss, before the ride, and the turn
# of the craft waits for the next park. With nothing owed the turn opens there. "Later" keeps the upgrade owed. In a park
# that has had its one choice the upgrade cannot open, and the ride is not held for it.
#
# Evidence limit: the fallen boss is a state and an event set by the test. One tick rate. No human play.

const BOSS_S := 2.0
# One turn, after the first world.
const KEST := "demolitions_caster"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _open_game("card_at_the_win_test")
	# Nothing here looks at the picture or hears the mix, and their frames are a third of the run time.
	_game.presentation.process_mode = Node.PROCESS_MODE_DISABLED
	await _owed_upgrade()
	await _nothing_owed()
	await _put_off_at_the_win()
	await _park_has_had_its_choice()
	_sounds_with_the_card()
	_close_game()
	quit(_t.verdict())


func _to_the_boss() -> void:
	await _new_run(SABLE)
	@warning_ignore("unsafe_method_access")
	_game.flow.enter_stage(2, CROSSING, false)
	await _arrive()
	await _play(1.0)
	var tree: UpgradeTree = _game.player.tree
	if not tree.pending():
		tree.open_checkpoint()
		await _tick()
	@warning_ignore("return_value_discarded")
	_t.check("the second upgrade is owed and had no card", tree.pending() and not tree.turn_pending() and tree.next_depth() == 2 and _opened.is_empty(),
		"pending %s, next %d, %s" % [tree.pending(), tree.next_depth(), _opened])


func _fall_and_wait() -> void:
	_fell_boss()
	await _play(COMES_WITHIN_S, func() -> bool: return _card_open() or _game.run.stage != 2)


func _ids(nodes: Array) -> Array:
	return nodes.map(func(node: Dictionary) -> String: return str(node["id"]))


# The pair the first card named: what lay ahead while the first upgrade was still open.
func _named_ahead() -> Array:
	var tree: UpgradeTree = _game.player.tree
	var before := UpgradeTree.new()
	before.class_id = tree.class_id
	before.world_one = tree.world_one
	before.allowed = 1
	return _ids(TreeAhead.of(before, tree.picks[0]))


func _owed_upgrade() -> void:
	await _to_the_boss()
	_game.flow.state = _game.flow.BOSS
	await _play(BOSS_S, _card_open)
	@warning_ignore("return_value_discarded")
	_t.check("no card opens while the boss stands", not _card_open() and _opened.is_empty(), str(_opened))
	await _fall_and_wait()
	var tree: UpgradeTree = _game.player.tree
	@warning_ignore("return_value_discarded")
	_t.eq("the owed upgrade opens where the world was won", _opened.map(func(row: Dictionary) -> Array: return [row["stage"], row["state"], row["depth"]]), [[2, "victory", 2]])
	var shown: Array = []
	if _card_open():
		@warning_ignore("unsafe_method_access")
		var cards: Array = _shop.pick.cards()
		@warning_ignore("unsafe_method_access")
		shown = cards.map(func(card: Control) -> String: return card.node_id())
	var named := _named_ahead()
	@warning_ignore("return_value_discarded")
	_t.check("the run is in the first world's table", tree.world_one)
	@warning_ignore("return_value_discarded")
	_t.eq("its cards are the pair the first card named", shown, named)
	@warning_ignore("return_value_discarded")
	_t.eq("and the pair the tree offers", shown, _ids(tree.offered(SABLE, 2)))
	if _card_open():
		_take_card()
	await _play(COMES_WITHIN_S, func() -> bool: return _card_open() or _game.run.stage != 2)
	@warning_ignore("return_value_discarded")
	_t.check("after it the ride goes on to the next world", _game.run.stage == 3 and not _card_open(), "park %d, open %s" % [_game.run.stage, _card_open()])
	@warning_ignore("return_value_discarded")
	_t.eq("one card opened at the win", _opened.filter(func(row: Dictionary) -> bool: return row["state"] == "victory").size(), 1)
	_opened = []
	await _arrive()
	await _play(COMES_WITHIN_S, _card_open)
	@warning_ignore("return_value_discarded")
	_t.check("in the next park the turn opens after the usual wait", _card_open() and _shop.pick.depth == -1 and _steered >= ChoiceWait.STEERED_S - 0.05,
		"open %s, %.2f s of steering, %s" % [_card_open(), _steered, _opened])
	if _card_open():
		_take_card()
	await _play(NOTHING_S, _card_open)
	@warning_ignore("return_value_discarded")
	_t.eq("and no other card in that park", _opened.map(func(row: Dictionary) -> Array: return [row["stage"], row["depth"]]), [[3, -1]])


# Both upgrades of the first world are taken before the boss: its own weight can then pay none.
func _nothing_owed() -> void:
	await _to_the_boss()
	var tree: UpgradeTree = _game.player.tree
	@warning_ignore("return_value_discarded")
	tree.pick(tree.offered(SABLE, 2)[0]["id"])
	await _tick()
	_opened = []
	@warning_ignore("return_value_discarded")
	_t.check("nothing is owed at the boss", not tree.pending(), "%s, allowed %d" % [tree.picks, tree.allowed])
	await _fall_and_wait()
	@warning_ignore("return_value_discarded")
	_t.eq("with nothing owed the turn opens where the world was won", _opened.map(func(row: Dictionary) -> Array: return [row["stage"], row["state"], row["depth"]]), [[2, "victory", -1]])
	if _card_open():
		_take_card()


func _put_off_at_the_win() -> void:
	await _to_the_boss()
	var tree: UpgradeTree = _game.player.tree
	var picks: Array = tree.path()
	await _fall_and_wait()
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	_t.check("the upgrade's card is there to put off", _card_open() and _shop.pick.depth == 2 and _game.flow.state_name() == "victory",
		"open %s, %s" % [_card_open(), _opened])
	if _card_open():
		@warning_ignore("unsafe_method_access")
		_shop.pick.later.emit()
	await _play(COMES_WITHIN_S, func() -> bool: return _game.run.stage != 2)
	@warning_ignore("return_value_discarded")
	_t.check("put off, the ride begins all the same", _game.run.stage == 3 and not _card_open(), "park %d, open %s" % [_game.run.stage, _card_open()])
	@warning_ignore("return_value_discarded")
	_t.check("and the upgrade is still owed", tree.path() == picks and tree.allowed > tree.picks.size(), "%s, allowed %d" % [tree.picks, tree.allowed])


func _park_has_had_its_choice() -> void:
	await _new_run(KEST)
	@warning_ignore("unsafe_method_access")
	_game.flow.enter_stage(4, CROSSING, false)
	await _arrive()
	await _play(1.0)
	var tree: UpgradeTree = _game.player.tree
	# Opened by hand, which saves the wait: what counts is that the turn is taken in this park.
	@warning_ignore("unsafe_method_access")
	_shop.open_pick()
	await _tick()
	@warning_ignore("return_value_discarded")
	_t.check("the one turn is taken in the second park of the second world", _card_open() and _shop.pick.depth == -1, str(_opened))
	if _card_open():
		_take_card()
	if not tree.pending():
		tree.open_checkpoint()
		await _tick()
	@warning_ignore("unsafe_method_access")
	var spent: bool = _game.world.turn_spent()
	@warning_ignore("return_value_discarded")
	_t.check("this park has had its choice and an upgrade is still owed", spent and tree.pending() and not tree.turn_pending() and not _card_open(),
		"spent %s, pending %s, turn %s, open %s" % [spent, tree.pending(), tree.turn_pending(), _card_open()])
	var picks: Array = tree.path()
	_opened = []
	# What the ride is told, each time it asks.
	var held: Array[bool] = []
	var ask: Callable = _game.flow.before_ride
	_game.flow.before_ride = func() -> bool:
		@warning_ignore("unsafe_method_access")
		var answer: bool = _shop.hold_ride()
		held.append(answer)
		return answer
	_fell_boss()
	await _play(COMES_WITHIN_S, func() -> bool: return _card_open() or _game.run.stage != 4)
	_game.flow.before_ride = ask
	@warning_ignore("return_value_discarded")
	_t.check("the ride is not held for an upgrade that cannot open", not held.is_empty() and not true in held,
		"asked %d times, held %d" % [held.size(), held.count(true)])
	@warning_ignore("return_value_discarded")
	_t.check("no card opens and the run goes on to park 5", _opened.is_empty() and not _card_open() and _game.run.stage == 5,
		"park %d, %s" % [_game.run.stage, _opened])
	@warning_ignore("return_value_discarded")
	_t.check("with the upgrade still owed", tree.path() == picks and tree.allowed > tree.picks.size(), "%s, allowed %d" % [tree.picks, tree.allowed])
