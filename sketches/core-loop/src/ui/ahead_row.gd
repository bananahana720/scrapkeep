extends HBoxContainer

@warning_ignore_start("return_value_discarded")

# Under each card to choose from the two upgrades it leads to (core/tree_ahead.gd), so that a pilot can be planned.

const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const THEN := "Then"
const OR := "or"
# A turn of the craft comes first and decides which two.
const TWO_OF := "Then two of"

var said: Array[String] = []


func _init(gap: float) -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", int(gap))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


# One pair for each card, as wide as the card. The row is away when no card leads on.
func tell(pairs: Array, wide: Array) -> void:
	for child in get_children():
		child.free()
	said.clear()
	visible = pairs.any(func(pair: Array) -> bool: return not pair.is_empty())
	if not visible:
		return
	for i: int in pairs.size():
		var under := HBoxContainer.new()
		var width: float = wide[i]
		under.alignment = BoxContainer.ALIGNMENT_CENTER
		under.custom_minimum_size.x = width
		under.add_theme_constant_override("separation", UiTokens.GAP_S)
		under.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(under)
		var words := PackedStringArray()
		for n: int in (pairs[i] as Array).size():
			var link := THEN if n == 0 and pairs[i].size() <= 2 else TWO_OF if n == 0 else OR if pairs[i].size() <= 2 else ""
			if link != "":
				under.add_child(_label(link, UiTokens.quiet(Palette.SAND)))
				words.append(link)
			var name := str(pairs[i][n]["name"]) + ("," if pairs[i].size() > 2 and n < pairs[i].size() - 1 else "")
			under.add_child(_label(name, Palette.LEDGER_CREAM))
			words.append(name)
		said.append(" ".join(words))


static func _label(words: String, tint: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_override("font", UiFonts.bold())
	label.add_theme_font_size_override("font_size", UiTokens.BODY)
	label.add_theme_color_override("font_color", tint)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
