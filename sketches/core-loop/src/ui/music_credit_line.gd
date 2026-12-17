extends CenterContainer

# The music credit under a music page's note. It holds its row even when empty, so the page
# does not jump as focus moves between credited and uncredited tracks. The credit is a link a
# pointer, the keys or a pad can press, and its address is written out in full as well.

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")

# The floor for anything a player can press (menu_size_test).
const ROW_H := 44.0

var link: CreditLink


func _init() -> void:
	name = "MusicCredit"
	custom_minimum_size = Vector2(0.0, ROW_H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	link = CreditLink.new()
	add_child(link)


# words replaces the usual "Made with" line where the page credits more than one track.
func show_credit(credit: Dictionary, words := "") -> void:
	link.text = "" if credit.is_empty() else (words if words != "" else MusicCredit.line(credit))
	link.uri = String(credit.get("link", ""))
	link.accessibility_name = link.text
	link.visible = link.text != ""


func shown() -> String:
	return link.text if link.visible else ""


func focused() -> bool:
	return link.has_focus()


# The pressable credit: underlined like a link, with the game's focus ring, and opened with a
# click, Enter or the pad's confirm. It is a licence line, not teaching text, so WordBudget counts
# its words on their own against WordBudget.LICENCE_CAP, apart from the page's own cap.
class CreditLink extends Button:
	var uri := ""
	var opener := func(address: String) -> void: OS.shell_open(address)

	func _init() -> void:
		name = "CreditLink"
		flat = true
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2(ROW_H, ROW_H)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_font_override("font", UiFonts.bold())
		add_theme_font_size_override("font_size", UiTokens.BODY)
		for state in ["font_color", "font_focus_color"]:
			add_theme_color_override(state, UiTokens.TEXT)
		for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(state, Palette.AMBER)
		var bare := StyleBoxEmpty.new()
		bare.content_margin_left = UiTokens.GAP_S
		bare.content_margin_right = UiTokens.GAP_S
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			add_theme_stylebox_override(state, bare)
		add_theme_stylebox_override("focus", UiTokens.focus_ring(UiTokens.GAP_S))
		visible = false

	func licence_words() -> String:
		return text

	func _pressed() -> void:
		if uri != "":
			opener.call(uri)

	func _draw() -> void:
		var font := get_theme_font("font")
		var px := get_theme_font_size("font_size")
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var baseline := (size.y - font.get_height(px)) * 0.5 + font.get_ascent(px)
		var y := baseline + font.get_underline_position(px)
		var ink := get_theme_color("font_hover_color" if is_hovered() else "font_color")
		draw_line(Vector2((size.x - width) * 0.5, y), Vector2((size.x + width) * 0.5, y), ink, maxf(1.0, font.get_underline_thickness(px)))
