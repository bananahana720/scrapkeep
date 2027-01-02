extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Flourish := preload("res://src/presentation/flourish_player.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const MachineNear := preload("res://tests/support/machine_near.gd")

# A named fight is live from its first phase until its own enemy dies, read from the bus and not
# latched until a pressure emission (PF-19). A mini-boss enters phase one and dies while the stage's
# pressure stays flat (the world emits pressure only when it moves by 0.05): a waiting card shows
# within the find's quiet hold plus 60 frames of the death. Planted control: before the death it must NOT
# show, so the card is really being held by the fight; and the old latch (no clear on death) is the
# state this test fails in.
# An ordinary fight is an exchange of blows: a machine winding up inside NEAR_M holds a card, and lets it out once
# there has been no blow for LULL_S. One that only stands there holds none, whatever the crowd score says. A named
# fight needs no machine near. fight_exchange_test has each kind of blow.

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
	ClearScreen.openings_heard(_game)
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
	await _an_exchange_of_blows_holds_a_card()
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


# The card it holds comes late, never not at all.
func _an_exchange_of_blows_holds_a_card() -> void:
	var busy = _game.ctx.screen_busy
	ClearScreen.now(_game)
	busy.fight_over()
	var machine = MachineNear.stand(_game, ScreenBusy.NEAR_M - 1.0)
	_game.events.pressure_changed.emit(1.0)
	await _settle(0.2)
	_t.check("a machine inside reach that does nothing is no fight", not busy.fighting(), "fighting %s" % busy.fighting())
	machine.winding = true
	# The busy owner sees the machine on its next step; a card raised before that finds no fight.
	await _settle(0.1)
	_game.presentation.banner.show_discovery("Magnet Spool", "part", "", "Found", "part:magnet_spool", "part_gained")
	await _settle(ScreenBusy.LULL_S + ScreenBusy.FIND_HOLD + SLACK_S)
	_t.check("planted control: a machine winding up inside reach holds the card", not _card_up() and busy.fighting(),
		"card up %s, fighting %s" % [_card_up(), busy.fighting()])
	machine.range_m = ScreenBusy.NEAR_M + 1.0
	await _settle(ScreenBusy.LULL_S - 0.5)
	_t.check("a machine just out of reach keeps the fight a while", busy.fighting(), "fighting %s" % busy.fighting())
	var until := _clock + 0.5 + ScreenBusy.FIND_HOLD + SLACK_S
	while _clock < until and not _card_up():
		await _settle(0.02)
		_game.hud.clear_toasts()
	_t.check("with nothing within reach the fight is over and the card shows", _card_up() and not busy.fighting(),
		"card up %s, fighting %s, waiting %s" % [_card_up(), busy.fighting(), busy.waiting()])
	machine.range_m = ScreenBusy.NEAR_M - 1.0
	await _settle(0.2)
	_t.check("a machine back inside reach is a fight again at once", busy.fighting(), "fighting %s" % busy.fighting())
	machine.free()
	_game.events.pressure_changed.emit(0.0)
	_game.events.fight_phase_changed.emit("miniboss", 1, 2)
	await _settle(ScreenBusy.LULL_S + 1.0)
	_t.check("a named fight needs no machine in reach", busy.fighting(), "fighting %s" % busy.fighting())
	_game.events.enemy_killed.emit("miniboss", Vector3.ZERO, 0)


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
	# His own name card may be up already: then he is the one who speaks.
	var flourish: Node = _game.presentation.flourish
	var screen: ScreenBusy = busy
	var his: bool = screen.showing() == Flourish.SLOT and String(flourish.get("id")).ends_with("_arrival")
	_t.check("in the arena the ride is over and a boss may speak",
		_game.flow.state_name() == "boss" and not busy.held_back() and (his or busy.open_to("test:boss", ScreenBusy.Rank.BOSS)),
		"flow %s, held back %s, on screen '%s' (%s)" % [_game.flow.state_name(), busy.held_back(), busy.showing(), flourish.get("id")])
