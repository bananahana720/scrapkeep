extends Node
# Round places packs stay out of. They come as far as the edge, wait there, and shoot in from there if they can shoot.
# Whoever is in one walks out: walls hold them like anybody else. A Warden, a boss and their pieces go where they like.
# The player cannot sit in one for good: after OPENS_S in it the packs come in after them, and stay free to until the player
# has been out of it for as long. A machine runs straight at the ball, so at the wall of an open place it would stand for good:
# there it is led round to the door and in.
#
# Rows: "id", "at" Vector2 in map metres, "radius_m", "y" [lowest, highest] in metres, which floor it is on.

const SiltBoil := preload("res://src/combat/silt_boil.gd")
const Roster := preload("res://src/combat/roster.gd")

const OUT_MPS := 20.0
const OPENS_S := 12.0
# Along a wall a machine finds its way out in this many bends.
const BENDS := 2
# Who comes this near the wall of an open place is led, round it at ROUND_M from it, in bites of BITE_RAD, no slower than a
# pack runs. Within DOOR_RAD of the door the way leads in, and IN_M behind the wall a machine finds the ball by itself.
const LED_M := 7.0
const ROUND_M := 3.0
const BITE_RAD := PI / 6.0
const DOOR_RAD := PI / 18.0
const IN_M := 3.0
const LED_MPS := 10.0

var rows: Array = []
var ball
# Gives the door of what stands at a place in the map: "way" Vector2 out of it and "wall_m" from the middle. {} for none.
var door := Callable()
# By id: how long the player has been in, and which are open to the packs.
var _stayed := {}
var _open := {}


func setup(places: Array, ball_ref, door_at := Callable()) -> void:
	rows = places
	ball = ball_ref
	door = door_at


func open(id: String) -> bool:
	return _open.has(id)


func _physics_process(delta: float) -> void:
	for row: Dictionary in rows:
		_watch(row, delta)
	for unit: Node3D in get_tree().get_nodes_in_group("enemy"):
		for row: Dictionary in rows:
			if not open(row.id) and inside(row, unit.global_position) > 0.0 and not SiltBoil.set_piece(unit):
				_walk_out(unit, row, delta)
	if door.is_valid():
		for row: Dictionary in rows:
			if open(row.id):
				_lead_in(row)


# How far in from the edge a place is, 0 or less outside.
static func inside(row: Dictionary, at: Vector3) -> float:
	return row.radius_m - Vector2(at.x, at.z).distance_to(row.at) if at.y > row.y[0] and at.y < row.y[1] else 0.0


func _watch(row: Dictionary, delta: float) -> void:
	var stayed: float = clampf(_stayed.get(row.id, 0.0) + (delta if inside(row, ball.ball_position()) > 0.0 else -delta), 0.0, OPENS_S)
	_stayed[row.id] = stayed
	if stayed >= OPENS_S:
		_open[row.id] = true
	elif stayed <= 0.0:
		_open.erase(row.id)


func _walk_out(unit: Node3D, row: Dictionary, delta: float) -> void:
	var off: Vector2 = Vector2(unit.global_position.x, unit.global_position.z) - row.at
	var out := (off.normalized() if off.length() > 0.01 else Vector2.DOWN) * minf(inside(row, unit.global_position), OUT_MPS * delta)
	var step := Vector3(out.x, 0.0, out.y)
	for i in BENDS:
		var wall: KinematicCollision3D = unit.move_and_collide(step)
		if wall == null:
			return
		step = wall.get_remainder().slide(wall.get_normal())


func _lead_in(row: Dictionary) -> void:
	var at: Vector3 = ball.ball_position()
	var to: Dictionary = door.call(row.at) if inside(row, at) > 0.0 else {}
	if to.is_empty() or Vector2(at.x, at.z).distance_to(row.at) >= to.wall_m:
		return
	for unit: Node3D in get_tree().get_nodes_in_group("enemy"):
		if unit.global_position.y <= row.y[0] or unit.global_position.y >= row.y[1] or not _walks(unit):
			continue
		var from := Vector2(unit.global_position.x, unit.global_position.z)
		var next := next_step(from - row.at, to)
		if next != Vector2.INF:
			var spot: Vector2 = row.at + next
			unit.rally_to(Vector3(spot.x, unit.global_position.y, spot.y), spot.distance_to(from) / LED_MPS)


static func _walks(unit: Node3D) -> bool:
	return unit.has_method("rally_to") and not SiltBoil.set_piece(unit) \
		and Roster.CHASSIS.get(str(unit.get("kind")), {}).get("move_class", "") == "ground"


# Where a machine at `off` from the middle goes next to get in, from the middle too. INF: nobody leads it.
static func next_step(off: Vector2, to: Dictionary) -> Vector2:
	if off.length() > to.wall_m + LED_M or off.length() < to.wall_m - IN_M:
		return Vector2.INF
	var turn := off.angle_to(to.way)
	var past_the_wall: bool = off.length() < to.wall_m
	if absf(turn) <= DOOR_RAD * (2.0 if past_the_wall else 1.0):
		return to.way * (to.wall_m - IN_M * 2.0)
	if past_the_wall:
		return Vector2.INF
	return off.normalized().rotated(clampf(turn, -BITE_RAD, BITE_RAD)) * (to.wall_m + ROUND_M)
