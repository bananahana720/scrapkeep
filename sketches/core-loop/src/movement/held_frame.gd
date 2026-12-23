extends RefCounted
# The frame the held keys are read in, once something has turned it from the view's, as a bore does.
# While the ball is carried the keys keep that turn against the view. Let loose with a key still held,
# the frame stays where it lies in the world. A view turned towards it takes up the difference, and at
# none the view has the keys again without anyone noticing. Letting go gives them back at once. A view
# turned clearly away gives them back over a moment. None of it turns the camera or the ball.

const BLEND_S := 0.3
# Turned this much further from the frame than it stood when let loose is turned away from it.
const AWAY := PI / 4.0
# This near, the two frames are one.
const MET := PI / 60.0

# The angle from the view to the keys. It never jumps at a half turn, so it has a side.
var _turn := 0.0
# The same frame in the world, once let loose.
var _world: Variant = null
var _loose_at := 0.0
var _back := -1.0
# What the keys already stood turned when the ball was taken, and how far it has been carried round.
var _base := 0.0
var _bore := 0.0
var _carried := false


func clear() -> void:
	_turn = 0.0
	_world = null
	_back = -1.0
	_carried = false


# `carried` is the angle the ball's travel has been turned by what carries it, or null where nothing does.
func step(view: Basis, carried: Variant, held: bool, delta: float) -> Basis:
	if carried != null:
		if not _carried:
			_base = wrapf(_turn, -PI, PI)
			_bore = 0.0
			_carried = true
			_world = null
			_back = -1.0
		_bore += wrapf(float(carried) - _bore, -PI, PI)
		_turn = _base + _bore
		return view if _turn == 0.0 else Basis(Vector3.UP, _turn) * view
	_carried = false
	if _turn == 0.0:
		return view
	if not held:
		clear()
		return view
	if _back < 0.0:
		if _world == null:
			_world = Basis(Vector3.UP, _turn) * view
			_loose_at = absf(wrapf(_turn, -PI, PI))
		var lies: Basis = _world
		var was := wrapf(_turn, -PI, PI)
		var now := wrapf(Vector2(view.z.x, -view.z.z).angle_to(Vector2(lies.z.x, -lies.z.z)), -PI, PI)
		_turn += wrapf(now - _turn, -PI, PI)
		if absf(now) < MET or (signf(now) != signf(was) and absf(was) < PI / 2.0 and absf(now) < PI / 2.0):
			clear()
			return view
		if absf(now) <= _loose_at + AWAY:
			return lies
		_back = 0.0
	_back += delta
	if _back >= BLEND_S:
		clear()
		return view
	return Basis(Vector3.UP, _turn * (1.0 - _back / BLEND_S)) * view
