extends SceneTree

# PLANT --plant-canopy-renamed -> [the roof holds its canopy]
# PLANT --plant-canopy-gone -> [the roof walk found its meshes]
# PLANT --plant-prop-renamed -> [the crew has a prop]
# PLANT --plant-prop-gone -> [the prop is a mesh]
# PLANT --plant-solid-skin -> [the roof and canopy carry no collider]
# PLANT --plant-solid-skin -> [the prop carries no collider]
# PLANT --plant-canopy-low -> [the ball fits under the drawn canopy]
# PLANT --plant-prop-aside -> [the ball hits the prop where it is drawn]
# PLANT --plant-other-slab -> [the falling slab is drawn as the canopy]
# PLANT --plant-roof-behind -> [the roof falls from where it was drawn]
# PLANT --plant-roof-behind -> [a swung roof falls from where it was drawn]
#
# The prop crew leaves the ride line clear (docs/art/reference/GROUNDING.md:269, "Prop crew
# placement check"). The crew's position is runtime (it walks to put its roof over its pack),
# so there is no static layout to plan-check; this pins the grounded claim instead:
# - the roof (ShoredRoof and its canopy), the prop and the falling slab carry no collider
#   (one skinned machine draws both, a bone for each part), so the standing frame blocks no
#   ride line;
# - what is drawn and what is hit agree: the ball fits under the canopy, the canopy hangs where
#   its roof falls, and a rolling ball stops at the drawn parts and nowhere else;
# - the committed RubbleFall (its Hazard child included) carries no collider, frees itself
#   after its live tick, and nothing collidable is left within the disc once it has gone;
# - the roof lands only on a ball on the floor (floor_rule.gd): a ball about 2 m up, inside
#   the hazard's reach so the disc contains it, is still not hit because it is off the floor;
#   a floor ball from the same setup is the positive control;
# - both counters (collider walk, stray scan) are run on a planted collider, so the zero
#   counts are not vacuous.
# That the crew's own body is hit is by design; only where it is hit is checked.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PropCrew := preload("res://src/combat/prop_crew.gd")
const FloorRule := preload("res://src/combat/floor_rule.gd")
const WarningGap := preload("res://src/world/events/warning_gap.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# The parts of the drawn machine, by the names of their bones.
const CANOPY := "PropCanopy"
const PROP := "PropShore"
const SOLID := 1 << 27
const DRAWN := 1 << 28
# As in enemy_contact_fit_test: how far drawn and solid may lie apart where the ball touches.
const FIT_M := 0.25
# As in enemy_prop_crew_test: how far a disc may lie from the middle of its roof.
const ROOF_OFF_M := 0.5
# How far the roof may jump in the tick in which it comes loose.
const JUMP_M := 0.05
const ROLL_FROM := 12.0
const ROLL_SIDES := 16
const ROLL_PAST := 4.0
const ROLL_STEP := 0.25

# From the crew's middle to a ball next to it: clear of its body, still under its roof.
const BESIDE_M := 2.3

var game
var t := T.new("prop_crew_clearance_test")
var ball := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _seconds(seconds: float) -> void:
	await _frames(int(seconds * Engine.physics_ticks_per_second))


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 23
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)
	_clear()
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	ball = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	game.player.reset_to(ball)


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _at(offset: Vector3) -> Vector3:
	var at := ball + offset
	at.y = game.ctx.terrain.height(at.x, at.z) + 1.5
	return at


func _spawn(kind: String, offset: Vector3):
	var enemy = game.combat.spawn_enemy(kind, _at(offset))
	if "_rest" in enemy:
		enemy._rest = 1000.0
	return enemy


func _ram(enemy, force := 30.0) -> void:
	game.combat._hit(enemy, "ram", force, Vector3.RIGHT, 0.0, "", "", "ram")


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


# Every CollisionObject3D and CollisionShape3D at or under node (the node included).
static func _colliders_under(node: Node) -> int:
	if node == null:
		return 0
	var count := 1 if (node is CollisionObject3D or node is CollisionShape3D) else 0
	for found in node.find_children("*", "CollisionObject3D", true, false):
		count += 1
	for found in node.find_children("*", "CollisionShape3D", true, false):
		count += 1
	return count


# Nodes at or under node, so a zero collider count is known to have walked something.
static func _nodes_under(node: Node) -> int:
	return 0 if node == null else 1 + node.find_children("*", "", true, false).size()


# What the crew's machine draws now: the name of each part's bone to its triangles in the world.
# A part that is missing, hidden or shrunk away has no entry.
static func _drawn_parts(machine) -> Dictionary:
	var drawn := {}
	if machine == null or not machine.skin.is_visible_in_tree():
		return drawn
	var skeleton: Skeleton3D = machine.skeleton
	var skin: Skin = machine.skin.skin
	var names := []
	var poses := []
	for bind in skin.get_bind_count():
		var bone := skin.get_bind_bone(bind)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(bind))
		var pose := skeleton.get_bone_global_pose(bone) if bone >= 0 else Transform3D.IDENTITY
		names.append(skeleton.get_bone_name(bone) if bone >= 0 and pose.basis.get_scale().x > 0.01 else "")
		poses.append(skeleton.global_transform * pose * skin.get_bind_pose(bind))
	var mesh: Mesh = machine.skin.mesh
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var each := bones.size() / points.size()
		for i in arrays[Mesh.ARRAY_INDEX]:
			var strongest: int = i * each
			for k in range(i * each, (i + 1) * each):
				if weights[k] > weights[strongest]:
					strongest = k
			var bind := bones[strongest]
			if names[bind] == "":
				continue
			if not drawn.has(names[bind]):
				drawn[names[bind]] = PackedVector3Array()
			drawn[names[bind]].append(poses[bind] * points[i])
	return drawn


static func _box_of(points: PackedVector3Array) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	return box


# Rolls the ball at the crew from all sides, past its middle and through it: once against its body
# and once against a solid copy of each drawn part by itself. Wherever the ball stops at one, the
# other must be close. Returns {ghost, hole}: for each part of the body the ball stopped at, how far
# the nearest drawn thing was at worst, and for each drawn part, how far the body was.
func _roll_at(crew, drawn: Dictionary) -> Dictionary:
	var proxies: Array[StaticBody3D] = []
	for part in drawn:
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(drawn[part])
		var holder := CollisionShape3D.new()
		holder.shape = shape
		var proxy := StaticBody3D.new()
		proxy.name = part
		proxy.collision_layer = DRAWN
		proxy.collision_mask = 0
		proxy.add_child(holder)
		root.add_child(proxy)
		proxies.append(proxy)
	var layer: int = crew.collision_layer
	crew.collision_layer = SOLID
	crew.set_physics_process(false)
	await _frames(2)
	var foot: Vector3 = crew.global_position + Vector3.UP * (Tuning.RADIUS - crew.half_height)
	var out := {"ghost": {}, "hole": {}}
	var casts := [["ghost", SOLID, DRAWN, [] as Array[RID]]]
	for proxy in proxies:
		var others: Array[RID] = []
		for other in proxies:
			if other != proxy:
				others.append(other.get_rid())
		casts.append(["hole", DRAWN, SOLID, others])
	for side in ROLL_SIDES:
		var ahead := Vector3.FORWARD.rotated(Vector3.UP, TAU * side / ROLL_SIDES)
		for step in int(ROLL_PAST / ROLL_STEP) * 2 + 1:
			var from := foot - ahead * ROLL_FROM + ahead.cross(Vector3.UP) * (step * ROLL_STEP - ROLL_PAST)
			for cast in casts:
				var stop := _stop(from, ahead * ROLL_FROM * 2.0, cast[1], cast[3])
				if stop.is_empty():
					continue
				var worst: Dictionary = out[cast[0]]
				worst[stop.part] = maxf(worst.get(stop.part, 0.0), _gap(stop.at, cast[2]))
	crew.collision_layer = layer
	crew.set_physics_process(true)
	for proxy in proxies:
		proxy.free()
	return out


# Where a rolling ball first touches something of this layer, and which part it is.
func _stop(from: Vector3, way: Vector3, mask: int, but_not: Array[RID]) -> Dictionary:
	var query := _ball_query(from, Tuning.RADIUS, mask)
	query.exclude = but_not
	query.motion = way
	var space := root.world_3d.direct_space_state
	var cast := space.cast_motion(query)
	if cast[1] >= 1.0:
		return {}
	query.motion = Vector3.ZERO
	query.transform.origin = from + way * cast[1]
	var touched := space.get_rest_info(query)
	if touched.is_empty():
		return {}
	var body = instance_from_id(touched.collider_id)
	var part: String = body.name
	if mask == SOLID:
		var at: Vector3 = body.shape_owner_get_transform(body.shape_find_owner(touched.shape)).origin
		part = "body at (%.2f, %.2f)" % [at.x, at.z]
	return {"at": query.transform.origin, "part": part}


# How far the ball standing here is from the nearest thing of this layer.
func _gap(at: Vector3, mask: int) -> float:
	var near := 0.0
	var far := ROLL_FROM
	while far - near > 0.01:
		var middle := (near + far) * 0.5
		if root.world_3d.direct_space_state.intersect_shape(_ball_query(at, Tuning.RADIUS + middle, mask), 1).is_empty():
			near = middle
		else:
			far = middle
	return far


func _ball_query(at: Vector3, radius: float, mask: int) -> PhysicsShapeQueryParameters3D:
	var shape := SphereShape3D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = at
	query.collision_mask = mask
	return query


static func _worst(gaps: Dictionary) -> float:
	return gaps.values().max() if not gaps.is_empty() else INF


static func _metres(gaps: Dictionary) -> String:
	return ", ".join(gaps.keys().map(func(part) -> String: return "%s %.2f m" % [part, gaps[part]]))


static func _slab_box(fall) -> AABB:
	var points := PackedVector3Array()
	for mesh in fall.get_child(0).find_children("*", "MeshInstance3D", true, false):
		points.append_array(mesh.global_transform * mesh.mesh.get_faces())
	return _box_of(points)


# In its first tick the loose roof covers the box in which the machine drew it, over its own disc.
func _falls_in_place(name: String, was: AABB, fall) -> void:
	if T.plant_active("--plant-roof-behind"):
		fall.get_child(0).global_position += Vector3.BACK * 1.3
	var now := _slab_box(fall)
	var jump := maxf(now.position.distance_to(was.position), now.end.distance_to(was.end))
	var off := _flat(now.get_center()).distance_to(_flat(fall.centre))
	t.check(name, jump <= JUMP_M and off <= JUMP_M, "jumps %.2f m, %.2f m off its disc" % [jump, off])


# Moves a part and all that hangs on it, by metres in the world.
static func _shift(skeleton: Skeleton3D, bone: int, by: Vector3) -> void:
	var turn := skeleton.global_basis * skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis
	skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone) + turn.inverse() * by)


func _plant(crew) -> void:
	var skeleton: Skeleton3D = crew.machine.skeleton
	var canopy := skeleton.find_bone(CANOPY)
	var prop := skeleton.find_bone(PROP)
	if T.plant_active("--plant-canopy-renamed"):
		skeleton.set_bone_name(canopy, "Other")
	if T.plant_active("--plant-canopy-gone"):
		crew.machine.show_load(0.0)
	if T.plant_active("--plant-prop-renamed"):
		skeleton.set_bone_name(prop, "Other")
	if T.plant_active("--plant-prop-gone"):
		crew.machine.lend("Part_Jack", true)
	if T.plant_active("--plant-canopy-low"):
		_shift(skeleton, canopy, Vector3.DOWN)
	if T.plant_active("--plant-prop-aside"):
		_shift(skeleton, prop, Vector3.RIGHT * 1.5)
	if T.plant_active("--plant-solid-skin"):
		var body := StaticBody3D.new()
		body.add_child(CollisionShape3D.new())
		body.collision_layer = 0
		skeleton.add_child(body)


# CollisionObject3D nodes in the tree that were not in before and sit within radius of centre
# in xz. Enemies that existed before are already in before, so the enemy group needs no
# exclusion: anything new the fall leaves, an enemy included, counts.
func _strays(before: Dictionary, centre: Vector3, radius: float) -> Array:
	var found_at := []
	for found in root.find_children("*", "CollisionObject3D", true, false):
		if before.has(found.get_instance_id()):
			continue
		if found is Node3D and _flat(found.global_position).distance_to(_flat(centre)) <= radius:
			found_at.append(found.get_path())
	return found_at


func _all_bodies() -> Dictionary:
	var ids := {}
	for found in root.find_children("*", "CollisionObject3D", true, false):
		ids[found.get_instance_id()] = true
	return ids


# Drops a fresh crew's roof on a ball placed under it (air = hovering above the disc).
# Returns {hit, floored, hp0, hp1, landed}.
func _drop_on_ball(air: bool) -> Dictionary:
	game.player.reset_to(ball)
	await _seconds(1.0)
	var crew = _spawn("prop_crew", Vector3(8.0, 0.0, 0.0))
	await _frames(2)
	crew.set_physics_process(false)
	var here: Vector3 = game.player.ball_position()
	# The crew stands under the middle of its roof. It is just downhill, so the ball leans on it and stays there.
	crew.global_position += Vector3(here.x, 0.0, here.z) - Vector3(crew.roof_centre().x, 0.0, crew.roof_centre().z) + Vector3.BACK * BESIDE_M
	var hp: float = game.run.hp
	var out := {"contained": null, "hit": null, "floored": null, "hp0": hp, "hp1": hp, "landed": false}
	root.remove_meta(WarningGap.LAST_META)
	var fall = crew.knock_prop()
	fall.landed.connect(func(_crushed: Array, hit_ball: bool) -> void:
		out.hit = hit_ball
		out.contained = fall.hazard.contains(game.player.ball_position())
		out.landed = true
		out.floored = FloorRule.on_floor(game.player.state))
	# About 2 m up: inside the hazard's reach (REACH_M 3.5), so contains() is true and only
	# the floor rule keeps the ball clear.
	var held: Vector3 = Vector3(here.x, game.ctx.terrain.height(here.x, here.z) + 2.0, here.z)
	var frames: int = 0
	while not out.landed and frames < 240:
		if air and fall.committed():
			game.player.reset_to(held)
		await physics_frame
		frames += 1
	out.hp1 = game.run.hp
	_clear()
	await _frames(2)
	return out


func _run() -> void:
	await _boot()

	# 1. Standing crew: roof, canopy and prop carry no collider.
	var crew = _spawn("prop_crew", Vector3(30.0, 0.0, 0.0))
	var mates := [_spawn("drill_crew", Vector3(42.0, 0.0, 8.0)), _spawn("drill_crew", Vector3(44.0, 0.0, -6.0))]
	await _frames(5)
	for mate in mates:
		mate.set_physics_process(false)
	var roof: Node3D = crew._roof
	var machine = crew.machine
	if not t.check("the crew stands as the machine the player sees", machine != null and machine.is_inside_tree()):
		quit(t.verdict())
		return
	_plant(crew)
	var drawn := _drawn_parts(machine)
	var canopy: PackedVector3Array = drawn.get(CANOPY, PackedVector3Array())
	var prop: PackedVector3Array = drawn.get(PROP, PackedVector3Array())
	t.check("the crew has a roof holder", roof != null and roof.is_inside_tree())
	t.check("the roof holds its canopy", machine.skeleton.find_bone(CANOPY) >= 0, CANOPY)
	t.check("the crew has a prop", machine.skeleton.find_bone(PROP) >= 0, PROP)
	t.check("the roof walk found its meshes", not canopy.is_empty(), "%d triangles" % (canopy.size() / 3))
	t.check("the prop is a mesh", not prop.is_empty(), "%d triangles" % (prop.size() / 3))
	var solid: int = _colliders_under(machine)
	t.check("the roof and canopy carry no collider", not canopy.is_empty() and _colliders_under(roof) + solid == 0, "%d" % (_colliders_under(roof) + solid))
	t.check("the prop carries no collider", not prop.is_empty() and solid == 0, "%d" % solid)

	# What is drawn is where it is hit.
	var ground: float = crew.global_position.y - crew.half_height
	var over: float = _box_of(canopy).position.y - ground if not canopy.is_empty() else 0.0
	t.check("the ball fits under the drawn canopy", over >= Tuning.RADIUS * 2.0, "%.2f m over the ground" % over)
	var off: float = _flat(_box_of(canopy).get_center()).distance_to(_flat(crew.roof_centre())) if not canopy.is_empty() else INF
	t.check("the canopy is drawn where its roof falls", off <= ROOF_OFF_M, "%.2f m apart" % off)
	var rolled: Dictionary = await _roll_at(crew, drawn)
	t.check("the ball stops only at what is drawn", _worst(rolled.ghost) <= FIT_M, "to the nearest drawn part: " + _metres(rolled.ghost))
	var at_prop: float = rolled.hole.get(PROP, INF)
	rolled.hole.erase(PROP)
	t.check("the ball hits the prop where it is drawn", at_prop <= FIT_M, "to the body: %.2f m" % at_prop)
	t.check("the ball passes through nothing else drawn", _worst(rolled.hole) <= FIT_M, "to the body: " + _metres(rolled.hole))

	# 4. Planted control, on the same helper: a collider in a copy of the roof is counted.
	var copy: Node3D = roof.duplicate()
	var planted := StaticBody3D.new()
	planted.add_child(CollisionShape3D.new())
	copy.add_child(planted)
	t.check("the control copy keeps the roof's nodes", _nodes_under(copy) > _nodes_under(roof))
	t.check("a collider planted in a roof copy is counted", _colliders_under(copy) >= 2, "%d" % _colliders_under(copy))
	copy.free()

	# 2. The knock: slab and fall are collider-free, the fall frees itself, nothing is left.
	for i in mates.size():
		mates[i].global_position = _at(crew.roof_centre() - ball + Vector3(2.0 * (i * 2 - 1), 0.0, 1.0))
	var before := _all_bodies()
	t.check("the scene has colliders to compare against", before.size() > 0, "%d" % before.size())
	var centre: Vector3 = crew.roof_centre()
	var loads: Array = machine.parts().filter(func(row: Dictionary) -> bool: return row.name == "load")
	root.remove_meta(WarningGap.LAST_META)
	var hung := _box_of(_drawn_parts(machine).get(CANOPY, PackedVector3Array([Vector3.ZERO])))
	_ram(crew)
	var fall = crew.last_fall
	t.check("the ram brings a fall", is_instance_valid(fall))
	_falls_in_place("the roof falls from where it was drawn", hung, fall)
	var slab: Node3D = fall.get_child(0) if is_instance_valid(fall) and fall.get_child_count() > 0 else null
	t.check("the fall carries the slab", slab == roof, "%s" % slab)
	t.check("the slab walk found its nodes", _nodes_under(slab) > 1, "%d" % _nodes_under(slab))
	var slab_meshes: Array = slab.find_children("*", "MeshInstance3D", true, false) if slab != null else []
	if T.plant_active("--plant-other-slab"):
		slab_meshes[0].mesh = BoxMesh.new()
	t.check("the falling slab is drawn as the canopy", loads.size() == 1 and slab_meshes.size() == 1 and slab_meshes[0].mesh == loads[0].mesh, "%d meshes" % slab_meshes.size())
	t.eq("the falling slab carries no collider", _colliders_under(slab), 0)
	# The Hazard is added when the fall commits; walk the whole fall with it present.
	var committing: int = 0
	while is_instance_valid(fall) and not fall.committed() and committing < 120:
		await physics_frame
		committing += 1
	t.check("the fall committed", is_instance_valid(fall) and fall.committed(), "%d frames" % committing)
	t.check("the fall's hazard is in the walk", fall.hazard != null and fall.is_ancestor_of(fall.hazard))
	t.check("the fall walk found slab and hazard", _nodes_under(fall) >= _nodes_under(slab) + 1, "%d nodes" % _nodes_under(fall))
	t.eq("the committed fall carries no collider", _colliders_under(fall), 0)
	var landed := []
	fall.landed.connect(func(_crushed: Array, _hit_ball: bool) -> void: landed.append(true))
	var waited: int = 0
	while is_instance_valid(fall) and waited < 360:
		await physics_frame
		waited += 1
	t.check("the fall landed", landed.size() == 1, "%d landings" % landed.size())
	t.check("the fall freed itself", not is_instance_valid(fall), "%d frames" % waited)
	var strays := _strays(before, centre, PropCrew.ROOF_RADIUS + 1.0)
	t.eq("nothing collidable is left within the disc", strays, [])
	# Control: a collider planted in the disc after the before-set is found by the same scan.
	var plant := StaticBody3D.new()
	plant.add_child(CollisionShape3D.new())
	root.add_child(plant)
	plant.global_position = centre
	t.eq("a collider planted in the disc is found", _strays(before, centre, PropCrew.ROOF_RADIUS + 1.0).size(), 1)
	plant.free()
	_clear()
	await _frames(2)

	# After its jack blow the machine carries the roof low and to one side.
	crew = _spawn("prop_crew", Vector3(30.0, 0.0, 0.0))
	await _frames(5)
	_shift(crew.machine.skeleton, crew.machine.skeleton.find_bone(CANOPY), Vector3(1.5, -1.5, 1.5))
	hung = _box_of(_drawn_parts(crew.machine)[CANOPY])
	_falls_in_place("a swung roof falls from where it was drawn", hung, crew.knock_prop())
	_clear()
	await _frames(2)

	# 3. Air pass, with the floor hit as the positive control from the same setup.
	var floor_drop: Dictionary = await _drop_on_ball(false)
	t.check("the control fall landed on a floor ball", floor_drop.landed and floor_drop.floored == true, "%s" % [floor_drop])
	t.check("the roof hits a ball on the floor (control)", floor_drop.hit == true and floor_drop.hp1 < floor_drop.hp0, "hp %.1f to %.1f" % [floor_drop.hp0, floor_drop.hp1])
	var air_drop: Dictionary = await _drop_on_ball(true)
	t.check("the air fall landed with the disc containing a ball off the floor", air_drop.landed and air_drop.contained == true and air_drop.floored == false, "%s" % [air_drop])
	t.check("the roof passes a ball in the air", air_drop.hit == false and air_drop.hp1 >= air_drop.hp0, "hp %.1f to %.1f" % [air_drop.hp0, air_drop.hp1])
	quit(t.verdict())
