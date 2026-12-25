extends Node3D

# What says from afar that the ground ends behind a Hauler: an old rail along that edge, broken open where the machine
# stands and leaning out over the drop. It has no body. A post that the ball comes to flies off before it.

const Beam := preload("res://src/movement/weathered_beam.gd")

const GROUP := &"edge_rail"
# How far to either side of the gap's middle the posts stand.
const POSTS_M := [4.0, 7.5, 11.0, 14.5, 18.0]
const HEIGHT := 3.3
const THICK := 0.46
const BARS_UP := [2.9, 1.6]
const BAR := 0.28
const LEAN := 0.14
const BROKEN_LEAN := 0.42
# The edge is looked for this far inland and outward of the rim that was found, and a post stands this far in from it.
const LOOK_M := 9.0
const LOOK_STEP := 0.5
const IN_M := 0.5
const BREAKS_M := 1.2
# Two rails nearer than this are the same rail.
const SAME_M := 14.0
const TOUCH_M := 1.7
# A post flies off before the ball that would hit it so soon, faster than the ball comes, and is gone after FLIES_S.
const SOON_S := 0.08
const AWAY := 1.3
const HOP_MPS := 4.0
const FALLS := 20.0
const SPIN := 3.0
const FASTEST := 80.0
const FLIES_S := 1.2
# What the game answers with a crack of timber and its dust. It pays nothing.
const BREAKS := "trestle_wrecked"
const RISE_S := 0.5
const STAYS_S := 12.0
# Grey, never cream: cream would say that it can be hit or used.
const WOOD := Color("c4d0e4")
const TIP := Color("8f98a6")

var player: Node3D
# {node, from, to, left, speed, turn}: `to` is where its bars end, `left` how long it still flies, -1 while it stands.
var bays: Array[Dictionary] = []

var _owner: WeakRef
var _out := Vector3.FORWARD
var _ball_was := Vector3.INF
var _age := 0.0
var _alone_s := 0.0


# Puts one up at this rim, unless one stands there. Null then, or where nothing can be put up.
static func raise(root: Node3D, terrain, rim: Dictionary, keeper: Node, ball_owner: Node3D) -> Node3D:
	if root == null or terrain == null or not root.is_inside_tree():
		return null
	for other in root.get_tree().get_nodes_in_group(GROUP):
		if other.global_position.distance_to(rim.at) < SAME_M:
			return null
	var rail = load("res://src/combat/edge_rail.gd").new()
	rail.player = ball_owner
	rail._owner = weakref(keeper)
	rail._out = rim.dir
	root.add_child(rail)
	rail.add_to_group(GROUP)
	rail.global_position = rim.at
	rail._build(terrain, rim)
	return rail


func _build(terrain, rim: Dictionary) -> void:
	var across: Vector3 = (rim.dir as Vector3).cross(Vector3.UP).normalized()
	for side in [-1.0, 1.0]:
		var feet: Array[Vector3] = []
		for off: float in POSTS_M:
			var foot := _edge(terrain, rim.at + across * side * off, rim.dir)
			if not foot.is_finite():
				break
			feet.append(foot)
		for i in feet.size():
			_bay(feet[i], feet[i + 1] if i + 1 < feet.size() else Vector3.INF, across * side, i == 0)


# The last ground before the drop on this line, a little inland. INF where the edge runs elsewhere.
static func _edge(terrain, at: Vector3, out: Vector3) -> Vector3:
	var before := at - out * LOOK_M
	before.y = terrain.height(before.x, before.z)
	var d := -LOOK_M + LOOK_STEP
	while d <= LOOK_M:
		var here := at + out * d
		here.y = terrain.height(here.x, here.z)
		if before.y - here.y > BREAKS_M:
			var foot := before - out * IN_M
			foot.y = terrain.height(foot.x, foot.z)
			return foot
		before = here
		d += LOOK_STEP
	return Vector3.INF


# A post and the bars from it to the next one. The post at the gap leans far out and its bars hang broken.
func _bay(foot: Vector3, next: Vector3, along: Vector3, broken: bool) -> void:
	var bay := Node3D.new()
	add_child(bay)
	bay.global_position = foot
	var tilt := Node3D.new()
	bay.add_child(tilt)
	tilt.basis = Basis(_out.cross(Vector3.UP).normalized(), -(BROKEN_LEAN if broken else LEAN))
	Beam.lay(tilt, Vector3.DOWN * 0.4, Vector3.UP * HEIGHT, THICK, Beam.ASH, WOOD)
	Beam.lay(tilt, Vector3.UP * HEIGHT, Vector3.UP * (HEIGHT + 0.22), THICK * 1.25, Beam.ASH, TIP)
	for up: float in BARS_UP:
		var from := tilt.basis * (Vector3.UP * up)
		if broken:
			Beam.lay(bay, from, from - along * (1.5 if up > 2.5 else 0.8) + _out * 0.7 + Vector3.DOWN * 0.8, BAR, Beam.ASH, WOOD)
		if next.is_finite():
			Beam.lay(bay, from, next - foot + Basis(_out.cross(Vector3.UP).normalized(), -LEAN) * (Vector3.UP * up), BAR, Beam.ASH, WOOD)
	bays.append({"node": bay, "from": foot, "to": next if next.is_finite() else foot, "left": -1.0, "speed": Vector3.ZERO, "turn": Vector3.RIGHT})


func _physics_process(delta: float) -> void:
	_age += delta
	scale.y = clampf(_age / RISE_S, 0.05, 1.0)
	var keeper = _owner.get_ref()
	if keeper == null or keeper.is_dead():
		_alone_s += delta
		scale.y = clampf((STAYS_S - _alone_s) / RISE_S, 0.05, 1.0)
		if _alone_s >= STAYS_S:
			queue_free()
			return
	var ball: Vector3 = player.ball_position() if is_instance_valid(player) else Vector3.INF
	var pace := (ball - _ball_was) / delta if ball.is_finite() and _ball_was.is_finite() else Vector3.ZERO
	_ball_was = ball
	for bay in bays:
		if bay.left < 0.0:
			if ball.is_finite() and _meets(ball, pace.limit_length(FASTEST), bay):
				bay.left = FLIES_S
				bay.speed = Vector3(pace.x, 0.0, pace.z).limit_length(FASTEST) * AWAY + Vector3.UP * HOP_MPS
				bay.turn = Vector3.UP.cross(bay.speed).normalized()
				_crack(bay.from)
			else:
				continue
		if bay.left == 0.0:
			continue
		bay.left = maxf(0.0, bay.left - delta)
		bay.speed += Vector3.DOWN * FALLS * delta
		var node: Node3D = bay.node
		node.global_position += bay.speed * delta
		node.rotate(bay.turn, SPIN * delta)
		node.visible = bay.left > 0.0


func _crack(at: Vector3) -> void:
	var events := get_parent().get_node_or_null("GameEvents")
	if events != null:
		events.world_fact.emit(BREAKS, at + Vector3.UP * BARS_UP[1])


# Whether the ball is at this post or its bars within SOON_S.
static func _meets(ball: Vector3, pace: Vector3, bay: Dictionary) -> bool:
	var points := Geometry3D.get_closest_points_between_segments(ball, ball + pace * SOON_S, bay.from + Vector3.UP, bay.to + Vector3.UP)
	return points[0].distance_to(points[1]) < TOUCH_M
