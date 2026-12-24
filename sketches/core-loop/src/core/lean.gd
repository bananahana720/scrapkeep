extends RefCounted

# Something on a foot that a ball runs into: it leans over the way it was pushed, shakes, and stands straight again.
# Its node turns about its own zero, which has to be the foot. It stops no ball, and never pushes one.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const FULL_SPEED := 24.0
const NUDGE_SPEED := 1.0
const RATE := 15.0
const REST := 2.3
# The ball has to leave by this much before it can touch it again.
const LEAVE_M := 1.0
const CALM_SHARE := 0.25

var _node: Node3D
var _home: Basis
var _most := 0.0
var _axis := Vector3.RIGHT
var _x := 0.0
var _v := 0.0
var _touching := true


# most: how far it leans at full speed, in radians.
func _init(node: Node3D, most: float) -> void:
	_node = node
	_home = node.basis
	_most = most


# How hard the ball ran into it in this tick, from 0 to 1. Once for each time it comes: 0 while it stays, and 0 for one
# that stands there. `off` is the ball seen from the foot.
func touched(off: Vector3, velocity: Vector3, reach: float, high: float) -> float:
	var flat := Vector2(off.x, off.z).length()
	if flat > reach + LEAVE_M or absf(off.y) > high + LEAVE_M:
		_touching = false
	elif not _touching and flat <= reach and absf(off.y) <= high:
		var speed := Vector2(velocity.x, velocity.z).length()
		if speed >= NUDGE_SPEED:
			_touching = true
			return clampf(speed / FULL_SPEED, 0.1, 1.0)
	return 0.0


func knock(push: Vector3, share: float) -> void:
	var way := Vector3(push.x, 0.0, push.z)
	if way.length() < 0.01:
		return
	if absf(_x) < 0.02 * _most:
		_axis = Vector3.UP.cross(way.normalized())
	_v = clampf(_v + _most * RATE * share, 0.0, _most * RATE)


# The exact swing of a spring that comes to rest, the same at any frame rate.
func step(delta: float) -> void:
	if still():
		return
	var w := sqrt(RATE * RATE - REST * REST)
	var fade := exp(-REST * delta)
	var c := cos(w * delta)
	var s := sin(w * delta)
	var next := fade * (_x * c + (_v + REST * _x) / w * s)
	_v = fade * (_v * c - (REST * _v + RATE * RATE * _x) / w * s)
	_x = next
	if absf(_x) < 0.003 * _most and absf(_v) < 0.02 * _most * RATE:
		rest()
		return
	_node.basis = Basis(_axis, _x * (CALM_SHARE if MotionPrefs.reduced_motion else 1.0)) * _home


func rest() -> void:
	_x = 0.0
	_v = 0.0
	_node.basis = _home


func still() -> bool:
	return _x == 0.0 and _v == 0.0
