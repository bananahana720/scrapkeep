extends CenterContainer

# The music credit under a music page's note. It holds its row even when empty, so the page
# does not jump as focus moves between credited and uncredited tracks. The address is written
# out in full for keys and pads; a pointer can also click it open.

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")

const ROW_H := 28.0

var link: LinkButton


func _init() -> void:
	name = "MusicCredit"
	custom_minimum_size = Vector2(0.0, ROW_H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	link = LinkButton.new()
	link.name = "CreditLink"
	link.focus_mode = Control.FOCUS_NONE
	link.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	link.add_theme_font_override("font", UiFonts.bold())
	link.add_theme_font_size_override("font_size", UiTokens.BODY)
	link.add_theme_color_override("font_color", UiTokens.TEXT)
	link.add_theme_color_override("font_hover_color", Palette.AMBER)
	link.add_theme_color_override("font_pressed_color", Palette.AMBER)
	link.visible = false
	add_child(link)


# words replaces the usual "Made with" line where the page credits more than one track.
func show_credit(credit: Dictionary, words := "") -> void:
	link.text = "" if credit.is_empty() else (words if words != "" else MusicCredit.line(credit))
	link.uri = String(credit.get("link", ""))
	link.accessibility_name = link.text
	link.visible = link.text != ""


func shown() -> String:
	return link.text if link.visible else ""
