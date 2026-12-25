extends Control

const Parts := preload("res://src/build/parts.gd")
const Crest := preload("res://src/ui/crest_ceremony.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const PENNANT := preload("res://assets/ui/crest_pennant.svg")
const INK := Crest.INK
const CLOTH := Vector2(420, 340)
const TRAVEL := 0.4
const SETTLE := 0.48
const REVEAL_DELAY := 0.23

var _slot: Slot
var _elapsed := 0.0
var trophy: String


# The seal is drawn over the page, not in the row, so it has to hear when the page above pushes the row down.
class Slot extends Control:
	signal moved

	func _init() -> void:
		set_notify_transform(true)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED:
			moved.emit()


func _init(award: String) -> void:
	trophy = award
	name = "VictorySeal"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func pin(row: HBoxContainer, travel: bool) -> void:
	_slot = Slot.new()
	_slot.name = "SealSlot"
	_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot.custom_minimum_size = Vector2(400, 240)
	row.add_child(_slot)
	_slot.item_rect_changed.connect(queue_redraw)
	_slot.moved.connect(queue_redraw)
	_slot.visibility_changed.connect(_sync_visibility)
	_elapsed = 0.0 if travel else TRAVEL + SETTLE
	set_process(travel)


func reserves(child: Control) -> bool:
	return _slot == child


func _sync_visibility() -> void:
	visible = _slot.is_visible_in_tree()


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_elapsed += delta
	queue_redraw()
	if _elapsed >= TRAVEL + SETTLE:
		set_process(false)


static func placement(screen: Vector2, space: Rect2, elapsed: float) -> Rect2:
	var fit := minf(space.size.x / CLOTH.x, space.size.y / CLOTH.y)
	var centre := space.get_center() - Vector2.DOWN * 54.0 * fit
	var target := Rect2(centre - Crest.SPAN * 0.21 * fit, Crest.SPAN * 0.42 * fit)
	var start := Crest.dock(screen)
	var travel := smoothstep(0.0, TRAVEL, elapsed)
	return Rect2(start.position.lerp(target.position, travel), start.size.lerp(target.size, travel))


func _draw() -> void:
	if _slot == null:
		draw_texture_rect(Crest.GLOW, Rect2(size * Vector2(-0.2, 0.47), size * Vector2(1.4, 0.7)), false, Color(Crest.INK, 0.96))
		Crest.seal(self, Crest.dock(size), -1.0, trophy)
		return
	var space := _slot.get_global_rect()
	var fit := minf(space.size.x / CLOTH.x, space.size.y / CLOTH.y)
	if fit <= 0.0:
		return
	var show := smoothstep(0.16, TRAVEL, _elapsed)
	var at := space.get_center() + Vector2.DOWN * (1.0 - show) * 34.0 * fit
	draw_texture_rect(PENNANT, Rect2(at - CLOTH * fit * 0.5, CLOTH * fit), false, Color(Color.WHITE, show))
	var words := Parts.display_name(trophy).to_upper()
	var label := at + Vector2(-140, 69) * fit
	draw_string(UiFonts.face(UiTokens.Hand.KEEPER), label, words, HORIZONTAL_ALIGNMENT_CENTER, 280 * fit,
		maxi(UiTokens.CAPTION, roundi(24 * fit)), Color(Crest.IVORY, show))
	Crest.seal(self, placement(size, space, _elapsed), _elapsed - TRAVEL, trophy)
