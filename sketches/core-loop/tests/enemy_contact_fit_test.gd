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
const Camps := preload("res://src/world/enemy_camp_bodies.gd")
const Pieces := preload("res://src/world/destructibles.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const SOLID := 1 << 27
const DRAWN := 1 << 28
const FLOOR_Y := 50.0
const START := 12.0
const LIMIT := 0.25
const LEAF_FROM := 5.5
const NON_BODY := {
	"DeckContact": "anchor crew projected shadow",
	"DrillContacts": "drill crew projected shadows",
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
	for kind in Footprint.PARTS:
		if PackMuster.governs(kind) and Roster.is_world_kind(kind):
			await _ranked_contacts(kind)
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


# Use actual triangles at rest. The skinning bounds also include space swept during attacks.
func _faces(body: Node3D) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for node in body.find_children("*", "GeometryInstance3D", true, false):
		if node.name in NON_BODY or not node.is_visible_in_tree():
			continue
		var mesh: Mesh
		var poses := [Transform3D.IDENTITY]
		if node is MeshInstance3D:
			mesh = node.mesh
			if node.skin != null and DisplayServer.get_name() != "headless":
				mesh = node.bake_mesh_from_current_skeleton_pose()
		elif node is MultiMeshInstance3D and node.multimesh:
			mesh = node.multimesh.mesh
			poses.clear()
			for i in node.multimesh.instance_count:
				# The dummy renderer does not retain instance transforms.
				if node.has_method("pose"):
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


# The crane's leaf hangs loose on its rope and swings away from the ball (crane_box_test).
func _without_leaf(faces: PackedVector3Array, body: Node3D) -> PackedVector3Array:
	var kept := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		var middle := body.to_local((faces[i] + faces[i + 1] + faces[i + 2]) / 3.0)
		if middle.z > -LEAF_FROM * body.site_scale:
			kept.append_array([faces[i], faces[i + 1], faces[i + 2]])
	return kept


# Cast the same rolling sphere against the body and a second layer made from its visible mesh.
func _measure(label: String, body: Node3D) -> void:
	await physics_frame
	var faces := _faces(body)
	if body.has_method("hanging_leaf"):
		faces = _without_leaf(faces, body)
	if not t.check(label + " has visible triangles", not faces.is_empty()):
		return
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
	await physics_frame
	var worst := -INF
	var sides := []
	var touched := false
	for side in 8:
		var direction := Vector3.FORWARD.rotated(Vector3.UP, TAU * side / 8.0)
		query.motion = -direction * START
		query.transform = Transform3D(Basis.IDENTITY, Vector3.UP * (FLOOR_Y + Tuning.RADIUS) + direction * START)
		var drawn := _reach(DRAWN)
		var solid := _reach(SOLID)
		sides.append("%.3f/%.3f" % [drawn, solid])
		worst = maxf(worst, drawn - solid)
		touched = touched or drawn > 0.0
	t.check(label + " rolling contact", worst <= LIMIT and (touched or label in ["kite_drone", "winch_drone"]),
		"worst %.3f m, drawn/solid %s" % [worst, " ".join(sides)])
	proxy.free()


func _reach(mask: int) -> float:
	query.collision_mask = mask
	var cast := root.world_3d.direct_space_state.cast_motion(query)
	return START * (1.0 - cast[1])


func _glance() -> void:
	var hz_before := Engine.physics_ticks_per_second
	var crane = game.ctx.spawner.spawn_enemy("rogue_crane", Vector3.UP * 53.6)
	crane.set_physics_process(false)
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var world := Node3D.new()
		root.add_child(world)
		var events := GameEvents.new()
		world.add_child(events)
		var player := PlayerBall.new()
		world.add_child(player)
		var start := Vector3(2.39, 51.0, -7.82)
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
		t.check("the crane's hanging leaf is no wall to a ball that glances it at %d Hz" % hz,
			normals.is_empty() and speed >= 19.9, "%s, %.3f m/s" % [normals, speed])
		world.free()
	crane.free()
	Engine.physics_ticks_per_second = hz_before
