extends ScrollContainer

# A list the stick and the arrow keys can read: while it holds focus, up and down turn it a window at a time,
# always to the top of a line. At either end the press goes on and moves the focus.
# It cuts off what it draws outside itself, so its owner shows the focus on the plate around it.

# A stick sends an event for every small move: one tilt turns the list once, until the stick is let go.
var _tilted := 0


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The tilt that brought the focus here is spent.
	focus_entered.connect(func(): _tilted = int(signf(Input.get_axis("ui_up", "ui_down"))))


func _gui_input(event: InputEvent) -> void:
	var stick := event is InputEventJoypadMotion
	for pair in [["ui_up", -1], ["ui_down", 1]]:
		if event.is_action_pressed(pair[0], true):
			var spent: bool = stick and _tilted == pair[1]
			_tilted = pair[1] if stick else 0
			if spent or _turn(pair[1]):
				accept_event()
		elif stick and _tilted == pair[1] and event.is_action(pair[0]):
			_tilted = 0


func _turn(way: int) -> bool:
	var was := scroll_vertical
	var want := was + way * size.y
	var tops := lines(get_child(0)).keys()
	tops.sort()
	if way > 0:
		tops = tops.filter(func(top): return top > was and top <= want + 1.0)
		scroll_vertical = int(tops.back() if not tops.is_empty() else want)
	else:
		# None between here and there: a line taller than the window, which is left a window at a time.
		tops = tops.filter(func(top): return top >= want - 1.0 and top < was)
		scroll_vertical = int(maxf(want, 0.0) if tops.is_empty() or want < 0.0 else tops.front())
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
