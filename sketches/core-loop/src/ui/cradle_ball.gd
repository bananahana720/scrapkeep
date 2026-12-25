extends RefCounted

# The player's ball in its cradle in the title's still picture, put together from the cut-outs of
# tools/title_ball_bake.gd. The player can rock it and make it hop while a first start waits. It never leaves the cradle.

const SHEET_PATH := "res://assets/ui/title/ball.webp"
const FACTS_PATH := "res://assets/ui/title/ball.json"
# How near the ball is, as in near.png.
const NEAR := 0.45
# Metres along the rails and across them, to where the chocks stop it.
const REACH_M := Vector2(0.34, 0.12)
const PUSH := Vector2(5.2, 2.6)
const RATE := Vector2(4.6, 6.4)
const REST := Vector2(0.9, 1.6)
const BOUNCE := 0.42
# From this speed on a chock or the ground rings, in metres a second.
const RINGS := 0.35
const HOP := 2.5
const FALLS := 9.8
const LENS_M := 6.64
# The pod hangs level in the shell and gives a little when the ball is pushed.
const POD_LEANS := 0.022
const POD_MOST := 0.09
const POD_FOLLOWS := 7.0
const LOOK_FADE_S := 0.14
const LOOKS_IDLE: Array[String] = ["lens", "string", "gate", "lens", "left", "lamp"]
const IDLE_S := [2.4, 5.2]
# Nobody touches it: the pilot shifts in the seat now and then.
const SHIFTS_S := [6.0, 11.0]
const SHIFT := 0.42

# Where the ball is, in metres: along the rails, across them, over them.
var at := Vector3.ZERO

var _speed := Vector3.ZERO
var _sheet: Texture2D
var _facts := {}
var _lean := 0.0
var _look := "lens"
var _was := "lens"
var _look_t := 1.0
var _held := 0.0
var _shifts := 4.0
var _turn := 0
var _rng := RandomNumberGenerator.new()


func setup(sheet: Texture2D) -> void:
	_sheet = sheet
	_facts = JSON.parse_string(FileAccess.get_file_as_string(FACTS_PATH))
	_rng.seed = 7


# Moves the ball by one frame. `push` is along the rails and away from the player, from -1 to 1. Returns how hard
# something was struck, 0 for nothing.
func step(delta: float, push: Vector2, hop: bool) -> float:
	var rang := 0.0
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 1.0 / 120.0)
		left -= dt
		rang = maxf(rang, _step(dt, push, hop))
		hop = false
	_step_look(delta, push)
	return rang


func _step(dt: float, push: Vector2, hop: bool) -> float:
	var rang := 0.0
	var before := _speed.x
	if hop and at.z <= 0.0:
		_speed.z = HOP
	for axis in 2:
		var pull: float = push[axis] * PUSH[axis] if at.z <= 0.0 else 0.0
		var home: float = at[axis] * RATE[axis] * RATE[axis] if at.z <= 0.0 else 0.0
		_speed[axis] += (pull - home - 2.0 * REST[axis] * _speed[axis]) * dt
		at[axis] += _speed[axis] * dt
		if absf(at[axis]) > REACH_M[axis]:
			at[axis] = signf(at[axis]) * REACH_M[axis]
			if _speed[axis] * at[axis] > 0.0:
				rang = maxf(rang, absf(_speed[axis]))
				_speed[axis] *= -BOUNCE
	if at.z > 0.0 or _speed.z > 0.0:
		_speed.z -= FALLS * dt
		at.z += _speed.z * dt
		if at.z <= 0.0:
			at.z = 0.0
			rang = maxf(rang, -_speed.z)
			_speed.z = -_speed.z * 0.28 if _speed.z < -1.0 else 0.0
	var wants := clampf(-(_speed.x - before) / dt * POD_LEANS, -POD_MOST, POD_MOST)
	_lean = lerpf(_lean, wants, 1.0 - exp(-POD_FOLLOWS * dt))
	return rang if rang > RINGS else 0.0


# Nobody holds a key: a small push from inside, now and then. Returns it for step().
func fidget(delta: float) -> Vector2:
	_shifts -= delta
	if _shifts < 0.0:
		_shifts = _rng.randf_range(SHIFTS_S[0], SHIFTS_S[1])
	return Vector2(SHIFT if int(_shifts * 10.0) % 2 == 0 else SHIFT * 0.6, 0.0) if _shifts < 0.4 else Vector2.ZERO


# The pilot turns to what moves: where the ball goes, the lamps it shook, else round the yard.
func glance(look: String, seconds: float) -> void:
	_held = seconds
	_set_look(look)


func looks_at() -> String:
	return _look


func _step_look(delta: float, push: Vector2) -> void:
	_look_t = minf(1.0, _look_t + delta / LOOK_FADE_S)
	_held -= delta
	if absf(push.x) > 0.5:
		glance("right" if push.x > 0.0 else "left", 0.5)
	elif _held <= 0.0:
		_turn += 1
		glance(LOOKS_IDLE[_turn % LOOKS_IDLE.size()], _rng.randf_range(IDLE_S[0], IDLE_S[1]))


func _set_look(look: String) -> void:
	if look == _look or not _facts.cuts.has("look_" + look):
		return
	_was = _look
	_look = look
	_look_t = 0.0


# `onto` turns points of the picture into points of `canvas`. `moved` is how far this part of the picture stands aside.
func draw(canvas: CanvasItem, onto: Transform2D, moved: Vector2) -> void:
	var middle := Vector2(_facts.middle[0], _facts.middle[1]) + moved
	var along := Vector2(_facts.along[0], _facts.along[1])
	var deep := Vector2(_facts.deep[0], _facts.deep[1])
	var up := Vector2(_facts.up[0], _facts.up[1])
	var ball := middle + along * at.x + deep * at.y + up * at.z
	var large := 1.0 - at.y / LENS_M
	var foot := middle + along * at.x + deep * at.y
	_cut(canvas, onto, "shadow", foot, 0.0, 1.0 + at.z * 0.3, clampf(1.0 - at.z * 1.4, 0.25, 1.0))
	# The shell rolls on the rails. Between two pictures the last bit of the turn is a turn of the picture.
	var turn := at.x / 0.98
	var step_no := clampi(roundi(turn / float(_facts.turn_step)), -int(_facts.turns), int(_facts.turns))
	_cut(canvas, onto, "shell%d" % (step_no + int(_facts.turns)), ball, turn - step_no * float(_facts.turn_step), large, 1.0)
	_cut(canvas, onto, "pod", ball, _lean, large, 1.0)
	if _look_t < 1.0:
		_cut(canvas, onto, "look_" + _was, ball, _lean, large, 1.0)
	_cut(canvas, onto, "look_" + _look, ball, _lean, large, _look_t)
	_cut(canvas, onto, "cradle", middle, 0.0, 1.0, 1.0)


func _cut(canvas: CanvasItem, onto: Transform2D, label: String, middle: Vector2, turn: float, large: float, alpha: float) -> void:
	var row: Array = _facts.cuts[label]
	canvas.draw_set_transform_matrix(onto * Transform2D(turn, Vector2.ONE * large, 0.0, middle))
	canvas.draw_texture_rect_region(_sheet, Rect2(row[4], row[5], row[2], row[3]), Rect2(row[0], row[1], row[2], row[3]), Color(1.0, 1.0, 1.0, alpha))
