extends Node
# Round places packs stay out of. They come as far as the edge, wait there, and shoot in from there if they can shoot.
# Whoever is in one walks out: walls hold them like anybody else. A Warden, a boss and their pieces go where they like.
# The player cannot sit in one for good: after OPENS_S in it the packs come in after them, and stay free to until the player
# has been out of it for as long.
#
# Rows: "id", "at" Vector2 in map metres, "radius_m", "y" [lowest, highest] in metres, which floor it is on.

const SiltBoil := preload("res://src/combat/silt_boil.gd")

const OUT_MPS := 20.0
const OPENS_S := 12.0
# Along a wall a machine finds its way out in this many bends.
const BENDS := 2

var rows: Array = []
var ball
# By id: how long the player has been in, and which are open to the packs.
var _stayed := {}
var _open := {}


func setup(places: Array, ball_ref) -> void:
	rows = places
	ball = ball_ref


func open(id: String) -> bool:
	return _open.has(id)


func _physics_process(delta: float) -> void:
	for row: Dictionary in rows:
		_watch(row, delta)
	for unit: Node3D in get_tree().get_nodes_in_group("enemy"):
		for row: Dictionary in rows:
			if not open(row.id) and inside(row, unit.global_position) > 0.0 and not SiltBoil.set_piece(unit):
				_walk_out(unit, row, delta)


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
