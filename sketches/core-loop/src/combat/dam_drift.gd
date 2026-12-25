extends RefCounted

# A timber the river threw over the gate beside the one that opens next. It lies at the foot of that gate from the first
# lamp on, and the wave drives it down the yard. So the way in carries, and what hurts comes down beside it.
const Count := preload("res://src/combat/dam_count.gd")
const HALF_M := 8.0
const DEEP_M := 2.0
const HIGH_M := 3.5
const MPS := 34.0
# Metres from the Warden's home, along the yard.
const FROM := 14.0
const TO := -96.0

var lies := false
# Metres across, from the Warden's home to its middle.
var across := 0.0
var along := FROM
var _was := FROM


# Beside the gate that opens next, on the side of the ball. A gate in the middle has a neighbour on both sides.
static func beside(lane: int, ball_across: float) -> int:
	if lane != 0:
		return 0
	return -1 if ball_across < 0.0 else 1


func step(count: Count, ball_across: float, dt: float) -> void:
	_was = along
	if not lies:
		if count.phase == 2 and count.counting():
			lies = true
			across = beside(count.lane, ball_across) * Count.PITCH
			along = FROM
			_was = FROM
		return
	if along < FROM or count.time >= Count.COUNT:
		along -= MPS * dt
		lies = along > TO


# How much of its time has run, from the first lamp until it is down the yard, 0 to 1.
func runs_in(count: Count) -> float:
	var way := (FROM - TO) / MPS
	return (minf(count.time, Count.COUNT) if along >= FROM else Count.COUNT + (FROM - along) / MPS) / (Count.COUNT + way)


# `at` counts from the Warden's home, with its height over the ground.
func meets(at: Vector3) -> bool:
	return lies and along < FROM and absf(at.x - across) < HALF_M and at.y < HIGH_M and at.z > along - DEEP_M and at.z < _was + DEEP_M


func breaks() -> void:
	lies = false
