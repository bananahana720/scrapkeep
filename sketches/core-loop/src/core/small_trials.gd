extends RefCounted

# Four small rules on trial, each behind its own switch. All are off unless somebody names them: --small=roll,part or
# --small=all. Off, the game is as it was.
# roll: the ball is heard rolling on the ground, louder and higher with its speed.
# part: a part the player chose flashes once when it first works, as a found one does.
# ride: the readouts of play step aside while the ball flies out of a finished park.
# jump: a jump early in the push after a landing or at a roll's start keeps the push, once. The next landing takes it back.

const FLAG := "--small="
const NAMES := ["roll", "part", "ride", "jump"]

# The bed of the ball on a bare floor (weather_audio.gd), its speeds from silent to full, the way there, and its pitch.
const ROLL_BED := "hall_roll_bed"
const ROLL_MPS := Vector2(2.0, 28.0)
const ROLL_EASE_S := 0.12
const ROLL_PITCH := Vector2(0.75, 1.3)

static var roll := false
static var part := false
static var ride := false
static var jump := false
# What this start named.
static var asked: Array[String] = []


# Reads the names after the flag. Returns those nobody knows.
static func ask(words: String) -> Array[String]:
	asked.clear()
	var unknown: Array[String] = []
	for word in words.split(",", false):
		if word == "all":
			asked.assign(NAMES)
		elif word in NAMES:
			asked.append(word)
		else:
			unknown.append(word)
	turn(true)
	return unknown


# Everything that was named, on or off.
static func turn(on: bool) -> void:
	roll = on and "roll" in asked
	part = on and "part" in asked
	ride = on and "ride" in asked
	jump = on and "jump" in asked


static func any_on() -> bool:
	return roll or part or ride or jump


# How much of the rolling is heard at this speed, 0 to 1.
static func roll_share(speed: float) -> float:
	return clampf(inverse_lerp(ROLL_MPS.x, ROLL_MPS.y, speed), 0.0, 1.0)


static func reset_for_tests() -> void:
	roll = false
	part = false
	ride = false
	jump = false
	asked.clear()
