extends Control

const Keycap := preload("res://src/ui/keycap.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")


const KEY_H := float(UiTokens.GAP_XL)
const BAR := Vector2(180.0, 10.0)
const GAP := float(UiTokens.GAP_M)

var fraction := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()
	size = custom_minimum_size


func set_fraction(value: float) -> void:
	if is_equal_approx(value, fraction):
		return
	fraction = value
	_fit()
	queue_redraw()


func _fit() -> void:
	custom_minimum_size = Vector2(Keycap.size_of(_glyph(), KEY_H).x + GAP + BAR.x, KEY_H)


func drawn_words() -> PackedStringArray:
	return Keycap.words(_glyph()) if fraction > 0.0 else PackedStringArray()


func word_colors() -> Array[Color]:
	return [UiTokens.ACCENT] if fraction > 0.0 else []


func _draw() -> void:
	if fraction <= 0.0:
		return
	var glyph := _glyph()
	var cap_w := Keycap.size_of(glyph, KEY_H).x
	var left := (size.x - custom_minimum_size.x) * 0.5
	var plate := Rect2(Vector2(left - float(UiTokens.GAP_M), -float(UiTokens.GAP_S)),
		Vector2(custom_minimum_size.x + float(UiTokens.GAP_XL), size.y + float(UiTokens.GAP_L)))
	UiDraw.hand_plate(self, plate, UiTokens.Hand.FLEET)
	Keycap.draw(self, Vector2(left + cap_w * 0.5, size.y * 0.5), glyph, UiTokens.ACCENT, KEY_H)
	UiDraw.bar(self, Rect2(Vector2(left + cap_w + GAP, (size.y - BAR.y) * 0.5), BAR), fraction, UiTokens.ACCENT)


func _glyph() -> String:
	return Glyphs.of_action("cl_retry", "key_r")
