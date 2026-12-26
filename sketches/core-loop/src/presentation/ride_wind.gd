extends CanvasLayer

# Thin streaks of wind that run out along the edge of the picture while the ride home has the ball. The faster the ball,
# the more of them. They are drawn on the picture and not in the world, so none can come near the lens.
# The middle, where the way is, stays free. With reduced motion there are none.

const HomeRide := preload("res://src/world/home_ride.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const WIND := preload("res://src/presentation/ride_wind.gdshader")

# Metres a second at which the first one shows, and at which all of them do.
const FROM_MPS := 35.0
const FULL_MPS := 85.0
const COMES_S := 0.5
# So large it lies in a corner until then, so that its shader is made before the ride.
const ASLEEP := Vector2(2.0, 2.0)

var _ride: HomeRide
var _pane := ColorRect.new()
var _paint := ShaderMaterial.new()
var _blows := 0.0
var _ran := 0.0


func _init(ride: HomeRide) -> void:
	_ride = ride
	name = "RideWind"
	# Under every sign and gauge.
	layer = 0
	_paint.shader = WIND
	_pane.material = _paint
	_pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pane.size = ASLEEP
	add_child(_pane)


func _process(delta: float) -> void:
	step(_ride.speed() if _ride.under_way() else 0.0, delta)


func step(mps: float, delta: float) -> void:
	var wants := 0.0 if MotionPrefs.reduced_motion else clampf(inverse_lerp(FROM_MPS, FULL_MPS, mps), 0.0, 1.0)
	_blows = move_toward(_blows, wants, delta / COMES_S)
	if MotionPrefs.reduced_motion:
		_blows = 0.0
	_pane.size = get_viewport().get_visible_rect().size if _blows > 0.0 else ASLEEP
	if _blows > 0.0:
		_ran += delta * lerpf(0.7, 1.5, _blows)
		_paint.set_shader_parameter(&"ran", _ran)
	_paint.set_shader_parameter(&"blows", _blows)


# How much wind there is, 0 to 1.
func blows() -> float:
	return _blows
