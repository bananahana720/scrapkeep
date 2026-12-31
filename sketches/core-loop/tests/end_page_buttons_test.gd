extends SceneTree
# guards: src/ui/screens.gd _run_ledger _fit_comic _end_on_a_line

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Parts := preload("res://src/build/parts.gd")
const T := preload("res://tests/support/t.gd")

# The page after a run keeps every button whole inside the picture, with no part, one part and twenty
# parts of the longest names, with the comic page and without it. A won run's page also keeps 24 px
# clear under its buttons on a 720 high window, and its comic page stays tall enough for its captions.
# An unlock card that comes up on a won page lies in the corner, over neither the comic page nor a
# button. A wide screen of any size scales the same 1600 x 900 page; all three common sizes are set all the
# same.

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const HELD := [0, 1, 20]
# Canvas units on the 900 high page: 24 px of a 720 high window.
const WON_FOOT := 30.0
# Under this the comic page drops its longest captions.
const COMIC_CAPTIONS := 390.0

var _t := T.new("end_page_buttons_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _longest_parts(count: int) -> Array:
	var ids: Array = Parts.ids()
	ids.sort_custom(func(a, b): return String(Parts.def(a).display_name).length() > String(Parts.def(b).display_name).length())
	return ids.slice(0, count)


# The buttons the page shows that are not whole on the screen, or closer to its foot than asked.
func _cut_off(screens, foot := 0.0) -> Array:
	var room: Rect2 = screens.get_viewport().get_visible_rect()
	var out := []
	var shown := 0
	for button: Button in screens.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree():
			continue
		shown += 1
		var rect := button.get_global_rect()
		if not room.grow(0.5).encloses(rect) or rect.end.y > room.size.y - foot + 0.5:
			out.append("%s %.0f to %.0f of %.0f" % [button.text, rect.position.y, rect.end.y, room.size.y])
	if shown == 0:
		out.append("no button shown")
	return out


func _page(won: bool, held: int, size: Vector2i, supper: bool) -> void:
	_game.flow.new_run()
	await _frames(4)
	for id in _longest_parts(held):
		_game.run.parts.append(id)
	_game.flow.end_run_summary(won)
	if supper:
		_game.flow.supper_due = true
		_game.events.flow_changed.emit("summary")
	await _frames(20)
	var screens = _game.screens
	var name := "%s, %d parts, %dx%d" % ["supper" if supper else ("won" if won else "lost"), held, size.x, size.y]
	var comic: Control = screens.comic_page()
	var foot := WON_FOOT if won else 0.0
	var cut := _cut_off(screens, foot)
	if comic != null and won:
		_t.check("%s: the comic page keeps its captions" % name, comic.size.y >= COMIC_CAPTIONS, "%.0f high" % comic.size.y)
	_t.check("%s, %s: every button is whole on the screen" % [name, "with the comic page" if comic != null else "no comic page came"],
		cut.is_empty(), str(cut))
	if won and held == 20 and comic != null:
		await _card_keeps_clear(screens, name)
	if comic != null:
		comic.visible = false
		await _frames(6)
		cut = _cut_off(screens, foot)
		_t.check("%s, without the comic page: every button is whole on the screen" % name, cut.is_empty(), str(cut))


func _card_keeps_clear(screens, name: String) -> void:
	_game.events.achievement_earned.emit("first_win")
	var card: Control = _game.hud.card_nodes()["unlock note"]
	for i in 1200:
		if card.is_visible_in_tree() and card.modulate.a > 0.9:
			break
		await process_frame
	await _frames(30)
	if not _t.check("%s: an unlock card comes up on the page" % name, card.is_visible_in_tree(), ""):
		return
	var rect := card.get_global_rect()
	var under := []
	if rect.intersects(screens.comic_page().get_global_rect()):
		under.append("the comic page %s" % screens.comic_page().get_global_rect())
	for button: Button in screens.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and rect.intersects(button.get_global_rect()):
			under.append(button.text)
	_t.check("%s: the unlock card covers neither the comic page nor a button" % name, under.is_empty(), "card %s over %s" % [rect, under])


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	await _frames(3)
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _frames(10)
	for size: Vector2i in SIZES:
		root.size = size
		for won in [true, false]:
			for held in HELD:
				await _page(won, held, size, false)
		for held in HELD:
			await _page(true, held, size, true)
	quit(_t.verdict())
