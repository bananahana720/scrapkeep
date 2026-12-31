extends Node3D

# The way through an open bash toy: in at the front, through the core, out at the back, at the ball's own speed.
# The rule a player learns: any pass takes one plate; a fast pass down the middle takes two.
# It holds what the ball can touch in there (the deck and two side walls), lifts the back door, and judges the pass.

const CraftGeo := preload("res://src/combat/elite_affixes.gd")

const CLEAN_MPS := 28.0
const CLEAN_OFF_M := 1.6
const TOUCH_M := 4.6
# Farther than this in one step is a ball that was put somewhere, not one that rolled.
const STEP_MOST_M := 3.0
const DECK_HALF_LEN := 10.2
const DOOR_LIFT_M := 9.0
const DOOR_LIFT_MPS := 14.0
# A clean pass throws the ball on, along its own way, never past this.
const CLEAN_PUSH_MPS := 6.0
const PUSH_TOP_MPS := 40.0

var open := false
var passes := 0
var clean_passes := 0

var _floor_body: StaticBody3D
var _deck_y := 3.0
var _half_w := 4.9
var _door: Node3D
var _door_home := 0.0
var _body: StaticBody3D
var _was := Vector3.INF


# walls: x from the lane's side to `wall_out`, z from `back` to `front`, `wall_h` above the deck.
func setup(deck_y: float, half_w: float, wall_out: float, back: float, front: float, wall_h: float, deck_mat: Material, door: Node3D) -> void:
	name = "ThroughLane"
	_deck_y = deck_y
	_half_w = half_w
	_door = door
	if door != null:
		_door_home = door.position.y
	_body = _solid("LaneWalls", 0)
	# The deck is drawn all the time, so it is solid all the time.
	_floor_body = _solid("LaneFloor", 1)
	var deck := Vector3(half_w * 2.0, deck_y + 0.5, DECK_HALF_LEN * 2.0)
	_box(_floor_body, deck, Vector3(0.0, (deck_y - 0.5) * 0.5, 0.0))
	var view := MeshInstance3D.new()
	view.name = "LaneDeck"
	view.mesh = CraftGeo.bevel_box(deck, 0.05)
	view.material_override = deck_mat
	view.position = Vector3(0.0, (deck_y - 0.5) * 0.5, 0.0)
	add_child(view)
	for side: float in [-1.0, 1.0]:
		_box(_body, Vector3(wall_out - half_w, deck_y + wall_h, front - back), Vector3(side * (half_w + wall_out) * 0.5, (deck_y + wall_h) * 0.5, (front + back) * 0.5))


func _solid(body_name: String, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = layer
	body.collision_mask = 0
	add_child(body)
	return body


func _box(body: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	body.add_child(shape)


func set_there(on: bool) -> void:
	_floor_body.collision_layer = 1 if on else 0


func set_open(on: bool) -> void:
	open = on
	_body.collision_layer = 1 if on else 0
	if not on:
		_was = Vector3.INF


func door_up() -> bool:
	return _door == null or _door.position.y >= _door_home + DOOR_LIFT_M - 0.01


# The door follows. It never drops on a ball that is still inside.
func step(delta: float, ball_local: Vector3) -> void:
	if _door == null:
		return
	if not open and inside(ball_local):
		return
	_door.position.y = move_toward(_door.position.y, _door_home + (DOOR_LIFT_M if open else 0.0), DOOR_LIFT_MPS * delta)


func inside(ball_local: Vector3) -> bool:
	return ball_local.is_finite() and absf(ball_local.x) < _half_w + 1.0 and absf(ball_local.z) < DECK_HALF_LEN + 1.0 and ball_local.y > _deck_y - 0.5


# True in the step in which the ball's own way crosses the core.
func crosses(ball_local: Vector3, core_local: Vector3) -> bool:
	var from := _was
	_was = ball_local
	if not open or not ball_local.is_finite() or not from.is_finite() or from.distance_to(ball_local) > STEP_MOST_M:
		return false
	return Geometry3D.get_closest_point_to_segment(core_local, from, ball_local).distance_to(core_local) <= TOUCH_M


# How the pass counts: {"plates", "clean", "speed", "off"}. `off` is how far beside the core the ball's line runs.
static func judge(ball_local: Vector3, vel_local: Vector3, core_local: Vector3) -> Dictionary:
	var flat := Vector2(vel_local.x, vel_local.z)
	var to := Vector2(core_local.x - ball_local.x, core_local.z - ball_local.z)
	var off := absf(flat.normalized().cross(to)) if flat.length() > 0.5 else INF
	var clean := flat.length() >= CLEAN_MPS and off <= CLEAN_OFF_M
	return {"plates": 2 if clean else 1, "clean": clean, "speed": flat.length(), "off": off}


func count(clean: bool) -> void:
	passes += 1
	if clean:
		clean_passes += 1


# What a clean pass adds: along the ball's own way only, and nothing above the top.
static func push_for(velocity: Vector3) -> Vector3:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	return flat.normalized() * clampf(PUSH_TOP_MPS - flat.length(), 0.0, CLEAN_PUSH_MPS)
