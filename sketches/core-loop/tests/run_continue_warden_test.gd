extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# The Warden is beaten and the way out is open, with its cards unchosen. It stays so, with the same cards.

var _t := T.new("run_continue_warden_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_warden_test")
	_run.call_deferred()


func _cards(game) -> Array:
	return game.build.gates.offers.map(func(offer): return offer["part_id"])


func _run() -> void:
	await _c.start(1)
	var game = _c.game
	game.run.add_cogs(300)
	game.flow.unseal()
	await _c.ticks(4)
	var cards := _cards(game)
	_t.check("the way out is open with cards", game.flow.state_name() == "gates" and not cards.is_empty(), str(cards))
	# Something that would change a new draw.
	game.run.add_part(cards[0], "test")
	game.flow.keep_now()
	var before: Dictionary = _c.held()
	_t.check("Continue after the Warden", await _c.again())
	game = _c.game
	_t.eq("the run after the Warden is as it was", _c.difference(before, _c.held()), "")
	_t.check("the Warden stays beaten", not game.flow.sealed and not is_instance_valid(game.flow.warden) and game.flow.state_name() == "gates", game.flow.state_name())
	_t.eq("the same cards hang there", _cards(game), cards)
	await _c.ticks(200)
	_t.check("nothing wakes a Warden again", game.flow.state_name() == "gates" and not is_instance_valid(game.flow.warden))

	# One card is taken; a second visit offers none.
	game.build.gates.chosen.emit(cards[0])
	game.build.gates.close()
	_t.eq("a card opens the launch", game.flow.state_name(), "launch")
	if not game.run.cleared:
		game.flow.keep_now()
		before = _c.held()
		_t.check("Continue with the card taken", await _c.again())
		game = _c.game
		_t.eq("the run with its card is as it was", _c.difference(before, _c.held()), "")
		_t.check("no second card", _cards(game).is_empty() and game.flow.state_name() == "launch", "%s %s" % [_cards(game), game.flow.state_name()])
	_c.close()
	quit(_t.verdict())
