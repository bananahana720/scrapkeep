# smoke: fixed-fps=60 timeout=360s
# After the blow that breaks a Warden or a world's boss the fall is there to be seen (screen_busy.gd WIN_S): for
# four seconds of game time no pick of an upgrade, no award card and no banner comes up, whether the pick fell due
# before the blow, with it or after it. A pause, a death or a save inside those seconds loses nothing.
# After a Warden the ball rides out to the gates, and the game keeps a pick for the next park; so a
# pick is checked twice: nothing may open one for the four seconds, and it comes in the next park, once the player
# has steered there for a while (core/choice_wait.gd).
# A live game whose Warden is engaged and broken, with no body that reports falling.
extends SceneTree

const ContinuedRun := preload("res://tests/support/continued_run.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const BallCarry := preload("res://src/core/ball_carry.gd")
const ChoiceWait := preload("res://src/core/choice_wait.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const T := preload("res://tests/support/t.gd")

# A pick waits for the ball to be down as well, so it may open a little after the hold.
const LATE_S := 0.6
const BEFORE_S := 3.95
const COMES_WITHIN_S := 12.0
# In a park it has only just reached, the ball rolls on a deck high above the ground while the player steers.
const DECK := Vector3(0.0, 901.5, 0.0)
const STEERS_WITHIN_S := 45.0

var _t := T.new("card_win_hold_test")
var _run
var _game
var _blow := 0


func _initialize() -> void:
	if _t.refused:
		return
	_go.call_deferred()


func _go() -> void:
	_clock_at_each_rate()
	_run = ContinuedRun.new(self, "card_win_hold")
	_deck()
	for due: float in [-1.0, 0.0, 2.0]:
		await _pick_due(due)
	await _banner_and_award()
	await _paused()
	await _died()
	await _saved()
	if _game != null:
		_run.close()
	quit(_t.verdict())


# The hold by itself, stepped as a 60, 90 and 120 Hz game steps it: both kinds of win.
func _clock_at_each_rate() -> void:
	for hz: int in [60, 90, 120]:
		for win: String in ["beacon_unsealed", "boss_defeated"]:
			var events := GameEvents.new()
			var busy = ScreenBusy.new()
			root.add_child(events)
			root.add_child(busy)
			busy.setup({"flow": null, "events": events, "carry": BallCarry.new()})
			busy.set_process(false)
			_t.check("planted control: %s at %d Hz, a calm screen before the win" % [win, hz], busy.settled(0.0) and not busy.win_held(), "")
			if win == "boss_defeated":
				events.boss_defeated.emit()
			else:
				events.beacon_unsealed.emit(1)
			paused = true
			for i in hz * 6:
				busy.step(1.0 / hz)
			paused = false
			var steps := 0
			while busy.win_held() and steps < hz * 10:
				busy.step(1.0 / hz)
				steps += 1
			var seconds := float(steps) / hz
			_t.check("%s at %d Hz holds four seconds of game time, a pause not counted" % [win, hz],
				absf(seconds - 4.0) <= 1.5 / hz and busy.settled(0.0), "%.3f s" % seconds)
			busy.free()
			events.free()


func _wait_s(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _shop():
	return _game.get_node("Workshop")


# A fresh run on the first park with nothing owed and nothing about.
func _fresh() -> void:
	if _game != null:
		_run.close()
	DirAccess.remove_absolute(_run.path)
	DirAccess.remove_absolute(_run.path + ".park")
	await _run.start(1, 0)
	_game = _run.game
	await _wait_s(1.0)
	var tree = _game.player.tree
	while tree.pending():
		tree.pick(String(tree.offered(tree.class_id, tree.next_depth())[0]["id"]))
	_game.ctx.calm = true
	# A pilot's first words go before any card that waits, and would be timed here in its place.
	ClearScreen.openings_heard(_game)
	for site in _game.world.activities.sites:
		if site.brute != null and is_instance_valid(site.brute):
			site.brute.queue_free()
	_game.world.activities.clear()
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _game.flow.warden:
			enemy.queue_free()


# A fresh run on the first park with nothing owed, its Warden engaged and nothing else about.
func _stand_fight() -> void:
	await _fresh()
	_game.events.enemy_struck.emit(_game.flow.warden, "arc", 1.0)
	_shop().armed = true
	await _wait_s(0.5)
	_t.check("planted control: the Warden is engaged", _game.flow.sealed and _game.flow.engaged(), "")


# The beaten Warden's weight makes an upgrade due by itself, a moment after the fall. Before that nothing may be due.
func _owe(after_weight := false) -> void:
	var tree = _game.player.tree
	var before: bool = tree.pending()
	tree.open_checkpoint()
	_t.check("planted control: an upgrade falls due", before == after_weight and tree.pending(), "allowed %d of %d" % [tree.allowed, tree.max_depth])


func _break_warden() -> void:
	_blow = Engine.get_physics_frames()
	_game.flow.warden.give_out()
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	for i in 30:
		if not _game.flow.sealed:
			break
		await physics_frame
	_t.check("planted control: the Warden is broken", not _game.flow.sealed, _game.flow.state_name())


func _deck() -> void:
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6000.0, 1.0, 6000.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = DECK + Vector3.DOWN * 1.5


# Seconds of a player's steering from now until the pick is up, or -1.
func _pick_after_steering() -> float:
	_game.player.source.hold = {"move": Vector2(0.0, 1.0)}
	_game.player.reset_to(DECK)
	_game.player.set_velocity_now(Vector3.FORWARD * 25.0, "test")
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(STEERS_WITHIN_S / tick):
		if _shop().pick.is_open():
			return i * tick
		await physics_frame
	return -1.0


# It comes, and not before the player has had the park to themselves for a while.
func _kept(name: String, at: float, since: String) -> void:
	_t.check(name, at >= ChoiceWait.STEERED_S - 0.1, "%.2f s %s" % [at, since])


# `due` is when the upgrade falls due, in seconds from the blow.
func _pick_due(due: float) -> void:
	var name := "due %+.0f s from the blow" % due
	await _stand_fight()
	if due < 0.0:
		_owe()
		await _wait_s(-due)
		_t.check("%s: no pick in the fight" % name, not _shop().pick.is_open(), "")
	await _break_warden()
	if due >= 0.0:
		if due > 0.0:
			await _wait_s(due)
		_owe(due > Flow.WEIGHT_AFTER_S)
	var free := await _free_after(COMES_WITHIN_S)
	var after := float(Engine.get_physics_frames() - _blow) / Engine.physics_ticks_per_second
	_t.check("%s: nothing may open the pick for four seconds" % name, free >= 0.0 and after >= BEFORE_S and after <= 4.0 + LATE_S,
		"free %.2f s after the blow" % after)
	await _comes_in_next_park(name)


# Seconds from now until a choice may open again, or -1. A pick that opens before counts as free.
func _free_after(seconds: float) -> float:
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(seconds / tick):
		if _shop().pick.is_open() or not _game.flow.choice_blocked():
			return i * tick
		await physics_frame
	return -1.0


func _comes_in_next_park(name: String) -> void:
	if not _shop().pick.is_open():
		_game.ctx.calm = true
		_game.flow.enter_stage(_game.run.stage + 1, Vector3.ZERO, false)
	_kept("%s: the pick is not lost" % name, await _pick_after_steering(), "in the next park")


# The banner, and the gate the reward card goes through, on a quiet screen: at once without a win, after the
# hold with one. After a real Warden the ride to the gates delays both anyway, so the win is told here
# on a park with no Warden.
func _banner_and_award() -> void:
	for win: bool in [false, true]:
		var banner := await _shown_after(win, func() -> void: _game.events.synergy_discovered.emit("shrapnel_bloom", "build", true),
			func() -> bool: return _game.presentation.banner.showing())
		var award := await _shown_after(win, func() -> void: pass,
			func() -> bool: return _game.presentation.ceremony.may_show_card())
		for seen: Array in [["banner", banner], ["reward card", award]]:
			if win:
				_t.check("the %s waits four seconds after a win and then comes" % seen[0], seen[1] >= BEFORE_S, "%.2f s" % seen[1])
			else:
				_t.check("planted control: without a win the %s comes sooner" % seen[0], seen[1] >= 0.0 and seen[1] < BEFORE_S, "%.2f s" % seen[1])


# No machine and no fight: the park sends more machines while a test waits.
func _keep_calm() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_game.ctx.screen_busy.fight_over()


# Waits until the first lines of a run are said and nothing holds the screen for a second.
func _quiet_screen() -> bool:
	var busy = _game.ctx.screen_busy
	var quiet := 0
	for i in 60 * Engine.physics_ticks_per_second:
		_keep_calm()
		busy.step(0.0)
		quiet = quiet + 1 if busy.showing() == "" and busy.settled() else 0
		if quiet >= Engine.physics_ticks_per_second:
			return true
		await physics_frame
	return false


# Seconds from `ask` until `shown` says yes on a fresh, quiet run, or -1.
func _shown_after(win: bool, ask: Callable, shown: Callable) -> float:
	await _fresh()
	_t.check("planted control: the screen is quiet", await _quiet_screen(), "holder '%s'" % _game.ctx.screen_busy.showing())
	# A gift shown at the run's start rests the next one; that rest is not what this measures.
	_game.ctx.screen_busy.step(ScreenBusy.GIFT_REST_S)
	if win:
		_game.events.beacon_unsealed.emit(_game.run.stage)
	ask.call()
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(COMES_WITHIN_S / tick):
		_keep_calm()
		if shown.call():
			return i * tick
		await physics_frame
	return -1.0


func _paused() -> void:
	await _stand_fight()
	await _break_warden()
	_owe()
	await _wait_s(1.0)
	paused = true
	await _wait_s(6.0)
	_t.check("paused inside the hold: no pick", not _shop().pick.is_open(), "")
	paused = false
	var free := await _free_after(COMES_WITHIN_S)
	_t.check("after the pause the rest of the hold runs", free >= 2.9 and free <= 3.0 + LATE_S, "free %.2f s after the pause" % free)
	await _comes_in_next_park("after a pause")

func _died() -> void:
	await _stand_fight()
	_owe()
	await _wait_s(1.0)
	_t.check("planted control: a pick due in the fight waits", not _shop().pick.is_open(), "")
	_game.flow.retry_stage()
	_kept("a death with a pick waiting loses no pick", await _pick_after_steering(), "after the retry")
	await _stand_fight()
	await _break_warden()
	_owe()
	await _wait_s(1.0)
	_game.flow.retry_stage()
	_kept("a death inside the hold loses no pick", await _pick_after_steering(), "after the retry")


func _saved() -> void:
	await _stand_fight()
	await _break_warden()
	_owe()
	await _wait_s(1.0)
	_game.flow.keep_now()
	_run.close()
	_run.boot()
	_game = _run.game
	_shop().armed = true
	await _run.frames(2)
	_t.check("planted control: the saved run goes on", _game.flow.resume_run(), "")
	await _comes_in_next_park("a save inside the hold")
