extends SceneTree

# PLANT --plant-feet -> [(f) every exposed foot sits on the ground]
# PLANT --plant-sawn -> [(m) no crossed brace runs into the ground before it reaches a post]
# PLANT --plant-soil -> [(n) no reeds of a leak stand on a flat slab]
# PLANT --plant-between -> [(h) a ball passes between every bent pair]
# PLANT --plant-footing-solid -> [(k) every block lies in the ground and none is solid]
# The timber and concrete footings under the Flume's trough, on the park's own row and the real baked terrain.
# (a) nothing of a cradle stands inside the trough, where a ball would seem to hit it and roll through;
# (b) where a bend's inside wall is low, the cradle ends at that wall, so the view over it stays open;
# (c) the legs reach the ground under every bent;
# (d) the outer face of the staves is a front face, so it opens up when it comes between the camera and the ball;
# (e) the walkway's boards and the footings show their outsides, never their insides;
# (f) on the real Flume terrain, no exposed foot of trough_big hangs over the ground AND all 4 bottom corners are
#     buried within 0.3 m (no corner hanging in the air on steep walls);
# (g) every standing leg collider reaches down into its footing block (<= 0.3 m above block top);
# (h) a ball passes between every bent pair's Legs and Footings colliders (replaces retired park_flume_piers_test.gd);
# (i) the drawn footing blocks have unique Footings_Span* names, stay visible to TroughFeet.FAR_M, and carry both
#     stone and sluice_iron surfaces;
# (j) every span with legs has a footing view;
# (k) every corner of a block's top lies within LIP_M of the ground, and no block is solid: the ground carries the ball;
# (l) every Legs collider bottom (including Bridge/Legs) sits on or below ground (<= 0.3 m above ground);
# (m) no crossed brace runs into the ground before it reaches a post, where it would look sawn off;
# (n) no reeds of a leak stand on a flat slab of earth, which would hang in the air on a slope.

const Trough := preload("res://src/world/trough.gd")
const TroughBridge := preload("res://src/world/trough_bridge.gd")
const TroughCourse := preload("res://src/world/trough_course.gd")
const TroughTimber := preload("res://src/presentation/trough_timber.gd")
const TroughFeet := preload("res://src/presentation/trough_feet.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const DEEP_M := 31.0
const OVER_M := 0.25
const INSIDE_M := 6.98
const FOOT_GAP_M := 0.3
const LIP_M := 0.1
const BALL_CLEARANCE_M := 0.1
const TEST_LAYER := 1 << 30
const TABLE := {"DEFS": [{"stage": 1, "world": 1, "map": "park_flume"}]}
const EXPECTED_CHECKS := 15

var _t := preload("res://tests/support/t.gd").new("trough_timber_test")


class _FakeCtx extends RefCounted:
	var terrain
	var events
	var camera = null


class _FakeEvents extends RefCounted:
	signal world_fact(id: String, at: Vector3)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	var trough := Trough.from_row(Trough.row_in(park, "trough_big"))
	var timber := TroughTimber.new()
	var inside := []
	var over := []
	var short := []
	var low := 0
	for span in trough.spans:
		for bent: Dictionary in trough.bents(span.x, span.y, 4):
			var walls: Vector2 = bent.walls
			low += int(minf(walls.x, walls.y) < 3.0)
			var points := PackedVector3Array()
			var mesh: ArrayMesh = timber.bake([{"frame": Transform3D.IDENTITY, "tall": DEEP_M, "walls": walls}])
			for s in mesh.get_surface_count():
				points.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
			var deepest := 0.0
			for p in points:
				var wall := walls.x if p.x < 0.0 else walls.y
				if Vector2(maxf(absf(p.x) - trough.flat * 0.5, 0.0), p.y - trough.radius).length() < INSIDE_M and p.y > 0.0:
					inside.append(p)
				if wall < 9.0 and p.y > wall + OVER_M:
					over.append(p)
				deepest = minf(deepest, p.y)
			if deepest > -DEEP_M:
				short.append(deepest)
	_t.check("(a) nothing stands inside the trough", inside.is_empty(), "%d points, %s" % [inside.size(), inside.slice(0, 3)])
	_t.check("(b) the bends have low walls to end at", low > 5, str(low))
	_t.check("(b) nothing stands over a low wall", over.is_empty(), "%d points, %s" % [over.size(), over.slice(0, 3)])
	_t.check("(c) the legs reach the ground", short.is_empty(), str(short))
	_t.eq("(d) every outer face is a front face", _turned_in(trough), 0)
	_t.eq("(e) every board and block shows its outside", _inside_out(timber), 0)
	await _check_live_feet(park)
	_t.eq("expected check count", _t.checks, EXPECTED_CHECKS)
	quit(_t.verdict())


func _check_live_feet(park: Dictionary) -> void:
	var args := OS.get_cmdline_user_args()
	var plant_feet := "--plant-feet" in args
	var plant_between := "--plant-between" in args
	var plant_solid := "--plant-footing-solid" in args
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	var terrain := Terrain.new(TABLE)
	terrain.build(world)
	terrain.use(1)
	var h := Callable(terrain, "height")
	TroughCourse.set_timber_view(Callable(TroughTimber, "new"))
	var ctx := _FakeCtx.new()
	ctx.terrain = terrain
	ctx.events = _FakeEvents.new()
	var course := TroughCourse.new()
	course.setup(ctx, TroughCourse.Trough.row_in(park, "trough_big"), false)
	world.add_child(course)
	course.set_physics_process(false)
	course.set_process(false)
	for _i in 2:
		await physics_frame

	var footing_views: Array[MeshInstance3D] = []
	var footing_bodies: Array[StaticBody3D] = []
	var view_names := {}
	var dup_names := []
	for child in course.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			footing_views.append(child as MeshInstance3D)
			if view_names.has(child.name):
				dup_names.append(child.name)
			view_names[child.name] = true
		elif child is StaticBody3D and String(child.name).begins_with("Footings_Span"):
			footing_bodies.append(child as StaticBody3D)
	var bad_range := 0
	var bad_surfs := 0
	var bad_names := 0
	for fv in footing_views:
		if not String(fv.name).begins_with("Footings_Span"):
			bad_names += 1
		if not is_equal_approx(fv.visibility_range_end, TroughFeet.FAR_M):
			bad_range += 1
		var names: Array[String] = []
		for si in fv.mesh.get_surface_count():
			names.append(fv.mesh.surface_get_name(si))
		if not ("stone" in names and "sluice_iron" in names):
			bad_surfs += 1
	_t.check("(i) every span with legs has a unique Footings_Span* view with stone and iron to TroughFeet.FAR_M",
			footing_views.size() > 0 and bad_range == 0 and bad_surfs == 0 and bad_names == 0 and dup_names.is_empty(),
			"%d views, bad_range=%d, bad_surfs=%d, bad_names=%d, dup=%s" % [footing_views.size(), bad_range, bad_surfs, bad_names, dup_names])

	var leg_bodies := course.find_children("Legs", "StaticBody3D", true, false)
	for body in leg_bodies:
		(body as StaticBody3D).collision_layer |= TEST_LAYER

	var bents_by_span := _bents_of(course.trough, h)
	var feet_checked := 0
	var leg_gaps := []
	var pairs_checked := 0
	var pairs_blocked := []
	var space := world.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS + BALL_CLEARANCE_M
	var planted_blocker: StaticBody3D = null
	for si in bents_by_span.size():
		for bi in bents_by_span[si].size():
			var bent: Dictionary = bents_by_span[si][bi]
			if bent.tall < TroughCourse.LEG_TOP_M:
				continue
			var side: Vector3 = bent.side
			var fwd := side.cross(Vector3.UP).normalized()
			var f0: Vector3 = bent.feet[0]
			var f1: Vector3 = bent.feet[1]
			for fi in 2:
				var foot: Vector3 = bent.feet[fi]
				feet_checked += 1
				var top_y := foot.y + TroughFeet.OVER_M
				var leg_bot_y := foot.y - 0.5
				if leg_bot_y - top_y > FOOT_GAP_M:
					leg_gaps.append("S%dB%dF%d=%.2fm" % [si + 1, bi, fi, leg_bot_y - top_y])
			var mid := (f0 + f1) * 0.5
			if Vector2(f0.x - f1.x, f0.z - f1.z).length() > Tuning.RADIUS * 4.0:
				if plant_between and planted_blocker == null:
					planted_blocker = StaticBody3D.new()
					planted_blocker.collision_layer = TEST_LAYER
					var bshape := CollisionShape3D.new()
					var box := BoxShape3D.new()
					box.size = Vector3(2.0, 4.0, 2.0)
					bshape.shape = box
					planted_blocker.add_child(bshape)
					planted_blocker.position = Vector3(mid.x, float(h.call(mid.x, mid.z)) + 1.0, mid.z)
					world.add_child(planted_blocker)
					await physics_frame
				var mid_y := float(h.call(mid.x, mid.z)) + sphere.radius
				var from := Vector3(mid.x, mid_y, mid.z) - fwd * 4.0
				var to := Vector3(mid.x, mid_y, mid.z) + fwd * 4.0
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = sphere
				q.collision_mask = TEST_LAYER
				q.transform = Transform3D(Basis.IDENTITY, from)
				q.motion = to - from
				pairs_checked += 1
				if space.cast_motion(q)[0] < 1.0:
					pairs_blocked.append("S%dB%d" % [si + 1, bi])
	var sawn := []
	var braces := 0
	var timber := TroughTimber.new()
	for si in bents_by_span.size():
		for bi in bents_by_span[si].size():
			var bent: Dictionary = bents_by_span[si][bi]
			if bent.tall < TroughCourse.LEG_TOP_M:
				continue
			var asked := {"tall": bent.tall, "at": bent.at} if "--plant-sawn" in args else bent
			for surface: Dictionary in timber.standing(asked):
				var boxes := TroughTimber.boxes_of(surface)
				for beam: int in boxes:
					var box: AABB = boxes[beam]
					if box.size.y < 2.5 or box.position.x > -0.5 or box.end.x < 0.5:
						continue
					braces += 1
					var foot_y: float = bent.at.y + TroughTimber.LEGS_TOP.y + box.position.y
					if foot_y < maxf(bent.feet[0].y, bent.feet[1].y) - 0.01:
						sawn.append("S%dB%d" % [si + 1, bi])
	_t.check("(m) no crossed brace runs into the ground before it reaches a post", braces > 20 and sawn.is_empty(), "%d braces, %s" % [braces, sawn])
	var leak := TroughFeet.new().puddle(Vector3.ZERO, 3.0, 0.5, func(_x: float, _z: float) -> float: return 0.0)
	var clump: Mesh = (leak.get_node("Reeds") as MultiMeshInstance3D).multimesh.mesh
	if "--plant-soil" in args:
		clump = (TroughFeet.REEDS.instantiate().find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var reeds := clump.get_faces()
	var flat := 0.0
	for i in range(0, reeds.size(), 3):
		var across := (reeds[i + 1] - reeds[i]).cross(reeds[i + 2] - reeds[i])
		flat += across.length() * 0.5 if absf(across.normalized().y) > 0.8 and reeds[i].y < 0.4 else 0.0
	_t.check("(n) no reeds of a leak stand on a flat slab", not reeds.is_empty() and flat < 0.2, "%.2f m2 lies flat" % flat)
	leak.free()
	var block_gaps := []
	var corner_gaps := []
	var blocks_checked := 0
	var worst_corner := -INF
	var worst_corner_at := Vector3.ZERO
	var lips := []
	# What the ball would touch at the corner of a block's top, whatever it is called. The legs stand there.
	var solids := {}
	var touch := PhysicsShapeQueryParameters3D.new()
	touch.shape = SphereShape3D.new()
	touch.shape.radius = 0.12
	var highest_lip := -INF
	for fv in footing_views:
		for si in fv.mesh.get_surface_count():
			if fv.mesh.surface_get_name(si) != "stone":
				continue
			var pts: PackedVector3Array = fv.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			var nblocks := pts.size() / 36
			for b in nblocks:
				var mn := Vector3(INF, INF, INF)
				var mx := Vector3(-INF, -INF, -INF)
				var verts: Array[Vector3] = []
				for vi in range(b * 36, (b + 1) * 36):
					var p: Vector3 = fv.global_transform * pts[vi]
					verts.append(p)
					mn = mn.min(p)
					mx = mx.max(p)
				blocks_checked += 1
				var cx := (mn.x + mx.x) * 0.5
				var cz := (mn.z + mx.z) * 0.5
				var lift := 0.5 if (plant_feet and blocks_checked == 1) else 0.0
				if plant_solid and blocks_checked == 1:
					var slab := StaticBody3D.new()
					slab.name = "Slab"
					var slab_shape := CollisionShape3D.new()
					var slab_box := BoxShape3D.new()
					slab_box.size = mx - mn
					slab_shape.shape = slab_box
					slab.add_child(slab_shape)
					course.add_child(slab)
					slab.global_position = (mn + mx) * 0.5
					await physics_frame
				# The last two triangles of a block are its top.
				var top_y := 0.0
				for p: Vector3 in verts.slice(30):
					top_y += p.y / 6.0
					var lip := p.y + lift - float(h.call(p.x, p.z))
					highest_lip = maxf(highest_lip, lip)
					touch.transform.origin = p
					for hit in space.intersect_shape(touch):
						if course.is_ancestor_of(hit.collider) and not leg_bodies.has(hit.collider):
							solids[hit.collider.name] = true
					if lip > LIP_M:
						lips.append("%s#%d(%.1f,%.1f)=%.2fm" % [fv.name, b, p.x, p.z, lip])
				var block_seat_y := top_y - TroughFeet.OVER_M + lift
				var gap := block_seat_y - float(h.call(cx, cz))
				if gap > FOOT_GAP_M:
					block_gaps.append("%s#%d(%.1f,%.1f)=%.2fm" % [fv.name, b, cx, cz, gap])
				var seen_corners := {}
				for p: Vector3 in verts:
					if absf(p.y - mn.y) > 0.01:
						continue
					var key := "%d_%d" % [roundi(p.x * 100.0), roundi(p.z * 100.0)]
					if seen_corners.has(key):
						continue
					seen_corners[key] = true
					var cgap := (p.y + lift) - float(h.call(p.x, p.z))
					if cgap > worst_corner:
						worst_corner = cgap
						worst_corner_at = Vector3(p.x, p.y, p.z)
					if cgap > FOOT_GAP_M:
						corner_gaps.append("%s#%d(%.1f,%.1f)=%.2fm" % [fv.name, b, p.x, p.z, cgap])
	print("trough_feet live: %d views, %d bodies, %d feet, %d blocks, %d pairs, worst_corner=%.2fm at (%.1f,%.1f,%.1f)" % [
		footing_views.size(), footing_bodies.size(), feet_checked, blocks_checked, pairs_checked, worst_corner, worst_corner_at.x, worst_corner_at.y, worst_corner_at.z])
	_t.check("(f) every exposed foot and all 4 bottom corners sit grounded within %.1fm" % FOOT_GAP_M,
			blocks_checked > 0 and block_gaps.is_empty() and corner_gaps.is_empty(),
			"%d drawn blocks, seat_gaps=%s, corner_gaps=%s" % [blocks_checked, block_gaps.slice(0, 5), corner_gaps.slice(0, 5)])
	_t.check("(g) every standing leg collider reaches its footing block",
			feet_checked > 0 and leg_gaps.is_empty(),
			"%d legs, leg_gaps=%s" % [feet_checked, leg_gaps.slice(0, 5)])
	_t.check("(k) every block lies in the ground and none is solid", blocks_checked > 0 and lips.is_empty() and footing_bodies.is_empty() and solids.is_empty(),
			"%d blocks, highest corner %.2f m, over %.2f m: %s, solid: %d %s" % [blocks_checked, highest_lip, LIP_M, lips.slice(0, 5), footing_bodies.size(), solids.keys()])
	_t.check("(h) a ball passes between every bent pair (Legs + Footings)", pairs_checked > 0 and pairs_blocked.is_empty(),
			"%d pairs, blocked: %s" % [pairs_checked, pairs_blocked.slice(0, 5)])
	_t.check("(j) every span with legs has a footing view", footing_views.size() == bents_by_span.size(),
			"%d views vs %d spans" % [footing_views.size(), bents_by_span.size()])

	var leg_bot_gaps := []
	var leg_cols_checked := 0
	var worst_leg_bot := -INF
	var worst_leg_at := Vector3.ZERO
	for body in leg_bodies:
		for ch in body.get_children():
			if not (ch is CollisionShape3D) or not ((ch as CollisionShape3D).shape is BoxShape3D):
				continue
			var cs := ch as CollisionShape3D
			var box := cs.shape as BoxShape3D
			var hy := box.size.y * 0.5
			var pa := cs.global_transform * Vector3(0.0, hy, 0.0)
			var pb := cs.global_transform * Vector3(0.0, -hy, 0.0)
			var bot := pa if pa.y < pb.y else pb
			var gap := bot.y - float(h.call(bot.x, bot.z))
			leg_cols_checked += 1
			if gap > worst_leg_bot:
				worst_leg_bot = gap
				worst_leg_at = bot
			if gap > FOOT_GAP_M:
				leg_bot_gaps.append("%s(%.1f,%.1f,%.1f)=%.2fm" % [body.get_parent().name, bot.x, bot.y, bot.z, gap])
	print("trough_feet leg_bots: %d colliders, worst=%.2fm at (%.1f,%.1f,%.1f)" % [
		leg_cols_checked, worst_leg_bot, worst_leg_at.x, worst_leg_at.y, worst_leg_at.z])
	_t.check("(l) every Legs collider bottom (incl. Bridge) sits on or below ground within %.1fm" % FOOT_GAP_M,
			leg_cols_checked > 0 and leg_bot_gaps.is_empty(),
			"%d colliders, gaps=%s" % [leg_cols_checked, leg_bot_gaps.slice(0, 5)])

	course.free()
	world.free()


static func _bents_of(trough: Trough, h: Callable) -> Array:
	var out := []
	for si in trough.spans.size():
		var span := trough.spans[si]
		var in_bridge := trough.break_span > 0 and (si == trough.break_span or si == trough.break_span - 1)
		var count := ceili((span.y - span.x) / TroughBridge.BENT_EVERY_M) if in_bridge else TroughCourse.BENTS_PER_SPAN
		var row := []
		for bent: Dictionary in trough.bents(span.x, span.y, count):
			var at: Vector3 = bent.at
			var side: Vector3 = bent.side
			var feet: Array[Vector3] = []
			for way: float in [-1.0, 1.0]:
				var leg_y := float(h.call(at.x, at.z))
				var foot := Vector3.ZERO
				for _it in 4:
					foot = at + side * way * (TroughCourse.LEG_HALF_M + (at.y - TroughCourse.LEG_TOP_M - leg_y) * TroughCourse.LEG_SPLAY)
					leg_y = float(h.call(foot.x, foot.z))
				foot.y = leg_y
				feet.append(foot)
			bent["feet"] = feet
			bent["tall"] = at.y - minf(feet[0].y, feet[1].y)
			row.append(bent)
		out.append(row)
	return out


func _turned_in(trough: Trough) -> int:
	var turned := 0
	var piece := trough.piece(trough.spans[1].x, trough.spans[1].y)
	var drawn: PackedVector3Array = piece.arrays[Mesh.ARRAY_VERTEX]
	for i in range(piece.faces.size(), drawn.size(), 3):
		# Each step starts with the two rims, which face up and not out.
		if (i - piece.faces.size()) % ((Trough.PROFILE + 2) * 6) < 12:
			continue
		var middle := (drawn[i] + drawn[i + 1] + drawn[i + 2]) / 3.0
		var at := trough.line.locate(middle)
		var axis := trough.line.at(at.x) + Vector3.UP * trough.radius
		# A front face is wound clockwise, so its cross product points away from whoever sees it.
		if (drawn[i + 1] - drawn[i]).cross(drawn[i + 2] - drawn[i]).dot(middle - axis) > 0.0:
			turned += 1
	return turned


# A front face is wound clockwise, so its cross product points against its normal.
func _inside_out(timber: TroughTimber) -> int:
	var tall := Vector2(10.0, 10.0)
	var walk := {"walk": 7, "frame": Transform3D.IDENTITY, "to": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.3, -4.0)), "walls": tall, "to_walls": tall}
	var turned := 0
	for mesh: ArrayMesh in [timber.bake([walk]), timber.feet.bake([[Vector3.ZERO, Vector3.RIGHT]])]:
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in range(0, points.size(), 3):
				turned += int((points[i + 1] - points[i]).cross(points[i + 2] - points[i]).dot(arrays[Mesh.ARRAY_NORMAL][i]) >= 0.0)
	return turned
