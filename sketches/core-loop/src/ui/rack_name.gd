extends Control

# The name of the one piece the ball is heading for, at any rack. It stands on the beam. Close up the beam leaves the
# picture, and then the name hangs under the price lights, never on them. The ball comes first: where the name would lie
# on it, the name goes.

const Palette := preload("res://src/core/palette.gd")
const RackWords := preload("res://src/ui/rack_words.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")

const FREE := "Free"
const SPEECH_GROUP := "speech_keep_clear"
const GAP := 8.0
# This much more room than it needs before a name goes back up onto the beam.
const BACK_PX := 32.0
# It goes this near the ball, and comes back with this much room.
const OFF_BALL_PX := 6.0
const BACK_BALL_PX := 30.0

var racks: Node3D
var playing := Callable()
var ball_box := Callable()
var plate: WorldPrompt
var _named := []
var _effect := ""
var _under := false
var _off := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(SPEECH_GROUP)
	plate = WorldPrompt.new()
	plate.owner_placed = true
	plate.detail_shown = true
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
		return
	var named := [what["row"]["kind"], what["row"]["id"]]
	if named != _named:
		_named = named
		var words := RackWords.of(what["row"])
		_effect = words["effect"]
		plate.set_parts(words["name"], _effect)
		plate.set_mark(words["mark"])
	var says := "%s\n%s" % [_effect, FREE if what["price"] <= 0 else WorldPrompt.price_line(what["price"], what["purse"])]
	if what["back"]:
		says = WorldPrompt.back_line(what["price"], what["unused"])
		if what["old"] != "":
			says = "%s comes back\n%s" % [RackWords.name_of(what["old"]), says]
	if says != plate.parts()["detail"]:
		plate.set_parts(plate.parts()["title"], says)
	plate.set_key("interact" if what["key"] else "")
	var view := get_viewport().get_visible_rect().size
	var space := Rect2(0.0, ScreenRegions.rect("top", view).end.y, view.x, 0.0)
	space.end.y = ScreenRegions.rect("bottom", view).position.y
	var spot := stand(cam.unproject_position(what["top"]), cam.unproject_position(what["low"]), plate.shown_extent(), space, _under)
	_under = spot["under"]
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


static func on_ball(name_rect: Rect2, ball: Rect2, was: bool) -> bool:
	return ball.has_area() and name_rect.intersects(ball.grow(BACK_BALL_PX if was else OFF_BALL_PX))


# The player sees this piece named, with the key on its sign. With too few cogs the sign has no key, and the name is enough.
func offers(row: Dictionary, with_key := true) -> bool:
	return plate.is_visible_in_tree() and (plate.keycap != "" or not with_key) and _named == [row["kind"], row["id"]]


func rect() -> Rect2:
	return Rect2(plate.position, plate.size) if plate.visible else Rect2()


func keep_clear_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if plate.visible:
		out.append(rect())
	return out
