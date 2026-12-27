extends SceneTree

# Headless contract test for grounded Islands wheel signal gateposts (`res://src/world/park/wheel_sign.gd`).
# Asserts strictly via public API and observable node transforms/visibility (zero private reach-ins).
#
# PLANT --plant-stowed-high -> [after run(false) sails and banner lie below ring crown]
# PLANT --plant-no-break -> [break_at breaks only nearest post with zero scrap]
# PLANT --plant-no-terrain -> [feet sit within 0.1 m of real ground.gd slope without ground body]
# PLANT --plant-exit-tree -> [parent.queue_free settles real destructibles pieces]
# PLANT --plant-level-landing -> [every broken part lies on the slope under it]
# PLANT --plant-wide-box -> [what a ball breaks is at most 0.4 m from what is drawn]
# PLANT --plant-in-lane -> [no part comes between the lens and the ball]
# PLANT --plant-in-lane -> [no part lies in another one]
# PLANT --plant-sawn -> [a snapped length is torn, not sawn]

const T := preload("res://tests/support/t.gd")
const Ground := preload("res://src/combat/ground.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const WheelSign := preload("res://src/world/park/wheel_sign.gd")

const RING_CROWN_Y := 8.6
const MIN_POST_OFFSET_M := 15.0

var t := T.new("wheel_sign_test")


# Rejects duplicate piece IDs just like real destructibles.gd validate_row().
class FakeDestructibles extends Node:
	var taken := {}
	var added: Array[Dictionary] = []
	var settled: Array[String] = []
	var paid_calls := 0

	func add_piece(row: Dictionary) -> bool:
		var id := String(row.get("id", ""))
		if id == "" or taken.has(id):
			return false
		taken[id] = true
		added.append(row)
		return true

	func has_piece(id: String) -> bool:
		return taken.has(id)

	func settle_broken(id: String) -> void:
		settled.append(id)


class PlantedNoSettleDestructibles extends Destructibles:
	func settle_broken(_id: String) -> void:
		pass


class FakeSlopeTerrain extends RefCounted:
	# A number here makes the ground level at that height.
	var level := NAN

	func height(x: float, z: float) -> float:
		return level if is_finite(level) else 42.0 + 0.12 * (x - 80.0) - 0.10 * (z - 650.0)


class FakeFlow extends RefCounted:
	var in_arena := false


class FakeGroundCtx extends RefCounted:
	var terrain = FakeSlopeTerrain.new()
	var flow = FakeFlow.new()
	var boss = null


class FakeHost extends Node3D:
	var ctx := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return

	var plant_high := T.plant_active("--plant-stowed-high")
	var plant_no_break := T.plant_active("--plant-no-break")
	var plant_no_terrain := T.plant_active("--plant-no-terrain")
	var plant_exit_tree := T.plant_active("--plant-exit-tree")

	var dest := FakeDestructibles.new()
	root.add_child(dest)
	var ground_ctx := FakeGroundCtx.new()
	var real_ground := Ground.new(ground_ctx)
	var host := FakeHost.new()
	host.ctx = {"destructibles": dest, "terrain": null if plant_no_terrain else real_ground}
	root.add_child(host)

	var sign_node := WheelSign.new()
	sign_node.transform = Transform3D(Basis.looking_at(Vector3(85, 0, 18).normalized()), Vector3(80, 50, 650))
	host.add_child(sign_node)
	await process_frame

	# 0. Real ground.gd slope check with ZERO ground body present (both feet within 0.1 m).
	var max_foot_err := 0.0
	for side_name: String in ["LeftPost", "RightPost"]:
		var pn := sign_node.get_node(side_name) as Node3D
		var foot_mesh := pn.get_node(side_name.replace("Post", "Shaft") + "/Foot") as MeshInstance3D
		var aabb := foot_mesh.get_aabb()
		# Plinth bottom is sunk 1.0 m into terrain, so true foot_y is aabb.position.y + 1.0.
		var foot_w := pn.to_global(Vector3(0.0, aabb.position.y + 1.0, 0.0))
		var want_y := real_ground.height(foot_w.x, foot_w.z)
		max_foot_err = maxf(max_foot_err, absf(foot_w.y - want_y))
	t.check("feet sit within 0.1 m of real ground.gd slope without ground body", max_foot_err <= 0.1,
		"max_err=%.3f m" % max_foot_err)

	# 1. Bare at spawn, no blocking physics bodies, foot-sized passable destructibles, >= 15 m from ring.
	var bodies := sign_node.find_children("*", "CollisionObject3D", true, false)
	t.eq("no blocking CollisionObject3D on wheel sign", bodies.size(), 0)
	t.eq("registers two passable breakable posts, each a mast and its foot", dest.added.size(), 4)
	var all_passable := true
	var min_off := INF
	for row: Dictionary in dest.added:
		if not bool(row.get("passable", false)):
			all_passable = false
	for side_name: String in ["LeftPost", "RightPost"]:
		var pn := sign_node.get_node(side_name) as Node3D
		min_off = minf(min_off, absf(pn.position.x))
	t.check("all breakable posts are passable", all_passable)
	var off := _boxes_off(sign_node, dest.added)
	t.check("what a ball breaks is at most 0.4 m from what is drawn", off.box <= 0.4 and off.foot <= 0.4,
		"the boxes stand out %.2f m, the foot %.2f m" % [off.box, off.foot])
	t.check("both posts stand at least 15 m from ring centre", min_off >= MIN_POST_OFFSET_M, "min_off=%.2f" % min_off)

	var l_car := sign_node.get_node("LeftPost/LeftShaft/LeftCarriage") as Node3D
	var r_car := sign_node.get_node("RightPost/RightShaft/RightCarriage") as Node3D
	var l_rotor := l_car.get_node("LeftRotor") as Node3D
	var r_rotor := r_car.get_node("RightRotor") as Node3D
	var l_roll := l_car.get_node("FurledRoll") as Node3D
	var l_sail := l_rotor.get_node("ArmPivot1/Sail1") as Node3D
	t.check("posts start bare below ring crown with furled roll", l_car.position.y < RING_CROWN_Y and l_roll.visible,
		"start_y=%.2f roll=%s" % [l_car.position.y, str(l_roll.visible)])

	# 2. run(true) hoists gradually over 1..2 s, double run(true) is a no-op.
	sign_node.run(true)
	_step(sign_node, 0.35)
	var mid_y := l_car.position.y
	sign_node.run(true)
	t.check("run(true) hoists gradually (not instant)", mid_y > 0.0 and mid_y < 18.0, "mid_y=%.2f" % mid_y)
	t.eq("double run(true) does not jump carriage", l_car.position.y, mid_y)
	_step(sign_node, 1.5)
	t.check("after run(true) settles, carriage is up high and unrolled", l_car.position.y >= 18.0 and (not l_roll.visible) and l_sail.visible,
		"up_y=%.2f roll=%s" % [l_car.position.y, str(l_roll.visible)])

	# 3. Spin direction (inwards at top) and ball_away(metres) speed boost.
	sign_node.ball_away(120.0)
	_step(sign_node, 0.4)
	var far_rate := _measure_spin_rate(sign_node, l_rotor, 0.2)
	t.check("far speed near 3.0 rad/s", absf(far_rate - 3.0) < 0.35, "far_rate=%.2f" % far_rate)
	t.check("rotors turn inwards at top (left CW, right CCW)", l_rotor.rotation.z < 0.0 and r_rotor.rotation.z > 0.0,
		"l=%.3f r=%.3f" % [l_rotor.rotation.z, r_rotor.rotation.z])
	sign_node.ball_away(0.0)
	_step(sign_node, 0.8)
	var near_rate := _measure_spin_rate(sign_node, l_rotor, 0.2)
	t.check("ball_away(0) boosts spin up to ~1.5x (4.5 rad/s)", near_rate > 4.0 and near_rate <= 4.7,
		"near_rate=%.2f" % near_rate)

	# 4. run(false) coasts spin down first, folds spars into furled roll below crown, double call no-op.
	sign_node.run(false)
	var y_before_coast := l_car.position.y
	_step(sign_node, 0.35)
	var y_mid_coast := l_car.position.y
	var coast_rate := _measure_spin_rate(sign_node, l_rotor, 0.1)
	sign_node.run(false)
	t.check("run(false) coasts spin down before sliding", y_mid_coast >= y_before_coast - 0.05 and coast_rate < near_rate,
		"before=%.2f mid=%.2f coast_rate=%.2f" % [y_before_coast, y_mid_coast, coast_rate])
	t.eq("double run(false) does not jump carriage", l_car.position.y, y_mid_coast)
	_step(sign_node, 3.2)
	if plant_high:
		l_car.position.y = 14.0
	var top_down_y := maxf(l_car.position.y, r_car.position.y)
	t.check("after run(false) sails and banner lie below ring crown", top_down_y < RING_CROWN_Y and l_roll.visible,
		"down_y=%.2f crown=%.2f roll=%s" % [top_down_y, RING_CROWN_Y, str(l_roll.visible)])
	t.check("bare posts stay standing after run(false)",
		(sign_node.get_node("LeftPost/LeftShaft") as Node3D).visible and (sign_node.get_node("RightPost/RightShaft") as Node3D).visible)

	# 5. break_at(point) breaks only the nearest post (with stone foot) into tumbling debris, zero scrap.
	sign_node.run(true)
	_step(sign_node, 1.8)
	var right_w := (sign_node.get_node("RightPost") as Node3D).to_global(Vector3(0.0, 4.0, 0.0))
	if not plant_no_break:
		sign_node.break_at(right_w)
	var r_shaft := sign_node.get_node("RightPost/RightShaft") as Node3D
	var l_shaft := sign_node.get_node("LeftPost/LeftShaft") as Node3D
	var r_rubble := sign_node.get_node("RightPost/Rubble") as MeshInstance3D
	var r_debris := (sign_node.get_node("RightPost") as Node3D).get_node_or_null("BrokenDebris_1")
	t.check("break_at breaks only nearest post with zero scrap",
		(not r_shaft.visible) and r_rubble.visible and l_shaft.visible and dest.settled.size() == 2 and dest.settled.all(func(id: String) -> bool: return "_right_" in id) and dest.paid_calls == 0,
		"r_vis=%s l_vis=%s rubble=%s settled=%d" % [str(r_shaft.visible), str(l_shaft.visible), str(r_rubble.visible), dest.settled.size()])
	t.check("breaking spawns toppling debris that clears after flight", r_debris != null)
	t.check("breaking UP throws real rotor and banner (<= 6 pieces)",
		r_debris != null and r_debris.get_node_or_null("RightRotor") != null and r_debris.get_node_or_null("RightBanner") != null and r_debris.get_child_count() <= 6)
	_step(sign_node, 7.5)
	await process_frame
	t.check("toppling debris cleans itself up after flight",
		(sign_node.get_node("RightPost") as Node3D).get_node_or_null("BrokenDebris_1") == null)
	var l_before_phase := l_rotor.rotation.z
	_step(sign_node, 0.5)
	t.check("remaining post keeps running after other breaks", not is_equal_approx(l_rotor.rotation.z, l_before_phase))

	# 5b. Breaking while rolled down throws the furled roll and NO open rotor!
	var s_roll := WheelSign.new()
	s_roll.transform = Transform3D(Basis.looking_at(Vector3(85, 0, 18).normalized()), Vector3(80, 50, 650))
	host.add_child(s_roll)
	await process_frame
	s_roll.break_at((s_roll.get_node("RightPost") as Node3D).to_global(Vector3(0.0, 2.0, 0.0)))
	var roll_deb := (s_roll.get_node("RightPost") as Node3D).get_node_or_null("BrokenDebris_1")
	t.check("breaking while rolled throws furled roll and no open rotor",
		roll_deb != null and roll_deb.get_node_or_null("FurledRoll") != null and roll_deb.get_node_or_null("RightRotor") == null and roll_deb.get_child_count() <= 6)
	s_roll.queue_free()
	await process_frame

	# 5c. A post as high as in the park, struck downhill: every part comes to lie on the slope where it is, not in the air at
	# the height of the post's foot. The planted fault lands them there. A part may dig in with an edge.
	var s_slope := WheelSign.new()
	s_slope.transform = Transform3D(Basis.looking_at(Vector3(85, 0, 18).normalized()), Vector3(80, real_ground.height(80.0, 650.0) + 3.0, 650))
	host.add_child(s_slope)
	await process_frame
	s_slope.run(true)
	_step(s_slope, 1.8)
	var struck := s_slope.get_node("RightPost") as Node3D
	var foot_y := real_ground.height(struck.global_position.x, struck.global_position.z)
	if T.plant_active("--plant-level-landing"):
		ground_ctx.terrain.level = foot_y
	s_slope.break_at(Vector3(struck.global_position.x, foot_y + 1.0, struck.global_position.z) + Vector3(0.12, 0.0, -0.10).normalized() * 2.0)
	_step(s_slope, 5.9)
	ground_ctx.terrain.level = NAN
	var gaps := _gaps_under(struck.get_node_or_null("BrokenDebris_1"), real_ground)
	t.check("every broken part lies on the slope under it", gaps.size() == 6 and gaps.values().all(func(gap: float) -> bool: return gap > -0.75 and gap < 0.3), str(gaps))
	s_slope.queue_free()
	await process_frame

	# 5d. A ball breaks it, at a ride's speed or stopped there, from both sides and at a slant, with the sails up or rolled up.
	for up: bool in [true, false]:
		for way: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3(0.6, 0.0, 0.8)]:
			await _check_fall(host, real_ground, way, up)
	await _check_pays_once(real_ground)

	# 6. Retry: build -> break both -> free -> build again against SAME FakeDestructibles!
	var left_w := (sign_node.get_node("LeftPost") as Node3D).to_global(Vector3(0.0, 4.0, 0.0))
	sign_node.break_at(left_w)
	var first_children_before_free := sign_node.get_child_count()
	sign_node.queue_free()
	await process_frame
	var added_before_retry := dest.added.size()
	var retry_sign := WheelSign.new()
	retry_sign.transform = Transform3D(Basis.looking_at(Vector3(85, 0, 18).normalized()), Vector3(80, 50, 650))
	host.add_child(retry_sign)
	await process_frame
	t.eq("retry registers two fresh breakable posts on same destructibles", dest.added.size(), added_before_retry + 4)
	# The first sign was built at this place too, so only the count at the end tells the two apart.
	var firsts := dest.added.slice(0, 4).map(func(row: Dictionary) -> String: return row.id)
	var agains := dest.added.slice(added_before_retry).map(func(row: Dictionary) -> String: return row.id)
	var place_of := func(id: String) -> String: return id.left(id.rfind("_"))
	t.check("a post is named by its place, the same in every run", firsts.all(func(id: String) -> bool: return id.ends_with("_1"))
		and firsts.map(place_of) == agains.map(place_of) and not agains.any(func(id: String) -> bool: return id in firsts), "%s, then %s" % [firsts, agains])
	t.check("retry stands both posts intact",
		(retry_sign.get_node("LeftPost/LeftShaft") as Node3D).visible and (retry_sign.get_node("RightPost/RightShaft") as Node3D).visible)
	retry_sign.break_at((retry_sign.get_node("LeftPost") as Node3D).to_global(Vector3(0.0, 2.0, 0.0)))
	retry_sign.break_at((retry_sign.get_node("RightPost") as Node3D).to_global(Vector3(0.0, 2.0, 0.0)))
	t.check("retry posts both break again cleanly",
		(not (retry_sign.get_node("LeftPost/LeftShaft") as Node3D).visible) and (not (retry_sign.get_node("RightPost/RightShaft") as Node3D).visible))
	t.eq("retry leaves zero orphaned sign nodes", host.get_child_count(), 1)
	retry_sign.queue_free()
	await process_frame

	# 7. Reparenting after the last blow must not rebuild, lose pieces, or move the sign.
	var sign_rep := WheelSign.new()
	sign_rep.transform = Transform3D(Basis.looking_at(Vector3(85, 0, 18).normalized()), Vector3(80, 50, 650))
	host.add_child(sign_rep)
	await process_frame
	var before_xf := sign_rep.global_transform
	var before_added := dest.added.size()
	var holder := Node3D.new()
	holder.name = "NewParent"
	root.add_child(holder)
	sign_rep.reparent(holder, true)
	await process_frame
	t.eq("reparent does not rebuild children", sign_rep.get_child_count(), first_children_before_free)
	t.eq("reparent does not double-register destructibles", dest.added.size(), before_added)
	t.check("reparent preserves world transform", sign_rep.global_transform.origin.distance_to(before_xf.origin) < 0.001)

	# 8. Real destructibles.gd PREDELETE cleanup when parent is freed (queue_free, free, reparent).
	var real_dest := PlantedNoSettleDestructibles.new() if plant_exit_tree else Destructibles.new()
	real_dest.build([], {"no_visuals": true, "root": root, "terrain": real_ground})
	var p1 := FakeHost.new()
	p1.ctx = {"destructibles": real_dest, "terrain": real_ground}
	root.add_child(p1)
	var s_p1 := WheelSign.new()
	s_p1.transform = Transform3D(Basis.looking_at(Vector3(85, 0, 18).normalized()), Vector3(80, 50, 650))
	p1.add_child(s_p1)
	await process_frame
	var ids_p1: Array[String] = real_dest.ids().duplicate()
	t.eq("real destructibles accepted all posts (no refusals)", real_dest.refusals().size(), 0)
	t.eq("real destructibles registered 2 intact posts for parent queue_free", real_dest.intact_count(), 4)
	p1.queue_free()
	await process_frame
	var alive_after_qf := 0
	for id: String in ids_p1:
		if real_dest.state_of(id) == "intact":
			alive_after_qf += 1
	t.eq("parent.queue_free settles real destructibles pieces", alive_after_qf, 0)

	var p2 := FakeHost.new()
	p2.ctx = {"destructibles": real_dest, "terrain": real_ground}
	root.add_child(p2)
	var s_p2 := WheelSign.new()
	s_p2.transform = Transform3D(Basis.looking_at(Vector3(85, 0, 18).normalized()), Vector3(80, 50, 650))
	p2.add_child(s_p2)
	await process_frame
	var alive_before_f := real_dest.intact_count()
	p2.free()
	t.eq("parent.free synchronously settles real destructibles pieces", real_dest.intact_count(), alive_before_f - 4)

	var p3 := FakeHost.new()
	p3.ctx = {"destructibles": real_dest, "terrain": real_ground}
	root.add_child(p3)
	var s_p3 := WheelSign.new()
	s_p3.transform = Transform3D(Basis.looking_at(Vector3(85, 0, 18).normalized()), Vector3(80, 50, 650))
	p3.add_child(s_p3)
	await process_frame
	var alive_before_rep := real_dest.intact_count()
	var rep_holder := Node3D.new()
	root.add_child(rep_holder)
	s_p3.reparent(rep_holder, true)
	await process_frame
	t.eq("reparent keeps real destructibles pieces intact", real_dest.intact_count(), alive_before_rep)
	p3.free()
	rep_holder.free()
	real_dest.teardown()
	real_dest.free()

	# 9. Speed retention through a passable post at 60, 90, and 120 Hz (>= 90% of 28 m/s).
	var prev_hz := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var arena := FakeHost.new()
		var dest2 := FakeDestructibles.new()
		arena.add_child(dest2)
		arena.ctx = {"destructibles": dest2, "terrain": real_ground}
		root.add_child(arena)
		var deck := StaticBody3D.new()
		var dshape := CollisionShape3D.new()
		var dbox := BoxShape3D.new()
		dbox.size = Vector3(80.0, 2.0, 80.0)
		dshape.shape = dbox
		dshape.position = Vector3(0.0, -4.0, 0.0)
		deck.add_child(dshape)
		arena.add_child(deck)
		var s2 := WheelSign.new()
		arena.add_child(s2)
		var ball := RigidBody3D.new()
		ball.gravity_scale = 0.0
		ball.linear_damp = 0.0
		var bshape := CollisionShape3D.new()
		var bsph := SphereShape3D.new()
		bsph.radius = 1.0
		bshape.shape = bsph
		ball.add_child(bshape)
		ball.position = Vector3(WheelSign.POST_X, 0.0, 8.0)
		ball.linear_velocity = Vector3(0.0, 0.0, -28.0)
		arena.add_child(ball)
		for _i in roundi(float(hz) * 0.6):
			await physics_frame
		var kept := ball.linear_velocity.length() / 28.0
		t.check("ball keeps >=90%% of 28 m/s past post at %d Hz" % hz, kept >= 0.90, "kept=%.3f" % kept)
		arena.queue_free()
		await process_frame
	Engine.physics_ticks_per_second = prev_hz

	holder.queue_free()
	host.queue_free()
	dest.queue_free()
	quit(t.verdict())


func _check_fall(host: Node3D, ground, way: Vector3, up: bool) -> void:
	var board := WheelSign.new()
	board.transform = Transform3D(Basis.IDENTITY, Vector3(80, ground.height(80.0, 650.0) + 3.0, 650))
	host.add_child(board)
	await process_frame
	board.run(up)
	_step(board, 1.8)
	var post := board.get_node("RightPost") as Node3D
	var foot := post.global_position
	foot.y = ground.height(foot.x, foot.z)
	board.break_at(foot + Vector3.UP - way * 2.0)
	var debris := post.get_node("BrokenDebris_1") as Node3D
	var said := "%s, sails %s" % [way, "up" if up else "rolled up"]
	var dt := 1.0 / Engine.physics_ticks_per_second
	var hidden := {"rolls on": 0.0, "stands there": 0.0}
	var boxes := _boxes_of(debris)
	for k in roundi(1.5 / dt):
		board._process(dt)
		if T.plant_active("--plant-in-lane"):
			for part: Node3D in debris.get_children():
				part.global_position = Vector3(foot.x, part.global_position.y, foot.z)
		for ball: String in hidden:
			var at: Vector3 = foot + Vector3.UP + (way * 28.0 * k * dt if ball == "rolls on" else Vector3.ZERO)
			hidden[ball] += dt * int(_hides(boxes, at - way * 8.5 + Vector3.UP * 2.8, at))
	t.check("no part comes between the lens and the ball: %s" % said, hidden.values().all(func(s: float) -> bool: return s <= 0.1), str(hidden))
	_step(board, 4.2)
	if T.plant_active("--plant-in-lane"):
		for part: Node3D in debris.get_children():
			part.global_position = Vector3(foot.x, part.global_position.y, foot.z)
	t.check("no part lies in another one: %s" % said, _fused(boxes).is_empty(), str(_fused(boxes)))
	for tag: String in ["MastLen1", "MastLen2"]:
		var wood := (debris.get_node(tag + "/Wood") as MeshInstance3D).mesh
		if T.plant_active("--plant-sawn"):
			var sawn := CylinderMesh.new()
			sawn.height = 6.0
			sawn.rings = 0
			wood = sawn
		var least := minf(_torn(wood, 1.0), _torn(wood, -1.0))
		t.check("a snapped length is torn, not sawn: %s, %s" % [tag, said], least > 0.5, "%.2f m between its longest and its shortest splinter" % least)
	board.queue_free()
	await process_frame


# Rammed by a real ball's sweep: one of the two goes, the other with it, and only one of them pays.
func _check_pays_once(ground) -> void:
	var pieces := Destructibles.new()
	pieces.build([], {"no_visuals": true, "root": root, "terrain": ground})
	var place := FakeHost.new()
	place.ctx = {"destructibles": pieces, "terrain": ground}
	root.add_child(place)
	var board := WheelSign.new()
	board.position = Vector3(80, ground.height(80.0, 650.0) + 3.0, 650)
	place.add_child(board)
	await process_frame
	var broken := []
	pieces.piece_shattered.connect(func(box: AABB) -> void: broken.append(box))
	var foot := (board.get_node("LeftPost") as Node3D).global_position
	foot.y = ground.height(foot.x, foot.z) + 1.0
	for id: String in pieces.ids():
		if "_left_" in id:
			pieces.hit_piece(id, "ram", INF, foot, Vector3.FORWARD, 28.0)
	t.eq("a post pays once", broken.size(), 1)
	t.eq("and nothing of it is left to break", pieces.intact_count(), 2)
	place.free()
	pieces.teardown()
	pieces.free()


# How far the boxes a ball breaks stand out from the drawn mast and foot, and how far the foot stands out from them.
static func _boxes_off(board: Node3D, rows: Array[Dictionary]) -> Dictionary:
	var out := {"box": 0.0, "foot": 0.0}
	for tag: String in ["Left", "Right"]:
		var shaft := board.get_node("%sPost/%sShaft" % [tag, tag]) as Node3D
		var drawn := {}
		for part: String in ["Foot", "MastAsh", "MastIron"]:
			var view := shaft.get_node(part) as MeshInstance3D
			drawn[part] = Array(view.mesh.get_faces()).map(func(at: Vector3) -> Vector3: return view.global_transform * at)
		var boxes: Array[Dictionary] = []
		for row: Dictionary in rows:
			if "_%s_" % tag.to_lower() in String(row.id):
				var half: Vector3 = row.size * 0.5
				if T.plant_active("--plant-wide-box"):
					half = Vector3(maxf(half.x, 1.65), half.y, maxf(half.z, 1.65))
				boxes.append({"half": half, "place": Transform3D(Basis(Vector3.UP, deg_to_rad(float(row.get("yaw_deg", 0.0)))), row.at)})
		var low: float = boxes[0].place.origin.y - boxes[0].half.y
		var high: float = boxes[0].place.origin.y + boxes[0].half.y
		# The stones round the foot are flat, and a ball rolls over them.
		var y := low + 0.3
		while y < high - 0.05:
			var cuts := {}
			for part: String in drawn:
				cuts[part] = _cut_at(drawn[part], y)
			var ring := []
			for box: Dictionary in boxes:
				if absf(y - box.place.origin.y) < box.half.y:
					for corner: Vector2 in [Vector2(1, 1), Vector2(1, 0), Vector2(1, -1), Vector2(0, -1), Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2(0, 1)]:
						ring.append(box.place * Vector3(corner.x * box.half.x, y - box.place.origin.y, corner.y * box.half.z))
			for at: Vector3 in ring:
				var least := INF
				for part: String in cuts:
					if _inside(cuts[part], at):
						least = 0.0
					for piece: Array in cuts[part]:
						least = minf(least, at.distance_to(Geometry3D.get_closest_point_to_segment(at, piece[0], piece[1])))
				out.box = maxf(out.box, least)
			for piece: Array in cuts.Foot:
				var least := INF
				for box: Dictionary in boxes:
					var here: Vector3 = box.place.affine_inverse() * (piece[0] as Vector3)
					least = minf(least, here.distance_to(here.clamp(-box.half, box.half)))
				out.foot = maxf(out.foot, least)
			y += 0.21
	return out


static func _inside(cut: Array, at: Vector3) -> bool:
	var crossed := 0
	for piece: Array in cut:
		var a: Vector3 = piece[0]
		var b: Vector3 = piece[1]
		if (a.z < at.z) != (b.z < at.z) and at.x < lerpf(a.x, b.x, (at.z - a.z) / (b.z - a.z)):
			crossed += 1
	return crossed % 2 == 1


# The lines in which a level plane at this height cuts these faces.
static func _cut_at(faces: Array, y: float) -> Array:
	var out := []
	for i in range(0, faces.size(), 3):
		var ends := []
		for k in 3:
			var a: Vector3 = faces[i + k]
			var b: Vector3 = faces[i + (k + 1) % 3]
			if (a.y < y) != (b.y < y):
				ends.append(a.lerp(b, (y - a.y) / (b.y - a.y)))
		if ends.size() == 2:
			out.append(ends)
	return out


# Each mesh that is seen of each part.
static func _boxes_of(debris: Node3D) -> Dictionary:
	var out := {}
	for part: Node3D in debris.get_children():
		out[part] = (part.find_children("*", "MeshInstance3D", true, false) + ([part] if part is MeshInstance3D else [])).filter(
			func(view: MeshInstance3D) -> bool: return view.is_visible_in_tree())
	return out


# Whether something lies on the line from the lens to the ball's middle.
static func _hides(parts: Dictionary, eye: Vector3, ball: Vector3) -> bool:
	for part: Node3D in parts:
		for view: MeshInstance3D in parts[part]:
			var into := view.global_transform.affine_inverse()
			if view.get_aabb().intersects_segment(into * eye, into * ball):
				return true
	return false


# Which parts lie one in another, seen from above.
static func _fused(parts: Dictionary) -> Array:
	var shapes := {}
	for part: Node3D in parts:
		var points := PackedVector2Array()
		for view: MeshInstance3D in parts[part]:
			for corner: Vector3 in view.mesh.get_faces():
				var at := view.global_transform * corner
				points.append(Vector2(at.x, at.z))
		shapes[String(part.name)] = Geometry2D.convex_hull(points)
	var out := []
	var names := shapes.keys()
	for i in names.size():
		for k in i:
			if not Geometry2D.intersect_polygons(shapes[names[i]], shapes[names[k]]).is_empty():
				out.append("%s in %s" % [names[i], names[k]])
	return out


# How far apart along the log its longest and its shortest splinter end, on this end of it.
static func _torn(wood: Mesh, end: float) -> float:
	var lengths := []
	for at: Vector3 in wood.get_faces():
		if at.y * end > 0.0:
			lengths.append(absf(at.y))
	return lengths.max() - lengths.min()


# How far the lowest point of each part that is seen is over the ground right under that point, in metres.
static func _gaps_under(debris: Node3D, ground) -> Dictionary:
	var out := {}
	if debris == null:
		return out
	for part: Node3D in debris.get_children():
		var least := INF
		var views := part.find_children("*", "MeshInstance3D", true, false)
		if part is MeshInstance3D:
			views.append(part)
		for view: MeshInstance3D in views:
			if view.is_visible_in_tree() and view.mesh != null:
				for corner: Vector3 in view.mesh.get_faces():
					var at := view.global_transform * corner
					least = minf(least, at.y - ground.height(at.x, at.z))
		out[String(part.name)] = snappedf(least, 0.01)
	return out


func _measure_spin_rate(node: Node, rotor: Node3D, dur_s: float) -> float:
	var a0 := rotor.rotation.z
	_step(node, dur_s)
	return absf(wrapf(rotor.rotation.z - a0, -PI, PI)) / maxf(dur_s, 0.001)


func _step(node: Node, total_s: float) -> void:
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var steps := maxi(1, roundi(total_s / dt))
	for _i in steps:
		node._process(dt)
