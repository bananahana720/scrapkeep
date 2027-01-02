extends RefCounted
## How a shot goes through the pilot: the hands take it, the chest follows the hands, the head follows the chest.
## x leans back, y turns to the left, z tips to the left, all in radians.

const Weapons := preload("res://src/combat/weapons.gd")
const Spring := preload("res://src/core/spring.gd")

# push: how far the hands go back at the peak, in degrees; below 0 the pilot throws himself forward with it.
# turn and tip go to the other side with every shot. stiffness and damping say how soon the hands are home again.
const ROWS := {
	Weapons.FORKED_LEAD: {"push": 5.5, "turn": 2.0, "tip": 0.0, "stiffness": 210.0, "damping": 18.0},
	Weapons.RAPID_LASER: {"push": 3.0, "turn": 0.0, "tip": 2.2, "stiffness": 480.0, "damping": 27.0},
	Weapons.ARC_CASTER: {"push": 6.5, "turn": 1.5, "tip": 2.5, "stiffness": 125.0, "damping": 12.0},
	Weapons.PYLON_TURRET: {"push": 6.0, "turn": 4.0, "tip": 2.5, "stiffness": 260.0, "damping": 23.0},
	Weapons.STICKY_CHARGE: {"push": -7.0, "turn": 5.0, "tip": 0.0, "stiffness": 95.0, "damping": 14.0},
	Weapons.CLAW_SWEEP: {"push": -4.5, "turn": 8.0, "tip": 3.0, "stiffness": 140.0, "damping": 17.0},
	Weapons.LEDGER_READER: {"push": -8.0, "turn": 0.0, "tip": 0.0, "stiffness": 300.0, "damping": 22.0},
	Weapons.CANNON_LANE: {"push": 11.0, "turn": 0.0, "tip": 2.0, "stiffness": 75.0, "damping": 13.0},
}
const PLAIN := {"push": 4.0, "turn": 0.0, "tip": 0.0, "stiffness": 165.0, "damping": 16.0}
const POWER := 1.4
const POWER_KINDS := ["charged", "overcharge", "hot", "rail", "barrage", "beat_3", "audit_close", "phase_snap", "short_circuit", "snap_airburst"]
# A shot on top of the last one finds less room, so constant fire swings about one place and never climbs.
const LEFT_OF_ROOM := 0.12
# The chest and the head hang on the part before them.
const CHEST := Vector2(420.0, 30.0)
const HEAD := Vector2(260.0, 21.0)

var hands := Vector3.ZERO
var chest := Vector3.ZERO
var head := Vector3.ZERO

var _hands_speed := Vector3.ZERO
var _chest_speed := Vector3.ZERO
var _head_speed := Vector3.ZERO
var _home := Vector2(float(PLAIN["stiffness"]), float(PLAIN["damping"]))
var _side := 1.0


## A card fires under its own name, and is stamped like the book it comes from.
static func row(weapon: String) -> Dictionary:
	return ROWS.get(Weapons.LEDGER_READER if weapon in Weapons.CARDS else weapon, PLAIN)


static func strength(kind: String) -> float:
	return POWER if kind in POWER_KINDS else 1.0


## `way` is where the shot goes, as the pilot sees it: ahead is -z.
func shot(weapon: String, way: Vector3, power := 1.0) -> void:
	var now := row(weapon)
	_home = Vector2(float(now["stiffness"]), float(now["damping"]))
	_side = -_side
	var aim := way.normalized() if way.length_squared() > 0.0001 else Vector3.FORWARD
	var push := float(now["push"])
	var goal := Vector3(-aim.z * push, _side * float(now["turn"]), aim.x * push + _side * float(now["tip"])) * deg_to_rad(power)
	var start := _speed_for_a_peak_of_one()
	for axis in 3:
		_hands_speed[axis] = _kicked(hands[axis], _hands_speed[axis], goal[axis], start)


func step(seconds: float) -> void:
	var swing := Spring.over(_home.x, _home.y, seconds)
	var was := hands
	hands = was * swing.x + _hands_speed * swing.y
	_hands_speed = was * swing.z + _hands_speed * swing.w
	swing = Spring.over(CHEST.x, CHEST.y, seconds)
	var gap := chest - hands
	chest = hands + gap * swing.x + _chest_speed * swing.y
	_chest_speed = gap * swing.z + _chest_speed * swing.w
	swing = Spring.over(HEAD.x, HEAD.y, seconds)
	gap = head - chest
	head = chest + gap * swing.x + _head_speed * swing.y
	_head_speed = gap * swing.z + _head_speed * swing.w


func fade(share: float) -> void:
	hands = hands.lerp(Vector3.ZERO, share)
	chest = chest.lerp(Vector3.ZERO, share)
	head = head.lerp(Vector3.ZERO, share)
	_hands_speed = Vector3.ZERO
	_chest_speed = Vector3.ZERO
	_head_speed = Vector3.ZERO
	if share >= 1.0:
		_side = 1.0


func _kicked(at: float, speed: float, goal: float, start: float) -> float:
	if is_zero_approx(goal):
		return speed
	var room := clampf(1.0 - (1.0 - LEFT_OF_ROOM) * at / goal, LEFT_OF_ROOM, 1.0)
	var kick := goal * start * room
	return maxf(speed, kick) if goal > 0.0 else minf(speed, kick)


func _speed_for_a_peak_of_one() -> float:
	var beat := sqrt(_home.x)
	var calm := clampf(_home.y / (2.0 * beat), 0.01, 0.99)
	return beat * exp(calm / sqrt(1.0 - calm * calm) * acos(calm))
