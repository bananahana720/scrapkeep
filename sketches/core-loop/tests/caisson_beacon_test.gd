extends SceneTree
# smoke: solo fixed-fps=90

# The guide beacon's place in the Sinkhole is the middle of the Lamp Warden's bowl, where its plate to
# strike is. While it lives, and after its fall, the beacon is not to be seen. The way on stays: the
# cards stand, one is taken and the launch opens, also in a run continued after the win.
# Plant: without the Warden's mark the beacon stands in the fight.

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")

var _t := T.new("caisson_beacon_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "caisson_beacon_test")
	_run.call_deferred()


func _run() -> void:
	await _enter()
	var game = _c.game
	_t.check("the Lamp Warden stands", is_instance_valid(game.flow.warden) and game.flow.warden.mount_driver.caisson != null)
	_t.check("the beacon is not to be seen while it lives", not game.flow.beacon.visible)
	game.flow.unseal()
	await _c.ticks(4)
	var cards: Array = game.build.gates.offers.map(func(offer): return offer["part_id"])
	_t.check("after its fall the way is open with cards", game.flow.state_name() == "gates" and not cards.is_empty(),
		"%s %s" % [game.flow.state_name(), cards])
	_t.check("and the beacon stays unseen", not game.flow.beacon.visible)
	game.flow.keep_now()
	_t.check("Continue after the win", await _c.again())
	game = _c.game
	_t.check("the Warden stays beaten", not game.flow.sealed and not is_instance_valid(game.flow.warden)
		and game.flow.state_name() == "gates", game.flow.state_name())
	_t.check("the beacon is unseen in the continued run", not game.flow.beacon.visible)
	for i in 6 * Engine.physics_ticks_per_second:
		if game.build.gates.visible:
			break
		await _c.ticks(1)
	_t.check("the cards are shown", game.build.gates.visible and game.flow.presenting_gates())
	game.build.gates.chosen.emit(cards[0])
	game.build.gates.close()
	await _c.ticks(2)
	_t.eq("a card opens the launch", game.flow.state_name(), "launch")
	_c.close()

	Fight.hides_beacon = false
	_c = Continued.new(self, "caisson_beacon_plant")
	await _enter()
	_t.check("plant: without the mark the beacon stands in the fight", _c.game.flow.beacon.visible)
	Fight.hides_beacon = true
	_c.close()
	quit(_t.verdict())


# The fourth park of a new run, its Warden standing and its pool built.
func _enter() -> void:
	await _c.start(4)
	for i in 900:
		if is_instance_valid(_c.game.flow.warden) and _c.game.flow.warden.mount_driver.caisson != null:
			break
		await _c.ticks(1)
