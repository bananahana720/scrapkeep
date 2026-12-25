# After the blow that breaks a Warden or a world's boss the fall is there to be seen (screen_busy.gd WIN_S): for
# four seconds of game time no pick of an upgrade, no award card and no banner comes up, whether the pick fell due
# before the blow, with it or after it. A pause, a death or a save inside those seconds loses nothing.
# After a Warden the ball rides out to the gates, and the game keeps a pick for the next park; so a
# pick is checked twice: nothing may open one for the four seconds, and it comes in the next park.
# A live game whose Warden is engaged and broken, with no body that reports falling.
# smoke: fixed-fps=60
extends SceneTree

const ContinuedRun := preload("res://tests/support/continued_run.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const BallCarry := preload("res://src/core/ball_carry.gd")
const Parts := preload("res://src/build/parts.gd")
const T := preload("res://tests/support/t.gd")

# A pick waits for the ball to be down as well, so it may open a little after the hold.
const LATE_S := 0.6
const BEFORE_S := 3.95
const COMES_WITHIN_S := 12.0

var _t := T.new("card_win_hold_test")
var _run
var _game


func _initialize() -> void:
	if _t.refused:
		return
	_go.call_deferred()


func _go() -> void:
	_clock_at_each_rate()
	_run = ContinuedRun.new(self, "card_win_hold")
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


# A fresh run on the first park with nothing owed, its Warden engaged and nothing else about.
func _stand_fight() -> void:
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
	for site in _game.world.activities.sites:
		if site.brute != null and is_instance_valid(site.brute):
			site.brute.queue_free()
	_game.world.activities.clear()
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _game.flow.warden:
			enemy.queue_free()
	_game.events.enemy_struck.emit(_game.flow.warden, "arc", 1.0)
	_shop().armed = true
	await _wait_s(0.5)
	_t.check("planted control: the Warden is engaged", _game.flow.sealed and _game.flow.engaged(), "")


func _owe() -> void:
	var tree = _game.player.tree
	var before: bool = tree.pending()
	tree.open_checkpoint()
	_t.check("planted control: an upgrade falls due", not before and tree.pending(), "allowed %d of %d" % [tree.allowed, tree.max_depth])


func _break_warden() -> void:
	_game.flow.warden.give_out()
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	for i in 30:
		if not _game.flow.sealed:
			break
		await physics_frame
	_t.check("planted control: the Warden is broken", not _game.flow.sealed, _game.flow.state_name())


# Seconds from now until the pick is up, or -1.
func _pick_after(seconds: float) -> float:
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(seconds / tick):
		if _shop().pick.is_open():
			return i * tick
		await physics_frame
	return -1.0


# `due` is when the upgrade falls due, in seconds from the blow.
func _pick_due(due: float) -> void:
	var name := "due %+.0f s from the blow" % due
	await _stand_fight()
	if due < 0.0:
		_owe()
		await _wait_s(-due)
		_t.check("%s: no pick in the fight" % name, not _shop().pick.is_open(), "")
	await _break_warden()
	var waited := 0.0
	if due >= 0.0:
		if due > 0.0:
			await _wait_s(due)
			waited = due
		_owe()
	var free := await _free_after(COMES_WITHIN_S)
	var after := waited + free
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
	var at := await _pick_after(COMES_WITHIN_S)
	_t.check("%s: the pick is not lost" % name, at >= 0.0, "%.2f s in the next park" % at)

func _banner_and_award() -> void:
	await _stand_fight()
	await _break_warden()
	_game.events.synergy_discovered.emit("shrapnel_bloom", "build", true)
	_game.run.add_part(_rare_part(), "pickup")
	var tick := 1.0 / Engine.physics_ticks_per_second
	var banner_at := -1.0
	var award_at := -1.0
	for i in roundi(COMES_WITHIN_S * 4.0 / tick):
		if banner_at < 0.0 and _game.presentation.banner.showing():
			banner_at = i * tick
		if award_at < 0.0 and not _game.presentation.ceremony.view.card.is_empty():
			award_at = i * tick
		if banner_at >= 0.0 and award_at >= 0.0:
			break
		await physics_frame
	_t.check("the banner waits four seconds and then comes", banner_at >= BEFORE_S, "%.2f s after the blow" % banner_at)
	_t.check("the reward card waits four seconds and then comes", award_at >= BEFORE_S, "%.2f s after the blow" % award_at)


func _rare_part() -> String:
	for id in Parts.ids():
		if String(Parts.def(id).rarity) == "rare":
			return id
	return ""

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
	var back := await _pick_after(COMES_WITHIN_S)
	_t.check("a death with a pick waiting loses no pick", back >= 0.0, "%.2f s after the retry" % back)
	await _stand_fight()
	await _break_warden()
	_owe()
	await _wait_s(1.0)
	_game.flow.retry_stage()
	var at := await _pick_after(COMES_WITHIN_S)
	_t.check("a death inside the hold loses no pick", at >= 0.0, "%.2f s after the retry" % at)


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
