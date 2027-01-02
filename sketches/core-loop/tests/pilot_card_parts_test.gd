extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const KeycapView := preload("res://src/ui/keycap_view.gd")
const T := preload("res://tests/support/t.gd")

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "untyped_declaration", "unsafe_call_argument", "unsafe_cast")

# A pilot card at rest is the picture and the name. The chosen one opens to one line and four named moves.

var _t := T.new("pilot_card_parts_test")
var _game


func _initialize() -> void:
	_game = Game.new()  # old map: the page stands before a run, no map is played
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _settle(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= _game.get_process_delta_time()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	for def in _game.flow.classes:
		def.body_ready = true
		_game.ctx.profile.unlock_pilot(def.id)
	_game.flow.press_start()
	await _settle(0.8)
	var cards: Array = _game.screens.class_cards()
	_t.check("seven cards, the first chosen", cards.size() == 7 and cards[0].has_focus(), str(cards.size()))
	_check_cards(cards, 0)
	cards[3].grab_focus()
	await _settle(0.7)
	_check_cards(cards, 3)
	await _check_small_page()
	await _check_levelled()
	quit(_t.verdict())


# The labels a player can read on the card.
func _labels(card: Button) -> Array:
	return card.find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return label.text != "" and _seen(label, card))


func _seen(item: CanvasItem, card: Button) -> bool:
	if not item.is_visible_in_tree():
		return false
	var alpha := item.self_modulate.a
	var at: Node = item
	while at != card:
		alpha *= (at as CanvasItem).modulate.a
		at = at.get_parent()
	return alpha * card.modulate.a > 0.05


func _texts(labels: Array) -> Array:
	var out: Array = labels.map(func(label: Label) -> String: return label.text.replace("\n", " "))
	out.sort()
	return out


func _check_cards(cards: Array, chosen: int) -> void:
	for i in cards.size():
		var card: Button = cards[i]
		var id := "card %d chosen, %s" % [chosen, card.def.id]
		var name_label: Label = card.name_label()
		var labels := _labels(card)
		var caps := card.find_children("*", "Control", true, false).filter(
			func(c: Control) -> bool: return c.get_script() == KeycapView and _seen(c, card))
		_t.check("%s: no keycap" % id, caps.is_empty(), str(caps.size()))
		var font := name_label.get_theme_font("font")
		var wide := font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.get_theme_font_size("font_size")).x
		_t.check("%s: the name is not cut" % id, wide <= name_label.size.x + 0.5 and card.get_global_rect().grow(0.5).encloses(name_label.get_global_rect()), "%s in %s" % [wide, name_label.size.x])
		if i != chosen:
			_t.eq("%s: the name alone" % id, _texts(labels), [name_label.text])
			_check_under(card, id)
			_t.check("%s: shorter than the chosen card" % id, card.size.y < cards[chosen].size.y - 30.0, "%s vs %s" % [card.size.y, cards[chosen].size.y])
			continue
		var moves: Array = card.moves_shown() if card.has_method("moves_shown") else []
		var want: Array = [name_label.text, card.fantasy_label().text]
		want.append_array(moves.map(func(move: Dictionary) -> String: return move["words"]))
		want.sort()
		_t.eq("%s: name, line and moves" % id, _texts(labels), want)
		var rows: Array = card.move_rows() if card.has_method("move_rows") else []
		_t.check("%s: four named moves" % id, moves.size() == 4 and rows.size() == 4, "%d, %d" % [moves.size(), rows.size()])
		_check_inside(card, id)


func _check_under(card: Button, id: String) -> void:
	var under: float = card.get_global_rect().end.y - card.preview.get_global_rect().end.y
	_t.check("%s: ends right under the picture" % id, under >= 0.0 and under <= 30.0, str(under))


func _check_inside(card: Button, id: String) -> void:
	var room := card.get_global_rect().grow(0.5)
	var out := _labels(card).filter(func(label: Label) -> bool: return not room.encloses(label.get_global_rect()))
	_t.check("%s: holds all its words" % id, out.is_empty(), str(_texts(out)))


# The page at the largest text size.
func _check_small_page() -> void:
	_game.flow.show_title()
	await _settle(0.5)
	root.content_scale_size = Vector2i(1231, 692)
	_game.flow.open_class_select()
	await _settle(0.8)
	var screen := root.get_visible_rect()
	_t.check("the page is the small one", screen.size.x < 1250.0, str(screen))
	var footers: Array = _game.screens.find_children("*", "Control", true, false).filter(
		func(c: Control) -> bool: return c.get_script() == CreditsHint and c.is_visible_in_tree())
	_t.check("one footer shows", footers.size() == 1, str(footers.size()))
	var foot: float = footers[0].get_global_rect().position.y if footers.size() == 1 else screen.end.y
	for card: Button in _game.screens.class_cards():
		var id := "small page, %s" % card.def.id
		var rect := card.get_global_rect()
		_t.check("%s: on the screen, above the footer" % id, screen.grow(0.5).encloses(rect) and rect.end.y <= foot + 0.5, "%s, footer %s" % [rect, foot])
		_check_inside(card, id)
		if not card.has_focus():
			_check_under(card, id)
			var tall: float = card.preview.size.y
			_t.check("%s: the picture has its full height" % id, is_equal_approx(tall, ClassCard.PREVIEW_H), str(tall))


# One card with more to say than it has room for: all the pictures give way, and the closed cards follow.
func _check_levelled() -> void:
	var cards: Array = _game.screens.class_cards()
	cards[0].fantasy_label().custom_minimum_size.y = 150.0
	_game.flow.show_title()
	await _settle(0.5)
	_game.flow.open_class_select()
	await _settle(0.8)
	for card: Button in _game.screens.class_cards():
		var id := "levelled, %s" % card.def.id
		var tall: float = card.preview.size.y
		_t.check("%s: the picture gave way" % id, tall < ClassCard.PREVIEW_H - 1.0, str(tall))
		if not card.has_focus():
			_check_under(card, id)
