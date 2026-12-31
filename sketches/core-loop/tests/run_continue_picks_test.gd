extends SceneTree
# guards: src/core/flow.gd _apply_tree_picks
# guards: src/core/upgrade_tree.gd restore_turns open_turns
# smoke: timeout=300s (seven pilots, each through a park and a Continue)

const Continued := preload("res://tests/support/continued_run.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const T := preload("res://tests/support/t.gd")

# A pilot has upgrades and craft turns from an earlier world and takes one more upgrade in the park. After Continue the
# pilot holds all of them, and each has done its work once.

var _t := T.new("run_continue_picks_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_picks_test")
	_run.call_deferred()


func _kit() -> Dictionary:
	var player = _c.game.player
	var out := {"picks": Array(player.tree.picks), "turns": Array(player.tree.turns), "waits": player.tree.pending(), "ultimate": player.abilities.ultimate_id}
	for name in AbilityState.SLOTS:
		var slot = player.abilities.slot(name)
		out[name] = "%s, %d charges, cooldown x%.3f" % [slot.id, slot.max_charges, slot.cooldown_scale]
	return out


func _take_all(tree) -> void:
	while tree.pending():
		if not tree.pick(tree.offered(tree.class_id, tree.next_depth())[0]["id"]):
			break


func _run() -> void:
	for pilot in 7:
		await _c.start(1, pilot)
		var game = _c.game
		var tree = game.player.tree
		var who: String = tree.class_id
		_take_all(tree)
		# The first world has fallen: its craft turn. Tally's second one is the one that also changes a button's numbers.
		tree.open_turns(2)
		if tree.turn_pending():
			tree.pick(tree.offered(who, tree.next_depth())[1]["id"])
		game.flow.enter_stage(3, Vector3(0.0, 0.0, 14.0), false)
		await _c.built()
		var on_the_way_in: int = tree.picks.size()
		tree.open_checkpoint()
		_take_all(tree)
		_t.check("%s: a craft turn is held, and one upgrade more is taken in the park" % who,
			tree.turns.size() == 1 and on_the_way_in >= 1 and tree.picks.size() == on_the_way_in + 1,
			"%s, %d, then %d" % [tree.turns, on_the_way_in, tree.picks.size()])
		var kit := _kit()
		game.flow.keep_now()
		_t.check("%s: Continue goes on" % who, await _c.again())
		var after := _kit()
		for part in kit:
			_t.eq("%s: %s as before" % [who, part], after[part], kit[part])
		_c.close()
	quit(_t.verdict())
