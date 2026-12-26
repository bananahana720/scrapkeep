extends ScrollContainer

# A list the stick and the arrow keys can read: while it holds focus, up and down turn it a window at a time,
# always to the top of a line. At either end the press goes on and moves the focus.

const UiTokens := preload("res://src/ui/ui_tokens.gd")


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	draw_focus_border = true
	# The ring stands outside the list, so holding focus moves no line.
	var ring := UiTokens.focus_ring(0.0)
	ring.set_content_margin_all(0.0)
	add_theme_stylebox_override("focus", ring)


func _gui_input(event: InputEvent) -> void:
	for pair in [["ui_up", -1], ["ui_down", 1]]:
		if event.is_action_pressed(pair[0], true) and _turn(pair[1]):
			accept_event()


func _turn(way: int) -> bool:
	var was := scroll_vertical
	var want := was + way * size.y
	var tops := lines(get_child(0)).keys()
	tops.sort()
	if way > 0:
		tops = tops.filter(func(top): return top > was and top <= want + 1.0)
		scroll_vertical = int(tops.back() if not tops.is_empty() else want)
	else:
		tops = tops.filter(func(top): return top >= want - 1.0)
		scroll_vertical = int(tops.front() if not tops.is_empty() and want > 0.0 else 0.0)
	return scroll_vertical != was


# The height that ends under the last line of `column` that fits into `window` whole.
static func whole_lines(column: Control, window: float) -> float:
	var end := 0.0
	for bottom: float in lines(column).values():
		if bottom <= window:
			end = maxf(end, bottom)
	return end


# Every line's top and bottom. The pieces of a flow container stand in lines of their own.
static func lines(column: Control) -> Dictionary:
	var out := {}
	for part: Control in column.get_children():
		var pieces: Array = part.get_children() if part is HFlowContainer else [part]
		for piece: Control in pieces:
			var top: float = piece.position.y + (part.position.y if part is HFlowContainer else 0.0)
			out[top] = maxf(out.get(top, 0.0), top + piece.size.y)
	return out
