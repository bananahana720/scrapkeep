extends SceneTree

# Headless contract test for grounded Islands wheel signal gateposts (`res://src/world/park/wheel_sign.gd`).
# Asserts strictly via public API and observable node transforms/visibility (zero private reach-ins).
#
# PLANT --plant-stowed-high -> [after run(false) sails and banner lie below ring crown]
# PLANT --plant-no-break -> [break_at breaks only nearest post with zero scrap]

const T := preload("res://tests/support/t.gd")
const WheelSign := preload("res://src/world/park/wheel_sign.gd")

const RING_CROWN_Y := 8.6
const MIN_POST_OFFSET_M := 15.0

var t := T.new("wheel_sign_test")


class FakeDestructibles extends Node:
	var added: Array[Dictionary] = []
	var settled: Array[String] = []
	var paid_calls := 0

	func add_piece(row: Dictionary) -> bool:
		added.append(row)
		return true

	func settle_broken(id: String) -> void:
		settled.append(id)


class FakeHost extends Node3D:
	var ctx := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return

	var plant_high := T.plant_active("--plant-stowed-high")
	var plant_no_break := T.plant_active("--plant-no-break")

	var dest := FakeDestructibles.new()
	root.add_child(dest)
	var host := FakeHost.new()
	host.ctx = {"destructibles": dest}
	root.add_child(host)

	var sign_node := WheelSign.new()
	sign_node.transform = Transform3D(Basis.looking_at(Vector3(85, 0, 18).normalized()), Vector3(80, 50, 650))
	host.add_child(sign_node)
	await process_frame

	# 1. Bare at spawn, no blocking physics bodies, >= 15 m clear of ring centre.
	var bodies := sign_node.find_children("*", "CollisionObject3D", true, false)
	t.eq("no blocking CollisionObject3D on wheel sign", bodies.size(), 0)
	t.eq("registers two passable breakable posts", dest.added.size(), 2)
	var all_passable := true
	var min_off := INF
	for row: Dictionary in dest.added:
		if not bool(row.get("passable", false)):
			all_passable = false
	for side_name: String in ["LeftPost", "RightPost"]:
		var pn := sign_node.get_node(side_name) as Node3D
		min_off = minf(min_off, absf(pn.position.x))
	t.check("all breakable posts are passable", all_passable)
	t.check("both posts stand at least 15 m from ring centre", min_off >= MIN_POST_OFFSET_M, "min_off=%.2f" % min_off)

	var l_car := sign_node.get_node("LeftPost/LeftShaft/LeftCarriage") as Node3D
	var r_car := sign_node.get_node("RightPost/RightShaft/RightCarriage") as Node3D
	var l_rotor := l_car.get_node("LeftRotor") as Node3D
	var r_rotor := r_car.get_node("RightRotor") as Node3D
	var l_sail := l_rotor.get_node("LeftSails/Sail1") as Node3D
	t.check("posts start bare below ring crown", l_car.position.y < RING_CROWN_Y and r_car.position.y < RING_CROWN_Y,
		"start_y=%.2f" % l_car.position.y)

	# 2. run(true) hoists gradually over 1..2 s, double run(true) is a no-op.
	sign_node.run(true)
	_step(sign_node, 0.35)
	var mid_y := l_car.position.y
	var mid_sail := l_sail.scale.y
	sign_node.run(true)
	t.check("run(true) hoists gradually (not instant)", mid_sail > 0.16 and mid_sail < 0.95,
		"mid_sail=%.3f mid_y=%.2f" % [mid_sail, mid_y])
	t.eq("double run(true) does not jump carriage", l_car.position.y, mid_y)
	_step(sign_node, 1.5)
	t.check("after run(true) settles, carriage is up high", l_car.position.y >= 18.0 and r_car.position.y >= 18.0,
		"up_y=%.2f" % l_car.position.y)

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

	# 4. run(false) coasts spin down first, lowers over 1..2 s, double run(false) is a no-op.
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
	t.check("after run(false) sails and banner lie below ring crown", top_down_y < RING_CROWN_Y and l_sail.scale.y < 0.20,
		"down_y=%.2f crown=%.2f sail=%.3f" % [top_down_y, RING_CROWN_Y, l_sail.scale.y])
	t.check("bare posts stay standing after run(false)",
		(sign_node.get_node("LeftPost/LeftShaft") as Node3D).visible and (sign_node.get_node("RightPost/RightShaft") as Node3D).visible)

	# 5. break_at(point) breaks only the nearest post with zero scrap; other post continues.
	sign_node.run(true)
	_step(sign_node, 1.8)
	var right_w := (sign_node.get_node("RightPost") as Node3D).to_global(Vector3(0.0, 4.0, 0.0))
	if not plant_no_break:
		sign_node.break_at(right_w)
	var r_shaft := sign_node.get_node("RightPost/RightShaft") as Node3D
	var l_shaft := sign_node.get_node("LeftPost/LeftShaft") as Node3D
	var r_stump := sign_node.get_node("RightPost/Stump") as MeshInstance3D
	t.check("break_at breaks only nearest post with zero scrap",
		(not r_shaft.visible) and r_stump.visible and l_shaft.visible and dest.settled.size() == 1 and dest.paid_calls == 0,
		"r_vis=%s l_vis=%s stump=%s settled=%d" % [str(r_shaft.visible), str(l_shaft.visible), str(r_stump.visible), dest.settled.size()])
	var l_before_phase := l_rotor.rotation.z
	_step(sign_node, 0.5)
	t.check("remaining post keeps running after other breaks", not is_equal_approx(l_rotor.rotation.z, l_before_phase))

	# 6. Reparenting after the last blow must not rebuild, lose pieces, or move the sign.
	sign_node.run(false)
	_step(sign_node, 3.5)
	var before_xf := sign_node.global_transform
	var before_children := sign_node.get_child_count()
	var before_added := dest.added.size()
	var holder := Node3D.new()
	holder.name = "NewParent"
	root.add_child(holder)
	sign_node.reparent(holder, true)
	await process_frame
	t.eq("reparent does not rebuild children", sign_node.get_child_count(), before_children)
	t.eq("reparent does not double-register destructibles", dest.added.size(), before_added)
	t.check("reparent preserves world transform", sign_node.global_transform.origin.distance_to(before_xf.origin) < 0.001)

	# 7. Speed retention through a passable post at 60, 90, and 120 Hz (>= 90% of 28 m/s).
	var prev_hz := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var arena := FakeHost.new()
		var dest2 := FakeDestructibles.new()
		arena.add_child(dest2)
		arena.ctx = {"destructibles": dest2}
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


func _measure_spin_rate(node: Node, rotor: Node3D, dur_s: float) -> float:
	var a0 := rotor.rotation.z
	_step(node, dur_s)
	return absf(wrapf(rotor.rotation.z - a0, -PI, PI)) / maxf(dur_s, 0.001)


func _step(node: Node, total_s: float) -> void:
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var steps := maxi(1, roundi(total_s / dt))
	for _i in steps:
		node._process(dt)
