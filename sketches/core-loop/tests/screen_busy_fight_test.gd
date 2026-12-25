extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const MachineNear := preload("res://tests/support/machine_near.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# A named fight is live from its first phase until its own enemy dies, read from the bus and not
# latched until a pressure emission (PF-19). A mini-boss enters phase one and dies while the stage's
# pressure stays flat (the world emits pressure only when it moves by 0.05): a waiting card shows
# within the find's quiet hold plus 60 frames of the death. Planted control: before the death it must NOT
# show, so the card is really being held by the fight; and the old latch (no clear on death) is the
# state this test fails in.
# Machines about the ball are a fight while one attacks, however far off it stands, and CLEAR_S longer; the crowd
# score with a machine that only stands there is none. A named fight needs no attack.

const SLACK_S := 1.0

var _t := T.new("screen_busy_fight_test")
var _game
var _clock := 0.0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _settle(seconds: float) -> void:
	var until := _clock + seconds
	while _clock < until:
		await process_frame
		_clock += _game.get_process_delta_time()


func _card_up() -> bool:
	return _game.presentation.banner.showing()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _settle(0.1)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# The hello is asked for at the end of the frame: put away after it, it cannot come into the fight.
	await _settle(0.1)
	ClearScreen.now(_game)
	await _settle(1.0)
	_game.events.fight_phase_changed.emit("miniboss", 1, 2)
	_game.presentation.banner.show_discovery("Arc Coil", "part", "", "Found", "part:arc_coil", "part_gained")
	await _settle(ScreenBusy.FIND_HOLD + SLACK_S)
	_t.check("planted control: a named fight in phase one holds the card", not _card_up() and _game.ctx.screen_busy.fighting(),
		"card up %s, fighting %s" % [_card_up(), _game.ctx.screen_busy.fighting()])
	_game.events.enemy_killed.emit("miniboss", Vector3.ZERO, 0)
	_t.check("its death ends the fight with the pressure never emitted", not _game.ctx.screen_busy.fighting(), "fighting %s" % _game.ctx.screen_busy.fighting())
	var shown_at := -1.0
	var over_at := _clock
	while _clock < over_at + ScreenBusy.FIND_HOLD + SLACK_S and shown_at < 0.0:
		await _settle(0.02)
		# A field tip can speak first and the find then waits for it; this times the fight's end alone.
		_game.hud.clear_toasts()
		if _card_up():
			shown_at = _clock - over_at
	_t.check("the waiting card shows within the quiet hold plus 60 frames of the death", shown_at >= 0.0, "shown after %.2f s" % shown_at)
	# Run while the ball is on the ground: a ball in the air holds every new card by itself.
	await _machines_are_a_fight_while_they_attack()
	await _what_counts_as_an_attack()
	# A field machine freed without a kill (the arena opens) takes its named fight with it; a
	# retry inside the arena keeps the Warden's.
	var busy = _game.ctx.screen_busy
	_game.events.fight_phase_changed.emit("rogue_crane", 2, 2)
	_game.events.stage_content_cleared.emit("arena_retry")
	_t.check("planted control: an arena retry keeps the named fight", busy.fighting(), "fighting %s" % busy.fighting())
	_game.events.stage_content_cleared.emit("arena")
	_t.check("the arena opening ends the field's named fight", not busy.fighting(), "fighting %s" % busy.fighting())
	# Two finished sets wait in the order they finished, both ahead of an older plain card.
	busy.request("test:plain")
	busy.request("test:set_a", true)
	busy.request("test:set_b", true)
	var line: Array = busy.waiting().filter(func(key: String): return key.begins_with("test:"))
	_t.eq("an earlier set stays ahead of a later one, both ahead of the plain card", line, ["test:set_a", "test:set_b", "test:plain"])
	# A boss announces its phases under its own name and dies as a boss, never as an enemy kind.
	for boss in ["brindle", "waking", "mind"]:
		_game.events.boss_arena_entered.emit()
		_game.events.fight_phase_changed.emit(boss, 1, 3)
		var live: bool = busy.fighting()
		_game.events.boss_defeated.emit()
		_t.check("beating %s ends its fight" % boss, live and not busy.fighting(), "before %s, after %s" % [live, busy.fighting()])
	await _flying_into_the_arena_ends_the_ride()
	quit(_t.verdict())


# The score counts the stage's clock, running events and machines far off, so it stays high with nothing at the ball.
func _machines_are_a_fight_while_they_attack() -> void:
	var busy = _game.ctx.screen_busy
	ClearScreen.now(_game)
	busy.fight_over()
	_game.events.pressure_changed.emit(0.9)
	var machine = MachineNear.stand(_game, 10.0)
	await _settle(0.2)
	_t.check("a machine that only stands by the ball is no fight, however high the score", not busy.fighting())
	machine.range_m = 200.0
	machine.attack(true)
	_t.check("a blow on its way from far off is one at once", busy.fighting())
	_game.presentation.banner.show_discovery("Magnet Spool", "part", "", "Found", "part:magnet_spool", "part_gained")
	await _settle(ScreenBusy.CLEAR_S + ScreenBusy.FIND_HOLD + SLACK_S)
	_t.check("planted control: while it attacks the card waits", not _card_up() and busy.fighting(),
		"card up %s, fighting %s" % [_card_up(), busy.fighting()])
	machine.attack(false)
	await _settle(ScreenBusy.CLEAR_S - 1.0)
	_t.check("after the last blow the fight goes on a while", busy.fighting())
	paused = true
	await _settle(ScreenBusy.CLEAR_S)
	paused = false
	_t.check("a pause does not run that time out", busy.fighting())
	var until := _clock + 1.0 + ScreenBusy.FIND_HOLD + SLACK_S
	while _clock < until and not _card_up():
		await _settle(0.02)
		_game.hud.clear_toasts()
	_t.check("then it is over and the card shows", _card_up() and not busy.fighting(),
		"card up %s, fighting %s, waiting %s" % [_card_up(), busy.fighting(), busy.waiting()])
	machine.free()
	_game.events.pressure_changed.emit(0.0)
	_game.events.fight_phase_changed.emit("miniboss", 1, 2)
	await _settle(ScreenBusy.CLEAR_S + 1.0)
	_t.check("a named fight needs no attack", busy.fighting(), "fighting %s" % busy.fighting())
	_game.events.enemy_killed.emit("miniboss", Vector3.ZERO, 0)


func _what_counts_as_an_attack() -> void:
	var busy = _game.ctx.screen_busy
	var events = _game.events
	var machine := Node3D.new()
	machine.add_to_group("enemy")
	var part := Node3D.new()
	machine.add_child(part)
	var ring := Node3D.new()
	var shell := Node3D.new()
	shell.add_to_group("enemy_shot")
	var mark := Node3D.new()
	mark.add_to_group(Threat.GROUP)
	for node in [machine, ring]:
		_game.add_child(node)
	var up := func(node: Node) -> void:
		_game.add_child(node)
		busy.step(0.0)
		_game.remove_child(node)
	for row in [["a blow taken", func(): events.player_hit.emit(1.0, "chaser"), true],
			["a machine struck", func(): events.enemy_struck.emit(machine, "ram", 1.0), true],
			["the line in a machine", func(): events.harpoon_bit.emit(machine, Vector3.ZERO), true],
			["the line in a part of one", func(): events.harpoon_bit.emit(part, Vector3.ZERO), true],
			["the line in a ring", func(): events.harpoon_bit.emit(ring, Vector3.ZERO), false],
			["a shell in the air", up.bind(shell), true],
			["a red warning", up.bind(mark), true]]:
		busy.fight_over()
		var before: bool = busy.fighting()
		row[1].call()
		_t.check("%s is %s" % [row[0], "a fight" if row[2] else "none"], not before and busy.fighting() == row[2],
			"before %s, after %s" % [before, busy.fighting()])
	busy.fight_over()
	for node in [machine, ring, shell, mark]:
		node.free()


# The flight out of a world's last park is a ride. The arena opens in the middle of it and takes the park away.
func _flying_into_the_arena_ends_the_ride() -> void:
	var busy = _game.ctx.screen_busy
	_game.flow.enter_stage(StageDefs.COUNT, Vector3(0.0, 0.0, 14.0), false)
	await _settle(1.0)
	_game.flow.unseal()
	_game.events.reward_chosen.emit("")
	await _settle(0.2)
	_t.check("planted control: the flight out of the park holds the screen", busy.riding(),
		"flow %s, riding %s" % [_game.flow.state_name(), busy.riding()])
	var until := _clock + 10.0
	while _game.flow.state_name() != "boss" and _clock < until:
		await _settle(0.1)
	await _settle(ScreenBusy.RIDE_TAIL + SLACK_S)
	_t.check("in the arena the ride is over and a boss may speak",
		_game.flow.state_name() == "boss" and not busy.held_back() and busy.open_to("test:boss", ScreenBusy.Rank.BOSS),
		"flow %s, held back %s, on screen '%s'" % [_game.flow.state_name(), busy.held_back(), busy.showing()])
