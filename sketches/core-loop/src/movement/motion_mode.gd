@abstract
class_name MotionMode
extends RefCounted


func is_holding() -> bool:
	return false


class Rolling extends MotionMode:
	pass


class Gliding extends MotionMode:
	pass


class Slamming extends MotionMode:
	var fall: float = 0.0
	var velocity: Vector3 = Vector3.ZERO


class Planted extends MotionMode:
	var time: float = 0.0
	var total: float = 0.0
	var at: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.UP
	var exit_velocity: Vector3 = Vector3.ZERO
	var jump_queued: bool = false
	var boost_queued: bool = false

	func is_holding() -> bool:
		return time > 0.0


class Mounted extends MotionMode:
	var point: Vector3 = Vector3.ZERO
	var face: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.ZERO
	var rolls: bool = false
	var age: float = 0.0
	var key_s: float = 0.0
	var keys: Vector2 = Vector2.ZERO
	var key_old: Vector2 = Vector2.ZERO
	var along: Vector3 = Vector3.ZERO
	var banked: float = 0.0

	func is_holding() -> bool:
		return true
