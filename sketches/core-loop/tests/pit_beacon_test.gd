extends SceneTree
# guards: src/combat/pit_fight.gd mark fits
# guards: src/combat/warden.gd setup

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# The guide beacon stands in the hoist's own ground, where it can be taken for the switch. It is unlit while the
# Pit's Warden lives. After its fall it stays unlit, through a Continue too, and the way on opens as at the Dam.

const PIT := 3

var _t := T.new("pit_beacon_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "pit_beacon_test")
	_run.call_deferred()


func _cards(game) -> Array:
	return game.build.gates.offers.map(func(offer): return offer["part_id"])


func _run() -> void:
	await _c.start(PIT)
	var game = _c.game
	_t.check("the Pit's Warden is standing", game.flow.sealed and is_instance_valid(game.flow.warden))
	game.flow.hold_warden()
	game.flow.open_warden_fight()
	_t.check("its iron opens no fight while the park holds it back", game.flow.warden_held() and not game.flow.engaged())
	game.flow.wake_warden()
	_t.check("no guide beacon stands in its fight", not game.flow.beacon.visible)
	await _c.ticks(200)
	_t.check("nor later, while it lives", is_instance_valid(game.flow.warden) and not game.flow.beacon.visible)

	game.flow.unseal()
	await _c.ticks(4)
	var cards := _cards(game)
	_t.check("after its fall the way out is open with cards", game.flow.state_name() == "gates" and not cards.is_empty(), str(cards))
	_t.check("and the beacon stays unlit", not game.flow.beacon.visible)
	game.flow.keep_now()
	_t.check("Continue after the win", await _c.again())
	game = _c.game
	_t.check("the Warden stays beaten", not game.flow.sealed and not is_instance_valid(game.flow.warden) and game.flow.state_name() == "gates", game.flow.state_name())
	_t.eq("the same cards hang there", _cards(game), cards)
	_t.check("the beacon is still unlit", not game.flow.beacon.visible)
	for i in 6 * Engine.physics_ticks_per_second:
		if game.build.gates.visible:
			break
		await _c.ticks(1)
	if _t.check("the cards are shown", game.build.gates.visible and game.flow.presenting_gates() and not cards.is_empty()):
		game.build.gates.chosen.emit(cards[0])
		game.build.gates.close()
		await _c.ticks(2)
		_t.eq("a card opens the launch", game.flow.state_name(), "launch")
	_c.close()
	quit(_t.verdict())
