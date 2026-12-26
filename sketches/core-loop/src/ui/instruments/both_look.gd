extends Control

# The ball carries the hull and the one tool of the moment, the dash in the corner holds the whole set and sleeps until
# something changes.

const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const DashLook := preload("res://src/ui/instruments/dash_look.gd")
const BallLook := preload("res://src/ui/instruments/ball_look.gd")

var _dash := DashLook.new()
var _ball := BallLook.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dash.answers = false
	for look: Control in [_dash, _ball]:
		add_child(look)
		look.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func seat(ring: Callable, red_at: Callable) -> void:
	_ball.seat(ring, red_at)


func take_off() -> void:
	_ball.take_off()


func key_drift() -> float:
	return _ball.key_drift()


func key_there() -> Dictionary:
	return _ball.key_there()


func rects() -> Array[Rect2]:
	return _dash.rects()


func tools_rect() -> Rect2:
	return _dash.tools_rect()


# How clearly the dash stands there while the ball rolls behind it. In a set piece the tools are put away.
func fade(there: float, put_away: bool) -> void:
	_dash.modulate.a = there
	_dash.put_away = put_away
	_ball.put_away = put_away


# The ball first, that is where the player looks. The dash follows with show_rest(), a frame later.
func show_reading(reading: Reading, delta: float) -> void:
	_ball.show_reading(reading, delta)


func show_rest(reading: Reading, delta: float) -> void:
	_dash.show_reading(reading, delta)


func alone(reading: Reading, up: float) -> void:
	_ball.take_off()
	_dash.alone(reading, up)


func swing(reading: Reading, delta: float) -> void:
	_dash.swing(reading, delta)
	_ball.swing(reading, delta)
