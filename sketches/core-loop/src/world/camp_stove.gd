extends Node3D

# Moss's stove by the road, left a moment ago: when a ball comes its door swings out, a lid clinks, and then
# the door hangs still again. Nobody is ever seen there. Everything counts in metres of the stove's own model.

# The door was thrown open: where a lid clinks.
signal swung(at: Vector3)

const FlashGuard := preload("res://src/core/flash_guard.gd")

const COMES_M := 12.0
# The door swings again only for a ball that has been this far away.
const GONE_M := 40.0
# The door on its hinge, in radians from shut: where it hangs, how fast it swings back and forth and comes to
# rest, how hard it is thrown open, how it springs back off the frame, and how far it goes at all.
const HANGS := 0.5
const RATE := 2.7
const REST := 0.62
const THROWN := 3.4
const REBOUND := 0.35
const WIDEST := 1.9
# How much of the fire's light on the ground gets past the door where it hangs.
const GLOW := 1.5

var _door: Node3D
var _glows: Array[Decal]
var _open := HANGS
var _speed := 0.0
var _waits := true


func setup(door: Node3D, glows: Array[Decal]) -> void:
	name = "CampStove"
	_door = door
	_glows = glows
	rest()


# As a ball finds it on coming home.
func rest() -> void:
	_waits = true
	_open = HANGS
	_speed = 0.0
	_pose(0.0, false)


# `far` is how many metres the ball is away.
func step(delta: float, clock: float, far: float, motion: bool) -> void:
	if far > GONE_M:
		_waits = true
	elif far < COMES_M and _waits:
		_waits = false
		_speed = THROWN if motion else 0.0
		swung.emit(_door.global_position)
	if motion:
		_speed += ((HANGS - _open) * RATE * RATE - _speed * 2.0 * REST) * delta
		_open = minf(_open + _speed * delta, WIDEST)
		if _open < 0.0:
			_open = 0.0
			_speed = absf(_speed) * REBOUND
	else:
		_open = HANGS
		_speed = 0.0
	_pose(clock, motion)


# How far the door stands open, in radians.
func ajar() -> float:
	return _open


func _pose(clock: float, motion: bool) -> void:
	_door.basis = Basis(Vector3.UP, -_open)
	var flare := 0.10 * sin(clock * 9.7) + 0.07 * sin(clock * 15.1 + 1.0) if motion else 0.0
	var energy := GLOW * (0.35 + 0.65 * sin(minf(_open, PI * 0.5)) / sin(HANGS))
	for glow in _glows:
		glow.emission_energy = FlashGuard.spike(energy, energy * (1.0 + flare))
