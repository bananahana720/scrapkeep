extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const T := preload("res://tests/support/t.gd")

# The flume's timber grapple posts collide as their drawn shaft, not as the 8 m box (tools/qa/invisible_walls.gd, 30 Oct):
# the crane booms (size 40) kept the box because their low band fitted it, while the drawn
# shaft above is about 4.5 m across, so a ball on the mesa rim beside a boom stopped in 1.75-2 m of visible air.
# The post on the east butte (size 22) had the plain box, too.
# anchor_fit.py now fits world 1 timber posts by their upper air too. On the built stage, a point 3 m off each post's
# axis at mid-shaft is clear of every collider on all four sides, and the axis itself still collides. A point, not the
# ball: the shaft's half-width is 1.95-2.25 m, so this proves the 8 m box (half-width 4) is gone, not a full ball's clearance.

const ROWS := {"crane_booms": 40.0, "east_butte": 22.0}
# The place of the post on the east butte is kept clear for a route, so its row is fitted and stands up nothing.
# Row -> the posts that stand today.
const STANDING := {"crane_booms": 3}
const OFF_M := 3.0
const SHAFT_R := 2.5

var _t := T.new("flume_post_walls_test")


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("--hz="))
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	for row: Dictionary in park["park_rows"]:
		if ROWS.has(String(row["id"])):
			_t.eq("%s is a size %d timber field" % [row["id"], ROWS[row["id"]]], float(row["size"][1]), ROWS[row["id"]])
			var fit := ParkRecipes.anchor_fit_boxes(row)
			_t.check("%s has fitted post boxes (%d)" % [row["id"], fit.size()], fit.size() >= 4)
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	var waited := 0
	while waited < 3000 and not (terrain.rows_ready(2) and terrain.is_ready(2) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	game.player.body().freeze = true
	game.player.body().global_position = Vector3(0.0, -5000.0, 0.0)
	for i in 3:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var zones := ParkRecipes.clear_zones(park)
	for id: String in STANDING:
		var node := game.find_child("Park_" + id, true, false) as Node3D
		_t.check("%s is built" % id, node != null)
		if node == null:
			continue
		var expected := PackedVector2Array()
		for row: Dictionary in park["park_rows"]:
			if String(row["id"]) == id:
				expected = ParkRecipes.anchor_posts(row, zones)
		var tall := float(ROWS[id]) + ParkRecipes.ANCHOR_SINK_M
		var shapes := ParkRecipes.collider_shapes(node.get_node("Collider"))
		var posts := _hull_posts(shapes)
		var missing := _missing_hull_posts(expected, posts)
		_t.check("%s has a hull collider for every placed post (%d/%d, missing: %s)" % [id, posts.size(), expected.size(), str(missing)],
			not expected.is_empty() and missing.is_empty() and posts.size() == expected.size())
		if not posts.is_empty():
			var drop_p: Vector3 = posts[posts.size() - 1]
			var thinned := posts.filter(func(o: Vector3) -> bool: return o != drop_p)
			_t.eq("%s planted: a post without a hull collider is caught" % id, _missing_hull_posts(expected, thinned).size(), 1)
		_t.check("%s stands with the posts it reports (%d, at least %d)" % [id, posts.size(), STANDING[id]],
			posts.size() >= int(STANDING[id]) and posts.size() == int(node.get_meta("anchor_posts", 0)))
		var clear := 0
		var blocked: Array = []
		var axis_hits := 0
		for p: Vector3 in posts:
			# A hull's origin is the post foot (anchor_hulls: h metres above the ground sample).
			var mid := p + Vector3.UP * tall * 0.5
			axis_hits += 1 if _solid(space, mid) else 0
			for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				var q: Vector3 = mid + d * OFF_M
				# A neighbour within a shaft's reach of the point (the trestles' doubled posts) is its own solid.
				if posts.any(func(o: Vector3) -> bool: return o != p and Vector2(o.x - q.x, o.z - q.z).length() < SHAFT_R):
					continue
				if _solid(space, q):
					blocked.append([snappedf(q.x, 0.1), snappedf(q.y, 0.1), snappedf(q.z, 0.1)])
				else:
					clear += 1
		_t.eq("%s: every post's axis collides at mid-shaft" % id, axis_hits, posts.size())
		_t.check("%s: %d points %.0f m off a post's axis at mid-shaft are clear (blocked: %s)" % [id, clear, OFF_M, str(blocked.slice(0, 4))],
			blocked.is_empty() and clear >= posts.size())
	await _guardrail_roll(game)
	game.free()
	quit(_t.verdict())


## mesa_rim_road's sluice_conduit guardrail (park_flume.json): sliding at 15 deg across >=4 joints from either side
## keeps >=80% speed along the rail with <=2 m/s lost in any single tick, head-on at 20 m/s never passes through,
## and a planted 10 deg / 0.3 m jutted box breaks the slide check.
func _guardrail_roll(game) -> void:
	var road := game.find_child("Park_mesa_rim_road", true, false) as Node3D
	_t.check("mesa_rim_road is built", road != null)
	if road == null:
		return
	var solid := road.get_node_or_null("sluice_conduit_solid") as StaticBody3D
	_t.check("mesa_rim_road has sluice_conduit_solid", solid != null and solid.get_child_count() >= 5)
	if solid == null:
		return
	var yaw := deg_to_rad(39.8)
	var b := Basis(Vector3.UP, yaw)
	var fwd := b.z.normalized()
	var right := b.x.normalized()
	var rail_origin := Vector3(-370.0, 0.0, -340.0) + right * 7.65
	var terrain = game.ctx.terrain
	game.player.body().freeze = false
	var hz := Engine.physics_ticks_per_second
	for side_info: Array in [["road", -1.0], ["outer", 1.0]]:
		var res := await _slide_rail(game, terrain, rail_origin, fwd, right, float(side_info[1]), true)
		print("GUARDRAIL_SLIDE hz=%d side=%s start_along=%.2f end_along=%.2f kept=%.1f%% max_tick_loss=%.2f dist_along=%.1f joints=%d hit=%s" % [
			hz, side_info[0], res["start"], res["end"], res["kept"] * 100.0, res["max_loss"], res["dist"], res["joints"], res["hit"]])
		_t.check("sluice_conduit %s side @ %d Hz crosses >=4 joints (%d, %.1f m)" % [side_info[0], hz, res["joints"], res["dist"]],
			res["hit"] and res["joints"] >= 4)
		_t.check("sluice_conduit %s side @ %d Hz keeps >=80%% along-rail speed (%.1f%%: %.2f -> %.2f)" % [side_info[0], hz, res["kept"] * 100.0, res["start"], res["end"]],
			res["kept"] >= 0.80)
		_t.check("sluice_conduit %s side @ %d Hz loses <=2 m/s in one tick (%.2f m/s)" % [side_info[0], hz, res["max_loss"]],
			res["max_loss"] <= 2.0)
	# Head-on at 20 m/s in the middle of bay 6 (s = 4.5 m) from road side (-right)
	var mid_bay := rail_origin + fwd * 4.5
	var head_start := mid_bay - right * 5.0
	head_start.y = float(terrain.height(head_start.x, head_start.z)) + 1.05
	game.player.source.hold = {}
	game.player.reset_to(head_start, Vector3.ZERO)
	game.player.set_velocity_now(right * 20.0)
	var min_signed := INF
	for _i in int(1.5 * hz):
		await physics_frame
		var bp: Vector3 = game.player.shown_position()
		min_signed = minf(min_signed, (bp - rail_origin).dot(-right))
	print("GUARDRAIL_HEADON hz=%d min_signed=%.2fm (>0 stayed on road side)" % [hz, min_signed])
	_t.check("sluice_conduit head-on 20 m/s @ %d Hz does not pass through (min %.2f m)" % [hz, min_signed], min_signed > 0.5)
	# Planted fault: turn bay 5 box 10 deg and push 0.3 m toward the road side, verify slide catches or loses speed.
	var fault_shape := solid.get_child(4) as CollisionShape3D
	var saved_xf := fault_shape.transform
	fault_shape.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(10.0)) * saved_xf.basis, saved_xf.origin - Vector3(0.3, 0.0, 0.0))
	for _i in 2:
		await physics_frame
	var fault_res := await _slide_rail(game, terrain, rail_origin, fwd, right, -1.0, true)
	fault_shape.transform = saved_xf
	print("GUARDRAIL_PLANTED hz=%d start_along=%.2f end_along=%.2f kept=%.1f%% max_tick_loss=%.2f dist_along=%.1f" % [
		hz, fault_res["start"], fault_res["end"], fault_res["kept"] * 100.0, fault_res["max_loss"], fault_res["dist"]])
	_t.check("planted: bay turned 10 deg / pushed 0.3 m fails slide guard (kept %.1f%%, loss %.2f m/s)" % [
		fault_res["kept"] * 100.0, fault_res["max_loss"]],
		fault_res["kept"] < 0.80 or fault_res["max_loss"] > 2.0)


func _slide_rail(game, terrain, rail_origin: Vector3, fwd: Vector3, right: Vector3, side_sign: float, trace := false) -> Dictionary:
	var hz := Engine.physics_ticks_per_second
	var start := rail_origin + fwd * (-50.0) + right * (side_sign * 4.2)
	start.y = float(terrain.height(start.x, start.z)) + 1.05
	var dir := (fwd * cos(deg_to_rad(15.0)) - right * side_sign * sin(deg_to_rad(15.0))).normalized()
	game.player.source.hold = {}
	game.player.reset_to(start, Vector3.ZERO)
	game.player.set_velocity_now(dir * 20.0)
	var hit := false
	var contact_s := 0.0
	var start_along := 0.0
	var prev_along := 0.0
	var max_loss := 0.0
	var end_along := 0.0
	var cur_s := -50.0
	for tick in int(4.0 * hz):
		await physics_frame
		var bp: Vector3 = game.player.shown_position()
		var bv: Vector3 = game.player.state.velocity
		var along := bv.dot(fwd)
		var off := (bp - rail_origin).dot(right * side_sign)
		cur_s = (bp - rail_origin).dot(fwd)
		if not hit and off <= 1.45:
			hit = true
			contact_s = cur_s
			start_along = prev_along if prev_along > 5.0 else along
			prev_along = along
			if trace:
				print("  CONTACT side=%.0f tick=%d s=%.2f off=%.2f along=%.2f v=%s" % [side_sign, tick, cur_s, off, along, bv])
		elif hit:
			var loss := prev_along - along
			if trace and loss > 0.5:
				print("  LOSS side=%.0f tick=%d s=%.2f off=%.2f along=%.2f loss=%.2f" % [side_sign, tick, cur_s, off, along, loss])
			max_loss = maxf(max_loss, loss)
			prev_along = along
			end_along = along
			if cur_s - contact_s >= 42.0 or cur_s >= 50.0:
				break
		else:
			prev_along = along
	var dist := cur_s - contact_s if hit else 0.0
	var joints := int(floor(dist / 9.0))
	var kept := (end_along / start_along) if start_along > 0.01 else 0.0
	return {"hit": hit, "start": start_along, "end": end_along, "kept": kept, "max_loss": max_loss, "dist": dist, "joints": joints}


func _hull_posts(shapes: Array) -> Array:
	var posts: Array = []
	var seen := {}
	for s: Dictionary in shapes:
		var at: Vector3 = (s["global_transform"] as Transform3D).origin
		var key := Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0))
		if s["shape"] is ConvexPolygonShape3D and not seen.has(key):
			seen[key] = true
			posts.append(at)
	return posts


func _missing_hull_posts(expected: PackedVector2Array, posts: Array) -> Array:
	var missing: Array = []
	for e: Vector2 in expected:
		if not posts.any(func(p: Vector3) -> bool: return Vector2(p.x - e.x, p.z - e.y).length() < 0.2):
			missing.append([snappedf(e.x, 0.1), snappedf(e.y, 0.1)])
	return missing


func _solid(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = p
	q.collision_mask = 1
	# The ground can rise past mid-shaft beside a post on a slope; only placed colliders count.
	for hit in space.intersect_point(q, 8):
		var body = hit.get("collider")
		if body is Node and String((body as Node).get_parent().name) != "Tiles":
			return true
	return false
