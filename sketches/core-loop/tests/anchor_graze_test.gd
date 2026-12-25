extends SceneTree
# smoke: timeout=150s fixed-fps=90

# A ball that brushes past a hook post of World 3 keeps rolling, and the hook meets what is drawn.
#   - every cairn of the Islands and every stone post of the Crown has fitted solids, never the plain 8 m block
#     (anchors/anchor_fit.json);
#   - the real ball rolls at 14 and 28 m/s so that it overlaps the post by 0.1 m, a graze, and by 0.3 m, a knock at
#     45 degrees, from eight sides. It is caught when it has less than half the speed left that a ball in the open has,
#     or clearly less than the drawn stone itself, taken as solid, would leave it. A side where the ball slips past that
#     stone untouched says nothing and is counted;
#   - a ball that brushes the round foot, 0.1 m of overlap, keeps 95 % of the speed a ball in the open has, on flat
#     ground and along a steep slope; a post without its foot goes red;
#   - a ray at a cairn's cream band, thrown from the ground 20 m away, ends within half a metre of the band's own height
#     or where the drawn stone stops it, too;
#     at a stone post, which has no band, a ray at its upper part ends within half a metre of the drawn rock,
#     on a side the rope takes;
#   - where a post stops a ball, from any side, at any height and from above, no more than 0.4 m is open between the ball
#     and the drawn stone;
#   - the foot of a stone post is in the ground all the way round;
#   - a plain 8 m block in place of a cairn, and of a stone post, goes red.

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
const BRUSH_KEEPS := 0.95
const SLOPE := 0.5
const UNTOUCHED := 0.03
const SOLID_BESIDE_M := 0.4
const DRAWN_LAYER := 1 << 30
const PLANTED := ["anchor_cairn b, 16 m", "anchor_hoodoo c, 9 m"]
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
		for result: Array in await _post(world, label, rows[label].duplicate()):
			_t.check(result[0], result[1], result[2])
	for label: String in PLANTED:
		var slope: Array = await _along_slope(world, rows[label].duplicate())
		_t.check("%s lets a ball brush past along a steep slope" % label, slope[0] >= BRUSH_KEEPS, slope[1])
	var bare: Array = await _along_slope(world, rows[PLANTED[0]].duplicate(), true)
	_t.check("%s without its round foot is found" % PLANTED[0], bare[0] < BRUSH_KEEPS - 0.1, bare[1])
	for label: String in PLANTED:
		var red := []
		for result: Array in await _post(world, label, rows[label].duplicate(), true):
			if not result[1]:
				red.append("%s: %s" % [result[0], result[2]])
		_t.check("a plain 8 m block in place of %s is found" % label, not red.is_empty(), " | ".join(red))
	world.free()
	quit(_t.verdict())


# [name, passed, detail] of each check of one post; as_block gives it the plain 8 m block for a solid.
func _post(world: Node3D, label: String, row: Dictionary, as_block := false) -> Array:
	row["at"] = [0, 0]
	row["yaw_deg"] = 0
	_player.reset_to(Vector3(60.0, 1.0, 60.0), Vector3.ZERO)
	var node: Node3D = ParkRecipes.place_row(row, world, func(_x: float, _z: float) -> float: return 0.0)
	var top := _mast(row, node)
	if as_block:
		_plant_block(row, node)
	for i in 2:
		await physics_frame
	var space := world.get_world_3d().direct_space_state
	var results := [_hook(space, label, row, node, top) if row["recipe"] == "anchor_cairn" else _hook_rock(space, label, row, node)]
	var stone := StaticBody3D.new()
	var cut := CollisionShape3D.new()
	cut.shape = ConcavePolygonShape3D.new()
	cut.shape.set_faces(_drawn(row, node))
	stone.add_child(cut)
	var solids: Array = await _rolls(world)
	stone.collision_layer = DRAWN_LAYER
	world.add_child(stone)
	for i in 2:
		await physics_frame
	results.append(_beside_stone(space, label, float(row["size"][1])))
	world.remove_child(node)
	world.remove_child(stone)
	stone.collision_layer = 1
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
		results.append(["%s lets a ball at %d m/s brush past" % [label, int(SPEEDS[s])], caught.is_empty() and slipped <= SIDES,
			"least left %.2f, on the drawn stone %.2f, in the open %.2f; %d slipped past the stone; %d caught: %s" % [solids[s].min(), stones[s].min(), _open[SPEEDS[s]], slipped, caught.size(), ", ".join(caught.slice(0, 5))]])
		var brushed: float = solids[s].slice(0, SIDES).min() / _open[SPEEDS[s]]
		results.append(["%s leaves a ball at %d m/s that brushes it 95 %%" % [label, int(SPEEDS[s])], brushed >= BRUSH_KEEPS, "least %.3f of the open" % brushed])
	stone.free()
	node.free()
	await physics_frame
	return results


# [least share of the open, detail] of a ball that brushes the post on its upper and its lower side, along a slope.
func _along_slope(world: Node3D, row: Dictionary, no_foot := false) -> Array:
	row["at"] = [0, 0]
	row["yaw_deg"] = 0
	_player.reset_to(Vector3(60.0, 100.0, 60.0), Vector3.ZERO)
	var level: Node3D = world.get_child(0)
	world.remove_child(level)
	var lean := Basis(Vector3.BACK, atan(SLOPE))
	var hill := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(200.0, 2.0, 200.0)
	hill.add_child(shape)
	hill.transform = Transform3D(lean, lean * Vector3.DOWN)
	world.add_child(hill)
	var node: Node3D = ParkRecipes.place_row(row, world, func(x: float, _z: float) -> float: return x * SLOPE)
	if no_foot:
		var body: CollisionObject3D = node.get_node("Collider")
		for owner_id in body.get_shape_owners().slice(0, 2):
			body.remove_shape_owner(owner_id)
	for i in 2:
		await physics_frame
	var space := world.get_world_3d().direct_space_state
	var speed: float = SPEEDS[-1]
	var least := INF
	var said := []
	for hand: float in [1.0, -1.0]:
		var way := lean * Vector3.BACK * hand
		var beside := way.cross(lean.y)
		var open := await _pass(way, beside * 40.0, speed, lean.y)
		# The slope draws the ball aside on its way to the post. It starts that much higher, to meet it by the same overlap.
		_player.reset_to(beside * 40.0 - way * FROM_M + lean.y * Tuning.RADIUS, way * speed)
		while way.dot(_player.shown_position()) < 0.0:
			await physics_frame
		var aside: float = beside.dot(_player.shown_position()) - 40.0
		var kept := await _pass(way, beside * (_edge(space, way, beside, lean.y) - OVERLAPS[0] - aside), speed, lean.y)
		least = minf(least, kept / open)
		said.append("%.2f of %.2f in the open, drawn %.2f m aside" % [kept, open, aside])
	node.free()
	hill.free()
	world.add_child(level)
	world.move_child(level, 0)
	await physics_frame
	return [least, ", ".join(said)]


# Swaps the fitted solids of a placed post for the block an unfitted one gets.
func _plant_block(row: Dictionary, node: Node3D) -> void:
	var body := node.get_node("Collider") as Node3D
	for solid in body.get_children():
		solid.free()
	var tall := float(row["size"][1]) + ParkRecipes.ANCHOR_SINK_M
	var block := CollisionShape3D.new()
	block.shape = BoxShape3D.new()
	block.shape.size = Vector3(ParkRecipes.ANCHOR_POST_M, tall, ParkRecipes.ANCHOR_POST_M)
	body.add_child(block)
	block.global_position = Vector3.UP * (tall * 0.5 - ParkRecipes.ANCHOR_SINK_M)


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
func _edge(space: PhysicsDirectSpaceState3D, way: Vector3, beside: Vector3, up := Vector3.UP) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = Tuning.RADIUS
	query.motion = way * FROM_M * 2.0
	var hits := 0.0
	var clear := 7.0
	while clear - hits > 0.01:
		var off := (hits + clear) * 0.5
		query.transform.origin = beside * off - way * FROM_M + up * (Tuning.RADIUS + 0.02)
		if space.cast_motion(query)[0] < 1.0:
			hits = off
		else:
			clear = off
	return hits


# The share of its speed the ball has left, whichever way it goes, after the time it needs for 16 m in the open.
func _pass(way: Vector3, off: Vector3, speed: float, up := Vector3.UP) -> float:
	_player.reset_to(off - way * FROM_M + up * Tuning.RADIUS, way * speed)
	for i in roundi(16.0 / speed * Engine.physics_ticks_per_second):
		await physics_frame
	var now: Vector3 = _player.body().linear_velocity
	return Vector2(now.x, now.z).length() / speed


# A ball comes at the post from all round at every height, and down on it from above. Where it is stopped, no more than
# SOLID_BESIDE_M is open between the ball and the drawn stone.
func _beside_stone(space: PhysicsDirectSpaceState3D, label: String, tall: float) -> Array:
	var starts := []		# [from, the way to the post]
	for high in ceili(tall):
		for k in 24:
			var out := Vector3.BACK.rotated(Vector3.UP, TAU * k / 24.0)
			for off: float in [-2.0, -1.0, 0.0, 1.0, 2.0]:
				starts.append([out * 15.0 + out.cross(Vector3.UP) * off + Vector3.UP * (Tuning.RADIUS + 0.05 + high), -out * 30.0])
	for x in range(-10, 11):
		for z in range(-10, 11):
			starts.append([Vector3(x * 0.5, tall + 5.0, z * 0.5), Vector3.DOWN * (tall + 3.9)])
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	ball.shape.radius = Tuning.RADIUS
	ball.exclude = [_player.body().get_rid()]
	ball.collision_mask = 1
	var near := PhysicsShapeQueryParameters3D.new()
	near.shape = SphereShape3D.new()
	near.collision_mask = DRAWN_LAYER
	var met := 0
	var far := []
	var worst := 0.0
	for start: Array in starts:
		ball.transform.origin = start[0]
		ball.motion = start[1]
		var share := space.cast_motion(ball)[1]
		if share >= 1.0:
			continue
		met += 1
		near.transform.origin = start[0] + start[1] * share
		var beside := SOLID_BESIDE_M
		near.shape.radius = Tuning.RADIUS + beside
		while beside < 3.0 and space.intersect_shape(near, 1).is_empty():
			beside += 0.05
			near.shape.radius = Tuning.RADIUS + beside
		if beside > SOLID_BESIDE_M:
			worst = maxf(worst, beside)
			far.append("%s %.2f m" % [near.transform.origin.snappedf(0.1), beside])
	return ["what stops a ball at %s is drawn within %.1f m" % [label, SOLID_BESIDE_M], met > 300 and far.is_empty(), "%d of %d stops, worst %.2f m: %s" % [far.size(), met, worst, ", ".join(far.slice(0, 6))]]


# Foot and top of the cream band of a placed cairn.
func _band(row: Dictionary) -> Vector2:
	var stretch := (float(row["size"][1]) + ParkRecipes.ANCHOR_SINK_M) / 10.0
	return (BAND + Vector2.ONE) * stretch - Vector2.ONE * ParkRecipes.ANCHOR_SINK_M


# The mast carries the band. Its middle is that of the stone drawn over the band.
func _mast(row: Dictionary, node: Node3D) -> Vector3:
	var high := _band(row).y
	var top := Vector3.ZERO
	var n := 0
	for p: Vector3 in _drawn(row, node):
		if p.y > high:
			top += p
			n += 1
	return top / n if n > 0 else Vector3.INF


func _hook(space: PhysicsDirectSpaceState3D, label: String, row: Dictionary, node: Node3D, top: Vector3) -> Array:
	var drawn := TriangleMesh.new()
	drawn.create_from_faces(_drawn(row, node))
	var low := _band(row).x
	var high := _band(row).y
	var missed := []
	var worst := 0.0
	for k in 36 if top.is_finite() else 0:
		var from := Vector3.BACK.rotated(Vector3.UP, TAU * k / 36.0) * 20.0 + Vector3.UP
		var to := Vector3(top.x, (low + high) * 0.5, top.z)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + (to - from) * 1.2))
		var rock := drawn.intersect_ray(from, (to - from).normalized())
		var on_stone: bool = not hit.is_empty() and not rock.is_empty() and rock.position.distance_to(hit.position) < 0.8
		if hit.is_empty() or ((hit.position.y < low - 0.5 or hit.position.y > high + 0.5) and not on_stone):
			worst = INF if hit.is_empty() else maxf(worst, maxf(low - hit.position.y, hit.position.y - high))
			missed.append("%d: %s" % [k * 10, "nothing" if hit.is_empty() else "%.1f m high, drawn %s" % [hit.position.y, "none" if rock.is_empty() else "%.1f" % rock.position.y]])
	return ["the hook meets %s at its cream band" % label, top.is_finite() and missed.is_empty(), "band %.1f to %.1f m; %d of 36 missed, at most %.2f m beside: %s" % [low, high, missed.size(), worst, ", ".join(missed.slice(0, 4))]]


func _hook_rock(space: PhysicsDirectSpaceState3D, label: String, row: Dictionary, node: Node3D) -> Array:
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
	return ["the hook meets %s where it is drawn" % label, met >= 90 and missed.is_empty(), "%d rays, at most %.2f m beside; %d missed: %s" % [met, worst, missed.size(), ", ".join(missed.slice(0, 4))]]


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
