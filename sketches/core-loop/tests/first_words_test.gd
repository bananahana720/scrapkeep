extends SceneTree
# smoke: fixed-fps=60 timeout=300s (whole stays in a park are played on the game's clock)

# What a park writes on the screen, and when (src/ui/first_words.gd, src/ui/hud.gd). Rules:
# - before the first smash nothing is written; a danger warning and the keys for a ball that lies still do not count
# - before it one voice speaks at most, and no second one begins within 6 s of the arrival, smash or not
# - after it, and never in a fight, the park's name comes first, then the goal, then the foreman's note, one at a time
# - the goal does not come in a fight, unless that goes on for 40 s after the smash, or without one after those 25 s; then the line comes once. And it never stands on the screen together with the crew's hello
# - who smashes nothing reads the goal after 25 s
# - the first goal is read to its end, whatever the ball rolls past; a bigger card takes it down at once
# - the foreman's note does not come in the first ten seconds, however early the smash
# - two orders never start within 6 s, at 60, 90 and 120 pictures a second
# - one thing goes before the last two rules on the goal: when the goal lamp moves on, the words follow at once, while the first goal is read and within 6 s of an order or the note. Once they have followed, or say the same as before, both rules hold again
# - the lamp's first look in a stay is no move, whatever it showed in the stay before
# - every park has the rule in its row, also those outside the run, and a stage tried again names nothing twice
# - what a machine breaks far off is not the player's first smash
# - a starting part chosen before the park's name comes has its picture on that name, and on no later one
# - a run that is cursed on arrival says so after the park's name, and a Warden's fight ends the quiet at once
# Planted: a second voice at once, no gap between orders, a goal that never comes by itself, a name that comes at once,
# each part of the rule about the lamp.
#
#   lamp   plays only the stand-alone rules and the lamp in the game
#
# PLANT --plant-deaf-words -> [in the game the goal's words follow the lamp while the first is read]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const FirstWords := preload("res://src/ui/first_words.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ObjectiveView := preload("res://src/ui/objective_view.gd")
const PartCard := preload("res://src/ui/part_card.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const GOAL_S := 25.0
const FIGHT_GOAL_S := 40.0
const GAP_S := 6.0
const VIEW_S := 10.0
const SAY_S := 4.5
const SEEN_ALPHA := 0.05
const FIGHT := "planted_foe"
# The hud looks at its goal line some ten times a second.
const FOLLOWS_S := 0.3

var _t := T.new("first_words_test")
var _game
var _line: ObjectiveView


func _initialize() -> void:
	_rows()
	_quiet_places()
	for hz in RATES:
		_clock(hz)
		_lamp_clock(hz)
	_lamp_looks()
	_planted()
	_planted_lamp()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _rows() -> void:
	var missing := []
	for def: Dictionary in ParkDefs.ALL:
		var row: Dictionary = LockRows.row(def.map).get("quiet_start", {})
		if row.get("goal_s", 0.0) != GOAL_S or row.get("fight_goal_s", 0.0) != FIGHT_GOAL_S or row.get("order_gap_s", 0.0) != GAP_S or row.get("voice_gap_s", 0.0) != GAP_S or row.get("view_s", 0.0) != VIEW_S:
			missing.append(def.map)
	_t.eq("all eight parks have the rule in their row", [ParkDefs.ALL.size(), missing], [8, []])


class Place:
	extends RefCounted
	var run := {"stage": 1}
	var stages := self
	var map := ""

	func of(_stage: int) -> Dictionary:
		return {"map": map}


func _quiet_places() -> void:
	var place := Place.new()
	var quiet := []
	for map: String in ["park_pit", "park_test", ""]:
		place.map = map
		quiet.append(LockRows.begins_quietly(place))
	place.stages = null
	_t.eq("a park begins quietly, any other place does not", quiet, [true, false, false])


# One stay with a screen that shows a card for two seconds and a goal for SAY_S. The goal changes every second from
# `restless` on, and a `fight` never stops. The goal lamp moves on at each time in `lamp`, and the goal with it. Gives back when
# each thing began, and how long the line said something else than the lamp's thing after the first goal had come.
func _stay(words, hz: int, smash_at: float, seconds: float, restless := INF, again := false, fight := false, lamp: Array[float] = []) -> Dictionary:
	var out := {"name": [], "goal": [], "note": [], "orders": [], "still_to": 0.0, "shown_s": 0.0, "behind_s": 0.0}
	words.begin(LockRows.QUIET_START, again)
	var busy_to := 0.0
	var line := ""
	var reading_to := -1.0
	for i in int(seconds * hz):
		var at := float(i + 1) / hz
		words.step(1.0 / hz)
		if at >= smash_at:
			words.smash()
		if words.still():
			out["still_to"] = at
		if reading_to >= 0.0 and at >= reading_to and words.goal_left():
			words.goal_given()
		var thing := lamp.filter(func(moves_at: float) -> bool: return at >= moves_at).size()
		var want := "goal %d of thing %d" % [0 if at < restless else int(at), thing]
		@warning_ignore("unsafe_method_access")
		words.lamp_shows("thing %d" % thing)
		if at >= busy_to:
			if words.name_due():
				words.name_given()
				out["name"].append(at)
				busy_to = at + 2.0
			elif words.note_due() and at >= reading_to:
				words.note_given()
				out["note"].append(at)
				out["orders"].append(at)
				busy_to = at + 2.0
		if words.keeps(want, 0, at < reading_to):
			want = line
		var free: bool = not words.goal_left() or line != "" or words.goal_due() and at >= busy_to and (not fight or words.goal_overdue())
		var show: String = want if words.order(want if free else "", 0) and free else ""
		if show != "" and show != line:
			out["orders"].append(at)
			reading_to = at + SAY_S
			if out["goal"].is_empty():
				out["goal"].append(at)
		if out["goal"] != [] and not show.ends_with("thing %d" % thing):
			out["behind_s"] += 1.0 / hz
		if show != "" and words.goal_left():
			out["shown_s"] += 1.0 / hz
		line = show
	return out


# When a crew that always has something to say, two seconds a line, begins its lines.
func _voices(words, hz: int, smash_at: float, seconds: float) -> Array:
	var out := []
	words.begin(LockRows.QUIET_START, false)
	var up_to := 0.0
	for i in int(seconds * hz):
		var at := float(i + 1) / hz
		words.step(1.0 / hz)
		if at >= smash_at:
			words.smash()
		if at >= up_to and words.voice_free():
			words.voice_given()
			out.append(at)
			up_to = at + 2.0
	return out


func _closest(starts: Array) -> float:
	var sorted := starts.duplicate()
	sorted.sort()
	var least := INF
	for i in range(1, sorted.size()):
		least = minf(least, sorted[i] - sorted[i - 1])
	return least


func _clock(hz: int) -> void:
	var tick := 1.5 / hz
	var smashed := _stay(FirstWords.new(), hz, 4.0, 40.0)
	_t.check("%d Hz: nothing is due before the first smash" % hz, absf(smashed["still_to"] - 4.0) < tick and smashed["name"][0] >= 4.0 - tick, str(smashed))
	_t.check("%d Hz: then the name, the goal when it has gone, and the note" % hz,
		smashed["name"].size() == 1 and smashed["goal"][0] >= smashed["name"][0] + 2.0 - tick and smashed["goal"][0] < smashed["name"][0] + 2.2
		and smashed["note"].size() == 1 and smashed["note"][0] >= smashed["goal"][0] + GAP_S - tick, str(smashed))
	var soon := _stay(FirstWords.new(), hz, 0.2, 40.0)
	_t.check("%d Hz: a smash in the first second, and the note still waits for the ten seconds" % hz, soon["note"].size() == 1 and absf(soon["note"][0] - VIEW_S) < tick and soon["goal"][0] < 3.0, str(soon))
	var none := _stay(FirstWords.new(), hz, INF, 40.0)
	_t.check("%d Hz: with no smash the goal comes after 25 s, and no name" % hz, absf(none["goal"][0] - GOAL_S) < tick and none["name"].is_empty() and none["note"].is_empty(), str(none))
	var restless := _stay(FirstWords.new(), hz, 1.0, 60.0, 8.0)
	_t.check("%d Hz: goals that change every second start 6 s apart, the note among them" % hz, restless["orders"].size() >= 7 and restless["note"].size() == 1 and _closest(restless["orders"]) >= GAP_S - tick, "%.3f s, %s" % [_closest(restless["orders"]), restless["orders"]])
	var passing := _stay(FirstWords.new(), hz, 1.0, 14.0, 4.0)
	_t.check("%d Hz: a goal that would change while the first is read lets it be read" % hz, passing["shown_s"] >= SAY_S - tick, str(passing))
	var fought := _stay(FirstWords.new(), hz, 5.0, 70.0, INF, false, true)
	_t.check("%d Hz: in a fight that never stops the goal comes 40 s after the smash" % hz, fought["goal"].size() == 1 and absf(fought["goal"][0] - 5.0 - FIGHT_GOAL_S) < tick, str(fought))
	var unbroken := _stay(FirstWords.new(), hz, INF, 90.0, INF, false, true)
	_t.check("%d Hz: and in one with nothing smashed, 40 s after it was due" % hz, unbroken["goal"].size() == 1 and absf(unbroken["goal"][0] - GOAL_S - FIGHT_GOAL_S) < tick, str(unbroken))
	var again := _stay(FirstWords.new(), hz, INF, 20.0, INF, true)
	_t.check("%d Hz: a stage tried again has the goal at once and no second name or note" % hz, again["goal"][0] < 0.1 and again["name"].is_empty() and again["note"].is_empty(), str(again))


	var early := _voices(FirstWords.new(), hz, 3.0, 12.0)
	_t.check("%d Hz: a smash after 3 s, and the second voice still waits for the 6 s" % hz, early.size() >= 2 and early[0] < tick and absf(early[1] - GAP_S) < tick, str(early))
	var late := _voices(FirstWords.new(), hz, 15.0, 20.0)
	_t.check("%d Hz: one voice before the smash" % hz, late.size() >= 2 and absf(late[1] - 15.0) < tick, str(late))


func _planted() -> void:
	var chatter := _voices(_bent("return not ruled() or not _spoken or", "return true or"), 90, 15.0, 20.0)
	_t.check("planted, a second voice before the smash is found out", chatter[1] < 3.0, str(chatter))
	var gapless := _stay(_bent("return _since_order >=", "return true or _since_order >="), 90, 1.0, 40.0, 8.0)
	_t.check("planted, orders without a gap are found out", _closest(gapless["orders"]) < GAP_S - 0.1, "%.2f s" % _closest(gapless["orders"]))
	var hasty := _stay(_bent("_gap_over() and view_over()", "_gap_over()"), 90, 0.2, 40.0)
	_t.check("planted, a note in the first ten seconds is found out", hasty["note"][0] < VIEW_S - 0.1, str(hasty["note"]))
	var never := _stay(_bent("return _clock >=", "return false and _clock >="), 90, INF, 40.0)
	_t.check("planted, a goal that never comes by itself is found out", never["goal"].is_empty())
	var cut := _stay(_bent("return reading and not _lamp_moved and _goal_left", "return false and _goal_left"), 90, 1.0, 14.0, 4.0)
	_t.check("planted, a first goal cut off by the next one is found out", cut["shown_s"] < SAY_S - 0.1, "%.2f s" % cut["shown_s"])
	var held := _stay(_bent("return goal_due() and _wanted_for", "return false and _wanted_for"), 90, 5.0, 70.0, INF, false, true)
	_t.check("planted, a fight that holds the goal back for ever is found out", held["goal"].is_empty())
	var early := _stay(_bent("return _name_left and _smashed and", "return _name_left and"), 90, 4.0, 40.0)
	_t.check("planted, a name before the smash is found out", early["name"][0] < 3.9)


@warning_ignore_start("return_value_discarded", "unsafe_method_access")
func _lamp_clock(hz: int) -> void:
	var tick := 1.5 / hz
	var read := _stay(FirstWords.new(), hz, 1.0, 9.0, INF, false, false, [4.0, 5.0])
	_t.check("%d Hz: the lamp moves on while the first goal is read, and the words follow at once" % hz, read["orders"].size() == 3 and read["behind_s"] < tick, str(read))
	var order := _stay(FirstWords.new(), hz, 1.0, 9.0, INF, false, false, [8.0])
	_t.check("%d Hz: and once it has been read, within 6 s of its start" % hz, order["orders"].size() == 2 and order["behind_s"] < tick, str(order))
	var note := _stay(FirstWords.new(), hz, 1.0, 14.0, INF, false, false, [11.0])
	_t.check("%d Hz: and within 6 s of the foreman's note" % hz, note["note"].size() == 1 and absf(note["note"][0] - VIEW_S) < tick and note["orders"].size() == 3 and note["behind_s"] < tick, str(note))
	var after := _stay(FirstWords.new(), hz, 1.0, 40.0, 5.0, false, false, [4.0])
	var orders: Array = after["orders"]
	_t.check("%d Hz: the words that followed the lamp are read to their end, and the next ones are 6 s apart again" % hz,
		orders.size() >= 5 and absf(orders[1] - 4.0) < tick and _closest(orders.slice(1)) >= GAP_S - tick and after["shown_s"] >= 1.0 + SAY_S - tick, str(after))


# What a look at the lamp opens, right after the note: [the first look of a stay, a move, the next words, words that change
# after a move that left them as they were, the first look of the next stay, and of one begun before a move was followed].
func _looks(words: Variant) -> Array:
	var out := []
	words.begin(LockRows.QUIET_START, false)
	words.note_given()
	words.lamp_shows("a")
	out.append(words.order("one", 0))
	words.lamp_shows("b")
	out.append(words.order("two", 0))
	out.append(words.order("three", 0))
	words.lamp_shows("c")
	words.order("four", 0)
	words.lamp_shows("d")
	words.order("four", 0)
	out.append(words.order("five", 0))
	words.begin(LockRows.QUIET_START, false)
	words.note_given()
	words.lamp_shows("e")
	out.append(words.order("one", 0))
	words.lamp_shows("f")
	words.begin(LockRows.QUIET_START, false)
	words.note_given()
	words.lamp_shows("f")
	out.append(words.order("one", 0))
	return out


func _lamp_looks() -> void:
	_t.eq("only a lamp that moved within the stay lets the words pass, and once", _looks(FirstWords.new()), [false, true, false, false, false, false])


func _planted_lamp() -> void:
	var moved := "_lamp_moved = _lamp_moved or _lamp != null and key != _lamp"
	var deaf := _stay(_bent(moved, "pass"), 90, 1.0, 9.0, INF, false, false, [4.0, 5.0])
	_t.check("planted, words that never hear of the lamp are found out", deaf["behind_s"] > 1.0, str(deaf))
	var kept := _stay(_bent("return reading and not _lamp_moved and", "return reading and"), 90, 1.0, 9.0, INF, false, false, [4.0, 5.0])
	_t.check("planted, a first goal read to its end though the lamp has moved is found out", kept["behind_s"] > 1.0, str(kept))
	var gap := "if not _gap_over() and not _lamp_moved:"
	for at: float in [4.0, 8.0, 11.0]:
		var waits := _stay(_bent(gap, "if not _gap_over():"), 90, 1.0, 14.0, INF, false, false, [at])
		_t.check("planted, a gap that a lamp moving at %.0f s has to wait for is found out" % at, waits["behind_s"] > 0.9, str(waits))
	var open := _stay(_bent("_lamp_moved = false", "pass"), 90, 1.0, 40.0, 5.0, false, false, [4.0])
	_t.check("planted, a move that opens the line for good is found out", _closest(open["orders"].slice(1)) < GAP_S - 0.1, str(open))
	_t.eq("planted, a first look that counts as a move is found out", _looks(_bent(moved, "_lamp_moved = _lamp_moved or key != _lamp"))[0], true)
	_t.eq("planted, a move that left the words as they were and still counts is found out", _looks(_bent("_lamp_moved = false\n\t\treturn true", "return true"))[3], true)
	_t.eq("planted, a stay that remembers the last one's lamp is found out", _looks(_bent("_lamp = null\n\t_lamp_moved = false", "_lamp_moved = false"))[4], true)
	_t.eq("planted, and one that remembers its last move", _looks(_bent("_lamp = null\n\t_lamp_moved = false", "_lamp = null"))[5], true)
@warning_ignore_restore("return_value_discarded", "unsafe_method_access")


func _bent(line: String, to: String):
	var script := GDScript.new()
	var source := FileAccess.get_file_as_string("res://src/ui/first_words.gd")
	_t.check("planted: the line is there", line in source, line)
	script.source_code = source.replace(line, to)
	script.reload()
	return script.new()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	_game.ctx.calm = true
	_game.screens.prologue_enabled = false
	_game.flow.show_title()
	await process_frame
	_game.flow.press_start()
	await process_frame
	_game.flow.choose_class(0)
	_game.player.source = Intent.Scripted.new()
	_line = _game.hud.find_children("*", "Control", true, false).filter(func(n): return n is ObjectiveView)[0]
	if T.plays("whole stays"):
		await _whole_stays()
	if T.plays("lamp") or T.plant_active("--plant-deaf-words"):
		await _lamp_in_the_game()
	quit(_t.verdict())


# The first of them is the first stay of the run.
func _whole_stays() -> void:
	await _no_smash()
	await _smash_and_fight()
	await _fight_without_end()
	await _cursed_run()
	await _chosen_part()
	await _try_again()
	_warden_fight()


func _alpha(item: CanvasItem) -> float:
	if not item.is_visible_in_tree():
		return 0.0
	var alpha := item.self_modulate.a
	var node: Node = item
	while node is CanvasItem:
		alpha *= (node as CanvasItem).modulate.a
		node = node.get_parent()
	return alpha


func _written() -> Dictionary:
	var out := {}
	var hud = _game.hud
	if hud.launch_card.showing() and _alpha(hud.launch_card) > SEEN_ALPHA:
		out["card"] = " | ".join(hud.launch_card.drawn_words())
	if _line.words != "" and _alpha(_line) > SEEN_ALPHA:
		out["goal"] = _line.line()
	if hud.toast_visible() and hud.toast_on_screen() != "":
		out["message"] = hud.toast_on_screen()
	if _game.presentation.banner.showing():
		out["side card"] = "banner"
	if not _game.presentation.ceremony.view.card.is_empty() and _game.presentation.ceremony.view.card_alpha() > SEEN_ALPHA:
		out["find card"] = "find"
	if hud.pickup_lines.showing():
		out["pickup"] = "pickup"
	if hud.part_name.visible and hud.part_name.left > 0.0:
		out["part"] = "part"
	return out


func _talk() -> bool:
	var bubble = _game.get_node("Workshop").bubble
	return bubble.visible and bubble.text != "" and _alpha(bubble) > SEEN_ALPHA


func _voice() -> String:
	if _talk():
		return _game.get_node("Workshop").bubble.text
	return "ticket" if _game.presentation.flourish.speaking() else ""


# Watches `seconds` of play with a ball held at rest: left alone it rolls and breaks things. Every change is printed, so a red says what stood there.
func _watch(what: String, seconds: float, at_tick := Callable()) -> Dictionary:
	var out := {"first": {}, "most": 0, "talk_with_goal": 0, "starts": [], "voices": [], "keys": -1.0}
	var said := ""
	var traced := []
	var before := {}
	var clock := 0.0
	while clock < seconds:
		if at_tick.is_valid():
			at_tick.call(clock)
		_game.player.set_velocity_now(Vector3.ZERO)
		await process_frame
		clock += _game.get_process_delta_time()
		var now := _written()
		var busy = _game.ctx.screen_busy
		var state := [now, _voice().left(30), busy.showing(), busy.fighting()]
		if state != traced:
			print("  %s %.2f s: %s, voice '%s', card '%s', fight %s" % [what, clock, now, state[1], state[2], state[3]])
		traced = state
		for key: String in now:
			if not out["first"].has(key):
				out["first"][key] = [clock, now[key]]
			if key in ["goal", "card"] and now[key] != before.get(key, ""):
				out["starts"].append([clock, now[key]])
		out["most"] = maxi(out["most"], now.size())
		out["talk_with_goal"] += int(_talk() and (now.has("goal") or now.has("card")))
		var saying := _voice()
		if saying != "" and saying != said:
			out["voices"].append([snappedf(clock, 0.01), saying.left(60)])
		said = saying
		if out["keys"] < 0.0 and "roll" in _game.hud.first_steps.shown_ids():
			out["keys"] = clock
		before = now
	return out


func _smash(away := 5.0) -> void:
	_game.events.world_fact.emit("piece_shattered", _game.player.shown_position() + Vector3.RIGHT * away)


# Words that are never told of the lamp, as with a hud that does not feed them.
class DeafWords:
	extends FirstWords

	func lamp_shows(_key: String) -> void:
		pass


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")
# The Flume's lamp begins on a guard. With his part taken it goes to the Warden, and with the guard back and the lamp
# begun anew it goes to him again: two moves within 6 s, the first one in the middle of the first goal.
func _lamp_in_the_game() -> void:
	if T.plant_active("--plant-deaf-words"):
		_game.hud.first_words = DeafWords.new()
	_game.flow.force_warden = true
	_game.flow.enter_stage(2, Vector3.ZERO, true)
	var lead = _game.world.park_lead
	var guards: Array = _game.world.guards()
	await _until(func() -> bool: return lead.leading().get("kind", "") == "guard" and _line.words == _game.hud.objective_reading().words, 20.0)
	await _until(func() -> bool: return false, 0.5)
	var first := _line.words
	_t.check("(premise) the lamp stands on the guard and the first goal, which names him, is being read",
		lead.leading().get("kind", "") == "guard" and first != "" and _line.saying() and _game.hud.first_words.goal_left(), "'%s', %s" % [first, lead.leading()])
	var state = guards[0].state
	guards[0].state = PartGuard.TAKEN
	await _follows("in the game the goal's words follow the lamp while the first is read", func() -> bool: return lead.leading().is_empty(), first)
	var second := _line.words
	guards[0].state = state
	lead.begin("park_flume", LockRows.park_first("park_flume"))
	await _follows("and again when it moves within 6 s of that", func() -> bool: return not lead.leading().is_empty(), second)
	_game.flow.force_warden = false


# Waits for the lamp to move, and then no longer than FOLLOWS_S for the words.
func _follows(what: String, moved: Callable, old: String) -> void:
	_t.check("(premise) the lamp moves on", await _until(moved, 1.0) < 1.0)
	var took := await _until(func() -> bool: return _line.words != "" and _line.words != old, 3.0)
	_t.check(what, took <= FOLLOWS_S and _line.words == _game.hud.objective_reading().words, "%.2f s, from '%s' to '%s'" % [took, old, _line.words])


# The seconds until this holds, with the ball at rest, or `most`.
func _until(holds: Callable, most: float) -> float:
	var clock := 0.0
	while clock < most and not holds.call():
		_game.player.set_velocity_now(Vector3.ZERO)
		await process_frame
		clock += _game.get_process_delta_time()
	return clock
@warning_ignore_restore("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")


func _no_smash() -> void:
	var seen: Dictionary = await _watch("no smash", 40.0, func(clock: float):
		if clock == 0.0:
			_smash(150.0))
	var first: Dictionary = seen["first"]
	var soonest := INF
	for key in first:
		soonest = minf(soonest, first[key][0])
	_t.check("in the game nothing is written for 25 s, a piece broken far off or not", soonest > GOAL_S - 0.1, str(first))
	_t.check("then the goal, without a name", first.has("goal") and first["goal"][0] < GOAL_S + 6.0 and not first.has("card"), str(first))
	var before: Array = seen["voices"].filter(func(row): return row[0] < GOAL_S - 0.1)
	_t.check("the crew spoke once in that time", before.size() == 1, str(seen["voices"]))
	_t.check("a ball nobody drives gets the driving keys, not before 4 s", seen["keys"] >= 4.0 and seen["keys"] < GOAL_S, "%.2f s" % seen["keys"])
	_t.check("and nobody spoke over the goal", seen["talk_with_goal"] == 0, "%d pictures" % seen["talk_with_goal"])


func _smash_and_fight() -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	var name: String = _game.ctx.stages.of(2).name
	var seen: Dictionary = await _watch("smash in a fight", 34.0, func(clock: float):
		if clock > 3.0 and clock < 3.02:
			_game.events.fight_phase_changed.emit(FIGHT, 2, 3)
			_smash()
		elif clock > 12.0 and clock < 12.02:
			_game.events.enemy_killed.emit(FIGHT, _game.player.shown_position() + Vector3.RIGHT * 200.0, 0))
	var starts: Array = seen["starts"]
	var first: Dictionary = seen["first"]
	_t.check("the fight that began with the smash keeps the park's name off; then it comes first, alone", not starts.is_empty() and starts[0][0] > 12.0 and starts[0][0] < 15.0 and starts[0][1] == name, str(starts))
	_t.check("the goal waits for the end of the fight", first.has("goal") and first["goal"][0] > 12.0, str(first.get("goal")))
	_t.check("one at a time", seen["most"] == 1 and seen["talk_with_goal"] == 0, "%d at once, %d pictures with talk" % [seen["most"], seen["talk_with_goal"]])
	var orders := starts.slice(1).map(func(row: Array) -> float: return row[0])
	_t.check("the goal and the note, 6 s apart", orders.size() >= 2 and _closest(orders) >= GAP_S - 0.1, str(starts))


func _fight_without_end() -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	var seen: Dictionary = await _watch("endless fight", 52.0, func(clock: float):
		if clock > 1.0 and clock < 1.02:
			_game.events.fight_phase_changed.emit(FIGHT, 2, 3)
			_smash())
	var goals: Array = seen["starts"]
	_t.check("in a fight that never stops the goal comes once, 40 s after the smash, and nothing else, not the park's name either", goals.size() == 1 and seen["first"].has("goal") and absf(goals[0][0] - 1.0 - FIGHT_GOAL_S) < 1.5 and seen["most"] == 1, str(seen["starts"]))


# A run that is cursed already when the ball arrives.
func _cursed_run() -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	_game.run.add_curse("planted")
	var seen: Dictionary = await _watch("cursed", 24.0, func(clock: float):
		if clock > 3.0 and clock < 3.02:
			_smash())
	_game.run.clear_curses()
	var starts: Array = seen["starts"]
	var cards := starts.map(func(row: Array) -> String: return row[1])
	var curse := cards.find_custom(func(card: String) -> bool: return card.contains(StageModifier.CURSE.line))
	_t.check("the curse has its card after the park's name, which is read first", cards.size() > 1 and cards[0] == _game.ctx.stages.of(2).name and starts[0][0] > 3.0 and curse > 0 and starts[1][0] - starts[0][0] > 1.8, str(starts))
	_t.check("and the goal comes too, one at a time", seen["first"].has("goal") and seen["most"] == 1, "%s, %d at once" % [seen["first"], seen["most"]])


# The starting part is chosen as the ball arrives, and the park writes its name later.
func _chosen_part() -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	var card = _game.hud.launch_card
	var marks := []
	StartPicks.apply(_game.run, "pylon_engineer", "long_barrel")
	await _watch("chosen part", 6.0, func(clock: float):
		if clock > 2.0 and clock < 2.02:
			_smash()
		if card.showing() and marks.is_empty():
			marks.append(card.starter_mark()))
	var picked := PartCard.for_id("long_barrel").mark as AtlasTexture
	var shown: AtlasTexture = marks[0] if not marks.is_empty() else null
	_t.check("a part chosen before the park's name is pictured on it when it comes", shown != null and shown.atlas == picked.atlas and shown.region == picked.region, str(marks))
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	marks.clear()
	await _watch("no part", 6.0, func(clock: float):
		if clock > 2.0 and clock < 2.02:
			_smash()
		if card.showing() and marks.is_empty():
			marks.append(card.starter_mark()))
	_t.eq("and not on the next name", marks, [null])


func _warden_fight() -> void:
	var busy = _game.ctx.screen_busy
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	var quiet: bool = busy.only_speech
	_game.events.warden_engaged.emit(2)
	_t.eq("a Warden's fight ends the quiet at once", [quiet, busy.only_speech], [true, false])


func _try_again() -> void:
	var busy = _game.ctx.screen_busy
	var held: bool = busy.claim(_game.hud.GOAL_KEY, busy.Rank.LINE)
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	_t.eq("a goal still up when a park is entered leaves its place and its words", [held, busy.holds(_game.hud.GOAL_KEY), _line.words], [true, false, ""])
	var quiet: bool = busy.only_speech
	_game.flow.enter_stage(2, Vector3.ZERO, true)
	_t.eq("a park entered is quiet from its first moment, and one tried again is not", [quiet, busy.only_speech], [true, false])
	var up := []
	var seen: Dictionary = await _watch("again", 8.0, func(clock: float):
		if up.is_empty() and clock > 1.5:
			up.append(_line.words)
			busy.claim("planted", busy.Rank.STAGE)
			up.append(_line.words)
			busy.done("planted"))
	_t.check("a bigger card takes the goal down at once", up.size() == 2 and up[0] != "" and up[1] == "", str(up))
	_t.check("tried again, the goal is there without waiting for a smash and the name is not", seen["first"].has("goal") and not seen["first"].has("card"), str(seen["first"]))
