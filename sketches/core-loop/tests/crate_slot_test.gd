extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Parts := preload("res://src/build/parts.gd")
const Hunts := preload("res://src/build/hunts.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const Hud := preload("res://src/ui/hud.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const T := preload("res://tests/support/t.gd")

# A found part's card and a boss's trophy take the screen's one card slot like any card. On the
# real game in a run, the trophy armed as in play, a message raised through the HUD's real path:
#   - message first: a part found while the message holds the screen shows its card only after the
#     message has gone, and then at once;
#   - both in one frame: the two are never on screen together;
#   - a boss's trophy outranks the message: it takes the screen after its calm hold, never beside it;
#   - the trophy waits for the ROUTED stamp, and a queued note cannot take its turn;
#   - mirror: a part found while the trophy is up shows its card after the trophy has left;
#   - planted control: with the ceremony's gate swapped for one that always says yes, the same
#     message-first scene must show the overlap, so a zero above means the slot held the card back.
# The trophy is skipped (the ceremony's own key path) so each order ends quickly.

const SLACK_S := 1.0
const MESSAGE_HOLD_S := 2.0
const MESSAGE_S := Hud.TOAST_IN + MESSAGE_HOLD_S + Hud.TOAST_OUT
var CALM_HOLD_S := float(EventKinds.reward_row("ceremony")["calm_hold_s"])
var TROPHY_OUT_S := float(EventKinds.reward_row("ceremony")["out_s"])

var _t := T.new("crate_slot_test")
var _game
var _used := {}
var _messages := 0


# A gate that always says yes: the ceremony's view of the screen with the slot request removed. What only tells
# how things stand comes from the real screen, so whoever else asks gets a true answer.
class YesGate extends Node:
	var real
	func ride(key: String, on: bool) -> void:
		real.ride(key, on)
	func riding() -> bool:
		return real.riding()
	func held_back() -> bool:
		return false
	func settling() -> bool:
		return false
	func fighting() -> bool:
		return real.fighting()
	func settled(hold := ScreenBusy.SETTLE) -> bool:
		return real.settled(hold)
	func named_fight() -> bool:
		return real.named_fight()
	func field_fight() -> bool:
		return real.field_fight()
	func calm_for(hold: float) -> bool:
		return real.calm_for(hold)
	func combat_quiet() -> float:
		return real.combat_quiet()
	func signs_wait() -> bool:
		return real.signs_wait()
	func trophy_up() -> bool:
		return real.trophy_up()
	func holds(key: String) -> bool:
		return real.holds(key)
	func card_waiting() -> bool:
		return real.card_waiting()
	func waiting() -> Array[String]:
		return real.waiting()
	func request(_key: String, _first := false) -> void:
		pass
	func ready(_key: String) -> void:
		pass
	func may_show(_key: String, _hold := ScreenBusy.SETTLE, _rank := ScreenBusy.Rank.FIND) -> bool:
		return true
	func open_to(_key: String, _rank: ScreenBusy.Rank) -> bool:
		return true
	func claim(_key: String, _rank: ScreenBusy.Rank) -> bool:
		return true
	func claim_note(_key: String) -> bool:
		return true
	func take(_key: String, _rank := ScreenBusy.Rank.FIND) -> bool:
		return true
	func may_show_gift(_key: String, _earned := false) -> bool:
		return true
	func gift_unread(_key: String) -> bool:
		return false
	func done(_key: String) -> void:
		pass
	func give_back(_key: String) -> void:
		pass
	func showing() -> String:
		return real.showing()


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


# Seconds of drawn frames, stepped by the game's own process delta.
var _clock := 0.0


func _now() -> float:
	return _clock


func _frame() -> void:
	await process_frame
	_clock += _game.get_process_delta_time()


func _ceremony():
	return _game.presentation.ceremony


func _busy():
	return _game.ctx.screen_busy


func _message_up() -> bool:
	return (_game.hud.card_nodes()["message"] as Control).is_visible_in_tree()


func _reward_up() -> bool:
	return not _ceremony().view.card.is_empty()


func _message() -> void:
	_messages += 1
	_game.hud.toast("GATE %d OPEN" % _messages, Color.WHITE, "diamond", 3, MESSAGE_HOLD_S)


# A part nothing has found yet this run, so its vault find earns a card.
# Its maker is one not held yet, so it wakes no maker trick (whose banner would take the slot), and it is
# no half of a hunted pair: those get no card.
func _fresh_part() -> String:
	var makers: Dictionary = Parts.maker_counts(_game.run.parts)
	for id in Parts.ids():
		if not _used.has(id) and not _ceremony().seen(id) and not (_game.run.parts as Array).has(id) and not makers.has(Parts.maker_of(id)) \
				and Hunts.pair_of(id) == "":
			_used[id] = true
			return id
	return ""


func _wait_until(cond: Callable, seconds: float) -> bool:
	var until := _now() + seconds
	while _now() < until:
		if cond.call():
			return true
		await _frame()
	return cond.call()


# The screen is clear: no message or reward card, no holder or line, the ball on the ground and calm.
func _quiet_screen() -> bool:
	# The rest after a gift's card has its own test (gift_cards_test).
	_busy().step(ScreenBusy.GIFT_REST_S)
	var calm_for := 0
	var until := _now() + 30.0
	while _now() < until:
		await _frame()
		var clear: bool = not _message_up() and not _reward_up() and _busy().showing() == "" and _busy().waiting().is_empty() \
			and not _ceremony().active() and _ceremony().queued() == 0
		calm_for = calm_for + 1 if clear and _ceremony().calm() else 0
		if calm_for >= 30:
			return true
	return false


# Watches until a reward card has come and gone beside no message, or `seconds` pass, skipping a
# trophy once it is up. Returns {overlap: frames both were up, began: seconds to the reward card,
# message_gone: seconds to the message leaving; -1 for never}.
func _watch(seconds: float) -> Dictionary:
	var start := _now()
	var out := {"overlap": 0, "began": -1.0, "message_gone": -1.0}
	var was_up := _message_up()
	while _now() - start < seconds:
		await _frame()
		var up := _message_up()
		if was_up and not up and float(out["message_gone"]) < 0.0:
			out["message_gone"] = _now() - start
		was_up = up
		if _reward_up():
			if float(out["began"]) < 0.0:
				out["began"] = _now() - start
			if up:
				out["overlap"] += 1
			if _ceremony().active() and _ceremony().phase() != "out":
				_ceremony().skip()
		elif float(out["began"]) >= 0.0 and not up:
			break
	return out


func _message_then(part: String, source: String) -> Dictionary:
	_message()
	# The HUD asks for the card on its own next step.
	await _frame()
	await _frame()
	var shown := _message_up()
	var holder: String = _busy().showing()
	_game.run.add_part(part, source)
	var seen: Dictionary = await _watch(MESSAGE_S + ScreenBusy.FIND_HOLD + 6.0)
	seen["shown"] = shown
	seen["holder"] = holder
	seen["part"] = part
	return seen


func _run() -> void:
	while _game.flow == null:
		await process_frame
	for i in 5:
		await _frame()
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	ClearScreen.now(_game)
	_ceremony().crest_armed = true
	_t.check("a quiet screen to start from", await _quiet_screen(), "holder '%s'" % _busy().showing())

	# Message first: the find's card waits for it.
	var a: Dictionary = await _message_then(_fresh_part(), "vault")
	_t.check("message first: the message holds the screen", a["shown"] and String(a["holder"]).begins_with("hud:"), "shown %s, holder '%s'" % [a["shown"], a["holder"]])
	_t.eq("message first: no frame shows the message and the card together", a["overlap"], 0)
	_t.check("message first: the card shows as soon as the message has gone",
		float(a["message_gone"]) >= 0.0 and float(a["began"]) >= float(a["message_gone"])
			and float(a["began"]) - float(a["message_gone"]) <= SLACK_S,
		"message gone at %.2f s, card at %.2f s (%s)" % [a["message_gone"], a["began"], a["part"]])

	# Both in one frame.
	_t.check("a quiet screen before both in one frame", await _quiet_screen(), "holder '%s'" % _busy().showing())
	_game.run.add_part(_fresh_part(), "vault")
	_message()
	var b: Dictionary = await _watch(MESSAGE_S + ScreenBusy.FIND_HOLD + 6.0)
	_t.eq("both in one frame: no frame shows the message and the card together", b["overlap"], 0)
	_t.check("both in one frame: the card still shows", float(b["began"]) >= 0.0, "began at %.2f s" % b["began"])

	# A boss's trophy takes the screen from a message.
	_t.check("a quiet screen before the boss trophy", await _quiet_screen(), "holder '%s'" % _busy().showing())
	var c: Dictionary = await _message_then(BossRules.CREST_PART, "boss")
	_t.eq("boss trophy: no frame shows the message and the trophy together", c["overlap"], 0)
	_t.check("boss trophy: it takes the screen after its calm hold, not after the message's life",
		float(c["began"]) >= 0.0 and float(c["began"]) <= CALM_HOLD_S + SLACK_S and CALM_HOLD_S + SLACK_S < MESSAGE_S,
		"message gone at %.2f s, trophy at %.2f s" % [c["message_gone"], c["began"]])

	_t.check("a quiet screen before the crest", await _quiet_screen(), "holder '%s'" % _busy().showing())
	_game.presentation.flourish.play("brindle_rout", 7, {}, "full")
	_game.run.add_part(BossRules.CREST_PART, "boss")
	var early := await _wait_until(func() -> bool: return _ceremony().active(), CALM_HOLD_S + 0.2)
	_t.check("the crest waits for ROUTED", not early and _ceremony().queued() == 1 and _ceremony().rout_stamp_visible.call(),
		"active %s, queued %d" % [early, _ceremony().queued()])
	var existing = _busy()
	var quiet := ScreenBusy.new()
	_game.ctx.screen_busy = quiet
	_ceremony().advance(0.0)
	_game.ctx.screen_busy = existing
	var note_cut_in := quiet.may_show(Hud.NOTE_KEY, ScreenBusy.SETTLE, ScreenBusy.Rank.NOTE)
	quiet.free()
	_t.check("a queued note cannot take the crest's turn", not note_cut_in, "note took slot %s" % note_cut_in)
	_game.presentation.flourish.skip()
	var crest_started := await _wait_until(func() -> bool: return _ceremony().active(), SLACK_S)
	_t.check("clearing the stamp releases the crest", crest_started and _ceremony().view.card.get("crest", false),
		"active %s, queued %d" % [crest_started, _ceremony().queued()])
	_ceremony().skip()
	_ceremony().skip()

	# Mirror: a part found while the trophy is up waits for it.
	_t.check("a quiet screen before the mirror", await _quiet_screen(), "holder '%s'" % _busy().showing())
	_game.run.add_part(BossRules.CREST_PART, "boss")
	var opened: bool = await _wait_until(func() -> bool: return _ceremony().active(), CALM_HOLD_S + SLACK_S)
	var trophy_holder: String = _busy().showing()
	var mirror_part := _fresh_part()
	_game.run.add_part(mirror_part, "vault")
	var cut_in := false
	var trophy_done_at := -1.0
	var card_at := -1.0
	var start := _now()
	while _now() - start < 20.0 and card_at < 0.0:
		await _frame()
		var shown: String = _ceremony().view.card.get("part", "")
		if _ceremony().active():
			cut_in = cut_in or shown == mirror_part
			if _ceremony().phase() == "build" or _ceremony().phase() == "reveal":
				_ceremony().skip()
		else:
			if trophy_done_at < 0.0:
				trophy_done_at = _now() - start
			if shown == mirror_part:
				card_at = _now() - start
	_t.check("mirror: the trophy holds the slot", opened and trophy_holder == "crate:" + BossRules.CREST_PART,
		"opened %s, holder '%s'" % [opened, trophy_holder])
	_t.check("mirror: a part found while the trophy is up shows no card over it", not cut_in, "cut in %s" % cut_in)
	_t.check("mirror: its card shows after the trophy, within the out fade and the calm hold plus a second",
		card_at >= 0.0 and trophy_done_at >= 0.0 and card_at - trophy_done_at <= TROPHY_OUT_S + ScreenBusy.FIND_HOLD + SLACK_S,
		"trophy done at %.2f s, card at %.2f s" % [trophy_done_at, card_at])

	# Planted control: the ceremony asks a gate that always says yes; the message-first scene must overlap.
	_t.check("a quiet screen before the control", await _quiet_screen(), "holder '%s'" % _busy().showing())
	var real = _game.ctx.screen_busy
	var yes := YesGate.new()
	yes.real = real
	_game.ctx.screen_busy = yes
	var p: Dictionary = await _message_then(_fresh_part(), "vault")
	_game.ctx.screen_busy = real
	yes.free()
	_t.check("planted control: with an always-yes gate the card shows over the message", p["shown"] and int(p["overlap"]) > 0,
		"shown %s, overlap frames %d, message gone at %.2f s, card at %.2f s" % [p["shown"], p["overlap"], p["message_gone"], p["began"]])

	quit(_t.verdict())
