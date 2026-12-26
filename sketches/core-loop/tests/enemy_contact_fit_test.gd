extends SceneTree

const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Game := preload("res://src/game.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const Roster := preload("res://src/combat/roster.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Warden := preload("res://src/combat/warden.gd")
const Camps := preload("res://src/world/enemy_camp_bodies.gd")
const Pieces := preload("res://src/world/destructibles.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")

const SOLID := 1 << 27
const DRAWN := 1 << 28
const FLOOR_Y := 400.0
const START := 12.0
const LIMIT := 0.25
const WARDEN_SIDES := 16
const WARDEN_START := 20.0
# Over the whole blow the drawing and the solid may be this far apart, either way. Only the round hull in the middle
# stands through every pose, also where the machine rears up over it.
const BLOW_LIMIT := 0.4
const POSE_STEP := 0.02
# So far along its wind-up a kind is measured. At its very end the drill already comes down for the blow.
const WOUND_UP := {"drill_crew": 0.8}
# Machines whose solid follows their drawing through a blow.
const FITTED := ["mag_trapper", "hooker", "ramp_flipper", "drill_crew", "lamp_swarm"]
# The Wardens that wear a body, each with the lowest and highest a ball meets him, from his middle. One that is part of its
# place, at the Dam and in the Flume, has neither body nor solid without that place.
# The neck in the headframe has no solid on purpose, so the measuring ends below it.
const WARDENS := [
	{"family": "mind", "stage": 5, "mounting": "under_island", "from": -10.5, "to": 3.5},
	{"family": "mind", "stage": 6, "mounting": "spires", "from": -3.0, "to": 8.5},
	{"family": "swarm", "stage": 3, "mounting": "headframe", "from": -2.5, "to": 6.0},
	{"family": "swarm", "stage": 4, "mounting": "sinkhole", "from": -2.5, "to": 6.5},
]
const NON_BODY := {
	"DeckContact": "anchor crew projected shadow",
	"DrillContacts": "drill crew projected shadows",
	"SwarmDrones_001": "fly round the hive and give way to the ball, see _drones",
	"BoomFloats": "independently popped and paid by BoomTender.pop_float_at",
	"BoomLamps": "markers on the breakaway floats",
}

var game
var t := T.new("enemy_contact_fit_test")
var query := PhysicsShapeQueryParameters3D.new()


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	query.shape = ball
	_run.call_deferred()


func _run() -> void:
	await process_frame
	game.ctx.calm = true
	for kind in Roster.ROWS.keys() + Rogue.ROWS.keys():
		if kind == "warden":
			continue
		var enemy = game.ctx.spawner.spawn_enemy(kind, Vector3.UP * FLOOR_Y)
		if not t.check(kind + " spawned its own model", enemy != null and enemy.kind == kind):
			continue
		enemy.set_physics_process(false)
		var height: float = enemy.half_height
		if kind == "dispatcher":
			height += enemy.perch_height()
			enemy.mast.collision_layer = SOLID
		elif kind == "winch_drone":
			height = enemy.HOVER
		elif kind == "kite_drone":
			height = enemy.HOVER + Tuning.RADIUS
		enemy.global_position = Vector3.UP * (FLOOR_Y + height)
		enemy.collision_layer = SOLID
		if kind == "splitter_pod" and T.plant_active("--plant-wide-pod"):
			enemy.visual_root().scale.x = 3.0
		await _measure(kind, enemy)
		if kind in Rogue.ROWS:
			for factor in [Rogue.SCALE_MIN, Rogue.SCALE_MAX]:
				enemy.fit_site(Rogue.SITE_FULL_M * factor)
				enemy.global_position = Vector3.UP * (FLOOR_Y + enemy.half_height)
				await _measure(kind + str(factor), enemy)
		enemy.free()
	for row in WARDENS:
		await _warden(row)
	for kind in Footprint.PARTS:
		if PackMuster.governs(kind) and Roster.is_world_kind(kind):
			await _ranked_contacts(kind)
	for kind in FITTED:
		await _through_a_blow(kind)
	for hz in [60, 90, 120]:
		_solid_waits_for_the_ball(hz)
		_back_follows_the_picture(hz)
		_two_let_the_ball_out(hz)
	for kind in MachineBody.GIVES_WAY:
		for hz in [60, 90, 120]:
			_arm_gives_way(kind, hz)
	for kind in Camps.SPECS.keys() + ["generic_depot"]:
		var pieces := Pieces.new()
		root.add_child(pieces)
		var row := Camps.make_piece_row("post", kind, Vector3.UP * FLOOR_Y, 0.0, 60.0, "ram", 12, true)
		if t.check(kind + " camp registered", pieces.add_piece(row)):
			pieces.get_node("Destructible_post").collision_layer = SOLID
			await _measure("camp_" + kind, row.visual)
		pieces.free()
	await _glance()
	game.free()
	quit(t.verdict())


# He is spawned bare. Only a fight gives him his body, and the solid that goes with it.
func _warden(row: Dictionary) -> void:
	var up := Vector3.UP * (FLOOR_Y + 20.0)
	var spec: Dictionary = game.ctx.spawner.fleet.dress("warden", {"family": row.family, "stage": row.stage, "plating": 90.0, "hp": 9999.0})
	spec.merge({"harpoon_anchor": true, "family": row.family, "mounting": row.mounting, "variant": "", "park_landmark": true,
		"anchor": [up.x, up.y, up.z]}, true)
	spec.erase("fleet")
	var warden = Warden.new()
	game.ctx.root.add_child(warden)
	warden.setup(game.player, game.ctx.terrain, game.ctx.root, func() -> bool: return false, 1.0, spec)
	for i in 20:
		await physics_frame
	warden.set_physics_process(false)
	for player: AnimationPlayer in warden.find_children("*", "AnimationPlayer", true, false):
		player.speed_scale = 0.0
	warden.collision_layer = SOLID
	if t.check("warden %s wears a body with its solid" % row.mounting, warden.has_node("HeroWarden") and warden.get_shape_owners().size() > 1):
		await _both_ways(row, warden)
		if row.family == "swarm":
			await _drones(row.mounting, warden)
	warden.free()


# The ball comes from 16 sides at every half metre of his height. Where it stops at his drawing his solid is at most LIMIT
# away, and where it stops at his solid his drawing is at most BLOW_LIMIT away.
# PLANT --plant-fat-warden -> [is drawn where he is solid]: his solid is fatter than he is
# PLANT --plant-still-drones -> [drones give way]: the drones stand still
func _both_ways(row: Dictionary, warden: Node3D) -> void:
	if T.plant_active("--plant-fat-warden"):
		var fat := BoxShape3D.new()
		fat.size = Vector3(8.4, 1.0, 1.0)
		warden.shape_owner_add_shape(warden.create_shape_owner(warden), fat)
	var proxy := _drawn_proxy(faces_of(warden))
	await physics_frame
	var bare := [-1.0, ""]
	var fat_by := [-1.0, ""]
	var met := 0
	for step in range(int(row.from * 2.0), int(row.to * 2.0) + 1):
		for side in WARDEN_SIDES:
			var direction := Vector3.FORWARD.rotated(Vector3.UP, TAU * side / WARDEN_SIDES)
			var middle: Vector3 = warden.global_position + Vector3.UP * step * 0.5
			query.motion = -direction * WARDEN_START
			query.transform = Transform3D(Basis.IDENTITY, middle + direction * WARDEN_START)
			for pair in [[DRAWN, SOLID, bare], [SOLID, DRAWN, fat_by]]:
				query.collision_mask = pair[0]
				var cast := root.world_3d.direct_space_state.cast_motion(query)
				if cast[1] >= 1.0:
					continue
				met += 1
				var stop: Vector3 = query.transform.origin + query.motion * cast[1]
				var far := _off(stop, pair[1])
				if far > pair[2][0]:
					pair[2][0] = far
					pair[2][1] = "at %.1f m, side %d, ball %s" % [step * 0.5, side, (stop - warden.global_position).snappedf(0.1)]
	t.check("warden %s is solid where he is drawn" % row.mounting, met > 0 and bare[0] <= LIMIT, "%.2f m, %s, %d touches" % [bare[0], bare[1], met])
	t.check("warden %s is drawn where he is solid" % row.mounting, met > 0 and fat_by[0] <= BLOW_LIMIT, "%.2f m, %s" % fat_by)
	proxy.free()


# How far a ball standing here is from the nearest thing on this layer, up to 4 m.
func _off(at: Vector3, mask: int) -> float:
	var ball := SphereShape3D.new()
	var near := PhysicsShapeQueryParameters3D.new()
	near.shape = ball
	near.collision_mask = mask
	near.transform.origin = at
	var low := 0.0
	var high := 4.0
	for i in 9:
		var mid := (low + high) * 0.5
		ball.radius = Tuning.RADIUS + mid
		if root.world_3d.direct_space_state.intersect_shape(near, 1).is_empty():
			low = mid
		else:
			high = mid
	return high


# A ball laid against the hive, wherever a drone hovers, never stands in the drawing of one.
func _drones(label: String, warden: Node3D) -> void:
	var worst := INF
	var moved := 0
	var view := warden.find_child("SwarmDrones_001", true, false) as MeshInstance3D
	var skeleton := view.get_node(view.skeleton) as Skeleton3D
	for bone in range(1, skeleton.get_bone_count()):
		var hover := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
		game.player.reset_to(hover + (hover - warden.global_position).normalized() * 0.3)
		if not T.plant_active("--plant-still-drones"):
			for i in 3:
				await process_frame
		var ball: Vector3 = game.player.shown_position()
		moved += 1 if (skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin).distance_to(hover) > 0.2 else 0
		for corner in _posed(view):
			worst = minf(worst, corner.distance_to(ball))
	game.player.reset_to(Vector3(0.0, FLOOR_Y - 40.0, 0.0))
	t.check("warden %s's drones give way" % label, moved > 0 and worst >= Tuning.RADIUS, "%d of 8 moved, nearest corner %.2f m from the ball's middle" % [moved, worst])


func _drawn_proxy(faces: PackedVector3Array) -> StaticBody3D:
	var proxy := StaticBody3D.new()
	proxy.collision_layer = DRAWN
	proxy.collision_mask = 0
	var shape := CollisionShape3D.new()
	var triangles := ConcavePolygonShape3D.new()
	triangles.backface_collision = true
	triangles.set_faces(faces)
	shape.shape = triangles
	proxy.add_child(shape)
	root.add_child(proxy)
	return proxy


# A full-size ball can pass under a raised tool even when the entire
# collision body scales with its model. Cast at the rolling height for both ranks.
func _ranked_contacts(kind: String) -> void:
	for lead in [false, true]:
		var rank := PackMuster.ranks([kind])[0] if lead else PackMuster.recruit(kind)
		var enemy = game.ctx.spawner.muster(rank, Vector3.UP * FLOOR_Y)
		enemy.set_physics_process(false)
		enemy.global_position = Vector3.UP * (FLOOR_Y + enemy.half_height)
		enemy.collision_layer = SOLID
		await _measure(kind + (" leader" if lead else " crew"), enemy)
		enemy.free()


# The same cast at the end of each pose of a blow. Neither side may reach past the other by more than BLOW_LIMIT.
func _through_a_blow(kind: String) -> void:
	EnemyClips.headless = true
	for lead in [false, true]:
		var rank := PackMuster.ranks([kind])[0] if lead else PackMuster.recruit(kind)
		var enemy = game.ctx.spawner.muster(rank, Vector3.UP * FLOOR_Y)
		enemy.set_physics_process(false)
		enemy.global_position = Vector3.UP * (FLOOR_Y + enemy.half_height)
		enemy.collision_layer = SOLID
		EnemyClips.seat(enemy)
		enemy.machine.set_physics_process(false)
		for pose in ["rest", "strike", "spent", "windup"]:
			_pose(enemy, pose)
			t.check("%s %s stands in its %s pose" % [kind, "leader" if lead else "crew", pose], enemy.machine.clip == pose, enemy.machine.clip)
			await _measure("%s %s %s" % [kind, "leader" if lead else "crew", pose], enemy, BLOW_LIMIT)
		enemy.free()
	EnemyClips.headless = false


func _pose(enemy, pose: String) -> void:
	var seconds := 1.0
	match pose:
		"strike":
			enemy.attack_phase.emit({"phase": TelegraphRecord.PHASE_ACTIVE})
			enemy.phase = enemy.Phase.LIVE
			if enemy.machine.shows_load():
				enemy.machine.show_load(0.0)
			seconds = 0.1
		"spent":
			seconds = 0.4
			enemy.stagger()
		"windup":
			enemy.phase = enemy.Phase.WARN
			enemy.set_windup_fact_progress(WOUND_UP.get(enemy.kind, 1.0))
	if enemy.kind == "ramp_flipper":
		enemy.machine.lend("Part_Flap", enemy.solid_part_out("flap"))
	for i in int(seconds / POSE_STEP):
		enemy.machine._physics_process(POSE_STEP)
	enemy.fit_solid(0.0)


# Use actual triangles as the machine stands now. The skinning bounds also include space swept during attacks.
func faces_of(body: Node3D) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for node in body.find_children("*", "GeometryInstance3D", true, false):
		# A body that wears another is hidden by its layers.
		if node.name in NON_BODY or not node.is_visible_in_tree() or node.layers == 0:
			continue
		var mesh: Mesh
		var poses := [Transform3D.IDENTITY]
		if node is MeshInstance3D and node.skin != null:
			faces.append_array(_posed(node, String(MachineBody.GIVES_WAY.get(body.get("kind"), "")) if body.get("machine") != null and body.machine.gives_way() else ""))
		elif node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh:
			mesh = node.multimesh.mesh
			poses.clear()
			for i in node.multimesh.instance_count:
				# The dummy renderer does not retain instance transforms.
				# A moving part's own pose(open, dt) is no list of places.
				if node.has_method("pose") and node.get_method_argument_count("pose") == 1:
					poses.append(node.pose(i))
				elif node.has_method("paw_pose"):
					poses.append(node.paw_pose(i))
				else:
					poses.append(node.multimesh.get_instance_transform(i))
		if mesh:
			var verts := mesh.get_faces()
			for pose in poses:
				faces.append_array((node.global_transform * pose) * verts)
	return faces


# Skinned triangles in the pose of their skeleton. The dummy renderer cannot bake them. Every vertex counts with
# its heaviest bone, because these machines are rigid parts.
func _posed(node: MeshInstance3D, arm := "", arm_only := false) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var skeleton := node.get_node(node.skeleton) as Skeleton3D
	var at: Array[Transform3D] = []
	var skipped := {}
	for i in node.skin.get_bind_count():
		var bone := node.skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(node.skin.get_bind_name(i))
		if _on_arm(skeleton, bone, arm) != arm_only:
			skipped[i] = true
		at.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone) * node.skin.get_bind_pose(i))
	for i in node.mesh.get_surface_count():
		var arrays := node.mesh.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var each := bones.size() / verts.size()
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size()))
		var placed := PackedVector3Array()
		var on := PackedInt32Array()
		for v in verts.size():
			var best := v * each
			for k in range(v * each, (v + 1) * each):
				if weights[k] > weights[best]:
					best = k
			placed.append(at[bones[best]] * verts[v])
			on.append(bones[best])
		for v in order:
			if not skipped.has(on[v]):
				faces.append(placed[v])
	return faces


func _on_arm(skeleton: Skeleton3D, bone: int, arm: String) -> bool:
	while bone >= 0 and skeleton.get_bone_name(bone) != arm:
		bone = skeleton.get_bone_parent(bone)
	return arm != "" and bone >= 0


# A turn stops at the ball and goes on when it is gone. A flap that comes back waits until the ball is out of its place.
func _solid_waits_for_the_ball(hz: int) -> void:
	var enemy = game.ctx.spawner.muster(PackMuster.recruit("ramp_flipper"), Vector3.UP * FLOOR_Y)
	enemy.set_physics_process(false)
	enemy.global_position = Vector3.UP * (FLOOR_Y + enemy.half_height)
	enemy.rotation.y = 0.0
	var away := Vector3(-40.0, FLOOR_Y, 0.0)
	var beside := Vector3(3.6, FLOOR_Y + Tuning.RADIUS, 0.0)
	var hz_before := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	game.player.reset_to(beside)
	for i in hz * 2:
		enemy.turn_to(PI * 0.5)
	var stopped: float = enemy.rotation.y
	var gap := Footprint.gap(enemy, beside)
	game.player.reset_to(away)
	for i in hz * 2:
		enemy.turn_to(PI * 0.5)
	t.check("a turn waits for the ball at %d Hz" % hz, stopped > 0.1 and stopped < 1.4 and gap >= Tuning.RADIUS - 0.02 and is_equal_approx(enemy.rotation.y, PI * 0.5),
		"stopped at %.2f rad, %.2f m from the ball's middle, then %.2f" % [stopped, gap, enemy.rotation.y])
	Engine.physics_ticks_per_second = hz_before
	enemy.rotation.y = 0.0
	var whole: float = enemy.body_reach
	enemy.phase = enemy.Phase.WARN
	enemy.set_windup_fact_progress(1.0)
	enemy.fit_solid(Tuning.RADIUS)
	var down: float = enemy.body_reach
	game.player.reset_to(Vector3(0.0, FLOOR_Y + Tuning.RADIUS, 2.6))
	enemy.phase = enemy.Phase.ROAM
	enemy.fit_solid(Tuning.RADIUS)
	var under: float = enemy.body_reach
	game.player.reset_to(away)
	enemy.fit_solid(Tuning.RADIUS)
	t.check("a flap comes back when the ball is out of its place at %d Hz" % hz, down < whole and under == down and enemy.body_reach == whole,
		"reach whole %.2f, down %.2f, ball in its place %.2f, ball gone %.2f" % [whole, down, under, enemy.body_reach])
	enemy.free()


# The chaser turns its picture only. The solid at its back goes along, but never into a ball that lies at its side.
func _back_follows_the_picture(hz: int) -> void:
	var hz_before := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	var enemy = game.ctx.spawner.muster(PackMuster.recruit("chaser"), Vector3.UP * FLOOR_Y)
	enemy.set_physics_process(false)
	enemy.global_position = Vector3.UP * (FLOOR_Y + enemy.half_height)
	var behind := Vector3(0.0, FLOOR_Y + Tuning.RADIUS, 20.0)
	var beside := Vector3(1.4 + Tuning.RADIUS, FLOOR_Y + Tuning.RADIUS, 0.3)
	var least := INF
	game.player.reset_to(Vector3(0.0, FLOOR_Y + Tuning.RADIUS, -9.0))
	for i in hz * 2:
		enemy._pose()
	var ahead := Footprint.gap(enemy, behind)
	game.player.reset_to(beside)
	var start := Footprint.gap(enemy, beside)
	for i in hz * 2:
		enemy._pose()
		least = minf(least, Footprint.gap(enemy, beside))
	# Far off it follows in big steps, so it may lag by up to half a radian there.
	game.player.reset_to(behind * Vector3(1.0, 1.0, 0.5))
	for i in hz * 2:
		enemy._pose()
	var turned := Footprint.gap(enemy, behind)
	t.check("a chaser's back follows its picture and waits for the ball at %d Hz" % hz, start >= Tuning.RADIUS and least >= Tuning.RADIUS - 0.02 and turned > ahead + 0.5,
		"beside it %.2f m from the ball's middle, least %.2f, to a spot behind it %.2f, turned away %.2f" % [start, least, ahead, turned])
	Engine.physics_ticks_per_second = hz_before
	enemy.free()


# Two machines with the ball between them part, and stand still when it is not between them.
func _two_let_the_ball_out(hz: int) -> void:
	var hz_before := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	var beside := _parted("mag_trapper", 3.6, [0.0, 0.0], Vector2(-3.6, 3.6), hz)
	var held := _parted("mag_trapper", 3.6, [0.0, 0.0], Vector2(-1.6, 1.8), hz)
	t.check("two machines let the ball out between them at %d Hz" % hz, absf(beside) < 0.01 and held > 0.5,
		"apart by %.2f m with the ball beside them, %.2f with it between them" % [beside, held])
	# It touches the second one and lies past it, so parting would drive that one into it.
	var past := _parted("drill_crew", 3.5, [PI * 0.25, PI * 1.25], Vector2(3.0, 5.0), hz)
	t.check("two machines do not part towards a ball past them at %d Hz" % hz, absf(past) < 0.01, "apart by %.2f m" % past)
	Engine.physics_ticks_per_second = hz_before


# How far two of a kind move apart in a fifth of a second. The second stands `apart` metres along z from the first, and
# the ball is placed from the first one's middle.
func _parted(kind: String, apart: float, turns: Array, ball: Vector2, hz: int) -> float:
	var pair := []
	for i in 2:
		var enemy = game.ctx.spawner.muster(PackMuster.recruit(kind), Vector3.UP * FLOOR_Y)
		enemy.set_physics_process(false)
		enemy.walk_speed = 0.0
		enemy.rotation.y = turns[i]
		enemy.global_position = Vector3(0.0, FLOOR_Y + enemy.half_height, apart * i)
		pair.append(enemy)
	game.player.reset_to(Vector3(ball.x, FLOOR_Y + Tuning.RADIUS, ball.y))
	for i in hz / 5:
		for enemy in pair:
			enemy._physics_process(1.0 / hz)
	var moved: float = pair[0].global_position.distance_to(pair[1].global_position) - apart
	for enemy in pair:
		enemy.free()
	return moved


# An arm without a solid must get out of the way of a ball that rolls through it, and come back when the ball is gone.
func _arm_gives_way(kind: String, hz: int) -> void:
	EnemyClips.headless = true
	var enemy = game.ctx.spawner.muster(PackMuster.recruit(kind), Vector3.UP * FLOOR_Y)
	enemy.set_physics_process(false)
	enemy.global_position = Vector3.UP * (FLOOR_Y + enemy.half_height)
	EnemyClips.seat(enemy)
	var machine = enemy.machine
	machine.set_physics_process(false)
	var arm: String = MachineBody.GIVES_WAY[kind]
	for pose in (["rest"] if kind in MachineBody.HOISTED else ["rest", "strike"]):
		_pose(enemy, pose)
		var deepest := 0.0
		var met := 0
		var most := 0.0
		for speed in [6.0, 14.0, 30.0]:
			for line in [2.8, 3.6, -3.6, 4.6]:
				# The third comes from the other side.
				var way := signf(line)
				var at := Vector3(-9.0 * way, FLOOR_Y + Tuning.RADIUS, absf(line))
				for i in int(18.0 / speed * hz):
					at.x += speed * way / hz
					game.player.reset_to(at, Vector3(speed * way, 0.0, 0.0))
					if pose == "strike":
						enemy.attack_phase.emit({"phase": TelegraphRecord.PHASE_ACTIVE})
					machine._physics_process(1.0 / hz)
					if absf(at.x) > 4.5:
						continue
					var depth := 0.0
					for v in _posed(machine.skin, arm, true):
						depth = maxf(depth, Tuning.RADIUS - v.distance_to(at))
					deepest = maxf(deepest, depth)
					met += int(absf(machine.arm_turn()) > 0.05)
					most = maxf(most, absf(machine.arm_turn()))
		game.player.reset_to(Vector3(-40.0, FLOOR_Y, 0.0))
		for i in hz * 2:
			machine._physics_process(1.0 / hz)
		t.check("%s %s arm gives way at %d Hz" % [kind, pose, hz], deepest <= BLOW_LIMIT and met > 0 and absf(machine.arm_turn()) < 0.01,
			"ball %.3f m deep in it, %d ticks swung, at most %.2f rad, afterwards %.2f" % [deepest, met, most, machine.arm_turn()])
	enemy.free()
	EnemyClips.headless = false


# Cast the same rolling sphere against the body and a second layer made from its visible mesh.
func _measure(label: String, body: Node3D, both_ways := 0.0, middle := Vector3.UP * (FLOOR_Y + Tuning.RADIUS)) -> void:
	await physics_frame
	var faces := faces_of(body)
	if not t.check(label + " has visible triangles", not faces.is_empty()):
		return
	_never_from_above(label, body)
	var proxy := _drawn_proxy(faces)
	await physics_frame
	var hull: float = body.radius + Tuning.RADIUS if both_ways > 0.0 else 0.0
	var worst := -INF
	var sides := []
	var touched := false
	for side in 8:
		var direction := Vector3.FORWARD.rotated(Vector3.UP, TAU * side / 8.0)
		query.motion = -direction * START
		query.transform = Transform3D(Basis.IDENTITY, middle + direction * START)
		var drawn := _reach(DRAWN)
		var solid := _reach(SOLID)
		sides.append("%.3f/%.3f" % [drawn, solid])
		worst = maxf(worst, maxf(drawn - solid, solid - maxf(drawn, hull)) if both_ways > 0.0 else drawn - solid)
		touched = touched or drawn > 0.0
	t.check(label + " rolling contact", worst <= (both_ways if both_ways > 0.0 else LIMIT) and (touched or label in ["kite_drone", "winch_drone"]),
		"worst %.3f m, drawn/solid %s" % [worst, " ".join(sides)])
	proxy.free()


# A part whose edge meets the ball above its middle presses the ball into the floor.
func _never_from_above(label: String, body: Node3D) -> void:
	if not body is CollisionObject3D or not Footprint.PARTS.has(body.get("kind")):
		return
	var over := []
	for id in body.get_shape_owners():
		if body.is_shape_owner_disabled(id):
			continue
		for i in body.shape_owner_get_shape_count(id):
			var shape: Shape3D = body.shape_owner_get_shape(id, i)
			if not (shape is BoxShape3D or shape is CylinderShape3D):
				continue
			var half: float = (shape.size.y if shape is BoxShape3D else shape.height) * 0.5
			var foot: float = (body.global_transform * (body.shape_owner_get_transform(id) * Vector3(0.0, -half, 0.0))).y - FLOOR_Y
			if foot > Tuning.RADIUS + 0.02 and foot < Tuning.RADIUS * 2.0:
				over.append("%.2f" % foot)
	t.check(label + " never presses the ball down", over.is_empty(), "undersides above the ball's middle: %s" % ", ".join(over))


func _reach(mask: int) -> float:
	query.collision_mask = mask
	var cast := root.world_3d.direct_space_state.cast_motion(query)
	return START * (1.0 - cast[1])


func _glance() -> void:
	var hz_before := Engine.physics_ticks_per_second
	var crane = game.ctx.spawner.spawn_enemy("rogue_crane", Vector3.UP * (FLOOR_Y + 3.6))
	crane.set_physics_process(false)
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var world := Node3D.new()
		root.add_child(world)
		var events := GameEvents.new()
		world.add_child(events)
		var player := PlayerBall.new()
		world.add_child(player)
		var start := Vector3(2.39, FLOOR_Y + 1.0, -7.82)
		player.setup(Tuning.new(), events, start)
		player.source = Intent.Scripted.new()
		player.fit_class(ClassDef.by_id("runner_gunner"))
		var normals := []
		player.body().enemy_touched.connect(func(other, normal):
			if other == crane:
				normals.append(normal))
		player.reset_to(start, Vector3(-3.0, 0.0, 20.0))
		for i in hz / 5:
			await physics_frame
			if not normals.is_empty():
				break
		var speed: float = player.state.velocity.z
		t.check("gate glance at %d Hz keeps travel along its edge" % hz,
			normals.size() == 1 and normals[0].x > 0.99 and speed >= 19.99, "%s, %.3f m/s" % [normals, speed])
		world.free()
	crane.free()
	Engine.physics_ticks_per_second = hz_before
