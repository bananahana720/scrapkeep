extends MeshInstance3D

# Drawn over a part that a guard wears, seen from afar: a thin line lights the part's outline, then runs round
# the half it belongs to as an open, broken line. Only the lock on the ball ever closes that one.
# It comes at most LOOPS times for one sighting and not again until the guard was out of view for FORGET_S.
# It never starts while the ball is in a turn, nor in a fight, and only one shows at a time. With reduced motion it stands still,
# once, for as long as the loops would have taken.

const PairShapes := preload("res://src/build/pair_shapes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const Line := preload("res://assets/shaders/pair_loop.gdshader")

const LOOPS := 3
const FORGET_S := 10.0
const SHOW_FROM_M := 150.0
const HIDE_PAST_M := 165.0
# Nearer than this the hook's own mark takes over.
const HIDE_WITHIN_M := 40.0
const SHOW_BEYOND_M := 46.0
const LOOK_S := 0.25
const TURN_RATE := 0.35
const ROLLING_MPS := 2.0
const FIRST_S := 0.4
const SECOND_S := 0.8
const HOLD_S := 1.5
const FADE_S := 0.3
const LOOP_S := FIRST_S + SECOND_S + HOLD_S + FADE_S
const GAP_S := 1.0
const SHOWING := &"pair_loop_showing"
const CULL_M := 12.0

var _shown := 0
var _left := 0.0
var _gap := 0.0
var _still := false
var _look_in := 0.0
var _seen := false
var _unseen := 0.0
var _in_reach := false
var _heading := Vector2.ZERO
var _turning := true
var _paint := ShaderMaterial.new()


# As a child of the part's view, whose origin is the middle of `side`.
func trace(outline: String, side: int) -> void:
	name = "PairLoop"
	mesh = PairShapes.open_line(outline, side)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = CULL_M
	_paint.shader = Line
	_paint.render_priority = 1
	_paint.set_shader_parameter("wide", mesh.get_aabb().size.x)
	_paint.set_shader_parameter("pale", Palette.LEDGER_CREAM)
	material_override = _paint
	visible = false


# Every tick. `away` is from the ball to the guard, `velocity` the ball's. `in_view` is asked four times a second.
func follow(delta: float, away: float, velocity: Vector3, held_back: bool, in_view: Callable) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in += LOOK_S
		_seen = away < HIDE_PAST_M and in_view.call()
		_note_turn(Vector2(velocity.x, velocity.z))
	_in_reach = away < (HIDE_PAST_M if _in_reach else SHOW_FROM_M) and away > (HIDE_WITHIN_M if _in_reach else SHOW_BEYOND_M)
	_unseen = 0.0 if _seen and away < HIDE_PAST_M else _unseen + delta
	if _unseen >= FORGET_S:
		_shown = 0
	if not _seen or not _in_reach or held_back:
		_stop()
	elif showing():
		_left -= delta
		if _left <= 0.0:
			_stop()
		else:
			_draw_line()
	else:
		_gap -= delta
		if _shown < LOOPS and _gap <= 0.0 and not _turning and get_tree().get_nodes_in_group(SHOWING).is_empty():
			_start()


# For good, and another line may start in the same tick.
func end() -> void:
	_stop()
	queue_free()


func showing() -> bool:
	return visible


func _note_turn(now: Vector2) -> void:
	if now.length() < ROLLING_MPS:
		_turning = false
		_heading = Vector2.ZERO
		return
	_turning = _heading == Vector2.ZERO or absf(_heading.angle_to(now)) > TURN_RATE * LOOK_S
	_heading = now


func _start() -> void:
	_still = MotionPrefs.reduced_motion
	_shown = LOOPS if _still else _shown + 1
	_left = LOOP_S * LOOPS if _still else LOOP_S
	visible = true
	add_to_group(SHOWING)
	_draw_line()


func _stop() -> void:
	if not showing():
		return
	visible = false
	remove_from_group(SHOWING)
	_gap = GAP_S


func _draw_line() -> void:
	var spent := LOOP_S - _left
	var run := minf(spent / FIRST_S, 1.0) + clampf((spent - FIRST_S) / SECOND_S, 0.0, 1.0)
	_paint.set_shader_parameter("run", 2.0 if _still else run)
	_paint.set_shader_parameter("strength", 1.0 if _still else minf(_left / FADE_S, 1.0))
