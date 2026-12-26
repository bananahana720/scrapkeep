extends Control

const FieldTools := preload("res://src/core/field_tools.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const Palette := preload("res://src/core/palette.gd")
const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")


const SHOW_SECONDS := 1.2
# A piece hit off a rack is seen before it is named: the word waits this long, and goes with the rest.
const SHAPE_FIRST_S := 0.2
const EFFECT_ROW := 22.0
const NAME_WORDS := 2
const FONT := UiTokens.BODY
const FADE := 0.25
# What is named here is on the ball already. Amber would call it a goal.
const INK := Palette.ARC
const LIFT := Vector2(0.0, -28.0)
# Under the row of beads at one side of the ball and the gear at the other, however long the name.
const DROP := Vector2(0.0, 60.0)
const SIDE := 34.0
const AVOID_GAP := 4.0

# The name of `part_id` has stood its whole time. A name taken down early says nothing.
signal said(part_id: String)

var avoid := Rect2()
var beside_tool := false

# A piece just hit off a rack: it waits for no card.
var bought := false
# The card of a gate, named while the water carries the ball: it hangs under the ball, off the way ahead.
var under := false
var effect := ""

var text := ""
var left := 0.0
var _id := ""
var _at := Vector2.ZERO
var _mark: Texture2D
var _pieces: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


static func name_of(part_id: String) -> String:
	if FieldTools.ROWS.has(part_id):
		return FieldTools.ROWS[part_id].name
	var named := Parts.display_name(part_id) if Parts.def(part_id) != null else String(Parts.token(part_id).get("name", "Spare part"))
	var words: PackedStringArray = named.split(" ", false)
	return " ".join(words.slice(0, NAME_WORDS))


func show_bought(words: Dictionary) -> void:
	clear()
	bought = true
	text = words["name"]
	effect = words["effect"]
	_mark = words["mark"]
	left = SHOW_SECONDS
	visible = true
	queue_redraw()


func show_taken(title: String, mark: Texture2D) -> void:
	show_bought({"name": " ".join(title.split(" ", false).slice(0, NAME_WORDS)), "effect": "", "mark": mark})
	under = true


func show_part(part_id: String) -> void:
	clear()
	_id = part_id
	text = name_of(part_id)
	_mark = EquipmentMarks.for_id(part_id)
	_pieces = Synergies.evolution_pair(part_id).map(EquipmentMarks.for_id)
	if _mark == null or _pieces.has(null):
		_pieces.clear()
	left = SHOW_SECONDS
	visible = true
	queue_redraw()


func step(delta: float) -> void:
	if left <= 0.0:
		return
	left = maxf(0.0, left - delta)
	if left == 0.0:
		var id := _id
		clear()
		if id != "":
			said.emit(id)
	else:
		queue_redraw()


func clear() -> void:
	left = 0.0
	_id = ""
	text = ""
	effect = ""
	bought = false
	under = false
	_mark = null
	_pieces.clear()
	beside_tool = false
	visible = false


# `ball_edge` is the ball's top on the screen, or its bottom for a name that hangs under it.
func follow(ball_edge: Vector2) -> void:
	var at := (ball_edge + (DROP if under else LIFT)).round()
	if not under and _box(at).intersects(avoid):
		at.y = floorf(avoid.position.y - _box(at).size.y * 0.5 - AVOID_GAP)
	if at != _at:
		_at = at
		queue_redraw()


func rect() -> Rect2:
	return _box(_at) if speaks() else Rect2()


# Where the last name stood, whether or not it is up.
func last_rect() -> Rect2:
	return _box(_at)


func recipe_marks() -> Array:
	return _pieces + [_mark] if visible and speaks() and _mark != null else []


func _box(at: Vector2) -> Rect2:
	var extent := Vector2(UiDraw.width(text, FONT) + 20.0, 40.0)
	if _pieces.size() == 2:
		extent += Vector2(160, 14)
	elif _mark != null:
		extent.x += SIDE + 4.0
	if effect != "":
		extent = Vector2(maxf(extent.x, UiDraw.width(effect, FONT) + 20.0), extent.y + EFFECT_ROW)
	return Rect2(at - extent * 0.5, extent)


func speaks() -> bool:
	return left > 0.0 and not (bought and left > SHOW_SECONDS - SHAPE_FIRST_S)


func drawn_words() -> PackedStringArray:
	if not speaks():
		return PackedStringArray()
	return PackedStringArray([text]) if effect == "" else PackedStringArray([text, effect])


func word_colors() -> Array[Color]:
	if not speaks():
		return []
	var c := INK
	var alpha := clampf(left / FADE, 0.0, 1.0)
	return [Color(c, 1.0) if alpha >= 0.99 else Color.BLACK.lerp(c, alpha)]


func _draw() -> void:
	if not speaks():
		return
	var color := INK
	# Plate, sign and letters with their dark edge go together.
	self_modulate.a = clampf(left / FADE, 0.0, 1.0)
	var plate := rect()
	UiDraw.pill(self, plate, UiDraw.OUTLINE, color, color.a)
	var x := plate.position.x + 10.0
	var y := _at.y
	if effect != "":
		y -= EFFECT_ROW * 0.5
		UiDraw.text(self, x, y + 20.0 + EFFECT_ROW * 0.4, effect, FONT, Color(Palette.LEDGER_CREAM, color.a))
	if _pieces.size() == 2:
		var pop := 0.0 if UiTokens.reduced_motion else sin(clampf((SHOW_SECONDS - left) / 0.22, 0.0, 1.0) * PI)
		EquipmentMarks.draw_pair(self, Vector2(x, _at.y), _pieces, _mark, color, pop)
		x += 160.0
	elif _mark != null:
		draw_texture_rect(_mark, Rect2(x - 4.0, y - SIDE * 0.5, SIDE, SIDE), false, Color(Color.WHITE, color.a))
		x += SIDE + 4.0
	UiDraw.text(self, x, y, text, FONT, color)
