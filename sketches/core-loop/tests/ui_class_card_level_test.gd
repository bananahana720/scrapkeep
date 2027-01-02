# PLANT --plant-missing-card -> [a first pick gives the playable pilot a full column]
extends SceneTree

const Game := preload("res://src/game.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const T := preload("res://tests/support/t.gd")

# The pilot cards level their wrapped text one frame after they are built. Opened from this
# script's _process, the frame signal that levels them comes before the containers' first sort,
# the order a key press takes in the game on a frame with no physics tick. A wrapped line then
# measured one letter wide, the row pinned that height, and every card's fantasy line and key
# rows fell off the card's floor. Two ways in: a first Start, whose prologue hides the row until
# it ends, and a plain open. For each, L1: every card's column fits its card. L2: the fantasy
# line keeps a two-line height. L3: every move of the chosen card ends inside it. L4: nothing stands over
# the cards, and the cards and the key hints row stack in that order without touching, all on the
# screen with a margin under the key row.

const LINE_MAX := 90.0
const SETTLE := 30
const WAYS := ["prologue", "open"]
const EDGE := 8.0

var _t := T.new("ui_class_card_level_test")
var _game
var _way := -1
var _frame := 0
var _step := 0
var _mark := 0


func _initialize() -> void:
	_next_way()


func _next_way() -> void:
	if _game != null:
		_game.free()
		_game = null
	_way += 1
	if _way >= WAYS.size():
		quit(_t.verdict())
		return
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_frame = 0
	_step = 0


func _process(_delta: float) -> bool:
	if _game == null or _game.flow == null:
		return false
	_frame += 1
	match _step:
		0:
			if _frame > 8:
				_game.screens.prologue_enabled = WAYS[_way] == "prologue"
				if WAYS[_way] == "prologue":
					_game.flow.press_start()
				else:
					_game.flow.open_class_select()
				_mark = _frame
				_step = 1
		1:
			if _frame - _mark == 4:
				if WAYS[_way] == "prologue":
					_t.check("prologue: a first Start shows it beside the cards", _game.screens.prologue_showing(), "")
					var next: Button = _game.screens.button_for("prologue_next")
					_t.check("prologue: the note and pilot controls are visible together",
						next != null and next.is_visible_in_tree() and _game.screens.class_cards()[0].is_visible_in_tree(), "next %s" % (next != null))
					_game.screens.end_prologue()
				_mark = _frame
				_step = 2
		2:
			if _frame - _mark == SETTLE:
				_check(WAYS[_way])
				_next_way()
	return false


func _check(way: String) -> void:
	var cards: Array = _game.screens.class_cards()
	_t.check("%s: the pilot cards are built" % way, cards.size() >= 3, "%d cards" % cards.size())
	var first: ClassCard = cards[0]
	var starter: Rect2 = first.get_global_rect()
	var waiting := cards.slice(2 if T.plant_active("--plant-missing-card") else 1)
	var previous := Vector2(-INF, -INF)
	var ordered := true
	var clear := true
	for card in waiting:
		var bounds: Rect2 = card.get_global_rect()
		ordered = ordered and (bounds.position.y > previous.y or (bounds.position.y == previous.y and bounds.position.x > previous.x))
		previous = bounds.position
		clear = clear and card.locked and bounds.position.x >= starter.end.x and bounds.end.y <= starter.end.y
		clear = clear and not _clue(card).intersects(card.preview.get_global_rect())
		for other in waiting:
			clear = clear and (other == card or not bounds.intersects(other.get_global_rect()))
	_t.check("%s: a first pick gives the playable pilot a full column and reads across the rows" % way,
		ordered and clear and not cards[0].locked and not first.move_rows().is_empty() and waiting.size() == ClassDef.all().filter(func(def): return def.body_ready).size() - 1
			and waiting.all(func(c): return c.size.y * 2.0 <= starter.size.y), str(starter))
	var spill := 0.0
	var tallest := 0.0
	var inside := true
	var worst := ""
	for card: ClassCard in cards:
		spill = maxf(spill, card.overflow())
		tallest = maxf(tallest, card.fantasy_label().size.y)
		var floor_y: float = card.get_global_rect().end.y + 0.5
		for cell in card.move_rows().filter(func(_row: Control) -> bool: return card.is_open()):
			if cell.get_global_rect().end.y > floor_y:
				inside = false
				worst = "%s cell ends at %.1f, card floor %.1f" % [card.def.get("id"), cell.get_global_rect().end.y, floor_y]
	_t.check("%s: L1 every card's column fits its card" % way, is_zero_approx(spill), "overflow %.1f px" % spill)
	_t.check("%s: L2 the fantasy line keeps a two-line height" % way, tallest > 0.0 and tallest <= LINE_MAX, "tallest %.1f px" % tallest)
	_t.check("%s: L3 every move of the chosen card ends inside it" % way, inside and not cards.is_empty(), worst)
	var screens = _game.screens
	var keys: Rect2 = screens._footer.get_global_rect()
	var top := INF
	var bottom := 0.0
	for card in cards:
		top = minf(top, card.get_global_rect().position.y)
		bottom = maxf(bottom, card.get_global_rect().end.y)
	var floor_y: float = screens._screen().y - EDGE
	var stacked: bool = not screens._body.visible and screens._footer.visible and not screens._title.visible and top >= 0.0
	stacked = stacked and bottom <= keys.position.y and keys.end.y <= floor_y
	_t.check("%s: L4 the cards and the key hints stack on the screen with nothing over them" % way, stacked and not cards.is_empty(),
		"cards %.0f-%.0f, keys %.0f-%.0f, floor %.0f" % [top, bottom,
			keys.position.y, keys.end.y, floor_y])


# The plate with the clue on a locked card.
func _clue(card: Node) -> Rect2:
	var clue := card.find_child("Clue", true, false) as Label
	return clue.get_global_rect() if clue.visible else Rect2()
