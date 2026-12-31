extends SceneTree
# guards: src/ui/hud.gd arriving _notes_time _moss_speaking _cards_time
# guards: src/game.gd notes_blocked
# guards: src/ui/moss_bubble.gd _waits

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Achievements := preload("res://src/core/achievements.gd")
const Parts := preload("res://src/build/parts.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")


const T := preload("res://tests/support/t.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const MachineNear := preload("res://tests/support/machine_near.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")

# Nothing talks over a fight (PF-19, wave 36 unit hud), and an unlock note never talks over play.
# On the real game in a run:
#   - with a fight on (a machine winds up near the ball), a record, a B-side, an achievement, a look, a field
#     note, a synergy and a fleet-grade find are raised and none of the seven shows;
#   - when the fight ends the synergy and the find come one at a time, oldest first, with the rest between two small
#     gifts between them, not before the screen has been quiet for two seconds; the five unlock notes stay waiting;
#   - a death is not a run end: after a death and a retry the notes are still kept;
#   - when the run ends the unlock cards come up on the end page, one at a time, and a banner card
#     or a crate still waiting is dropped;
#   - the field note's pill asks for a key the end page does not answer, so it waits until the page
#     is left;
#   - planted control: with no fight a synergy card shows, so the "none shows" check can see a card.

const SETTLE_S := ScreenBusy.SETTLE
# A card is due within this many frames of the moment it may show.
const SLACK_S := 1.0
const NOTES := ["record", "b-side", "achievement", "look", "note"]
const ORDER := ["synergy", "fleet grade"]

var _t := T.new("hud_quiet_test")
var _game
var _clock := 0.0
var _texts := {}


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_clock += _game.get_process_delta_time()


func _settle(seconds: float) -> void:
	var until := _clock + seconds
	while _clock < until:
		await _frames(1)


func _look_id() -> String:
	for id in Achievements.ROWS:
		if Achievements.toast_text(id).contains("New look") or Achievements.toast_text(id).contains("look unlocked"):
			return id
	return ""


func _rare_part() -> String:
	for id in Parts.ids():
		if String(Parts.def(id).rarity) == "rare":
			return id
	return ""


# The kinds on screen now, by what each one says.
func _on_screen() -> Array:
	var out: Array = []
	var hud = _game.hud
	for text in hud.ach_toasts():
		out.append(_texts.get(text, "achievement?"))
	if hud.lore_pulse_visible():
		out.append("note")
	if _game.presentation.banner.showing():
		out.append("synergy")
	if not _game.presentation.ceremony.view.card.is_empty():
		out.append("fleet grade")
	return out


func _raise_all() -> void:
	var hud = _game.hud
	var look := _look_id()
	_texts = {"Test Record\nOn Moss's jukebox at camp": "record", "Test Take\nOn the radio at KEEP Live": "b-side",
		Achievements.toast_text("first_win"): "achievement", Achievements.toast_text(look): "look"}
	hud.tune_found("Test Record")
	hud.take_found("Test Take", "KEEP Live", "b-side")
	_game.events.achievement_earned.emit("first_win")
	_game.events.achievement_earned.emit(look)
	_game.codex.lore_found.emit("test_note")
	_game.presentation.banner.show_discovery("Test Synergy", "build", "Two parts work as one.", "New synergy", "test_synergy")
	_game.run.add_part(_rare_part(), "pickup")


# Seconds the kinds on screen are collected for, as the list of everything seen.
func _collect(seconds: float) -> Array:
	var seen := []
	var until := _clock + seconds
	while _clock < until:
		await _frames(1)
		seen.append_array(_on_screen())
	return seen


func _crate_state() -> Array:
	var ceremony = _game.presentation.ceremony
	return [ceremony.queued(), ceremony.active()]


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	_game.ctx.calm = true
	# Background playback must not unlock a second record ahead of the two queued cards.
	for id in TuneRows.ids():
		_game.audio().knows_tune(id)
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# The fights below are this machine's: it winds up near the ball.
	var foe := MachineNear.stand(_game)
	# The hello is asked for at the end of the frame: put away after it, it cannot come before the cards.
	await _frames(3)
	ClearScreen.now(_game)
	ClearScreen.openings_heard(_game)
	await _settle(1.0)
	_t.check("the look card exists", _look_id() != "", "row '%s'" % _look_id())
	_t.check("a fleet-grade part exists", _rare_part() != "", "part '%s'" % _rare_part())

	# Planted control: with no fight a card shows inside the settle hold plus a second, so an empty
	# list in the fight below means the cards waited and not that this check cannot see one.
	_game.presentation.banner.show_discovery("Control Synergy", "build", "Two parts work as one.", "New synergy", "control_synergy")
	var control: Array = await _collect(ScreenBusy.FIND_HOLD + SLACK_S)
	_t.check("planted control: a card with no fight is seen", "synergy" in control, "seen %s" % [control])
	await _settle(4.0)
	# The control card is no gift of this run: the first card after the fight owes it no rest.
	_game.ctx.screen_busy.drop_all()

	# A fight is on: the seven cards wait.
	foe.fight(true)
	await _frames(2)
	_raise_all()
	var seen_in_fight: Array = await _collect(SETTLE_S + SLACK_S)
	_t.eq("with a fight on none of the seven shows", seen_in_fight, [])

	# The fight ends: one at a time, oldest first, after two quiet seconds, the second a second at most after the rest between two gifts.
	foe.fight(false)
	var over_at := _clock
	var first_at := -1.0
	var order: Array = []
	var together := false
	var empty_for := 0.0
	var stalled := false
	while order.size() < ORDER.size() and not stalled:
		await _frames(1)
		var now := _on_screen()
		if now.size() > 1:
			together = true
		if now.is_empty():
			empty_for += _game.get_process_delta_time()
			stalled = empty_for > (ScreenBusy.FIND_HOLD if first_at < 0.0 else ScreenBusy.GIFT_REST_S) + SLACK_S
		else:
			empty_for = 0.0
		for kind in now:
			if not kind in order:
				order.append(kind)
				if first_at < 0.0:
					first_at = _clock - over_at
	_t.eq("they come oldest first", order, ORDER)
	_t.check("none stalls: the first inside the settle hold plus a second, each next inside the rest plus a second", not stalled, "stalled after %s" % [order])
	_t.check("each is alone on screen", not together, "two at once %s" % [together])
	_t.check("none comes before the screen has been quiet for two seconds", first_at >= SETTLE_S - 0.1, "first at %.2f s" % first_at)
	var in_play: Array = await _collect(8.0)
	_t.check("no unlock note comes up over play", not (order + in_play).any(func(kind): return kind in NOTES), "seen %s" % [order + in_play])

	# A death is not a run end: after a death and a retry of the same run the notes are still kept.
	foe.fight(true)
	await _frames(2)
	_game.hud.tune_found("Death Record")
	_texts["Death Record\nOn Moss's jukebox at camp"] = "record"
	await _frames(5)
	_game.events.player_died.emit()
	# The retry takes the machine away.
	_game.flow.retry_stage()
	await _settle(SETTLE_S + SLACK_S)
	var kept: Array = _game.hud.tune_waiting() + _game.hud.ach_waiting()
	_t.check("after a death and a retry the waiting record and achievement are kept",
		kept.has("Death Record\nOn Moss's jukebox at camp") and kept.has(Achievements.toast_text("first_win")), "waiting %s" % [kept])

	# The run ends with a banner card and a crate waiting: those are dropped, the notes come up.
	foe = MachineNear.stand(_game)
	_game.presentation.ceremony.crest_armed = true
	foe.fight(true)
	await _frames(2)
	_game.presentation.banner.show_discovery("Late Synergy", "build", "Two parts work as one.", "New synergy", "late_synergy")
	_game.run.add_part(BossRules.CREST_PART, "boss")
	await _frames(5)
	var crate_waits: Array = _crate_state()
	_game.flow._end_run(false)
	foe.fight(false)
	var late: Array = []
	var two := false
	var waiting: int = _game.hud.tune_waiting().size() + _game.hud.ach_waiting().size()
	var until: float = _clock + SETTLE_S + _game.hud.ACH_TOTAL * (waiting + 2) + _game.hud.LORE_TOTAL
	while _clock < until:
		await _frames(1)
		var now := _on_screen()
		two = two or now.size() > 1
		late.append_array(now)
	_t.eq("a crate was waiting before the run ended", crate_waits, [1, false])
	_t.check("after the run the unlock notes come up, one at a time",
		["record", "achievement"].all(func(kind): return kind in late) and not two, "seen %s, two at once %s" % [late, two])
	_t.check("the field note's pill stays off the end page", not "note" in late and _game.flow.state_name() == "summary",
		"seen %s in %s" % [late, _game.flow.state_name()])
	_t.check("the waiting banner and crate are dropped", not "synergy" in late and not "fleet grade" in late
		and _crate_state() + [_game.presentation.banner.queued()] == [0, false, 0], "seen %s, crate %s" % [late.has("synergy"), _crate_state()])
	_game.flow.show_title()
	var after: Array = await _collect(SETTLE_S + _game.hud.LORE_TOTAL)
	_t.check("the field note comes once the end page is left", "note" in after, "seen %s" % [after])
	_game.presentation.ceremony.crest_armed = false

	quit(_t.verdict())
