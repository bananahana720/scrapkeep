extends RefCounted

# A ball beside a building has the building behind it, and the lens stands inside or on its far side. From there the
# player would see its dark inside or a bare wall and not the ball. So such a building is not drawn, as rock is not
# drawn from behind. Its shadow stays. The lens, the aim and what is solid stay as they are.

const PictureLayers := preload("res://src/core/picture_layers.gd")

const WORLD_BIT := 1
# Smaller than this it is a thing the lens looks past, larger than this no single building.
const LEAST := Vector3(3.0, 2.5, 3.0)
const MOST := Vector3(60.0, 60.0, 60.0)
# Up and to the four sides of the lens, so often two lines side by side have to end in the building. Some have no roof or
# no back wall. A derrick or a frame is none, its legs and beams are narrower than the lines are apart.
const CLOSED := 3
const APART_M := 1.2
# Of the lines from the lens to the ball's middle and its four edges, so many have to end in it where it is not closed.
const HIDES := 4
const EDGE_M := 0.7
# It is drawn again when the lens has been out of it this long, so its edge never flickers.
const LINGERS_S := 0.1
const KNOWN_MOST := 256

var _ray := PhysicsRayQueryParameters3D.new()
var _point := PhysicsPointQueryParameters3D.new()
var _known := {}
var _hidden := {}
var _views: Array = []
var _out := 0.0


func _init() -> void:
	_ray.collision_mask = WORLD_BIT
	_point.collision_mask = WORLD_BIT


# The building that is not drawn now, or null.
func building() -> Node3D:
	return _hidden.get("root")


func update(space: PhysicsDirectSpaceState3D, eye: Vector3, ball: Vector3, delta: float) -> void:
	if not _hidden.is_empty() and not is_instance_valid(_hidden.root):
		_views.clear()
		_hidden = {}
	var found := _around(space, eye, ball)
	if not found.is_empty():
		_out = 0.0
		if _hidden.get("root") != found.root:
			show_all()
			_hide(found)
	elif not _hidden.is_empty():
		_out += delta
		if _out >= LINGERS_S:
			show_all()


func show_all() -> void:
	for row: Array in _views:
		if is_instance_valid(row[0]):
			(row[0] as GeometryInstance3D).cast_shadow = row[1]
			PictureLayers.put((row[0] as GeometryInstance3D), row[2])
	_views.clear()
	_hidden = {}


func _hide(found: Dictionary) -> void:
	_hidden = found
	var all := (found.root as Node3D).find_children("*", "GeometryInstance3D", true, false)
	if found.root is GeometryInstance3D:
		all.append(found.root)
	for view: GeometryInstance3D in all:
		_views.append([view, view.cast_shadow, view.layers])
		# A piece without a shadow must not get one now, so it leaves every layer.
		if view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			PictureLayers.put(view, 0)
		else:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


# The closed building the lens stands in while the ball is outside it, or nothing.
func _around(space: PhysicsDirectSpaceState3D, eye: Vector3, ball: Vector3) -> Dictionary:
	_ray.hit_back_faces = false
	_ray.from = ball
	_ray.to = eye
	var hit := space.intersect_ray(_ray)
	if hit.is_empty():
		return {}
	var found := _building_of(hit.collider)
	if found.is_empty() or _under_roof(space, found, ball):
		return {}
	if not (found.box as AABB).has_point(eye):
		return found if _hides(space, found, eye, ball) else {}
	# A solid block ends no line that begins in it.
	_point.position = eye
	for row: Dictionary in space.intersect_point(_point, 4):
		if _building_of(row.collider).get("root") == found.root:
			return found
	if _hides(space, found, eye, ball):
		return found
	_ray.hit_back_faces = true
	var closed := 0
	var near := (found.box as AABB).grow(0.3)
	for way: Vector3 in [Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var aside := Vector3(way.y + absf(way.z), 0.0, absf(way.x)) * APART_M * 0.5
		var ends := 0
		for from: Vector3 in [eye - aside, eye + aside]:
			_ray.from = from
			_ray.to = from + way * near.size.length()
			var wall := space.intersect_ray(_ray)
			ends += int(not wall.is_empty() and near.has_point(wall.position))
		closed += int(ends == 2)
	return found if closed >= CLOSED else {}


# A ball that is in the building itself keeps it.
func _under_roof(space: PhysicsDirectSpaceState3D, found: Dictionary, ball: Vector3) -> bool:
	var box: AABB = found.box
	if not box.has_point(ball):
		return false
	_ray.hit_back_faces = true
	_ray.from = ball
	_ray.to = Vector3(ball.x, box.end.y + 1.0, ball.z)
	return not space.intersect_ray(_ray).is_empty()


# Whether the building stands before the whole ball. A beam or a post never does.
func _hides(space: PhysicsDirectSpaceState3D, found: Dictionary, eye: Vector3, ball: Vector3) -> bool:
	var side := (ball - eye).cross(Vector3.UP).normalized() * EDGE_M
	var ends := 0
	_ray.hit_back_faces = true
	for spot: Vector3 in [ball, ball + side, ball - side, ball + Vector3.UP * EDGE_M, ball - Vector3.UP * EDGE_M]:
		_ray.from = spot
		_ray.to = eye
		var wall := space.intersect_ray(_ray)
		ends += int(not wall.is_empty() and _building_of(wall.collider).get("root") == found.root)
	return ends >= HIDES


# The building a solid piece belongs to: the highest node over it that is still one building in size. Kept, so each
# piece is looked at once.
func _building_of(body: Object) -> Dictionary:
	if not body is StaticBody3D:
		return {}
	var id := body.get_instance_id()
	if not _known.has(id):
		if _known.size() > KNOWN_MOST:
			_known.clear()
		var found := {}
		var node: Node = body
		# What can be broken has its picture beside it, and that is all there is to it. The picture comes later than the
		# piece, so a piece without one is asked again.
		if body.has_meta("destructible_id"):
			var picture: Variant = body.get_meta("picture") if body.has_meta("picture") else null
			if not is_instance_valid(picture):
				return {}
			var own := _solid_box(body)
			node = null
			if own.size.x >= LEAST.x and own.size.y >= LEAST.y and own.size.z >= LEAST.z:
				found = {"root": picture, "box": own}
		while node is Node3D:
			var drawn := _box(node)
			if drawn.size.x > MOST.x or drawn.size.y > MOST.y or drawn.size.z > MOST.z:
				break
			var box := _solid_box(node) if drawn.has_volume() else AABB()
			# A tile of the ground is as large as a building, but nothing hangs on it that is drawn.
			if drawn.has_volume() and box.size.x >= LEAST.x and box.size.y >= LEAST.y and box.size.z >= LEAST.z:
				found = {"root": node, "box": box}
			node = node.get_parent()
		_known[id] = found
	var known: Dictionary = _known[id]
	return known if known.is_empty() or is_instance_valid(known.root) else {}


# What is solid in `node`, as a box in the world. Light rings and signs round a building are not in it.
func _solid_box(node: Node) -> AABB:
	var box := AABB()
	for piece: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
		var body := piece.get_parent() as StaticBody3D
		if body == null or body.collision_layer & WORLD_BIT == 0 or piece.disabled or piece.shape == null:
			continue
		var own: AABB = piece.global_transform * _shape_box(piece.shape)
		box = own if not box.has_volume() else box.merge(own)
	return box


# The box round `shape` alone. The engine would build a picture of its edges for that, which takes far longer than reading
# the points: 0.2 s for the ground of a park, in the frame the ground first comes before the lens.
func _shape_box(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		return AABB((shape as BoxShape3D).size * -0.5, (shape as BoxShape3D).size)
	var points := PackedVector3Array()
	if shape is ConcavePolygonShape3D:
		points = (shape as ConcavePolygonShape3D).get_faces()
	elif shape is ConvexPolygonShape3D:
		points = (shape as ConvexPolygonShape3D).points
	if points.is_empty():
		return shape.get_debug_mesh().get_aabb()
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	return box


# What `node` draws, as a box in the world. It stops as soon as that is too large for a building.
func _box(node: Node) -> AABB:
	var box := AABB()
	var left: Array[Node] = [node]
	while not left.is_empty():
		var next: Node = left.pop_back()
		if next is GeometryInstance3D and not next is GPUParticles3D and not next is CPUParticles3D and next.is_visible_in_tree():
			var own: AABB = (next as GeometryInstance3D).global_transform * (next as GeometryInstance3D).get_aabb()
			box = own if not box.has_volume() else box.merge(own)
			if box.size.x > MOST.x or box.size.z > MOST.z:
				break
		left.append_array(next.get_children())
	return box
