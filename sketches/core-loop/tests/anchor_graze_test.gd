extends SceneTree
# smoke: timeout=150s fixed-fps=90

# A ball that brushes past a hook post of World 3 keeps rolling, and the hook meets what is drawn.
#   - every cairn of the Islands and every stone post of the Crown has fitted solids, never the plain 8 m block
#     (anchors/anchor_fit.json);
#   - the real ball rolls at 14 and 28 m/s so that it overlaps the post by 0.1 m, a graze, and by 0.3 m, a knock at
#     45 degrees, from eight sides. It is caught when it has less than half the speed left that a ball in the open has,
#     or clearly less than the drawn stone itself, taken as solid, would leave it. A side where the ball slips past that
#     stone untouched says nothing and is counted;
#   - a ray at a cairn's cream band, thrown from the ground 20 m away, ends within half a metre of the band's own height
#     or where the drawn stone stops it, too;
#     at a stone post, which has no band, a ray at its upper part ends within half a metre of the drawn rock,
#     on a side the rope takes;
#   - one ray in ten may miss that, by less than BESIDE_M: a convex solid spans a notch in the side of a stone;
#   - the foot of a stone post is in the ground all the way round.

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

const Augments := preload("res://src/movement/augments.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Bake := preload("res://tools/park_cliff_bake.gd")

const POSTS := {"anchor_cairn": "park_islands", "anchor_hoodoo": "park_crown"}
const SPEEDS := [14.0, 28.0]
const OVERLAPS := [0.1, 0.3]
const SIDES := 8
const FROM_M := 9.0
const KEEPS := 0.5
const CLEARLY := 0.15
const UNTOUCHED := 0.03
const MAY_MISS := 0.1
const BESIDE_M := 1.6
# Foot and top of the band on the authored post, y -1 to 9 (tools/blender/park/anchors.py cairn()).
const BAND := Vector2(7.15, 8.2)

var _t := T.new("anchor_graze_test")
var _player: Node3D
var _open := {}		# speed -> the share a ball keeps that meets nothing


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rows := {}
	for recipe: String in POSTS:
		var plain := []
		var kinds := {}
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % POSTS[recipe]))
		for row: Dictionary in park["park_rows"]:
			if row.get("recipe", "") != recipe:
				continue
			if ParkRecipes.anchor_fit_boxes(row).is_empty():
				plain.append(row["id"])
			kinds["%s %s, %d m" % [recipe, ParkRecipes.ANCHOR_VARIANTS[ParkRecipes.anchor_variant(row)], int(row["size"][1])]] = row
		_t.check("%s stands in the park and none is a plain block" % recipe, kinds.size() >= 3 and plain.is_empty(), str(plain))
		rows.merge(kinds)
		if recipe == "anchor_hoodoo":
			_feet(park, POSTS[recipe])
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(200.0, 2.0, 200.0)
	floor_body.add_child(shape)
	floor_body.position.y = -1.0
	world.add_child(floor_body)
	_player = PlayerBall.new()
	world.add_child(_player)
	_player.setup(Tuning.new(), Events.new(), Vector3.UP)
	for i in 2:
		await physics_frame
	for speed: float in SPEEDS:
		_open[speed] = await _pass(Vector3.BACK, Vector3(60.0, 0.0, 0.0), speed)
	for label: String in rows:
		await _post(world, label, rows[label].duplicate())
	world.free()
	quit(_t.verdict())


func _post(world: Node3D, label: String, row: Dictionary) -> void:
	row["at"] = [0, 0]
	row["yaw_deg"] = 0
	_player.reset_to(Vector3(60.0, 1.0, 60.0), Vector3.ZERO)
	var node: Node3D = ParkRecipes.place_row(row, world, func(_x: float, _z: float) -> float: return 0.0)
	for i in 2:
		await physics_frame
	if row["recipe"] == "anchor_cairn":
		_hook(world.get_world_3d().direct_space_state, label, row, node)
	else:
		_hook_rock(world.get_world_3d().direct_space_state, label, row, node)
	var stone := StaticBody3D.new()
	var cut := CollisionShape3D.new()
	cut.shape = ConcavePolygonShape3D.new()
	cut.shape.set_faces(_drawn(row, node))
	stone.add_child(cut)
	var solids: Array = await _rolls(world)
	world.remove_child(node)
	world.add_child(stone)
	for i in 2:
		await physics_frame
	var stones: Array = await _rolls(world)
	for s in SPEEDS.size():
		var caught := []
		var slipped := 0
		for i in OVERLAPS.size() * SIDES:
			var kept: float = solids[s][i]
			var touched: bool = stones[s][i] < _open[SPEEDS[s]] - UNTOUCHED
			slipped += 0 if touched else 1
			if kept < KEEPS * float(_open[SPEEDS[s]]) or (touched and kept < stones[s][i] - CLEARLY):
				caught.append("side %d, %.1f m: %.2f, on the drawn stone %.2f" % [i % SIDES, OVERLAPS[i / SIDES], kept, stones[s][i]])
		_t.check("%s lets a ball at %d m/s brush past" % [label, int(SPEEDS[s])], caught.is_empty() and slipped <= SIDES,
			"least left %.2f, on the drawn stone %.2f, in the open %.2f; %d slipped past the stone; %d caught: %s" % [solids[s].min(), stones[s].min(), _open[SPEEDS[s]], slipped, caught.size(), ", ".join(caught.slice(0, 5))])
	stone.free()
	node.free()
	await physics_frame


# For each speed the share of it that is left after every overlap and side, on whatever stands in the middle now.
func _rolls(world: Node3D) -> Array:
	var space := world.get_world_3d().direct_space_state
	var out := []
	for speed: float in SPEEDS:
		var left := []
		for overlap: float in OVERLAPS:
			for k in SIDES:
				var way := Vector3.BACK.rotated(Vector3.UP, TAU * k / SIDES)
				var beside := way.cross(Vector3.UP)
				left.append(await _pass(way, beside * (_edge(space, way, beside) - overlap), speed))
		out.append(left)
	return out


# The triangles of a placed post as they are drawn.
func _drawn(row: Dictionary, node: Node3D) -> PackedVector3Array:
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var at: Transform3D = node.global_transform * ParkRecipes.anchor_draws(row, ParkRecipes.anchor_posts(row), flat, node.transform, true)[0]
	var faces := PackedVector3Array()
	for p: Vector3 in (node.get_node("Posts") as MultiMeshInstance3D).multimesh.mesh.get_faces():
		faces.append(at * p)
	return faces


# How far beside the middle a ball just clears the post.
func _edge(space: PhysicsDirectSpaceState3D, way: Vector3, beside: Vector3) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = Tuning.RADIUS
	query.motion = way * FROM_M * 2.0
	var hits := 0.0
	var clear := 7.0
	while clear - hits > 0.01:
		var off := (hits + clear) * 0.5
		query.transform.origin = beside * off - way * FROM_M + Vector3.UP * (Tuning.RADIUS + 0.02)
		if space.cast_motion(query)[0] < 1.0:
			hits = off
		else:
			clear = off
	return hits


# The share of its speed the ball has left, whichever way it goes, after the time it needs for 16 m in the open.
func _pass(way: Vector3, off: Vector3, speed: float) -> float:
	_player.reset_to(off - way * FROM_M + Vector3.UP * Tuning.RADIUS, way * speed)
	for i in roundi(16.0 / speed * Engine.physics_ticks_per_second):
		await physics_frame
	var now: Vector3 = _player.body().linear_velocity
	return Vector2(now.x, now.z).length() / speed


func _hook(space: PhysicsDirectSpaceState3D, label: String, row: Dictionary, node: Node3D) -> void:
	var tall := float(row["size"][1])
	var drawn := TriangleMesh.new()
	drawn.create_from_faces(_drawn(row, node))
	var stretch := (tall + ParkRecipes.ANCHOR_SINK_M) / 10.0
	var low := (BAND.x + 1.0) * stretch - ParkRecipes.ANCHOR_SINK_M
	var high := (BAND.y + 1.0) * stretch - ParkRecipes.ANCHOR_SINK_M
	# The mast carries the band. Its middle is that of the highest solid.
	var top := Vector3.ZERO
	var n := 0
	for solid: Dictionary in ParkRecipes.collider_shapes(node):
		if solid.shape is ConvexPolygonShape3D:
			for p: Vector3 in solid.shape.points:
				if p.y > high:
					top += node.global_transform * solid.transform * p
					n += 1
	var missed := []
	var worst := 0.0
	for k in 36 if n > 0 else 0:
		var from := Vector3.BACK.rotated(Vector3.UP, TAU * k / 36.0) * 20.0 + Vector3.UP
		var to := Vector3(top.x / n, (low + high) * 0.5, top.z / n)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + (to - from) * 1.2))
		var rock := drawn.intersect_ray(from, (to - from).normalized())
		var on_stone: bool = not hit.is_empty() and not rock.is_empty() and rock.position.distance_to(hit.position) < 0.8
		if hit.is_empty() or ((hit.position.y < low - 0.5 or hit.position.y > high + 0.5) and not on_stone):
			worst = INF if hit.is_empty() else maxf(worst, maxf(low - hit.position.y, hit.position.y - high))
			missed.append("%d: %s" % [k * 10, "nothing" if hit.is_empty() else "%.1f m high, drawn %s" % [hit.position.y, "none" if rock.is_empty() else "%.1f" % rock.position.y]])
	_t.check("the hook meets %s at its cream band" % label, n > 0 and missed.size() <= 36 * MAY_MISS and worst < BESIDE_M, "band %.1f to %.1f m; %d of 36 missed, at most %.2f m beside: %s" % [low, high, missed.size(), worst, ", ".join(missed.slice(0, 4))])


func _hook_rock(space: PhysicsDirectSpaceState3D, label: String, row: Dictionary, node: Node3D) -> void:
	var tall := float(row["size"][1])
	var drawn := TriangleMesh.new()
	drawn.create_from_faces(_drawn(row, node))
	var missed := []
	var worst := 0.0
	var met := 0
	for share: float in [0.7, 0.8, 0.9]:
		for k in 36:
			var from := Vector3.BACK.rotated(Vector3.UP, TAU * k / 36.0) * 20.0 + Vector3.UP
			var way := (Vector3.UP * tall * share - from).normalized()
			var rock := drawn.intersect_ray(from, way)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * 40.0))
			if rock.is_empty():
				continue
			met += 1
			var off := INF if hit.is_empty() else (hit.position as Vector3).distance_to(rock.position)
			worst = maxf(worst, off)
			if off > 0.5:
				missed.append("%d at %.1f m: %.2f m" % [k * 10, tall * share, off])
			elif hit.normal.y > Augments.WALKABLE_Y:
				missed.append("%d at %.1f m: too flat for the rope" % [k * 10, tall * share])
	_t.check("the hook meets %s where it is drawn" % label, met >= 90 and missed.size() <= met * MAY_MISS and worst < BESIDE_M, "%d rays, at most %.2f m beside; %d missed: %s" % [met, worst, missed.size(), ", ".join(missed.slice(0, 4))])


# The lowest ring of a stone post, in all four quarter turns, against the park's own ground.
func _feet(park: Dictionary, id: String) -> void:
	var heights: PackedFloat32Array = Bake.read_ground("res://assets/park/" + id).heights
	var ground := func(x: float, z: float) -> float: return Terrain.grid_height(heights, x, z)
	var hung := []
	var posts := 0
	for row: Dictionary in park["park_rows"]:
		if row.get("recipe", "") != "anchor_hoodoo":
			continue
		var holder := Node3D.new()
		root.add_child(holder)
		var node: Node3D = ParkRecipes.place_row(row, holder, ground)
		var mesh: Mesh = (node.get_node("Posts") as MultiMeshInstance3D).multimesh.mesh
		var low := mesh.get_aabb().position.y + 0.1
		for draw: Transform3D in ParkRecipes.anchor_draws(row, ParkRecipes.anchor_posts(row), ground, node.transform, true):
			posts += 1
			var air := -INF
			for p: Vector3 in mesh.get_faces():
				if p.y < low:
					var at: Vector3 = node.global_transform * draw * p
					air = maxf(air, at.y - ground.call(at.x, at.z))
			if air > 0.0:
				hung.append("%s %.2f m" % [row["id"], air])
		holder.free()
	_t.check("the foot of every stone post is in the ground", posts >= 20 and hung.is_empty(), "%d posts; air under %s" % [posts, ", ".join(hung)])
