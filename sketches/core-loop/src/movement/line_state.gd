@abstract
class_name LineState
extends RefCounted


@abstract func state_id() -> String


func is_hooked() -> bool:
	return false


func is_on_body() -> bool:
	return false


func code() -> int:
	return 0


func target_node() -> Node3D:
	return null


class Idle extends LineState:
	func state_id() -> String:
		return ""


class Searching extends LineState:
	func state_id() -> String:
		return "searching"


class Locked extends LineState:
	var target: Node3D = null
	var point: Vector3 = Vector3.ZERO

	func _init(p_target: Node3D = null, p_point: Vector3 = Vector3.ZERO) -> void:
		target = p_target
		point = p_point

	func state_id() -> String:
		return "locked"

	func target_node() -> Node3D:
		return target


class LatchedWorld extends LineState:
	var anchor: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.ZERO
	var rope: float = 0.0
	var winching: bool = false

	func state_id() -> String:
		return "latched_world"

	func is_hooked() -> bool:
		return true

	func code() -> int:
		return 1


class LatchedBody extends LineState:
	var body: Node3D = null
	var anchor: Vector3 = Vector3.ZERO
	var offset: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.ZERO
	var rope: float = 0.0
	var grip: String = ""
	var pole_time: float = 0.0
	var winching: bool = false
	var sling_closing: bool = false

	func state_id() -> String:
		return "latched_body"

	func is_hooked() -> bool:
		return true

	func is_on_body() -> bool:
		return true

	func code() -> int:
		return 1

	func target_node() -> Node3D:
		return body


class SmashCommitted extends LineState:
	var body: Node3D = null
	var anchor: Vector3 = Vector3.ZERO
	var offset: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.ZERO
	var rope: float = 0.0
	var grip: String = ""
	var pole_time: float = 0.0
	var smash_left: float = 0.0
	var smash_floor: float = 0.0
	var closing: float = 0.0
	var winching: bool = false
	var sling_closing: bool = false

	func state_id() -> String:
		return "smash_committed"

	func is_hooked() -> bool:
		return true

	func is_on_body() -> bool:
		return true

	func code() -> int:
		return 2

	func target_node() -> Node3D:
		return body


class Rewinding extends LineState:
	func state_id() -> String:
		return "rewinding"


class Transient extends LineState:
	var id: String = ""
	var target: Node3D = null
	var hold_left: float = 0.0

	func _init(p_id: String = "", p_target: Node3D = null, p_hold: float = 0.0) -> void:
		id = p_id
		target = p_target
		hold_left = p_hold

	func state_id() -> String:
		return id

	func target_node() -> Node3D:
		return target
