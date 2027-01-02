extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const ClassRow := preload("res://src/ui/class_row.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

# The pilot row with all seven unlocked. The chosen card is wide enough for its words at full
# size; the others step back; moving along the row with keys glides, and nothing jumps: the row
# keeps its width, no card overshoots or overlaps, names, lines and pictures keep their height on
# screen, the picture is never redrawn at a new size, and a mouse left lying on the row does not
# steal the choice.

var _t := T.new("ui_class_row_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _settle(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= _game.get_process_delta_time()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	# The row has to hold every pilot, so each one's body counts as ready here.
	for def in _game.flow.classes:
		def.body_ready = true
		_game.ctx.profile.unlock_pilot(def.id)
	_game.flow.press_start()
	await _settle(0.8)
	var cards: Array = _game.screens.class_cards()
	_t.check("seven cards, the first chosen", cards.size() == 7 and cards[0].has_focus(), str(cards.size()))
	var tops := _tops(cards)
	var pictures: Array = cards.map(func(c): return c.preview.size)
	var span: float = cards[-1].get_global_rect().end.x - cards[0].get_global_rect().position.x
	for i in range(0, cards.size()):
		if i > 0:
			await _step(cards, KEY_RIGHT, i, span, tops)
		_check_words(cards[i])
	_t.eq("no picture was ever redrawn at a new size", cards.map(func(c): return c.preview.size), pictures)
	_t.check("every picture is as wide as the open card shows", pictures.all(func(s): return is_equal_approx(s.x, ClassRow.OPEN_WIDTH - 2.0 * ClassCard.PAD)), str(pictures))
	await _check_hurried(cards, span)
	await _check_resting_mouse(cards)
	await _check_still(cards)
	_check_rates()
	quit(_t.verdict())


func _tops(cards: Array) -> Array:
	var out := []
	for card in cards:
		out.append_array([card.name_label().global_position.y, card.fantasy_label().global_position.y,
			card.preview.get_global_rect().position.y, card.preview.get_global_rect().size.y])
	return out


# One key press, watched every frame until the row is still.
func _step(cards: Array, key: Key, want: int, span: float, tops: Array) -> void:
	var from: Array = cards.map(func(c): return c.get_global_rect())
	Push.key(root, key)
	var seen := [from]
	for frame in 45:
		await process_frame
		seen.append(cards.map(func(c): return c.get_global_rect()))
	var to: Array = seen[-1]
	var steady := true
	var apart := true
	var kept := true
	for rects in seen:
		kept = kept and absf(rects[-1].end.x - rects[0].position.x - span) <= 1.0
		for i in cards.size():
			var low: float = minf(from[i].position.x, to[i].position.x) - 1.0
			var high: float = maxf(from[i].position.x, to[i].position.x) + 1.0
			steady = steady and rects[i].position.x >= low and rects[i].position.x <= high
			steady = steady and rects[i].size.x >= minf(from[i].size.x, to[i].size.x) - 1.0 and rects[i].size.x <= maxf(from[i].size.x, to[i].size.x) + 1.0
			if i > 0:
				apart = apart and rects[i].position.x >= rects[i - 1].end.x
	_t.check("card %d: chosen and wide" % want, cards[want].has_focus() and is_equal_approx(cards[want].size.x, ClassRow.OPEN_WIDTH), str(to[want]))
	_t.check("card %d: it glides there rather than snapping" % want, seen[1][want].size.x < ClassRow.OPEN_WIDTH - 20.0, str(seen[1][want]))
	_t.check("card %d: no card overshoots on the way" % want, steady)
	_t.check("card %d: no card overlaps another on the way" % want, apart)
	_t.check("card %d: the row keeps its width" % want, kept)
	_t.check("card %d: names, lines and pictures keep their height on screen" % want, _tops(cards) == tops, "%s vs %s" % [_tops(cards), tops])


func _check_words(card: ClassCard) -> void:
	var line: Label = card.fantasy_label()
	_t.eq("%s: the name is at full size" % card.def.get("id"), card.name_label().get_theme_font_size("font_size"), UiTokens.HEADING)
	_t.eq("%s: the promise is at body size" % card.def.get("id"), line.get_theme_font_size("font_size"), UiTokens.BODY)
	_t.check("%s: the promise takes two lines at most" % card.def.get("id"), line.get_line_count() <= 2 and line.get_visible_line_count() == line.get_line_count(), str(line.get_line_count()))
	var room: Rect2 = card.get_global_rect().grow(0.5)
	_t.check("%s: name, promise and every move sit inside the card" % card.def.get("id"),
		room.encloses(card.name_label().get_global_rect()) and room.encloses(line.get_global_rect())
		and card.move_rows().all(func(c): return room.encloses(c.get_global_rect())))


# Keys faster than the glide: the row never loses width and lands where the last press asked.
func _check_hurried(cards: Array, span: float) -> void:
	var kept := true
	for i in 4:
		Push.key(root, KEY_LEFT)
		await _frames(2)
		kept = kept and absf(cards[-1].get_global_rect().end.x - cards[0].get_global_rect().position.x - span) <= 1.0
	await _settle(0.5)
	_t.check("hurried presses keep the row's width", kept)
	_t.check("and land on the card asked for", cards[2].has_focus() and cards.map(func(c): return is_equal_approx(c.size.x, ClassRow.OPEN_WIDTH)) == [false, false, true, false, false, false, false])


func _check_resting_mouse(cards: Array) -> void:
	Push.hover(root, cards[1])
	await _settle(0.5)
	_t.check("the mouse chooses a card", cards[1].has_focus() and is_equal_approx(cards[1].size.x, ClassRow.OPEN_WIDTH))
	for i in 3:
		Push.key(root, KEY_RIGHT)
		await _settle(0.4)
	_t.check("and left lying there it does not take the choice back", cards[4].has_focus(), str(cards.map(func(c): return c.has_focus())))


func _check_still(cards: Array) -> void:
	ClassCard.reduced_motion = true
	Push.key(root, KEY_RIGHT)
	await _frames(1)
	_t.check("with reduced motion the row does not glide", is_equal_approx(cards[5].size.x, ClassRow.OPEN_WIDTH), str(cards[5].size.x))
	ClassCard.reduced_motion = false


# The glide takes the same time at any frame rate.
func _check_rates() -> void:
	var after := []
	for hz in [60, 90, 120]:
		var row = ClassRow.new()
		root.add_child(row)
		row.configure(7, 201.0, 12.0)
		var stubs := []
		for i in 7:
			var card := ClassCard.new(_game.flow.classes[i], "key_%d" % (i + 1), 201.0)
			card.column = i
			card.span(row.closed_width(), row.open_width())
			row.seat(card)
			stubs.append(card)
		row.set_process(false)
		stubs[0].grab_focus()
		stubs[3].grab_focus()
		for frame in hz / 10:
			row._process(1.0 / hz)
		after.append(stubs[3].size.x)
		row.free()
	_t.check("after a tenth of a second the glide stands the same at 60, 90 and 120 Hz",
		absf(after[0] - after[1]) <= 1.0 and absf(after[1] - after[2]) <= 1.0, str(after))
