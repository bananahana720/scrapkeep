extends RefCounted

# The part of a story scene that moves answers the ball and the player's shots: a bell swings, a beam tips over its edge and falls back, a needle
# whirls, washing flaps. It has no body, so the ball keeps its speed. A blow on a part that still moves adds to its swing.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const MIN_SPEED := 4.0
const FULL_SPEED := 30.0
# A shot hits as hard as a ball at this speed.
const SHOT_SPEED := 18.0
const AGAIN_S := 0.45
const GRACE_M := 0.35
# How a part swings back: turns a second, how fast it dies away, and the furthest it goes in radians.
const SWINGS := {
	"ring": {"hz": 0.8, "fade": 0.55, "far": 1.05},
	"snap": {"hz": 1.7, "fade": 1.3, "far": 1.15},
	"spin": {"hz": 1.3, "fade": 0.9, "far": 5.5},
	# A square beam that lies flat tips up over one lower edge, falls back and does the same over the other.
	"roll": {"hz": 1.1, "fade": 1.0, "far": 0.75},
}
const STILL := 0.004
const REDUCED := 0.35

var _parts: Array[Part] = []


class Part extends RefCounted:
	var holder: Node3D
	var nodes: Array[Node3D] = []
	var rests: Array[Transform3D] = []
	var kind := ""
	var axis := Vector3.RIGHT
	var box := AABB()
	var middle := Vector3.ZERO
	var reach := 0.0
	# The part's own shape: what lies turns over its lower edges, what hangs about its origin.
	var body := AABB()
	# How far it is turned and how fast it turns, in radians.
	var angle := 0.0
	var speed := 0.0
	var moves := false
	var since := INF


func clear() -> void:
	_parts.clear()


func moving() -> int:
	return _parts.filter(func(p: Part) -> bool: return p.moves).size()


func index(holders: Array[Node3D]) -> void:
	clear()
	for holder in holders:
		var hit_name := String(holder.get_meta("hit_node", ""))
		if hit_name.is_empty():
			continue
		var part := Part.new()
		part.holder = holder
		part.kind = String(holder.get_meta("hit_kind"))
		part.axis = {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}[String(holder.get_meta("hit_axis"))]
		# The farther levels of a model may carry a number after the name.
		for node: Node3D in holder.find_children(hit_name + "*", "Node3D", true, false):
			part.nodes.append(node)
			part.rests.append(node.transform)
		if part.nodes.is_empty():
			continue
		if part.kind == "roll" and part.nodes[0] is MeshInstance3D:
			part.body = (part.nodes[0] as MeshInstance3D).get_aabb()
		part.box = _box_of(holder, part.nodes[0]).grow(GRACE_M)
		part.middle = holder.global_transform * part.box.get_center()
		part.reach = part.box.size.length() * 0.5
		_parts.append(part)


static func _box_of(holder: Node3D, node: Node3D) -> AABB:
	var into := holder.global_transform.affine_inverse() * node.global_transform
	return into * (node as MeshInstance3D).get_aabb() if node is MeshInstance3D else AABB(into.origin, Vector3.ZERO)


# Moves what was struck and says what the ball struck in this step.
func step(delta: float, ball: Vector3, velocity: Vector3, radius: float) -> Array[Dictionary]:
	var struck: Array[Dictionary] = []
	for part in _parts:
		part.since += delta
		if part.moves:
			_turn(part, delta)
		var speed := velocity.length()
		if speed >= MIN_SPEED and part.since >= AGAIN_S and ball.distance_to(part.middle) <= part.reach + radius:
			var at := part.holder.to_local(ball)
			if at.distance_to(at.clamp(part.box.position, part.box.end)) <= radius:
				struck.append(_strike(part, velocity, speed))
	return struck


# A shot that flew from here to there.
func shot(from: Vector3, to: Vector3) -> Array[Dictionary]:
	var struck: Array[Dictionary] = []
	for part in _parts:
		if part.since < AGAIN_S:
			continue
		if Geometry3D.get_closest_point_to_segment(part.middle, from, to).distance_to(part.middle) > part.reach:
			continue
		if part.box.has_point(part.holder.to_local(from)) or part.box.intersects_segment(part.holder.to_local(from), part.holder.to_local(to)) != null:
			struck.append(_strike(part, to - from, SHOT_SPEED))
	return struck


func _strike(part: Part, push: Vector3, speed: float) -> Dictionary:
	var share := clampf(speed / FULL_SPEED, 0.25, 1.0)
	var local := part.holder.global_basis.inverse() * push
	# What hangs is pushed at its foot, what lies is pushed over its top.
	var arm := Vector3.UP if part.kind == "roll" else Vector3.DOWN
	var way := arm.cross(local).dot(part.axis)
	var most := float(SWINGS[part.kind]["far"]) * TAU * float(SWINGS[part.kind]["hz"])
	most *= REDUCED if MotionPrefs.reduced_motion else 1.0
	part.speed = clampf(part.speed + (-most if way < 0.0 else most) * share, -most, most)
	part.moves = true
	part.since = 0.0
	return {"at": part.middle, "kind": part.kind, "speed": speed, "pitch": float(part.holder.get_meta("hit_pitch", 1.0))}


func _turn(part: Part, delta: float) -> void:
	var swing: Dictionary = SWINGS[part.kind]
	var pace := TAU * float(swing["hz"])
	part.speed = (part.speed - pace * pace * part.angle * delta) * exp(-2.0 * float(swing["fade"]) * delta)
	part.moves = absf(part.speed) > STILL * pace or absf(part.angle) > STILL
	part.angle = part.angle + part.speed * delta if part.moves else 0.0
	var turned := Transform3D(Basis(part.axis, part.angle), Vector3.ZERO)
	var edge := _edge(part)
	turned.origin = edge - turned.basis * edge
	for i in part.nodes.size():
		if is_instance_valid(part.nodes[i]):
			part.nodes[i].transform = part.rests[i] * turned


# The lower edge it tips over, on the side it turns to, so no corner goes into what it lies on.
static func _edge(part: Part) -> Vector3:
	if not part.body.has_volume():
		return Vector3.ZERO
	var side := part.axis.cross(Vector3.UP) * signf(part.angle)
	var half := part.body.size * 0.5
	return part.body.get_center() + side * absf(half.dot(side)) + Vector3.DOWN * half.y
