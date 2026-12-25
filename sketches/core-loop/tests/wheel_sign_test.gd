extends SceneTree

# Headless contract test for grounded Islands wheel signal gateposts (`res://src/world/park/wheel_sign.gd`).
# Asserts strictly via public API and observable node transforms/visibility (zero private reach-ins).
#
# PLANT --plant-stowed-high -> [after run(false) sails and banner lie below ring crown]
# PLANT --plant-no-break -> [break_at breaks only nearest post with zero scrap]
# PLANT --plant-no-terrain -> [feet sit within 0.1 m of real ground.gd slope without ground body]
# PLANT --plant-exit-tree -> [parent.queue_free settles real destructibles pieces]
# PLANT --plant-level-landing -> [every broken part lies on the slope under it]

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
	t.eq("registers two passable breakable posts", dest.added.size(), 2)
	var all_passable := true
	var foot_sized := true
	var min_off := INF
	for row: Dictionary in dest.added:
		if not bool(row.get("passable", false)):
			all_passable = false
		var sz: Vector3 = row.get("size", Vector3.ZERO)
		if sz.x < WheelSign.FOOT_R * 1.9 or sz.z < WheelSign.FOOT_R * 1.9:
			foot_sized = false
	for side_name: String in ["LeftPost", "RightPost"]:
		var pn := sign_node.get_node(side_name) as Node3D
		min_off = minf(min_off, absf(pn.position.x))
	t.check("all breakable posts are passable", all_passable)
	t.check("breakable pieces match full stone foot width", foot_sized)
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
		(not r_shaft.visible) and r_rubble.visible and l_shaft.visible and dest.settled.size() == 1 and dest.paid_calls == 0,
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
	s_slope.break_at(Vector3(struck.global_position.x, foot_y + 1.0, struck.global_position.z) + Vector3(0.12, 0.0, -0.10).normalized() * 2.0)
	if T.plant_active("--plant-level-landing"):
		ground_ctx.terrain.level = foot_y
	_step(s_slope, 5.9)
	ground_ctx.terrain.level = NAN
	var gaps := _gaps_under(struck.get_node_or_null("BrokenDebris_1"), real_ground)
	t.check("every broken part lies on the slope under it", gaps.size() == 6 and gaps.values().all(func(gap: float) -> bool: return gap > -0.75 and gap < 0.3), str(gaps))
	s_slope.queue_free()
	await process_frame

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
	t.eq("retry registers two fresh breakable posts on same destructibles", dest.added.size(), added_before_retry + 2)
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
	t.eq("real destructibles registered 2 intact posts for parent queue_free", real_dest.intact_count(), 2)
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
	t.eq("parent.free synchronously settles real destructibles pieces", real_dest.intact_count(), alive_before_f - 2)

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
