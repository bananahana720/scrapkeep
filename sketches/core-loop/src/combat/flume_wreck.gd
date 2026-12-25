extends Node3D

# What is left of the pump after the last blow. The tower tips over the edge of its foot the way the ball flies, and so
# beside it. The housing comes down ahead of the ball on the other side of its way. Both are solid once they lie still and
# the ball is clear of them. The spent core in the middle is solid from the start: it stops a slow ball, and a fast one
# goes through it and keeps its speed.
signal core_broke

const Augments := preload("res://src/movement/augments.gd")

# Metres. The tower's foot, how far it skids, and how far its rim and its thin end dig into the sand.
const FOOT := 7.0
const SKIDS := 3.9
const DIGS := 0.7
const TIP_DIGS := 0.3
# How far round it may go, and in what steps its rest is looked for.
const LIES := deg_to_rad(100.0)
const STEP := deg_to_rad(0.25)
const TOP := 30.0
# The whistle on its thin end.
const END := 33.1
# A ball that flew this far has the falling top ahead of it.
const FALLS := 28.0
const QUICKEST := 1.0
const SLOWEST := 1.6
# The housing: this far from the middle, this far aside from the ball's way, inside the drum, and its middle so high.
const LANDS := 30.0
const ASIDE := 12.0
const INSIDE := 39.0
const LID_HEIGHT := 7.9
const LID_LANDS := 1.0
# How far the ball is from a piece when that piece turns solid.
const CLEAR := 3.0
# Along each piece's own axis: how high, and how wide.
const PLATE: Array[Vector2] = [Vector2(0.0, 7.0), Vector2(1.1, 6.8)]
const SHAFT: Array[Vector2] = [Vector2(6.5, 2.5), Vector2(8.0, 2.0), Vector2(TOP, 2.0), Vector2(END, 1.65)]
const LID: Array[Vector2] = [Vector2(-0.7, 8.2), Vector2(2.2, 7.9), Vector2(4.5, 6.3), Vector2(7.5, 4.3)]
const HEART: Array[Vector2] = [Vector2(0.0, 4.7), Vector2(5.2, 4.7)]
# The box that breaks lies inside the round core, so a ball breaks it before the two touch.
const HEART_BOX := Vector3(6.6, 5.2, 6.6)
const HEART_ID := "flume_spent_core"
const AROUND := 16
# The tower stands on four legs with open air between them: how high, and from where to where outwards.
const LEGS := 4
const LEG: Array[Vector3] = [Vector3(1.0, 5.3, 6.4), Vector3(4.5, 4.8, 5.7), Vector3(6.9, 2.4, 4.0)]
const LEG_WIDE := 0.8
# The stub of the outlet pipe stands out of the shaft on one side: how high its middle, how far out, how thick.
const STUB_HIGH := 7.5
const STUB := Vector2(4.9, 2.0)

var way := Vector3.RIGHT
var fall_time := QUICKEST
var lid_rests := Vector3.ZERO
var lies := LIES
var _pieces: Array[StaticBody3D] = []
var _lies_after: Array[float] = []
var _age := 0.0
var _ball: Node


# Everything is measured from the pump's middle, where this node stands. `ground` says how high the floor is at a place:
# the drum rises to its wall, and both pieces come to rest on that.
func plan(ball: Vector3, motion: Vector3, ground: Callable) -> void:
	var level := motion.slide(Vector3.UP)
	way = level.normalized() if level.length() > 5.0 else Vector3.RIGHT
	fall_time = clampf(FALLS / maxf(level.length(), 1.0), QUICKEST, SLOWEST)
	var side := way.cross(Vector3.UP)
	side *= 1.0 if side.dot(ball) > 0.0 else -1.0
	var rests := way * LANDS + side * ASIDE + ball.slide(way).slide(Vector3.UP)
	rests = rests.limit_length(INSIDE)
	var high: float = ground.call(rests)
	var outward := rests.normalized()
	var slope: float = (ground.call(rests + outward) - ground.call(rests - outward)) * 0.5
	lid_rests = rests + Vector3.UP * (high + LID_HEIGHT * sqrt(1.0 + slope * slope))
	lies = LIES
	while lies > 0.0 and not _clears(lies, ground):
		lies -= STEP


# Whether the shaft lies on the floor or above it at this angle, but for what its end digs in.
func _clears(angle: float, ground: Callable) -> bool:
	for far in range(int(SHAFT[1].x), ceili(END) + 1):
		var up := minf(far, END)
		var thick := SHAFT[2].y if up <= TOP else lerpf(SHAFT[2].y, SHAFT[3].y, (up - TOP) / (END - TOP))
		var under := FOOT - thick
		var along := FOOT + SKIDS - under * cos(angle) + up * sin(angle)
		if under * sin(angle) + up * cos(angle) - DIGS < float(ground.call(way * along)) - TIP_DIGS:
			return false
	return true


# The tower after this share of its fall.
func tower(share: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP.cross(way), lies * pow(share, 1.7)), way * (FOOT + SKIDS * share) + Vector3.DOWN * DIGS * share)


func lid() -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, PI * 0.5), lid_rests)


# It goes with the park, whichever way the player leaves.
func stand(ball: Node, events: Object, breakables: Object) -> void:
	_ball = ball
	events.stage_entered.connect(queue_free.unbind(2))
	events.stage_content_cleared.connect(queue_free.unbind(1))
	events.run_ended.connect(queue_free.unbind(1))
	events.flow_changed.connect(_on_flow_changed)
	var stands_on := Transform3D(Basis.IDENTITY, -way * FOOT)
	var parts: Array[PackedVector3Array] = [_round(PLATE), _round(SHAFT)]
	for i in LEGS:
		for n in LEG.size() - 1:
			parts.append(_leg(TAU * (i + 0.5) / LEGS, LEG[n], LEG[n + 1]))
	parts.append(_stub())
	_piece([_round(HEART)], Transform3D.IDENTITY, 0.0)
	_piece(parts, tower(1.0) * stands_on, fall_time)
	_piece([_round(LID)], lid(), LID_LANDS)
	if breakables != null:
		breakables.add_piece({"id": HEART_ID, "tier": 1, "at": global_position + Vector3.UP * HEART_BOX.y * 0.5, "size": HEART_BOX,
			"solid": false, "drawn": false, "dust_kind": "iron", "scrap_reward": 0, "on_break": _on_core_broken})


func _on_core_broken(_id: String, _at: Vector3) -> void:
	_pieces[0].queue_free()
	_pieces.remove_at(0)
	_lies_after.remove_at(0)
	core_broke.emit()


func _on_flow_changed(state: String) -> void:
	if state == "title":
		queue_free()


static func _round(rings: Array[Vector2]) -> PackedVector3Array:
	var points := PackedVector3Array()
	for ring in rings:
		for i in AROUND:
			points.append(Vector3(0.0, ring.x, ring.y).rotated(Vector3.UP, TAU * i / AROUND))
	return points


static func _leg(yaw: float, low: Vector3, high: Vector3) -> PackedVector3Array:
	var points := PackedVector3Array()
	for end: Vector3 in [low, high]:
		for far: float in [end.y, end.z]:
			for side: float in [-LEG_WIDE * 0.5, LEG_WIDE * 0.5]:
				points.append(Vector3(far, end.x, side).rotated(Vector3.UP, yaw))
	return points


static func _stub() -> PackedVector3Array:
	var points := PackedVector3Array()
	for far: float in [0.0, STUB.x]:
		for i in AROUND:
			points.append(Vector3(-far, STUB_HIGH, 0.0) + Vector3(0.0, 0.0, STUB.y).rotated(Vector3.RIGHT, TAU * i / AROUND))
	return points


func _piece(hulls: Array[PackedVector3Array], at: Transform3D, after: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	# Whoever is pressed against it slides along.
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = 0.0
	for points in hulls:
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var shape := CollisionShape3D.new()
		shape.shape = hull
		body.add_child(shape)
	body.transform = at
	add_child(body)
	_pieces.append(body)
	_lies_after.append(after)


func _physics_process(delta: float) -> void:
	_age += delta
	var waits := false
	for i in _pieces.size():
		if _pieces[i].collision_layer != 0:
			continue
		if _age >= _lies_after[i] and _apart(_pieces[i]) >= CLEAR:
			_pieces[i].collision_layer = Augments.WORLD_MASK
		else:
			waits = true
	set_physics_process(waits)


# How far the ball is from a piece, never more than the truth.
func _apart(body: StaticBody3D) -> float:
	var ball: Vector3 = body.global_transform.affine_inverse() * _ball.shown_position()
	var nearest := INF
	for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", false, false):
		var bounds := AABB((shape.shape as ConvexPolygonShape3D).points[0], Vector3.ZERO)
		for point in (shape.shape as ConvexPolygonShape3D).points:
			bounds = bounds.expand(point)
		nearest = minf(nearest, ball.distance_to(ball.clamp(bounds.position, bounds.end)))
	return nearest
