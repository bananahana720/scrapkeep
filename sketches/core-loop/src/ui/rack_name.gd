extends Control

# The name of the one piece the ball is heading for, at any rack. It stands on the beam. Close up the beam leaves the
# picture, and then the name hangs under the price lights, never on them. The ball comes first: where the name would lie
# on it, the name goes. Beside a gate's name it moves along the beam until the two are apart.

const Palette := preload("res://src/core/palette.gd")
const RackWords := preload("res://src/ui/rack_words.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")

const FREE := "Free"
const GAP := 8.0
# This much more room than it needs before a name goes back up onto the beam.
const BACK_PX := 32.0
# It goes this near the ball, and comes back with this much room.
const OFF_BALL_PX := 6.0
const BACK_BALL_PX := 30.0
# This share of its own width a name moves along the beam for another name. Farther off it would hang at the wrong piece,
# so it goes, and comes back once it needs to move no farther than ASIDE_BACK.
const ASIDE := 0.6
const ASIDE_BACK := 0.45

var racks: Node3D
var playing := Callable()
var ball_box := Callable()
var plate: WorldPrompt
var _named := []
var _effect := ""
var _under := false
var _off := false
# How far the name has moved along the beam; INF while no place there is free.
var _aside := 0.0
var _lies := Rect2()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(ScreenCards.CHOICE)
	plate = WorldPrompt.new()
	plate.owner_placed = true
	plate.detail_shown = true
	plate.ledger = true
	plate.visible = false
	plate.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	add_child(plate)


func _process(_delta: float) -> void:
	var what: Dictionary = racks.ahead() if racks != null and (not playing.is_valid() or playing.call()) else {}
	var cam := get_viewport().get_camera_3d()
	if what.is_empty() or cam == null or cam.is_position_behind(what["top"]):
		plate.visible = false
		_named = []
		_off = false
		_aside = 0.0
		return
	var ware: RackWords.Ware = what["ware"]
	var named := [ware.kind, ware.id]
	if named != _named:
		_named = named
		var words := RackWords.of(ware)
		_effect = words["effect"]
		plate.set_parts(words["name"], _effect)
		plate.set_mark(words["mark"])
	# On one line with the price: a fourth line would hang so low that the ball hides the sign where the player decides.
	var says := "%s\n%s" % [_effect, FREE if what["price"] <= 0 else WorldPrompt.price_line(what["price"], what["purse"], what["rise"])]
	if says != plate.parts()["detail"]:
		plate.set_parts(plate.parts()["title"], says)
	plate.set_key("interact" if what["key"] else "")
	var view := get_viewport().get_visible_rect().size
	var space := Rect2(0.0, ScreenRegions.rect("top", view).end.y, view.x, 0.0)
	space.end.y = ScreenRegions.rect("bottom", view).position.y
	var spot := stand(cam.unproject_position(what["top"]), cam.unproject_position(what["low"]), plate.shown_extent() + WorldPrompt.LEDGER_ROOM, space, _under)
	_under = spot["under"]
	_aside = aside(spot["rect"], _other_names(), space, _aside)
	if is_inf(_aside):
		plate.visible = false
		return
	spot["rect"].position.x += _aside
	_lies = Rect2((spot["rect"] as Rect2).position.round(), spot["rect"].size)
	plate.position = _lies.position + WorldPrompt.LEDGER_CORNER
	plate.size = _lies.size - WorldPrompt.LEDGER_ROOM
	_off = ball_box.is_valid() and on_ball(spot["rect"], ball_box.call(), _off)
	plate.visible = not _off and space.has_point(Vector2(clampf(spot["rect"].get_center().x, 0.0, view.x - 1.0), spot["rect"].get_center().y))


# On the beam while there is room above it, else from `low` down.
static func stand(top: Vector2, low: Vector2, extent: Vector2, space: Rect2, was_under: bool) -> Dictionary:
	var y := top.y - GAP - extent.y
	var under := y < space.position.y + (BACK_PX if was_under else 0.0)
	if under:
		y = low.y + GAP
	var x := clampf(top.x - extent.x * 0.5, space.position.x, maxf(space.position.x, space.end.x - extent.x))
	return {"under": under, "rect": Rect2(Vector2(x, y), extent)}


func _other_names() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for node in get_tree().get_nodes_in_group(ScreenCards.CHOICE):
		if node != self:
			out.append_array(node.keep_clear_rects())
	return out


# How far to the side `rect` is clear of the names in `others`: the shorter way, and never across to the other side while
# the side it went to before still has room.
static func aside(rect: Rect2, others: Array[Rect2], space: Rect2, was: float) -> float:
	var tall := GAP if was == 0.0 else GAP + BACK_PX
	var near := others.filter(func(other: Rect2) -> bool: return rect.position.y < other.end.y + tall and other.position.y < rect.end.y + tall)
	var ways: Array[float] = [0.0]
	for other: Rect2 in near:
		ways.append_array([other.position.x - GAP - rect.end.x, other.end.x + GAP - rect.position.x])
	var most := rect.size.x * (ASIDE_BACK if is_inf(was) else ASIDE)
	var best := INF
	var cost := INF
	for way in ways:
		var left := rect.position.x + way
		var free := near.all(func(other: Rect2) -> bool: return left + rect.size.x <= other.position.x - GAP + 0.1 or left >= other.end.x + GAP - 0.1)
		var inside := way == 0.0 or left >= space.position.x and left + rect.size.x <= space.end.x
		var turns := not is_inf(was) and way * was < 0.0
		var price := absf(way) + (most if turns else 0.0)
		if free and inside and absf(way) <= most and price < cost:
			best = way
			cost = price
	return best


static func on_ball(name_rect: Rect2, ball: Rect2, was: bool) -> bool:
	return ball.has_area() and name_rect.intersects(ball.grow(BACK_BALL_PX if was else OFF_BALL_PX))


# All that is drawn: the words and the plate they lie on.
func rect() -> Rect2:
	return _lies if plate.visible else Rect2()


func keep_clear_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if plate.visible:
		out.append(rect())
	return out
