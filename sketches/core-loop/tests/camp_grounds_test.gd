extends SceneTree

# Rule: Camp is one place you can roll all over. Where a ball can roll the solid ground lies within 0.3 m of the drawn ground
# (where the walls' rock hides that ground camp_cliffs_test looks after it),
# nothing worth rolling to is over 60 m from the next, the gate takes a ball that rolls into it, slow or fast,
# its lamps swing in a passing ball's wind, further for a fast one, and the fence gives way without taking a ball's speed and stands mended, dent and all, next time.
const T := preload("res://tests/support/t.gd")
const Grounds := preload("res://tests/support/camp_grounds.gd")
const Drawn := preload("res://tests/support/camp_drawn.gd")
const Layout := preload("res://src/world/camp_layout.gd")
const Gate := preload("res://src/world/camp_gate.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Fence := preload("res://src/world/camp_fence.gd")
const APART_M := 0.3
const ROLLED_M := 100.0
const STEEPEST_DEG := 45.0

var _t := T.new("camp_grounds_test")


class Store:
	var kept := {}

	func camp_get(key: String, fallback):
		return kept.get(key, fallback)

	func camp_set(key: String, value) -> void:
		kept[key] = value


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var grounds = Grounds.stand(root, ["_gate"], true)
	await physics_frame
	_drawn_and_solid(grounds.land)
	_near_enough()
	_gate(grounds)
	_lamps(grounds)
	await _askew(grounds)
	await _lens(grounds)
	await _fence(grounds)
	quit(_t.verdict())


func _drawn_and_solid(land) -> void:
	var worst := 0.0
	var where := Vector3.ZERO
	var tried := 0
	var ground: Node3D = land.get_node("Ground")
	var drawn := Drawn.new(land)
	for view: MeshInstance3D in ground.find_children("*", "MeshInstance3D", true, false):
		for s in view.mesh.get_surface_count():
			for at: Vector3 in view.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				if Vector2(at.x, at.z).length() > ROLLED_M:
					continue
				if land.slope(at.x, at.z).y < cos(deg_to_rad(STEEPEST_DEG)) or drawn.is_hidden(at):
					continue
				tried += 1
				var gap := absf(land.height(at.x, at.z) - at.y)
				if gap > APART_M:
					# At the foot of a wall the rock may lie over the ground, then that is what one sees.
					gap = drawn.nearest(Vector3(at.x, land.height(at.x, at.z), at.z) + land.slope(at.x, at.z), land.slope(at.x, at.z))
				if gap > worst:
					worst = gap
					where = at
	_t.check("the ball rolls on the ground it is seen on", tried > 10000 and worst <= APART_M, "%.2f m at %s, %d points" % [worst, where, tried])
	var space := root.world_3d.direct_space_state
	var off := 0.0
	for id: String in Layout.PLACES:
		var at := Layout.spot(id) + Vector2(3.0, 9.0)
		var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, 60.0, at.y), Vector3(at.x, -60.0, at.y))
		var hit := space.intersect_ray(query)
		off = maxf(off, absf(hit.position.y - land.height(at.x, at.y)) if not hit.is_empty() else INF)
	_t.check("the height the yard is set on is the height a ray finds", off < 0.35, "%.2f m" % off)


func _near_enough() -> void:
	var worst := 0.0
	for x in range(-90, 91, 10):
		for z in range(-90, 91, 10):
			if Vector2(x, z).length() > 90.0:
				continue
			var best := INF
			for id: String in Layout.PLACES:
				best = minf(best, Layout.spot(id).distance_to(Vector2(x, z)))
			worst = maxf(worst, best)
	_t.check("no spot lies over 60 m from something to roll to", worst <= 60.0, "%.0f m" % worst)
	_t.check("the start lies about 104 m from the gate", absf(Layout.START.distance_to(Layout.spot("gate")) - 104.0) < 3.0)


func _gate(grounds) -> void:
	var gate := Gate.new()
	grounds.root.add_child(gate)
	gate.setup(grounds.yard)
	gate.open()
	var frame: Transform3D = grounds.yard.places["gate"].transform
	var mid := frame * Vector3(0.0, 1.0, 0.5)
	var way := -frame.basis.z
	_t.check("a ball that only sits in the gate stays", not gate.step(0.011, mid, Vector3.ZERO, true, true))
	_t.check("a ball that rolls out of it stays", not gate.step(0.011, mid, way * -20.0, true, true))
	_t.check("a ball past the side of it stays", not gate.step(0.011, frame * Vector3(5.0, 1.0, 0.5), way * 20.0, true, true))
	_t.check("a gate that is not ready lets it through", not gate.step(0.011, mid, way * 20.0, false, true))
	_t.check("a ball that slides in while its player pulls it back stays", not gate.step(0.011, mid, way * 2.5, true, true, way * -1.0))
	_t.check("and so does one that is pulled away to the side", not gate.step(0.011, mid, way * 2.5, true, true, frame.basis.x))
	_t.check("a ball that rolls in slowly is taken", gate.step(0.011, mid, way * 1.5, true, true))
	gate.open()
	_t.check("and so is a fast one its player drives in", gate.step(0.011, mid, way * 12.0, true, true, (way + frame.basis.x * 0.5).normalized()))
	_t.check("once", not gate.step(0.011, mid, way * 12.0, true, true))
	for i in 30:
		gate.step(0.011, mid, way * 12.0, true, true)
	_t.check("and the arms close behind it", gate.closed == 1.0 and gate.pressure > 0.9, "%.2f %.2f" % [gate.closed, gate.pressure])


# Two seconds after a ball went by at that speed, 6 m beside the gate.
func _sway(grounds, speed: float, motion: bool, hz: int) -> float:
	var gate := Gate.new()
	grounds.root.add_child(gate)
	gate.setup(grounds.yard)
	var frame: Transform3D = grounds.yard.places["gate"].transform
	var most := 0.0
	for i in int((40.0 / speed + 2.0) * hz):
		gate.step(1.0 / hz, frame * Vector3(12.0, 1.0, 20.0 - speed * i / hz), frame.basis * Vector3(0.0, 0.0, -speed), false, motion)
		most = maxf(most, gate.sway())
	gate.queue_free()
	return most


func _lamps(grounds) -> void:
	var slow := _sway(grounds, 6.0, true, 60)
	var fast := _sway(grounds, 30.0, true, 60)
	_t.check("a ball that rolls by swings the lamps", slow > deg_to_rad(4.0), "%.1f degrees" % rad_to_deg(slow))
	_t.check("a fast one swings them further", fast > slow * 1.8, "%.1f and %.1f degrees" % [rad_to_deg(slow), rad_to_deg(fast)])
	_t.check("the same at every tick rate", absf(_sway(grounds, 14.0, true, 120) / _sway(grounds, 14.0, true, 60) - 1.0) < 0.1)
	_t.eq("whoever wants less motion sees them hang still", _sway(grounds, 30.0, false, 60), 0.0)


func _ball(parent: Node3D) -> RigidBody3D:
	var ball := RigidBody3D.new()
	ball.mass = 6.0
	ball.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	ball.continuous_cd = true
	ball.collision_layer = 2
	ball.collision_mask = 1
	var round := SphereShape3D.new()
	round.radius = 1.0
	var collider := CollisionShape3D.new()
	collider.shape = round
	ball.add_child(collider)
	parent.add_child(ball)
	return ball


# Nobody hits the middle of the mouth every time.
func _askew(grounds) -> void:
	var gate := Gate.new()
	grounds.root.add_child(gate)
	gate.setup(grounds.yard)
	var frame: Transform3D = grounds.yard.places["gate"].transform
	var ball := _ball(grounds.root)
	var missed := []
	for speed: float in [12.0, 22.0, 34.0]:
		for off: float in [-3.6, -2.4, 0.0, 2.4, 3.6]:
			for drift: float in [-1.5, 1.5]:
				gate.open()
				var from := frame * Vector3(off, 0.0, 19.0)
				from.y = grounds.land.height(from.x, from.z) + 1.05
				ball.global_position = from
				ball.linear_velocity = frame.basis * Vector3(drift, 0.0, -speed)
				ball.angular_velocity = Vector3.UP.cross(ball.linear_velocity)
				var taken := false
				for i in int(32.0 / speed * Engine.physics_ticks_per_second):
					await physics_frame
					taken = taken or gate.step(1.0 / Engine.physics_ticks_per_second, ball.global_position, ball.linear_velocity, true, true)
				if not taken:
					missed.append([speed, off, drift])
	ball.queue_free()
	_t.check("a run-up up to 3.6 m askew still ends in the gate", missed.is_empty(), "missed at speed, side, drift: %s" % [missed])


# The lens trails a thrown ball through the arms that close behind it.
func _lens(grounds) -> void:
	var gate := Gate.new()
	grounds.root.add_child(gate)
	gate.setup(grounds.yard)
	var frame: Transform3D = grounds.root.global_transform * grounds.yard.places["gate"].transform
	var eye := PhysicsShapeQueryParameters3D.new()
	eye.shape = SphereShape3D.new()
	eye.shape.radius = ChaseCamera.PROBE_RADIUS
	eye.collision_mask = 1
	var held := {}
	gate.fire()
	for i in 14:
		gate.step(1.0 / Engine.physics_ticks_per_second, Vector3.ZERO, Vector3.ZERO, false, true)
		await physics_frame
		for x: float in [-1.6, -0.8, 0.0, 0.8, 1.6]:
			for z: float in [2.0, 0.0, -2.4, -5.0, -8.0]:
				for climb: float in [1.6, 2.4, 3.2]:
					eye.transform = Transform3D(Basis.IDENTITY, frame * Vector3(x, 1.8, z))
					eye.motion = frame.basis * Vector3(0.0, climb, 7.6)
					var space: PhysicsDirectSpaceState3D = grounds.root.get_world_3d().direct_space_state
					var free: Vector2 = Vector2(space.cast_motion(eye)[0], space.cast_motion(eye)[1])
					if free.x < 1.0:
						eye.transform.origin += eye.motion * free.y
						eye.motion = Vector3.ZERO
						var hit := space.get_rest_info(eye)
						var body = instance_from_id(int(hit.get("collider_id", 0)))
						var by := String(body.get_parent().name) if body is Node else "nothing"
						held[by] = held.get(by, []) + [[i, x, z, climb, snappedf(free.x, 0.01)]]
	for by: String in held:
		print("lens held by %s: %d times, such as %s" % [by, held[by].size(), held[by].slice(0, 4)])
	_t.check("the lens follows a thrown ball out of the gate", held.is_empty(), "held by: %s" % [held.keys()])


func _fence(grounds) -> void:
	var store := Store.new()
	store.kept["fence"] = {"3": 1.0, "99": 1.0, "x": 2.0, "4": "?"}
	_t.eq("only real panels are read from a save", Fence.dents_of(store), {"3": 1.0})
	_t.eq("a save without a fence has none", Fence.dents_of(Store.new()), {})
	store.kept.clear()
	var fence := Fence.new()
	grounds.root.add_child(fence)
	var spot := Layout.spot("fence")
	fence.setup(Layout.pose("fence", grounds.land.height(spot.x, spot.y)), grounds.land, store)
	var ball := _ball(grounds.root)
	ball.gravity_scale = 0.0
	var way: Vector3 = fence.basis.z
	var mid: Vector3 = fence.transform * (fence.spot(5) + Vector3(0.0, 1.5, 0.0))
	for speed: float in [3.0, 9.0, 32.0]:
		fence.mend()
		await physics_frame
		ball.global_position = mid - way * 6.0
		ball.linear_velocity = way * speed
		ball.angular_velocity = Vector3.ZERO
		for i in int(12.0 / speed * Engine.physics_ticks_per_second):
			fence.step(1.0 / Engine.physics_ticks_per_second, ball.global_position, ball.linear_velocity)
			await physics_frame
		var through := (ball.global_position - mid).dot(way) > 1.0
		if speed < Fence.BREAK_MPS:
			_t.check("the fence holds a slow ball", not through and fence.standing(5))
		else:
			_t.check("a ball at %d m/s goes through" % speed, through and not fence.standing(5))
			_t.check("and keeps its speed", ball.linear_velocity.dot(way) > speed * 0.97, "%.1f of %.1f m/s" % [ball.linear_velocity.dot(way), speed])
	_t.check("the save remembers the panel and the side", Fence.dents_of(store).get("5") == 1.0, str(store.kept))
	fence.mend()
	await physics_frame
	_t.check("next time it stands again", fence.standing(5) and fence.get_node_or_null("Panel5") != null)
