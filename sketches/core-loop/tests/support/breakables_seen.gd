extends RefCounted
# What anybody can see of the parks' breakables: the pieces in the air, and how far from one the ball was.

const Destructibles := preload("res://src/world/destructibles.gd")
const KINDS: Array[String] = ["Shard", "Puff", "CampDust"]


# The pooled bits of a kind, hidden ones too.
static func pool(pieces: Destructibles, kind: String) -> Array[MeshInstance3D]:
	var bits: Array[MeshInstance3D] = []
	bits.assign(pieces.get_children().filter(func(node: Node) -> bool: return String(node.name).begins_with(kind)))
	return bits


static func flying(pieces: Destructibles, kind: String) -> int:
	return pool(pieces, kind).filter(func(node: MeshInstance3D) -> bool: return node.visible).size()


# The parts that broken machines threw.
static func thrown_parts(pieces: Destructibles) -> int:
	return pieces.get_children().filter(func(node: Node) -> bool:
		return node is Node3D and (node as Node3D).top_level and not node.is_queued_for_deletion() and not (
			KINDS.any(func(kind: String) -> bool: return String(node.name).begins_with(kind)))).size()


static func picture(pieces: Destructibles, id: String) -> Node3D:
	var shown: Node3D = pieces.body_of(id).get_meta("picture")
	return shown


# A named part of a piece's own model.
static func part(pieces: Destructibles, id: String, called: String) -> Node3D:
	return picture(pieces, id).find_child(called, true, false) as Node3D


# From the ball's skin to the piece's box.
static func gap(pieces: Destructibles, id: String, ball: Vector3) -> float:
	var box := pieces.bounds_of(id)
	return maxf(0.0, ball.distance_to(ball.clamp(box.position, box.end)) - Destructibles.BALL_RADIUS)
