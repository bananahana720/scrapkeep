extends RefCounted

# The gate leaf on its rope. It is no wall: a ball that rolls into it keeps its way and its speed, and the
# leaf swings out before it, the wider the faster the ball was, and back again. It tells once for each pass
# that it was hit; until it hangs quietly again and the ball is clear of it, it can only swing.

const TIP := Vector3(0.0, 3.1, -6.9)
const HANGS := Vector3(0.0, -2.22, -6.9)
const LOWEST := -2.35
const SIZE := Vector3(2.54, 2.42, 0.34)
const LEAST_MPS := 2.0
# How far it swings, in radians: this, and so much for each m/s. No further, or it would swing into the mast.
const SWINGS := 0.25
const SWINGS_PER_MPS := 0.032
const WIDEST := 0.95
# It goes up as fast as the ball rolls, slower toward the end, and falls back like a weight on a rope.
const SLOWS_TO := 0.25
const PULL := 9.0
const DAMP := 1.8
const QUIET := 0.3
const CLEAR_M := 4.0
# A ball that was placed somewhere else did not roll there.
const PLACED_M := 3.0

var out := 0.0

var _way := Vector3.ZERO
var _turns := 0.0
var _up_to := 0.0
var _drives := 0.0
var _quiet := true
var _ball_was := Vector3.INF


# One tick: `at` is where the machine stands and looks, `lift` how far the leaf is pulled up. True when the ball
# has just rolled into it.
func step(delta: float, at: Transform3D, factor: float, lift: float, ball: Vector3, velocity: Vector3, ball_radius: float, meets: bool) -> bool:
	_swing(delta, factor)
	var from := _ball_was
	_ball_was = ball
	var where := pose(at, factor, lift)
	var gap := ball - where.origin
	if not _quiet:
		_quiet = out < QUIET and Vector2(gap.x, gap.z).length() > CLEAR_M * factor
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if not meets or not _quiet or flat.length() < LEAST_MPS or not from.is_finite() or from.distance_to(ball) > PLACED_M:
		return false
	var room := AABB(-SIZE * factor * 0.5, SIZE * factor).grow(ball_radius)
	var into := where.affine_inverse()
	if not room.has_point(into * ball) and not room.intersects_segment(into * from, into * ball):
		return false
	_quiet = false
	_way = flat.normalized()
	_drives = flat.length()
	_up_to = minf(WIDEST, SWINGS + SWINGS_PER_MPS * _drives)
	return true


func way() -> Vector3:
	return _way


# Where the leaf is, in the world.
func pose(at: Transform3D, factor: float, lift: float) -> Transform3D:
	var turn := at.basis.orthonormalized() * Basis(turned(at))
	return Transform3D(turn, at * (TIP * factor) + turn * ((hangs(lift) - TIP) * factor))


# Its turn about the tip of the jib, as the machine sees it.
func turned(at: Transform3D) -> Quaternion:
	if is_zero_approx(out) or _way == Vector3.ZERO:
		return Quaternion.IDENTITY
	var way_in := at.basis.orthonormalized().inverse() * _way
	return Quaternion(Vector3.DOWN.cross(way_in).normalized(), out)


static func hangs(lift: float) -> Vector3:
	return Vector3(0.0, maxf(LOWEST, HANGS.y + lift), HANGS.z)


func _swing(delta: float, factor: float) -> void:
	if _drives > 0.0:
		var rope := (TIP.y - HANGS.y) * factor
		_turns = _drives / rope * maxf(SLOWS_TO, cos(clampf(out / _up_to, 0.0, 1.0) * PI * 0.5))
		out += _turns * delta
		if out < _up_to:
			return
		out = _up_to
		_turns = 0.0
		_drives = 0.0
		return
	_turns += (-out * PULL - _turns * DAMP) * delta
	out += _turns * delta
	if absf(out) < 0.002 and absf(_turns) < 0.01:
		out = 0.0
		_turns = 0.0
