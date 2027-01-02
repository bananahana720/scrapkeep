extends SceneTree
# guards: src/ui/hud.gd _process
# smoke: timeout=120s

const ClearScreen := preload("res://tests/support/clear_screen.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MomentRows := preload("res://src/core/moment_rows.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const CallerTile := preload("res://src/ui/caller_tile.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const PrologueRows := preload("res://src/core/prologue_rows.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const Worlds := preload("res://src/core/worlds.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")

# The speech bubble with a caller on the line (moss_bubble.gd, caller_tile.gd): the caller's
# plate stands at the bubble's left with the name on its tag, and the bubble holds the words.
#   B1  a call brings the caller's plate up; the bubble shows the words alone, and `text` keeps
#       the whole line, name and all.
#   B2  the words start clear of the plate and under the name tag, and the card is on the screen.
#   B3  the bubble's edge takes the caller's colour.
#   B4  a pilot's call wears the pilot's screen colour (Sable's is not mint), by the name the row uses.
#   B5  a speaker nobody drew keeps the plain "Name: words" bubble.
#   B6  a site crew's hello line and a boss's intro line get their plate too.
#   B7  Moss's counter talk after a call is his own bubble again: no plate, the tail to the edge.
#   B8  clearing the line takes the plate with it.
#   B9  a hushed call's plate stops babbling at once, and nobody is on the line once it is down.
#   B11 the plate names the speaker, so no line in the game repeats that name or gives another one,
#       and neither does the voice.
#   B12 sent away anew every frame, as while a fight is on, a line still fades out once and gives the card back.
#
#   B13 the marks at the screen's edge know the bubble, and a machine's head on its way down the left
#       edge is never on it, on a wide and on a narrow screen: one hop over it when it
#       stands midway and with none when it stands in its high seat.
#
#   B15 every machine and neighbour with a name is heard when it speaks outside a fight.
#   B16 in a fight a machine's words are read and not heard.
#   B17 in a fight a neighbour is still heard.
#   B18 a fight that begins ends a machine's voice and leaves its words.
#   B19 beside one line of words the sign stays inside the box, and a machine's words are level with it.
#
# PLANT --plant-other-name -> [B11 no line names its speaker beside the plate]

const T := preload("res://tests/support/t.gd")

var _t := T.new("ui_caller_bubble_test")
var _game
var _bubble


func _initialize() -> void:
	_run()


func _clear() -> void:
	_bubble._clear_line()


# Every line as the bubble gets it: who speaks, and the line with the name before it.
func _lines() -> Array:
	var out := []
	for row in LoreRows.ROWS + PrologueRows.ROWS + PrologueRows.for_world(2) + PrologueRows.for_world(3):
		if row.get("kind", "exchange") == "field_note":
			continue
		var line := String(row["text"])
		out.append([LoreRows.world_voice_of(row), "%s: %s" % [row["speaker"], line] if row.has("speaker") else line])
	var calls: Array = LoreRows.CALLS + LoreRows.WORLD_CALLS + LoreRows.YARD_HANDOFFS
	for axis in PilotStory.FOREMAN_AXES.values():
		calls.append({"speaker": "mind", "text": axis["crown_lines"]})
	for clue in PilotStory.PATCH_TRAIL.values():
		calls.append({"speaker": "patch", "text": clue.get("call", [])})
		for spots in clue.get("spots", {}).values():
			calls.append({"speaker": "patch", "text": spots.map(func(spot): return spot["call"])})
	# In a pair's line the one who is not flying speaks. Only its words matter here.
	for pair in PilotStory.PAIRS.values():
		for words in pair["field"]["variants"].values():
			calls.append({"speaker": "patch", "text": words})
	for row in calls:
		for words in (row["text"] if row["text"] is Array else [row["text"]]):
			out.append([row["speaker"], "%s: %s" % [LoreRows.SPEAKERS[row["speaker"]], words]])
	if T.plant_active("--plant-other-name"):
		out.append(["mind", "The Mind: Good evening."])
	return out


func _names_once() -> void:
	var names: Array = LoreRows.SPEAKERS.values() + LoreRows.WORLD_SPEAKER_ALIASES.keys() + Worlds.BOSSES.values().map(func(boss): return boss["name"])
	names += names.map(func(known): return String(known).trim_prefix("The "))
	var named := func(words: String) -> bool: return names.any(func(known): return words.begins_with("%s:" % known))
	var wrong := []
	var lines := _lines()
	for line in lines:
		var shown: String = _bubble._seat_caller(line[0], line[1], 0.0)
		if not _bubble.get_node("Caller").visible or named.call(shown) or named.call(LoreRows.spoken({"text": line[1]})):
			wrong.append("%s: '%s'" % [LoreRows.SPEAKERS.get(line[0], "no plate"), shown])
	_t.check("B11 no line names its speaker beside the plate", not lines.is_empty() and wrong.is_empty(), "%d lines, wrong %s" % [lines.size(), wrong])


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_bubble = _game.get_node("Workshop").bubble
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 4:
		await physics_frame
	_names_once()
	_clear()
	var tile = _bubble.get_node("Caller")
	var label: Label = _bubble._label

	_bubble._present("pump_crew", "Camp's quiet.", 2.0)
	await process_frame
	_t.check("B1 a call brings its caller's plate up and the bubble holds the words alone", _bubble.caller() == "pump_crew" and tile.visible
			and tile.talking() and label.text == "Camp's quiet." and _bubble.text == "Pump crew: Camp's quiet.",
		"caller '%s', label '%s', text '%s'" % [_bubble.caller(), label.text, _bubble.text])
	var plate_right: float = tile.position.x + CallerTile.SIDE
	var tag_bottom: float = tile.position.y - CallerTile.TAG_H * 0.55 + CallerTile.TAG_H
	var card := Rect2(_bubble.global_position, _bubble.size)
	var screen: Rect2 = _bubble.get_viewport().get_visible_rect()
	_t.check("B2 the words start clear of the plate and under its name tag, on the screen", label.position.x >= plate_right
			and label.position.y >= tag_bottom and screen.encloses(Rect2(card.position, Vector2(card.size.x, _bubble._body.y))),
		"label at %s, plate to %.0f, tag to %.0f, card %s" % [label.position, plate_right, tag_bottom, card])
	_t.check("B3 the bubble's edge is the caller's colour", tile.tint() == CallerTile.CALLERS["pump_crew"]["color"], str(tile.tint()))

	var sable = null
	for def in _game.flow.classes:
		if String(def.display_name) == "Sable":
			sable = def
	_bubble._present("sable", "Three at once. Show-off.", 1.0)
	_t.check("B4 a pilot's call wears the pilot's colour", sable != null and _bubble.caller() == "sable" and tile.hands() == "keeper"
			and tile.tint() == ClassDef.screen_color(sable.color) and tile.tint() != sable.color and label.text == "Three at once. Show-off.", "caller '%s', label '%s'" % [_bubble.caller(), label.text])

	var bubble_node: MossBubble = _bubble
	var tile_node: CallerTile = tile
	bubble_node.say_line("dam_judge", "Clean jump.")
	var judge_ok: bool = bubble_node.caller() == "dam_judge" and tile_node.visible and tile_node.hands() == "keeper" and label.text == "Clean jump." and bubble_node.text == "Railing hand: Clean jump." and tile_node.caller_name == ""
	bubble_node.say_line("fleet_chaser", "Lane clear.")
	var chaser_ok: bool = bubble_node.caller() == "fleet_chaser" and tile_node.visible and tile_node.hands() == "fleet" and label.text == "Lane clear." and bubble_node.text == "Chaser: Lane clear." and tile_node.caller_name == ""
	var _b14: bool = _t.check("B14 a neighbour and a machine show their sign and their words, and no name", judge_ok and chaser_ok,
		"judge (%s), chaser '%s' (%s)" % [judge_ok, label.text, chaser_ok])
	var inside: Array[bool] = []
	var off_centre := INF
	for who: String in ["fleet_chaser", "pump_crew"]:
		bubble_node.say_line(who, "Lane clear.")
		inside.append(bubble_node.caller() == who and tile.position.y >= 0.0 and tile.position.y + CallerTile.SIDE <= bubble_node.size.y - MossBubble.HAND * 3.5)
		if who.begins_with("fleet_"):
			off_centre = absf(label.position.y + label.size.y * 0.5 - (tile.position.y + CallerTile.SIDE * 0.5))
	var _b19: bool = _t.check("B19 beside one line of words the sign is inside the box, and a machine's words are level with it",
		inside == [true, true] and off_centre <= 2.0, "inside %s, words off the sign's middle by %.1f" % [inside, off_centre])
	var audio_node: Node = _game.presentation.audio
	audio_node.set("sound_ready", true)
	var silent: Array[String] = []
	for machine: String in MomentRows.VOICES:
		audio_node.call("clear_sound_gap")
		bubble_node.say_line(machine, "Lane clear.")
		if not tile_node.talking():
			silent.append(machine)
	var _b15: bool = _t.check("B15 every one of them is heard outside a fight", silent.is_empty(), "silent: %s" % [silent])
	var busy: Node = _game.ctx.screen_busy
	var happenings: Object = _game.ctx.events
	var _told: Error = happenings.emit_signal("fight_phase_changed", "test_fight", 1, 2)
	audio_node.call("clear_sound_gap")
	bubble_node.say_line("fleet_chaser", "Lane clear.")
	var _b16: bool = _t.check("B16 in a fight a machine's words are read and not heard", tile_node.visible and not tile_node.talking())
	bubble_node.say_line("dam_judge", "Lane clear.")
	var _b17: bool = _t.check("B17 in a fight a neighbour is still heard", tile_node.talking())
	busy.call("fight_over")
	audio_node.call("clear_sound_gap")
	bubble_node.say_line("fleet_chaser", "Lane clear. Lane clear. Lane clear.", true)
	var before: bool = tile_node.talking()
	_told = happenings.emit_signal("fight_phase_changed", "test_fight", 1, 2)
	await process_frame
	await process_frame
	var _b18: bool = _t.check("B18 a fight that begins ends a machine's voice and leaves its words", before and tile_node.visible and not tile_node.talking())
	busy.call("fight_over")

	_bubble._present("nobody_drew_this", "Hello.", 0.0)
	_t.check("B5 a speaker nobody drew keeps the plain bubble", _bubble.caller() == "" and not tile.visible and label.text == "nobody_drew_this: Hello."
			and is_zero_approx(_bubble._lead), "caller '%s', label '%s', lead %.0f" % [_bubble.caller(), label.text, _bubble._lead])

	ClearScreen.now(_game)
	_bubble._exchange = [{"speaker": "Flume crew", "text": "Morning. Mind the sluice."}]
	_bubble._exchange_index = 0
	_bubble._show_exchange_line()
	var crew_ok: bool = _bubble.caller() == "flume_crew" and label.text == "Morning. Mind the sluice." and _bubble.text == "Flume crew: Morning. Mind the sluice."
	_bubble._exchange = []
	_bubble._intro_queue = [{"intro_key": "test.brindle", "text": "Brindle: On schedule.", "waited": MossBubble.DOOR_S}]
	_clear()
	# The run's own hello is still waiting for the cold open's card, and an intro waits behind
	# a waiting hello (bubble_gives_way_test B2). The plate is this check's subject.
	_bubble._hello_due = 0
	_bubble._flush_intro()
	_t.check("B6 a crew's hello line and a boss's intro line get their plate", crew_ok and _bubble.caller() == "brindle" and tile.hands() == "fleet"
			and label.text == "On schedule." and _bubble.text == "Brindle: On schedule.", "crew %s, caller '%s', label '%s', text '%s'" % [crew_ok, _bubble.caller(), label.text, _bubble.text])
	var tag_left: float = _bubble.global_position.x + tile.position.x - 4.0 - CallerTile.KEYLINE
	var plate_left: float = _bubble.global_position.x + tile.position.x
	_t.check("B10 a caller's plate and tilted tag stay clear of the left viewport edge",
			_bubble.global_position.x >= MossBubble.EDGE_PAD_X and plate_left >= 8.0 and tag_left >= 4.0,
			"bubble_x=%.1f plate_left=%.1f tag_left=%.1f" % [_bubble.global_position.x, plate_left, tag_left])
	var told := false
	for i in 120:
		await process_frame
		told = told or _bubble.card_rects().any(func(card): return card in _game.hud.edge_markers.sign_rects)
	_t.check("B13 the marks at the edge know where the bubble stands", told, "bubble %s, signs %s" % [_bubble.card_rects(), _game.hud.edge_markers.sign_rects])
	for size: Vector2 in [Vector2(1600, 900), Vector2(1600, 1200), Vector2(3200, 900)]:
		_down_the_edge(size, Rect2(Vector2(_bubble.position.x, size.y * 0.30), _bubble.size), 1)
		_down_the_edge(size, MossBubble.seats(size, _bubble.size)[0], 0)
	_bubble._end_intro()

	_bubble._present("mind", "A sensible choice.", 1.0)
	_bubble.bark({"line_id": "test", "text": "Not for sale.", "root": ""}, "shop_refused")
	_t.check("B7 Moss's counter talk after a call is his own bubble again", _bubble.caller() == "" and not tile.visible and label.text == "Not for sale."
			and is_zero_approx(_bubble._lead) and is_zero_approx(_bubble._head) and is_equal_approx(label.position.x, MossBubble.TAIL + MossBubble.PAD.x),
		"caller '%s', label '%s' at %s" % [_bubble.caller(), label.text, label.position])

	_bubble._present("moss", "I packed for either way.", 1.0)
	var moss_up: bool = tile.visible and tile.hands() == "hatch"
	_clear()
	_t.check("B8 clearing the line takes the plate with it", moss_up and not tile.visible and _bubble.caller() == "", "moss up %s, plate %s" % [moss_up, tile.visible])

	_bubble._present("flume_crew", "Mind the sluice.", 3.0)
	var babbling: bool = tile.talking()
	_bubble.hush()
	var still: bool = not tile.talking()
	# The fade is timed, not counted in frames: step its tween past the end, whatever the frame rate.
	_bubble._tween.custom_step(1.0)
	_t.check("B9 a hushed call's plate stops babbling at once and the line is free once it is down", babbling and still and not _bubble.visible
			and _bubble.caller() == "", "babbling %s, still %s, bubble up %s, caller '%s'" % [babbling, still, _bubble.visible, _bubble.caller()])

	ClearScreen.now(_game)
	_bubble.bark({"text": "Mind the sluice."}, "moss_beat")
	var held: bool = _game.ctx.screen_busy.showing() == MossBubble.SLOT
	var asked := 0.0
	while asked < 1.0:
		_bubble.hush()
		await process_frame
		asked += root.get_process_delta_time()
	_t.check("B12 a line sent away again every frame is gone in a second and gives the card back", held and not _bubble.visible
			and _game.ctx.screen_busy.showing() != MossBubble.SLOT, "held %s, bubble up %s, card '%s'" % [held, _bubble.visible, _game.ctx.screen_busy.showing()])
	_game.free()
	quit(_t.verdict())


# A machine passes from ahead on the left to behind: its head goes down the whole left edge.
func _down_the_edge(size: Vector2, card: Rect2, wanted: int) -> void:
	var view := EdgeMarkers.view_rect(size)
	var spot := Vector2.INF
	var before := Vector2.INF
	var on_card := 0
	var hops := 0
	var met := 0
	for i in 3600:
		var dir := Vector2.from_angle(deg_to_rad(270.0 - i * 0.05))
		var tip := EdgeMarkers.edge_point(view, size * 0.5, dir, [] as Array[Rect2])
		if absf(tip.x - view.position.x) > 0.5:
			continue
		met += int(EdgeMarkers.edge_footprint(tip, dir, EdgeMarkers.MAX_SIZE, true).intersects(card))
		var slide := EdgeMarkers.arrow_slide(view, tip, dir, EdgeMarkers.MAX_SIZE, [card] as Array[Rect2], EdgeMarkers.held_slide(view, spot, tip), true)
		tip += Vector2.DOWN * slide
		spot = tip if slide != 0.0 else Vector2.INF
		on_card += int(EdgeMarkers.edge_footprint(tip, dir, EdgeMarkers.MAX_SIZE, true).intersects(card))
		# The one small step back as it meets the bubble is no hop.
		hops += int(before.is_finite() and before.distance_to(tip) > EdgeMarkers.ARROW_HOLD + 3.0)
		before = tip
	_t.check("B13 %d by %d: the head makes way for the bubble, %s" % [size.x, size.y, "hopping over it once" if wanted == 1 else "high in its seat, without a hop"], met > (100 if wanted == 1 else 90) and on_card == 0 and hops == wanted,
		"in the way %d times, on it %d times, %d hops" % [met, on_card, hops])
