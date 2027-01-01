extends SceneTree

const Game := preload("res://src/game.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const InstanceBuffer := preload("res://src/core/instance_buffer.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const Remnant := preload("res://src/combat/swarm_remnant.gd")
const Intent := preload("res://src/movement/intent.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const T := preload("res://tests/support/t.gd")
const ROLES := ["chaser", "hooker", "lobber", "plated_brute", "winch_drone", "netcaster", "swatter"]

var _t := T.new("horde_silhouettes_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_lens_clearance()
	await _test_swarm_flash()
	await _test_scatter_restart()
	if DisplayServer.get_name() != "headless":
		await _test_reassigned_slot()
		await _test_ball_silhouette()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await process_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	for tick in 10:
		await physics_frame
	var combat = _game.combat
	for e in get_nodes_in_group("enemy"):
		combat.spatial_hash.remove(e)
		e.free()
	combat.horde_pool.clear()
	await physics_frame
	var here: Vector3 = _game.player.shown_position()
	var bodies := []
	for i in 24:
		bodies.append(_spawn("chaser", here + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0) * 10.0))
	var far := []
	for i in ROLES.size():
		for depth in [70.0, 138.0]:
			far.append(_spawn(ROLES[i], here + Vector3.RIGHT * (4.0 * i - 12.0) + Vector3.FORWARD * depth))
	for tick in 6:
		await physics_frame
	_t.eq("The close fighters have their own real bodies", bodies.filter(_is_whole).size(), 24)
	var batches := _batches()
	var surfaces := 0
	var shown := 0
	var silhouettes := {}
	var colors_ok := true
	var shapes_ok := true
	for node in batches:
		var mm: MultiMesh = node.multimesh
		surfaces += mm.mesh.get_surface_count()
		shown += mm.visible_instance_count
		var shape := mm.mesh.get_aabb()
		var triangles := mm.mesh.get_faces().size() / 3
		silhouettes[triangles] = true
		shapes_ok = shapes_ok and triangles > 100 and shape.position.y < 0.0 and shape.end.y > 0.0
		var arrays := mm.mesh.surface_get_arrays(0)
		var colors = arrays[Mesh.ARRAY_COLOR]
		colors_ok = colors_ok and colors != null and _varied(colors)
	_t.eq("All fourteen distant machines are visible exactly once", shown, far.size())
	_t.eq("One shared silhouette per kind across both distances", silhouettes.size(), ROLES.size())
	_t.check("Rigs retain the hull above and below their real pivot", shapes_ok)
	_t.check("The body and its trim stay distinct", colors_ok)
	_t.eq("Every live proxy surface is counted", combat.horde_pool.far_proxy_draw_count(), surfaces)
	_t.eq("One draw per visible kind", surfaces, ROLES.size())
	_t.check("The crowd keeps the same lens clearance as the close fighters", batches.all(
		func(batch): return _clears_lens(batch.material_override)))
	var old: Vector3 = far[0].global_position
	var moved := old + Vector3.RIGHT * 18.0
	far[0].global_position = moved
	_t.check("The drawing crosses a cell in the same tick as the hull", _at(moved) and not _at(old))
	var second: Vector3 = far[1].global_position
	far[0].set_proxy_rendered(false)
	_t.check("Showing an articulated attack removes its silhouette immediately", not _at(moved) and _at(second))
	far[1].global_position += Vector3.RIGHT
	_t.check("The remaining machine still moves after its neighbour leaves", not _at(second) and _at(second + Vector3.RIGHT))
	var steering := far[0].visual_root().get_node("ChaserBody") as Node3D
	far[0].rotation_degrees.y = 29.0
	steering.rotation_degrees.y = 82.0
	far[0].set_proxy_rendered(true)
	_t.check("Returning from an attack restores just that machine", _at(moved) and _at(second + Vector3.RIGHT))
	_t.check("The chaser keeps its facing when the crowd takes over", _at(moved, steering))
	var grid = combat.spatial_hash
	_t.check("A knock across two cells is targetable on the same tick", grid.query_radius(moved, 0.25, 0.0).has(far[0]))
	_t.check("A sweep covers a new cell before the next crowd sort", grid.query_segment(moved - Vector3.RIGHT, moved + Vector3.RIGHT, 0.4).has(far[0]))
	for step in 3:
		far[0].global_position = moved + Vector3.LEFT * 18.0
		far[0].global_position = moved
	_t.eq("A returning body occupies one slot after rapid reversals", grid.query_radius(moved, 0.25, 0.0).count(far[0]), 1)
	_t.eq("Cell changes keep the roster intact", grid.size(), bodies.size() + far.size())
	for tick in 6:
		await physics_frame
	_t.check("A moving proxy keeps its heading and position", _at(moved, steering) and not _at(old))
	for i in 2:
		var chaser = far[i]
		var start: Vector3 = chaser.global_position
		chaser.set_hitstop_frozen(false)
		for tick in 36:
			await physics_frame
		chaser.set_hitstop_frozen(true)
		var rig := chaser.visual_root().get_node("ChaserBody") as Node3D
		var travel: Vector3 = chaser.global_position - start
		travel.y = 0.0
		var tier := Enemy.LodTier.MID if i == 0 else Enemy.LodTier.FAR
		_t.check("A moving chaser faces its path at distance tier %d" % tier,
			chaser.lod_tier == tier and travel.length() > 0.05 and -rig.global_basis.z.dot(travel.normalized()) > 0.99
			and _at(chaser.global_position, rig))
	moved = far[0].global_position
	far[0].global_position = here + Vector3.RIGHT * 3.0
	for tick in 12:
		await physics_frame
	_t.check("A new close threat gets a physical body before the ball crosses it", _is_whole(far[0]) and not _at(moved))
	_t.eq("Swapping one threat preserves the close budget", (bodies + far).filter(_is_whole).size(), 24)
	var target = far[3]
	var gone: Vector3 = target.global_position
	target.set_hitstop_frozen(false)
	target.take_damage(100000.0)
	_t.check("The last hit removes exactly the struck silhouette", not _at(gone) and _at(far[2].global_position))
	await process_frame
	await process_frame
	# Read when the next physics step begins, before it has moved anything: the opening and the ball are then as the
	# last picture had them. Read after it, a rolling ball can be a metre on.
	await physics_frame
	var sight := EnemyModelKit.ball_silhouette()
	# It is told where the ball was drawn last, so it may be one frame of flight behind.
	var ball: Object = _game.player
	var goes: Vector3 = ball.call(&"planar_velocity")
	var behind := 1.0 + goes.length() / 60.0
	_t.check("The opening follows the displayed ball", sight.w > 0.0
		and Vector3(sight.x, sight.y, sight.z).distance_to(_game.player.shown_position()) < behind, str(sight))
	_t.eq("The retired machine waits for its next life", combat.horde_pool.pooled_enemy_count("hooker"), 1)
	var fresh := _spawn("hooker", here + Vector3.BACK * 2.0)
	_t.check("A distant casualty comes back close with its rig visible", fresh == target and fresh.is_visible_in_tree() and target.reaction_pivot.is_visible_in_tree() and not target.is_proxy_rendered())
	_game.codex.mark_known("armour_wet")
	var arrival := _spawn("chaser", here + Vector3.FORWARD * 135.0)
	var badge := arrival.get_node_or_null("ArmourIcon") as MeshInstance3D
	_t.check("A badge added after the crowd sort starts hidden with its rig",
		arrival.is_proxy_rendered() and badge != null and not badge.visible)
	combat.horde_lod_enabled = false
	await physics_frame
	await physics_frame
	_t.check("The same badge returns on the full fighter", badge != null and badge.is_visible_in_tree())
	_t.eq("Nothing from the last pack is left on screen", _batches().size(), 0)
	_overflow(combat.horde_pool)
	var live_count: int = grid.size()
	far[1].free()
	_t.eq("Despawn without a kill leaves the crowd immediately", grid.size(), live_count - 1)
	var sample := here + Vector3(1300.0, 120.0, 0.0)
	var dummies: Array[Node3D] = []
	for offset in [Vector3.UP * 6.0, Vector3.RIGHT * 3.0, Vector3.LEFT * 4.0, Vector3.BACK * 5.0]:
		var body := Node3D.new()
		root.add_child(body)
		body.global_position = sample + offset
		grid.insert(body)
		grid.insert(body)
		dummies.append(body)
	_t.eq("The ground ring includes the airborne body", grid.query_radius(sample, 5.0, 0.0).size(), 4)
	_t.eq("Attacks take real 3D distance through the exact boundary", combat.nearest_enemies(sample, 5.0, 5), dummies.slice(1))
	_t.eq("Item hits use the same nearest bodies", _game.build.enemies_near(sample, 5.0, 2), dummies.slice(1, 3))
	_t.eq("The next chain skips its last target", combat.nearest_enemy(sample, 5.0, [dummies[1]]), dummies[2])
	dummies[1].queue_free()
	_t.eq("A retiring body cannot catch a hit", combat.nearest_enemy(sample, 5.0), dummies[2])
	for body in dummies:
		body.free()
	_t.eq("Temporary actors leave once without a death signal", grid.size(), live_count - 1)
	_game.free()
	_t.eq("Leaving the fight clears the opening on shared paint", EnemyModelKit.ball_silhouette(), Vector4.ZERO)
	await process_frame
	quit(_t.verdict())


func _test_swarm_flash() -> void:
	var drone := Remnant.new()
	drone.setup(null, null, null, Callable(), 1.0)
	root.add_child(drone)
	var hull := drone.visual_root().find_child("RemnantBody", true, false) as MeshInstance3D
	var paint := hull.get_active_material(0) as StandardMaterial3D
	var enamel := paint.albedo_color
	_t.check("Drone paint has its flash ready before the first hit",
		paint.emission_enabled and is_zero_approx(paint.emission_energy_multiplier))
	drone.flash()
	await physics_frame
	await physics_frame
	_t.check("The hit lights the same enamel", paint.emission_enabled and paint.emission_energy_multiplier > 0.0)
	for tick in ceili(0.5 * Engine.physics_ticks_per_second):
		await physics_frame
	_t.check("The flash fades without changing the drone shader", is_zero_approx(drone.flash_amount())
		and paint.emission_enabled and is_zero_approx(paint.emission_energy_multiplier) and paint.albedo_color == enamel)
	drone.flash()
	await physics_frame
	await physics_frame
	drone.reset_for_pool()
	drone.setup(null, null, null, Callable(), 1.0)
	_t.check("A reused drone keeps the same unlit paint", hull.get_active_material(0) == paint
		and paint.emission_enabled and is_zero_approx(paint.emission_energy_multiplier) and paint.albedo_color == enamel)
	drone.free()


func _test_lens_clearance() -> void:
	for script in [Chaser, Lobber, Remnant]:
		var body: Enemy = script.new()
		body.setup(null, null, null, Callable(), 1.0)
		var parts := body.visual_root().find_children("*", "MeshInstance3D", true, false)
		var blocked := []
		for part in parts:
			for surface in part.mesh.get_surface_count():
				if not _clears_lens(part.get_active_material(surface)):
					blocked.append(part.name)
		_t.check("The %s clears the camera with all its moving parts" % body.kind,
			not parts.is_empty() and blocked.is_empty(), str(blocked))
		body.free()


func _clears_lens(paint: Material) -> bool:
	var lens: Vector2
	if paint is ShaderMaterial:
		var fade = paint.get_shader_parameter("lens_fade")
		if not fade is Vector2:
			return false
		lens = fade
	elif paint is BaseMaterial3D and paint.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER:
		lens = Vector2(paint.distance_fade_min_distance, paint.distance_fade_max_distance)
	return lens.x >= 2.0 and lens.y > lens.x and lens.y < 7.5


func _test_ball_silhouette() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.set_orthogonal(8.0, 0.1, 20.0)
	camera.position.z = 10.0
	camera.current = true
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.GREEN
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(8.0, 8.0, 0.25)
	var hull := ArrayMesh.new()
	hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	plate.mesh = hull
	plate.position.z = 3.0
	root.add_child(plate)
	for single_pass in [true, false]:
		# A new draw batch must pick up a sightline published before its material existed.
		EnemyModelKit.set_ball_silhouette(Vector3.ZERO, 1.0)
		plate.material_override = EnemyModelKit.shared_archetype_material("sight_test",
			{"albedo": Color.BLACK, "use_painted_tex": false, "single_pass_outline": single_pass})
		if not single_pass:
			_t.eq("The second ink pass still attaches to crowd armour", InkOutline.apply(plate), 1)
		for ball_z in [0.0, 5.0]:
			if ball_z > 0.0:
				EnemyModelKit.set_ball_silhouette(Vector3.BACK * ball_z, 1.0)
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var centre := image.get_size() / 2
			var edge := centre + Vector2i(image.get_height() / 4, 0)
			_t.eq("Only foreground armour opens around the ball at z=%s" % ball_z, image.get_pixelv(centre).g > 0.6, ball_z == 0.0)
			_t.check("Armour beside the ball stays opaque", image.get_pixelv(edge).g < 0.3)
	EnemyModelKit.set_ball_silhouette(Vector3.ZERO, 0.0)
	plate.free()
	var lobber := Lobber.new()
	lobber.setup(null, null, null, Callable(), 1.0)
	root.add_child(lobber)
	lobber.set_hitstop_frozen(true)
	for depth in [4.5, 9.0]:
		camera.position = lobber.muzzle_point() + Vector3.BACK * depth
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var centre := image.get_size() / 2
		var patch := image.get_region(Rect2i(centre - Vector2i(8, 8), Vector2i(16, 16)))
		patch.resize(1, 1, Image.INTERPOLATE_LANCZOS)
		_t.eq("The tall bulb clears the lens but stays visible in the fight at %s m" % depth,
			patch.get_pixel(0, 0).g > 0.7, depth == 4.5)
	lobber.free()
	camera.free()


func _test_reassigned_slot() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.set_orthogonal(8.0, 0.1, 20.0)
	camera.position.z = 10.0
	camera.current = true
	var mesh := BoxMesh.new()
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color.RED
	mesh.material = paint
	var batch := InstanceBuffer.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.instance_count = 2
	batch.multimesh.visible_instance_count = 0
	batch.multimesh.mesh = mesh
	root.add_child(batch)
	var left := Node3D.new()
	var right := Node3D.new()
	root.add_child(left)
	root.add_child(right)
	left.position.x = -3.0
	right.position.x = 3.0
	await physics_frame
	batch.attach(left)
	batch.attach(right)
	for tick in 4:
		await physics_frame
	await RenderingServer.frame_post_draw
	await physics_frame
	batch.detach(left)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var viewport_point := camera.unproject_position(right.position)
	var point := Vector2i(viewport_point * Vector2(image.get_size()) / root.get_visible_rect().size)
	var pixel := image.get_pixelv(point)
	_t.check("The surviving body stays on the right in the first frame after its neighbour dies",
		pixel.r > 0.75 and pixel.g < 0.1, str(pixel))
	for node in [camera, batch, left, right]:
		node.free()


func _overflow(pool) -> void:
	var extras: Array[Node3D] = []
	var batch
	for index in 132:
		var machine := Node3D.new()
		root.add_child(machine)
		machine.position = Vector3(-1250.0 + float(index), 8.0, 200.0)
		batch = pool.attach_proxy("hooker", machine)
		extras.append(machine)
	_t.eq("A full batch makes space for the whole pack", batch.multimesh.visible_instance_count, extras.size())
	var aligned := true
	for i in extras.size():
		var pose: Transform3D = batch.pose(i) if DisplayServer.get_name() == "headless" else batch.multimesh.get_instance_transform(i)
		aligned = aligned and pose.is_equal_approx(extras[i].global_transform)
	_t.check("Growing the batch preserves every earlier machine", aligned)
	if DisplayServer.get_name() != "headless":
		var spare_ok := true
		for i in range(extras.size(), batch.multimesh.instance_count):
			spare_ok = spare_ok and batch.multimesh.get_instance_transform(i).is_equal_approx(Transform3D.IDENTITY)
		_t.check("Spare transforms cannot spoil the pack's bounds", spare_ok and batch.get_aabb().is_finite())
	var retired := extras[17]
	var swapped := extras.back() as Node3D
	batch.detach(retired)
	batch.detach(retired)
	retired.position.x += 0.125
	batch.follow(retired)
	swapped.position.x += 0.125
	batch.follow(swapped)
	_t.check("A moved survivor takes the vacated slot after the batch grows",
		batch.multimesh.visible_instance_count == extras.size() - 1 and batch.pose(17) == swapped.global_transform)
	batch.attach(retired)
	retired.rotation.y += 0.125
	batch.attach(retired)
	_t.check("A second attachment updates the heading without adding another copy",
		batch.multimesh.visible_instance_count == extras.size() and batch.pose(extras.size() - 1) == retired.global_transform)
	for body in extras:
		batch.detach(body)
		body.free()
	_t.check("The last retirement hides the batch", not batch.is_visible_in_tree() and batch.multimesh.visible_instance_count == 0)


func _spawn(kind: String, at: Vector3) -> Node3D:
	var e = _game.combat.spawn_enemy(kind, at)
	e.set_hitstop_frozen(true)
	return e


func _batches() -> Array:
	return _game.find_children("HordeFarProxy*", "MultiMeshInstance3D", true, false).filter(func(node): return node.is_visible_in_tree())


func _at(point: Vector3, steering: Node3D = null) -> bool:
	for node in _batches():
		var mm: MultiMesh = node.multimesh
		for i in mm.visible_instance_count:
			var pose: Transform3D = node.pose(i)
			if DisplayServer.get_name() != "headless":
				_t.check("Rendered hull matches its submitted transform", mm.get_instance_transform(i).is_equal_approx(pose))
			var placed: Transform3D = node.global_transform * pose
			if placed.origin.distance_to(point) < 0.01:
				return steering == null or placed.basis.is_equal_approx(steering.global_basis)
	return false


func _varied(colors: PackedColorArray) -> bool:
	if colors.is_empty():
		return false
	for color in colors:
		if color != colors[0]:
			return true
	return false

func _test_scatter_restart() -> void:
	var pool := HordePool.new()
	var stage := Node3D.new()
	root.add_child(stage)
	pool.setup(stage)
	for hz: int in [60, 90, 120]:
		var dt := 1.0 / hz
		while Engine.get_physics_frames() % 3 != 1:
			await physics_frame
		pool.spawn_death_scatter(Vector3.ZERO, Vector3.RIGHT, 6, 1.0, "pop", Callable())
		pool.step_scatter(dt)
		pool.clear()
		await physics_frame
		pool.spawn_death_scatter(Vector3.ZERO, Vector3.RIGHT, 6, dt * 2.5, "pop", Callable(), Color.RED)
		pool.step_scatter(dt)
		await physics_frame
		pool.spawn_death_scatter(Vector3.UP, Vector3.LEFT, 2, dt * 8.0, "collapse", Callable(), Color.BLUE)
		pool.step_scatter(dt)
		var debris := stage.get_child(-1) as MultiMeshInstance3D
		var batch := debris.multimesh
		_t.eq("Fresh debris gets its full lifetime after a stage change at %d Hz" % hz, batch.visible_instance_count, 8)
		for tick in 3:
			await physics_frame
			pool.step_scatter(dt)
		_t.eq("Only the later fragments remain at %d Hz" % hz, batch.visible_instance_count, 2)
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var tint := batch.get_instance_color(0)
			_t.check("The first frame after compaction keeps the surviving fragment’s colour", tint.is_equal_approx(Color.BLUE), str(tint))
		pool.clear()
	stage.free()


# A body the ball can strike, drawn as itself and not as one of the crowd. Not all of them take every step in full.
func _is_whole(e: Enemy) -> bool:
	return (e.lod_tier == Enemy.LodTier.NEAR or e.is_whole()) and e.get_collision_layer_value(3) and not e.is_proxy_rendered()
