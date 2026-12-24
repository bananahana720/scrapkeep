extends Control

# The name of the one piece the ball is heading for, at any rack. It stands on the beam. Close up the beam leaves the
# picture, and then the name hangs under the price lights, never on them. The ball comes first: where the name would lie
# on it, the name goes. Beside a gate's name it moves along the beam until the two are apart.

const Palette := preload("res://src/core/palette.gd")
const Icons := preload("res://src/ui/icons.gd")
const Makers := preload("res://src/ui/makers.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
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
# The receipt stays this long after a buy, and the stamp is down after the first part of it.
const PAID := "PAID"
const PAID_S := 0.85
const STAMP_S := 0.09
const TAG_H := 34.0
const TAG_PAD := 14.0
const STAMP_PX := 30

var racks: Node3D:
	set(value):
		racks = value
		if racks != null and racks.has_signal("bought") and not racks.bought.is_connected(_on_bought):
			racks.bought.connect(_on_bought)
var playing := Callable()
var ball_box := Callable()
var plate: WorldPrompt
var _named := []
var _effect := ""
var _under := false
var _off := false
# How far the name has moved along the beam; INF while no place there is free.
var _aside := 0.0
var _price := 0
var _covered := true
var _paid := INF
var _hung: Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(ScreenCards.CHOICE)
	plate = WorldPrompt.new()
	plate.owner_placed = true
	plate.detail_shown = true
	plate.visible = false
	plate.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	add_child(plate)
	plate.ledger = Makers.pages != ""
	if plate.ledger:
		_hung = Control.new()
		_hung.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hung.draw.connect(_draw_hung)
		plate.add_child(_hung)


func _on_bought(row: Dictionary) -> void:
	if _hung != null and plate.visible and _named == [row["kind"], row["id"]]:
		# The ball itself says what it got; only the stamped tag stays.
		_paid = 0.0
		plate.self_modulate.a = 0.0
		_hung.queue_redraw()


# The price on a brass tag at the plate's end, clear of the price lights, and over it the stamp once it is paid.
func _draw_hung() -> void:
	if _price > 0:
		var digits := str(_price)
		var font := Makers.poster_face()
		var tag := _tag_box()
		var left := tag.position.x + TAG_PAD
		var shine := 1.08 if _covered else 0.84
		Makers.draw(_hung, "tag", tag, Color(shine, shine, shine))
		_hung.draw_texture_rect(Icons.texture("res_scrap"), Rect2(left, tag.get_center().y - 10.0, 20.0, 20.0), false, Makers.PRINT)
		Makers.print_words(_hung, font, Vector2(left + 26.0, Makers.baseline(font, Makers.WORDS, tag.get_center().y)), digits, Makers.WORDS, Makers.PRINT)
	if _paid < PAID_S:
		var down := 1.0 if UiTokens.reduced_motion else clampf(_paid / STAMP_S, 0.0, 1.0)
		var press := lerpf(1.8, 1.0, down * down)
		var font := Makers.poster_face()
		var ink := Color(Makers.STAMP_PAINT, 0.96 * down)
		var wide := font.get_string_size(PAID, HORIZONTAL_ALIGNMENT_LEFT, -1, STAMP_PX).x
		_hung.draw_set_transform(_tag_box().get_center(), -0.12, Vector2.ONE * press)
		var frame := Rect2(-wide * 0.5 - 13.0, -23.0, wide + 26.0, 46.0)
		_hung.draw_rect(frame, Color(Makers.PRINT, 0.82 * down))
		_hung.draw_rect(frame.grow(-4.0), ink, false, 3.0)
		_hung.draw_string(font, Vector2(-wide * 0.5, Makers.baseline(font, STAMP_PX, 0.0)), PAID, HORIZONTAL_ALIGNMENT_LEFT, -1, STAMP_PX, ink)
		_hung.draw_set_transform(Vector2.ZERO)


func _tag_box() -> Rect2:
	var wide := Makers.poster_face().get_string_size(str(_price), HORIZONTAL_ALIGNMENT_LEFT, -1, Makers.WORDS).x + 26.0 + TAG_PAD * 2.0
	return Rect2(plate.size.x + 14.0, (plate.size.y - TAG_H) * 0.5, wide, TAG_H)


func _process(delta: float) -> void:
	if _paid < PAID_S:
		_paid += delta
		_hung.queue_redraw()
		if _paid < PAID_S:
			plate.visible = (not playing.is_valid() or playing.call()) and not (ball_box.is_valid() and on_ball(rect_kept(), ball_box.call(), _off))
			return
		plate.self_modulate.a = 1.0
	var what: Dictionary = racks.ahead() if racks != null and (not playing.is_valid() or playing.call()) else {}
	var cam := get_viewport().get_camera_3d()
	if what.is_empty() or cam == null or cam.is_position_behind(what["top"]):
		plate.visible = false
		_named = []
		_off = false
		_aside = 0.0
		return
	var named := [what["row"]["kind"], what["row"]["id"]]
	if named != _named:
		_named = named
		var words := RackWords.of(what["row"])
		_effect = words["effect"]
		plate.set_parts(words["name"], _effect)
		plate.set_mark(words["mark"])
	# On one line with the price: a fourth line would hang so low that the ball hides the sign where the player decides.
	var says := "%s\n%s" % [_effect, FREE if what["price"] <= 0 else WorldPrompt.price_line(what["price"], what["purse"], what["rise"])]
	if says != plate.parts()["detail"]:
		plate.set_parts(plate.parts()["title"], says)
	plate.set_key("interact" if what["key"] else "")
	if _hung != null and (_price != what.get("price", 0) or _covered != what.get("covered", true)):
		_price = what.get("price", 0)
		_covered = what.get("covered", true)
		_hung.queue_redraw()
	var view := get_viewport().get_visible_rect().size
	var space := Rect2(0.0, ScreenRegions.rect("top", view).end.y, view.x, 0.0)
	space.end.y = ScreenRegions.rect("bottom", view).position.y
	var spot := stand(cam.unproject_position(what["top"]), cam.unproject_position(what["low"]), plate.shown_extent(), space, _under)
	_under = spot["under"]
	_aside = aside(spot["rect"], _other_names(), space, _aside)
	if is_inf(_aside):
		plate.visible = false
		return
	spot["rect"].position.x += _aside
	plate.position = (spot["rect"] as Rect2).position.round()
	plate.size = spot["rect"].size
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


# Whether the plate says a name now. After a buy only its stamped price tag still hangs there.
func speaks() -> bool:
	return plate.visible and plate.self_modulate.a > 0.0


func rect_kept() -> Rect2:
	return Rect2(plate.position, plate.size)


func rect() -> Rect2:
	if not plate.visible:
		return Rect2()
	var tag := _tag_box()
	return rect_kept().merge(Rect2(plate.position + tag.position, tag.size)) if _hung != null and _price > 0 else rect_kept()


func keep_clear_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if plate.visible:
		out.append(rect())
	return out
