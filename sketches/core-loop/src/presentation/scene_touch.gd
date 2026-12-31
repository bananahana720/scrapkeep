extends RefCounted

# The part of a story scene that moves answers the ball and the player's shots: a bell swings, a log rolls, a needle
# whirls, washing flaps. It has no body, so the ball keeps its speed.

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
}
const ROLL_TURNS_S := 1.6
const ROLL_FADE := 1.1
const STILL := 0.004
const REDUCED := 0.35

var reduced_motion := false
var _parts: Array[Part] = []


class Part extends RefCounted:
	var holder: Node3D
	var nodes: Array[Node3D] = []
	var rests: Array[Basis] = []
	var kind := ""
	var axis := Vector3.RIGHT
	var box := AABB()
	var middle := Vector3.ZERO
	var reach := 0.0
	var far := 0.0
	var way := 1.0
	var turned := 0.0
	var since := INF


func clear() -> void:
	_parts.clear()


func moving() -> int:
	return _parts.filter(func(p: Part) -> bool: return p.far > 0.0).size()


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
			part.rests.append(node.basis)
		if part.nodes.is_empty():
			continue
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
		if part.far > 0.0:
			_turn(part)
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
	part.way = -1.0 if way < 0.0 else 1.0
	part.far = share * (REDUCED if reduced_motion else 1.0)
	part.since = 0.0
	return {"at": part.middle, "kind": part.kind, "speed": speed, "pitch": float(part.holder.get_meta("hit_pitch", 1.0))}


func _turn(part: Part) -> void:
	var t := part.since
	var angle := 0.0
	var left := 0.0
	if part.kind == "roll":
		left = part.far * exp(-t * ROLL_FADE)
		angle = part.turned + part.way * part.far * TAU * ROLL_TURNS_S * (1.0 - exp(-t * ROLL_FADE)) / ROLL_FADE
	else:
		var swing: Dictionary = SWINGS[part.kind]
		left = part.far * exp(-t * float(swing["fade"]))
		angle = part.way * left * float(swing["far"]) * sin(t * TAU * float(swing["hz"]))
	if left < STILL:
		part.far = 0.0
		part.turned = angle if part.kind == "roll" else 0.0
		angle = part.turned
	for i in part.nodes.size():
		if is_instance_valid(part.nodes[i]):
			part.nodes[i].basis = part.rests[i] * Basis(part.axis, angle)
