extends SceneTree
# guards: src/combat/warden_dam.gd _pay_timber step
# guards: src/core/flow.gd _place_beacon _set_state

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")
const Count := preload("res://src/combat/dam_count.gd")
const SHELL := "riveted_shell"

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
	await _timber()
	var game = _c.game
	game.run.add_cogs(300)
	_t.check("this Warden hides the beacon", not game.flow.beacon.visible)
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
	_t.check("the beacon stays hidden", not game.flow.beacon.visible)
	await _c.ticks(200)
	_t.check("the wall of the fight stays gone, drawn and solid", not game.world.pipe_works.stands("return_wall") and not game.world.pipe_works.has_node("PipeLook/return_wall"))
	_t.check("nothing wakes a Warden again", game.flow.state_name() == "gates" and not is_instance_valid(game.flow.warden))

	# A park may lie still for a moment before it shows its cards; the relic comes with them.
	for i in 6 * Engine.physics_ticks_per_second:
		if game.build.gates.visible:
			break
		await _c.ticks(1)
	_t.check("the cards are shown", game.build.gates.visible and game.flow.presenting_gates())

	# The rack beside the cards sells its one relic.
	_t.eq("a relic hangs by the way out", _c.racks("dear").size(), 1)
	# It is for sale only once it has hung for a moment and swung down. The ball waits where it lies, clear of the gates.
	var piece = _c.racks("dear")[0].hooks[0]
	for i in 3 * Engine.physics_ticks_per_second:
		if piece.open and piece.hoist <= 0.0:
			break
		await _c.ticks(1)
	await _c.ticks(2)
	var hung: Dictionary = game.build.gates.beside
	_t.eq("it is named beside the gates", hung.get("id", ""), _c.racks("dear")[0].hooks[0].row["id"])
	_t.eq("with its price", hung.get("price", 0), _c.racks("dear")[0].price(_c.racks("dear")[0].hooks[0].row))
	game.run.add_cogs(5000)
	var relic: String = _c.racks("dear")[0].hooks[0].row["id"]
	await _c.ram(_c.racks("dear")[0].hooks[0])
	_t.check("the relic is bought", _c.racks("dear")[0].purchases == 1 and relic in game.run.parts)
	_t.eq("the cards still hang there", game.flow.state_name(), "gates")
	await _c.ticks(2)
	_t.check("a sold relic has no name any more", game.build.gates.beside.is_empty(), str(game.build.gates.beside))
	game.flow.keep_now()
	before = _c.held()
	_t.check("Continue with the relic", await _c.again_at_once())
	game = _c.game
	if not _t.check("its rack is found again", _c.racks("dear").size() == 1, "%d" % _c.racks("dear").size()):
		_c.close()
		quit(_t.verdict())
		return
	await _c.ram(_c.racks("dear")[0].hooks[0])
	_t.check("it stays sold", _c.racks("dear")[0].purchases == 1 and _c.racks("dear")[0].hooks[0].row["id"] == relic)
	_t.eq("no second relic", _c.difference(before, _c.held()), "")

	# One card is taken, the shell that makes armour take more of a hit; a second visit offers none.
	var bare: float = game.run.armour_share
	_t.check("the shell is among the cards", SHELL in cards, str(cards))
	game.build.gates.chosen.emit(SHELL)
	game.build.gates.close()
	await _c.ticks(2)
	var armoured: float = game.run.armour_share
	_t.check("the shell takes more of a hit", SHELL in game.run.parts and armoured > bare, "%s after %s" % [armoured, bare])
	_t.eq("a card opens the launch", game.flow.state_name(), "launch")
	_t.check("the park goes on until the ball flies out", not game.run.cleared)
	game.flow.keep_now()
	before = _c.held()
	_t.check("Continue with the card taken", await _c.again())
	game = _c.game
	_t.eq("the run with its card is as it was", _c.difference(before, _c.held()), "")
	_t.eq("the shell still takes as much of a hit", game.run.armour_share, armoured)
	_t.check("no second card", _cards(game).is_empty() and game.flow.state_name() == "launch", "%s %s" % [_cards(game), game.flow.state_name()])
	await _over_the_launch()
	_c.close()
	quit(_t.verdict())


# The Dam's Warden sends timber down its sheet, and a rider who breaks it is paid. The fight starts over after Continue;
# what it has paid stays paid.
func _timber() -> void:
	_t.eq("the first timber pays", await _smash_timber(), 12)
	_t.eq("the second pays too", await _smash_timber(), 12)
	_c.game.flow.keep_now()
	for time in ["once", "twice"]:
		_t.check("Continue in the middle of the fight, %s" % time, await _c.again())
		_t.eq("the first timber pays nothing more, %s" % time, await _smash_timber(), 0)
		_c.game.flow.keep_now()
	_t.eq("the second pays nothing more", await _smash_timber(), 0)
	_t.eq("a third one pays", await _smash_timber(), 12)


# Puts a fast ball in the way of a falling timber; what the run gets for it.
func _smash_timber() -> int:
	var game = _c.game
	var w = game.flow.warden
	var d = w.mount_driver
	if not game.flow.engaged():
		game.combat.strike(w, "ram", 1.0)
	d.count.phase = 2
	d.count.time = Count.COUNT + 0.9 * d.TIMBER_TIME
	d.timber = true
	game.player.reset_to(d.log_position(w), Vector3(0.0, 0.0, Count.SKIM + 4.0))
	var scrap: int = game.run.scrap
	d.step(w, 0.0)
	_t.check("the timber breaks", game.flow.engaged() and not d.timber)
	return game.run.scrap - scrap


# The ball is in the air to the next park: everything comes along, the held tool and its charges too.
func _over_the_launch() -> void:
	var game = _c.game
	var rack = game.build.active_rack()
	if rack == null:
		_t.check("a held tool can be tried", false)
		return
	rack.rack("lift_pulse")
	rack.progress = 0.25
	rack.charges = maxi(0, rack.charges - 1)
	var tool: Dictionary = rack.now()
	var cogs: int = game.run.cogs
	game.flow.save_cleared(Vector3(0.0, 4.0, 20.0))
	_t.check("Continue on the way to the next park", await _c.again())
	game = _c.game
	_t.eq("the next park begins", game.run.stage, 2)
	_t.eq("its cogs came along", game.run.cogs, cogs)
	_t.eq("the held tool came along", game.build.active_rack().now(), tool)
	_t.eq("the next park has given nothing", game.ctx.given.ids(), [])
