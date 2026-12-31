# smoke: fixed-fps=60 (the pulse on the socket lasts a set time, and is read a set number of frames on)
extends SceneTree
# guards: src/ui/hud.gd confirm_kit _tools _process

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Cards := preload("res://src/core/trees/world_one_cards.gd")
const WordFxWord := preload("res://src/presentation/world_fx/world_fx_word.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const T := preload("res://tests/support/t.gd")
const Push := preload("res://tests/workshop/push.gd")

# The kit pick a first-timer can read (PF-01, PF-10, PF-30):
#   - copy: no sentence appears on two world-one cards, none of the old jargon lines survives, and
#     every card's first sentence is within the word budget;
#   - one kit lands in its socket: its place pulses once, with no word, also for the very first pick, whose tool
#     joins the row at that moment. A skipped pair gets a receipt;
#   - while a pick card is up in the middle of a fight, the prize shows and the hit
#     word, the synergy callout, the toast row and Moss's line behind it do not. Fight cues return
#     on release. Coaching, Moss and new equipment wait for the kit confirmation to clear;
#   - pick_quiet.gd reaches the HUD through quiet() alone: no tree walk, no read of a HUD member.

const FIRST_LINE_WORDS := 8
const OLD_LINES := [
	"Vault kicks zap what's near.", "Mount walls from twice as far.", "Vaults restore jumps. Heavy fins steer harder.",
]
const SETTLE := 20

var _game
var _ws
var _failures := 0
var _phase := "boot"
var _wait := 0
var _free := 0
var _word: Label3D
var _hidden_words := 0
var _name := ""
var _slot := ""
var _chain: Array = []
var _skip_names: Array = []
var _watched := 0
var _after_card := false
var _early: Array = []


func _initialize() -> void:
	if T.new("pick_card_clarity_test").refused:
		return
	_copy()
	_quiet_source()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _copy() -> void:
	var seen := {}
	var dupes: Array = []
	var long: Array = []
	var jargon: Array = []
	for id in Cards.ROWS:
		var line := String(Cards.ROWS[id])
		for old in OLD_LINES:
			if line.contains(old) or line == old:
				jargon.append(id)
		var first := true
		for sentence in line.split(".", false):
			var text := sentence.strip_edges()
			if first and text.split(" ", false).size() > FIRST_LINE_WORDS:
				long.append(id)
			first = false
			if seen.has(text):
				dupes.append("%s/%s: %s" % [seen[text], id, text])
			seen[text] = id
	_report("no sentence on two cards", dupes.is_empty(), "%d rows, repeats %s" % [Cards.ROWS.size(), dupes])
	_report("old jargon lines gone", jargon.is_empty(), "still present on %s" % [jargon])
	_report("first lines within the budget", long.is_empty(), "over %d words: %s" % [FIRST_LINE_WORDS, long])


# pick_quiet.gd calls hud.quiet and the word effects' quiet, and nothing else of the HUD's.
func _quiet_source() -> void:
	var text := FileAccess.get_file_as_string("res://src/ui/pick_quiet.gd")
	var reaches: Array = []
	for banned in ["get_tree", "find_children", "get_children"]:
		if text.contains(banned):
			reaches.append(banned)
	var hud_calls := RegEx.create_from_string("hud[.\\w]*")
	for found in hud_calls.search_all(text):
		var member := found.get_string()
		if member != "hud" and member != "hud.quiet" and not text.contains("# " + member):
			reaches.append(member)
	_report("pick_quiet reaches the HUD only through quiet", reaches.is_empty(), "reaches %s" % [reaches])


func _process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_wait += 1
	match _phase:
		"boot":
			_ws = _game.get_node("Workshop")
			_ws.armed = true
			_game.bot_driven = false
			_game.ctx.calm = true
			_game.player.source = Intent.Scripted.new()
			_game.run.run_seed_override = 0
			_game.flow.press_start()
			_game.flow.choose_class(0)
			_next("first")
		"first":
			if _wait == SETTLE:
				var cards: Array = _ws.pick.cards()
				var name_of: String = String(cards[0].node.get("name", ""))
				_report("the first pick shows the pause seal", _ws.pick.prize().is_visible_in_tree()
					and _ws.pick.prize().accessibility_name == "Paused" and paused, "tree paused %s" % paused)
				Push.key(root, KEY_1)
				_report("a1 taken card marked, with no word", cards[0].is_taken() and not cards[1].is_taken() and _ws.pick.visible and _no_taken_label(cards[0]),
					"card 0 taken %s, card 1 taken %s, screen still up %s" % [cards[0].is_taken(), cards[1].is_taken(), _ws.pick.visible])
				_report("a2 no toast while the pick is up", _game.hud.toast_texts().is_empty() and _ws.pick.visible, "toasts %s" % [_game.hud.toast_texts()])
				_name = name_of
				_slot = String(cards[0].node.key)
				_next("brief")
		"brief":
			if _wait >= SETTLE and _ws.pick.visible and _wait < 600:
				return false
			if _wait >= SETTLE:
				var toasts: Array = _game.hud.toast_texts()
				_report("a2 the first kit goes to its socket without a word", not _ws.pick.visible and toasts.is_empty()
					and _slot != "" and _game.hud.ability_bar.fitted_slot() == _slot,
					"toast %s for %s, slot '%s', fitted '%s'" % [toasts, _name, _slot, _game.hud.ability_bar.fitted_slot()])
				if _game.flow.gift_on_hooks():
					# In a park the gift hangs on the first rack the ball reaches, and the ball is the player's at once.
					_report("the start gift hangs on a rack, and no card asks for it", not _game.flow.start_card.showing()
						and _game.run.start_pick_pending() and not paused, "card %s, paused %s" % [_game.flow.start_card.showing(), paused])
					_next("stage_card")
					return false
				Push.key(root, KEY_D)
				Push.key(root, KEY_ENTER)
				_report("the core applies with the starting kit", _game.run.start_pick.get("taken") == "core" and _game.run.bonus_cores == 1, str(_game.run.start_pick))
				_next("stage_card")
		"stage_card":
			if _wait == 8:
				var hud = _game.hud
				_report("no lesson, key or line comes up beside the pulse",
					hud.launch_card.showing() and hud.ability_bar.fitted_slot() == _slot
					and hud.first_steps.shown_ids().is_empty() and not hud.key_glyphs.is_visible_in_tree() and hud.toast_texts().is_empty(),
					"fitted '%s', lessons %s, toast %s" % [hud.ability_bar.fitted_slot(), hud.first_steps.shown_ids(), hud.toast_texts()])
			if _game.hud.launch_card.showing() and _wait < 1500:
				return false
			if not _after_card:
				_after_card = true
				return false
			_next("t_expire")
		"t_expire":
			if _game.hud.kit_confirming() and _wait < 900:
				return false
			_report("t3 the pulse has ended by itself, and no line about the kit follows the stage name", not _game.hud.kit_confirming() and _game.hud.toast_texts().is_empty(), "toasts %s after %d frames" % [_game.hud.toast_texts(), _wait])
			_next("first_words")
		"first_words":
			# A park begins with its name, its goal and a note, and what was found meanwhile. The rest comes after them.
			# The note keeps its distance to the goal, so the screen has to stay free for that long.
			_free = 0 if _game.hud.first_words.goal_left() or _game.ctx.screen_busy.busy() else _free + 1
			var gap := float(LockRows.quiet_start(String(_game.ctx.stages.of(_game.run.stage).get("map", ""))).get("order_gap_s", 0.0))
			var over: bool = _free > gap * 60.0
			if not over and _wait < 3600:
				return false
			_report("the park's first words come to an end by themselves", over, "after %d frames" % _wait)
			_next("fight")
		"fight":
			if _wait == SETTLE:
				# A fight in progress: a hit word in the world, a synergy callout and Moss's line up. The
				# run's own opening card is over by then.
				_game.presentation.flourish.stop_all()
				_ws.bubble.stand_down()
				_word = WordFxWord.stamp(_game, "KA-CHUNK", Vector3.ZERO)
				var hand: Array = _game.run.parts.duplicate()
				_game.run.parts.assign(["double_feed", "hot_rivets"])
				_game.events.cause_fired.emit("wrecking_ball", null, _game.player.ball_position())
				_game.run.parts.assign(hand)
				_ws.bubble.beat({"text": "Mind the gap."})
				# The stage card holds the toast row back; clear it so the row can show.
				_game.hud.launch_card.visible = false
				_game.hud.toast("Test toast")
				_next("fight_up")
		"fight_up":
			if _wait == 10:
				_report("the fight words are up before the pick", _ws.bubble.showing() and _word.is_visible_in_tree() and _game.hud.why_callout.is_visible_in_tree(),
					"Moss's line %s, hit word %s, callout %s" % [_ws.bubble.showing(), _word.is_visible_in_tree(), _game.hud.why_callout.is_visible_in_tree()])
				# One card at a time: the notice is queued behind the crew line, and comes after the pick.
				_report("the notice waits while the crew line has the card", not _game.hud._toast_row.is_visible_in_tree() and _game.hud.toast_texts() == ["Test toast"],
					"toast row visible %s, toasts %s" % [_game.hud._toast_row.is_visible_in_tree(), _game.hud.toast_texts()])
				_game.player.tree.open_checkpoint()
				# In play a choice waits for a calm moment. This is about what the card covers in a fight.
				_ws.open_pick()
				_next("held")
		"held":
			if _wait == 3:
				var open: bool = _ws.pick.is_open()
				var seal = _ws.pick.prize()
				var cam := root.get_camera_3d()
				var hero := cam.unproject_position(_game.player.shown_position())
				_report("the reward rises from the projected ball as instruments clear", open and paused and seal.opening()
					and seal.origin.distance_to(hero) < 2.0 and seal.is_visible_in_tree() and _game.hud.ability_bar.get_parent().modulate.a == 0.0,
					"open %s, origin %s, hero %s" % [open, seal.origin, hero])
				_slot = String(_ws.pick.cards()[0].node.key)
				_report("the toast row is hidden behind the card", not _game.hud._toast_row.is_visible_in_tree(), "toast row visible %s" % _game.hud._toast_row.is_visible_in_tree())
				_report("fight words hidden behind the card", _ws.bubble.showing() == false and not _word.is_visible_in_tree() and not _ws.bubble.is_visible_in_tree() and not _game.hud.why_callout.is_visible_in_tree(),
					"hit word %s, Moss's line %s, callout %s" % [_word.is_visible_in_tree(), _ws.bubble.is_visible_in_tree(), _game.hud.why_callout.is_visible_in_tree()])
				Push.key(root, KEY_1)
				_next("after")
		"after":
			if _wait == 3:
				_report("the toast row returns after the pick", not _game.hud.toast_texts().is_empty() and _game.hud._toast_row.is_visible_in_tree(), "toast row visible %s, toasts %s" % [_game.hud._toast_row.is_visible_in_tree(), _game.hud.toast_texts()])
				_report("fight words return on release while Moss waits", not _ws.pick.is_open() and _word.is_visible_in_tree() and not _ws.bubble.showing() and _game.hud.why_callout.is_visible_in_tree(),
					"pick open %s, hit word %s, Moss's line %s, callout %s" % [_ws.pick.is_open(), _word.is_visible_in_tree(), _ws.bubble.showing(), _game.hud.why_callout.is_visible_in_tree()])
				_report("the handoff holds the equipment queue and coaching", _quiet_kit(), str(_game.hud.toast_texts()))
				_next("landing")
		"landing":
			if _ws.pick.visible and _wait < 600:
				return false
			var hud = _game.hud
			var kit: Array = hud.toast_texts()
			hud.toast("Next find", Color.WHITE, "diamond", 2)
			hud.toast("Next find", Color.WHITE, "diamond", 2)
			hud.toast("Old find", Color.WHITE, "diamond", 2)
			hud.toast("Last find", Color.WHITE, "diamond", 2)
			hud.drop_toast("Old find")
			_report("the slot confirms the kit without a second headline or an early find", hud.kit_confirming()
				and hud.ability_bar.fitted_slot() == _slot and not _ws.bubble.showing()
				and kit.all(func(line): return not line.ends_with(" taken")) and kit == hud.toast_texts(), str(hud.toast_texts()))
			hud.drop_toast("Test toast")
			_next("release")
		"release":
			var hud = _game.hud
			if (hud.kit_confirming() or hud.toast_texts().is_empty()) and _wait < 900:
				return false
			_report("the queued find gets its own turn before Moss", not hud.kit_confirming() and not _ws.bubble.showing()
				and hud.first_steps.is_visible_in_tree() and hud.key_glyphs.is_visible_in_tree()
				and hud.objective_rect().has_area() != hud.first_steps.drive_leads() and hud.toast_texts() == ["Next find"],
				"toasts %s, Moss %s, Drive %s, prompts %s, objective %s" % [hud.toast_texts(), _ws.bubble.showing(),
					hud.first_steps.is_visible_in_tree(), hud.key_glyphs.is_visible_in_tree(), hud.objective_rect()])
			hud.first_steps.step(hud.first_steps.DRIVE_LEAD + 0.05)
			hud.drop_toast("Next find")
			_next("next_find")
		"next_find":
			var hud = _game.hud
			if hud.toast_texts().is_empty() and _wait < 20:
				return false
			_report("the next distinct notice follows in order, skipping the retired one", hud.toast_texts() == ["Last find"], str(hud.toast_texts()))
			hud.drop_toast("Last find")
			_next("dialogue")
		"dialogue":
			if _wait == 3:
				_report("Moss finishes the interrupted line after the finds", _ws.bubble.showing()
					and _ws.bubble.text == "Mind the gap.", _ws.bubble.text)
				_report("the objective returns after Drive", _game.hud.objective_rect().has_area(), str(_game.hud.objective_rect()))
				_next("chain_open")
		"chain_open":
			if _wait >= 3 and not _ws.pick.visible:
				_game.hud.launch_card.visible = false
				_game.player.tree.open_checkpoint()
				_ws.open_pick()
				_next("chain_pick")
		"chain_pick":
			if _wait > 600:
				_report("a3 the pick opened", false, "no open pick after %d frames" % _wait)
				_finish()
				return true
			if _wait >= SETTLE and _ws.pick.is_open():
				_name = String(_ws.pick.cards()[1].node.get("name", ""))
				_slot = String(_ws.pick.cards()[1].node.key)
				Push.key(root, KEY_2)
				if not _chain.is_empty():
					_report("the previous pulse clears before the new mark flies in",
						_game.hud.kit_confirming() and _game.hud.ability_bar.fitted_slot() == "", str(_game.hud.toast_texts()))
				_next("chain_gone")
		"chain_gone":
			if _ws.pick.visible and _wait < 600:
				return false
			_report("a3 the screen has gone", not _ws.pick.visible, "visible %s after %d frames" % [_ws.pick.visible, _wait])
			var seen: Array = _game.hud.toast_texts()
			_chain.append(_slot)
			_report("a3 pick %d pulses only the chosen socket with navigation back" % _chain.size(),
				_game.hud.ability_bar.fitted_slot() == _slot and _game.hud.objective_rect().has_area()
				and not seen.has(_name + " taken"), "toasts %s for %s, slot %s" % [seen, _name, _slot])
			if _chain.size() < 2:
				_next("chain_open")
				return false
			_next("skip_open")
		"skip_open":
			# A fresh tree owing two picks at once: they are never two in a row, the second waits for its own moment.
			if _wait == 3:
				_game.hud.drop_toast(_game.hud.toast_texts()[0] if not _game.hud.toast_texts().is_empty() else "")
				_game.hud.launch_card.visible = false
				var tree = _game.player.tree
				tree.reset(tree.class_id)
				tree.open_checkpoint()
				tree.open_checkpoint()
				_ws.open_pick()
				_next("skip_first")
		"skip_first":
			if _wait > 600:
				_report("s1 the first pick opened", false, "no open pick after %d frames" % _wait)
				_finish()
				return true
			if _wait >= SETTLE * 2 and _ws.pick.is_open() and _ws.pick.depth == 1:
				_skip_names.append(String(_ws.pick.cards()[0].node.get("name", "")))
				Push.key(root, KEY_1)
				_next("skip_second")
		"skip_second":
			if _wait > 600:
				_report("s1 the second pick opened", false, "no reopened pick after %d frames" % _wait)
				_finish()
				return true
			_watch_toasts()
			if _wait == 1:
				# Opened by hand while the first card is still leaving: that is when one notice names both kits.
				_report("s1 the second choice does not follow by itself", not _ws.pick.is_open() and _game.player.tree.pending(), "open %s" % _ws.pick.is_open())
				_ws.open_pick()
			if _wait >= SETTLE and _ws.pick.is_open() and _ws.pick.depth == 2:
				_skip_names.append(String(_ws.pick.cards()[1].node.get("name", "")))
				Push.key(root, KEY_2)
				_next("skip_gone")
		"skip_gone":
			_watch_toasts()
			if _ws.pick.visible and _wait < 600:
				return false
			var seen: Array = _game.hud.toast_texts()
			var want: String = ", ".join(_skip_names) + " taken"
			_report("s2 the screen has gone", not _ws.pick.visible, "visible %s after %d frames" % [_ws.pick.visible, _wait])
			_report("s3 no toast at any frame while the pick was up", _watched > 0 and _early.is_empty(), "%d frames watched, toasts seen %s" % [_watched, _early])
			_report("s4 one toast names both kits in order", _skip_names.size() == 2 and seen == [want], "toast %s, want [%s]" % [seen, want])
			_toast_life()
			_finish()
			return true
	return false


func _quiet_kit() -> bool:
	var hud = _game.hud
	return hud.kit_confirming() and _game.ctx.screen_busy.busy() and not hud.first_steps.is_visible_in_tree() \
		and not hud.key_glyphs.is_visible_in_tree() and not hud.objective_rect().has_area() and hud.ability_bar.is_visible_in_tree()


# The HUD's toast lifetime, stepped by hand: the hold for an unseen toast must not freeze one in
# play, and a toast hushed or held under a card shows for its full life once it can be seen.
func _toast_life() -> void:
	var hud = _game.hud
	hud.drop_toast(hud.toast_texts()[0] if not hud.toast_texts().is_empty() else "")
	hud.launch_card.visible = false
	hud.toast("Plain toast")
	hud._step_toast(0.0)
	hud._step_toast(2.0)
	var mid: bool = hud.toast_texts() == ["Plain toast"]
	hud._step_toast(0.8)
	_report("t4 an ordinary toast expires in its normal time", mid and hud.toast_texts().is_empty(), "present at 2.0 s %s, after 2.8 s %s" % [mid, hud.toast_texts()])
	hud.quiet(true)
	hud.toast("Hushed toast")
	hud._step_toast(10.0)
	var held: bool = hud.toast_texts() == ["Hushed toast"]
	hud.quiet(false)
	hud._step_toast(0.0)
	hud._step_toast(2.5)
	var shown: bool = hud.toast_texts() == ["Hushed toast"]
	hud._step_toast(0.4)
	_report("t5 a toast held under quiet shows for its full life after quiet ends", held and shown and hud.toast_texts().is_empty(),
		"kept through 10 s of quiet %s, still up 2.5 s after %s, gone after 2.9 s %s" % [held, shown, hud.toast_texts().is_empty()])


func _watch_toasts() -> void:
	if _ws.pick.visible:
		_watched += 1
		for text in _game.hud.toast_texts():
			_early.append(text)


func _finish() -> void:
	print("pick_card_clarity_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)


# No label on the card says "Taken": the colour carries it.
func _no_taken_label(card: Control) -> bool:
	for node in card.find_children("*", "Label", true, false):
		if (node as Label).text == "Taken":
			return false
	return true


func _next(phase: String) -> void:
	_phase = phase
	_wait = 0
