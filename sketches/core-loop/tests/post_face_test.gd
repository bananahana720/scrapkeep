extends SceneTree
# smoke: timeout=150s

# A rolling ball touches the rock it sees. Every stone post of the Crown and every cairn of the Islands stands on its
# park's own ground, and a sphere of the ball's size comes in along that ground from eight sides, once against the post's
# solids and once against its drawn mesh. The two first touches lie at most half a metre apart.
# A plain 8 m block, which the slimmer rocks once stood in, goes red.

const T := preload("res://tests/support/t.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const Bake := preload("res://tools/park_cliff_bake.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const POSTS := {"anchor_hoodoo": "park_crown", "anchor_cairn": "park_islands"}
const LEAST := {"anchor_hoodoo": 22, "anchor_cairn": 9}
const SIDES := 8
const APART_M := 0.5
const FROM_M := 12.0
const STEP_M := 0.05
const SOLID := 1 << 20
const DRAWN := 1 << 21

var _t := T.new("post_face_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for recipe: String in POSTS:
		await _park(recipe, POSTS[recipe])
	quit(_t.verdict())


func _park(recipe: String, id: String) -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % id))
	var heights: PackedFloat32Array = Bake.read_ground("res://assets/park/" + id).heights
	var ground := func(x: float, z: float) -> float: return Terrain.grid_height(heights, x, z)
	var zones := ParkRecipes.clear_zones(park)
	var seen := 0
	var kinds := {}
	for row: Dictionary in park["park_rows"]:
		if row.get("recipe", "") != recipe:
			continue
		var world := Node3D.new()
		root.add_child(world)
		var node := ParkRecipes.place_anchor_field(row, world, ground, zones)
		var feet := _dress(world, node, row, ground, zones)
		await physics_frame
		await physics_frame
		for foot: Vector3 in feet:
			seen += 1
			var gaps := _gaps(world, foot, ground)
			var label := "%s %s, %s m (%s)" % [recipe, ParkRecipes.ANCHOR_VARIANTS[ParkRecipes.anchor_variant(row)], row["size"][1], row["id"]]
			_t.check("%s: solid and drawn rock meet the ball at the same place" % label, gaps.all(func(gap: float) -> bool: return absf(gap) <= APART_M),
				"air before the rock %s" % " ".join(gaps.map(func(gap: float) -> String: return "%.2f" % gap)))
			var kind := "%s %s" % [ParkRecipes.anchor_variant(row), row["size"][1]]
			if not kinds.has(kind):
				kinds[kind] = true
				await _planted(world, node, foot, ground, label)
		world.free()
	_t.check("%s: every one of its posts was measured" % id, seen >= LEAST[recipe], "%d posts" % seen)


# Moves the solids to a layer of their own and gives the drawn mesh a body on another. Returns where the posts stand.
# Headless Godot forgets what a MultiMesh was given, so the transforms come from the function that made them.
func _dress(world: Node3D, node: Node3D, row: Dictionary, ground: Callable, zones: Array) -> Array:
	for body: CollisionObject3D in node.find_children("*", "CollisionObject3D", true, false):
		body.collision_layer = SOLID
	if node is CollisionObject3D:
		node.collision_layer = SOLID
	var views := node.find_children("Posts*", "MultiMeshInstance3D", true, false)
	_t.check("%s is drawn as one batch" % row["id"], views.size() == 1)
	var draws := ParkRecipes.anchor_draws(row, ParkRecipes.anchor_posts(row, zones), ground, node.transform, true)
	_t.eq("%s draws as many posts as it places" % row["id"], (views[0] as MultiMeshInstance3D).multimesh.instance_count, draws.size())
	var feet := []
	for draw: Transform3D in draws:
		var xf := node.global_transform * draw
		var faces: PackedVector3Array = views[0].multimesh.mesh.get_faces()
		for i in faces.size():
			faces[i] = xf * faces[i]
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		_body(world, shape, Vector3.ZERO, DRAWN)
		feet.append(xf.origin)
	return feet


func _body(world: Node3D, shape: Shape3D, at: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var holder := CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	body.position = at
	world.add_child(body)
	return body


# How much sooner the ball meets the solid than the drawn rock, from each side.
func _gaps(world: Node3D, foot: Vector3, ground: Callable) -> Array:
	return range(SIDES).map(func(side: int) -> float:
		var way := Vector2.from_angle(TAU * side / SIDES)
		return _touch(world, foot, ground, way, DRAWN) - _touch(world, foot, ground, way, SOLID))


# How far the ball comes from FROM_M away before it touches something on this layer, FROM_M if it meets nothing.
func _touch(world: Node3D, foot: Vector3, ground: Callable, way: Vector2, layer: int) -> float:
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = SphereShape3D.new()
	ask.shape.radius = Tuning.RADIUS
	ask.margin = 0.0
	ask.collision_mask = layer
	for i in int(FROM_M / STEP_M):
		var at := Vector2(foot.x, foot.z) + way * (FROM_M - i * STEP_M)
		ask.transform.origin = Vector3(at.x, ground.call(at.x, at.y) + Tuning.RADIUS, at.y)
		if not world.get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty():
			return i * STEP_M
	return FROM_M


func _planted(world: Node3D, node: Node3D, foot: Vector3, ground: Callable, label: String) -> void:
	for body: CollisionObject3D in node.find_children("*", "CollisionObject3D", true, false):
		body.collision_layer = 0
	if node is CollisionObject3D:
		node.collision_layer = 0
	var block := BoxShape3D.new()
	block.size = Vector3(ParkRecipes.ANCHOR_POST_M, 12.0, ParkRecipes.ANCHOR_POST_M)
	_body(world, block, foot, SOLID)
	await physics_frame
	await physics_frame
	var gaps := _gaps(world, foot, ground)
	_t.check("%s: a plain block in its place is found" % label, gaps.any(func(gap: float) -> bool: return gap > APART_M), "%.2f m of air" % gaps.max())
