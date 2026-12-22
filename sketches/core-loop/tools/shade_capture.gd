extends "res://tools/capture_rig.gd"

const Camp := preload("res://src/world/camp_hub.gd")
const Lap := preload("res://src/world/victory_lap.gd")
const Look := preload("res://src/presentation/world_look.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
# Move inside the mine entrance, and clear the launch gantry on the islands.
const VIEWS := {
	3: {"eye": Vector3(134, -26, 187)},
	4: {"eye": Vector3(8, 8, 30)},
	5: {"enemy": Vector3(-10, 0, 10)},
}
const KIT := ["frost_vane", "arc_coil", "chain_arc", "cross_split", "hot_rivets", "long_spool",
	"tread_plating", "boost_coil", "loose_trigger", "double_feed", "spiral_wave", "ram_plow"]


func _initialize() -> void:
	_parse_out_arg()
	if not _require_out_dir():
		return
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_run.call_deferred(OS.get_cmdline_user_args()[0])


func _run(space: String) -> void:
	seed(1)
	game = Game.new()
	root.add_child(game)
	for i in WAIT_TICKS:
		await process_frame
		if game.flow != null and game.gameplay_ready():
			break
	game.run_menu_modules()
	cam = Camera3D.new()
	cam.far = 1800
	cam.fov = 56
	game.add_child(cam)
	if space == "camp":
		game.screens.toggle_camp()
		await _frames(12)
		var hub := Camp.HUB_ORIGIN
		await snap(space + "-open", hub + Vector3(26, 16, 44), hub + Vector3(-12, 5, -24))
		await snap(space + "-shade", hub + Vector3(5, 2, -55), hub + Vector3(0, 5, -70))
	else:
		var stage := space.to_int()
		game.ctx.rng.seed = 1
		game.run.run_seed_override = 1
		game.flow.press_start()
		game.flow.choose_class(0)
		if stage != 1:
			game.flow.enter_stage(stage, Vector3.ZERO, false)
		var tree = game.player.tree
		while tree != null and tree.pending():
			var choices: Array = tree.offered(tree.class_id, tree.path().size() + 1)
			if choices.is_empty() or not tree.pick(choices[0].id):
				_fail("no kit")
				return
		game.flow.take_start_pick(0)
		var terrain = game.ctx.terrain
		for i in WAIT_TICKS:
			if terrain.is_ready(stage) and terrain.rows_ready(stage):
				break
			await process_frame
		if not terrain.rows_ready(stage):
			_fail("missing park")
			return
		terrain.finish_scatter(stage)
		game.presentation.park_props.finish()
		game.player.set_frozen(true)
		await _frames(6)
		if space.ends_with("boss"):
			await arena(stage)
		elif space.ends_with("lap"):
			await crater()
		else:
			await park(stage, terrain)
	game.queue_free()
	await _frames(4)
	quit()


func park(stage: int, terrain) -> void:
	var id: String = Parks.of(stage).map
	var spawn: Vector3 = terrain.spawn_point(stage)
	var beacon: Vector3 = terrain.beacon_point(stage)
	var back := _flat(spawn - beacon)
	var view: Dictionary = VIEWS.get(stage, {})
	var eye: Vector3 = spawn + view.get("eye", back * 25 + Vector3.UP * 48)
	await snap(id + "-open", eye, spawn.lerp(beacon, 0.33))
	# Look into the unlit side of the same enemy at each park entrance.
	var look := Look.stage_look(stage, Parks.world_of(stage), id)
	var shade := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(look.sun_rotation.y))
	var at: Vector3 = spawn + view.get("enemy", -back * 8)
	at.y = terrain.height(at.x, at.z) + 0.85
	var enemy: Node3D = game.ctx.spawner.spawn_enemy("chaser", at)
	await _frames(2)
	await snap(id + "-shade", at + shade * 5 + Vector3.UP, at)
	if Parks.local(stage) == 1:
		var ball := spawn
		ball.y = terrain.height(ball.x, ball.z) + 0.9
		game.player.reset_to(ball)
		for part in KIT:
			game.run.add_part(part, "stress")
		var fx = game.presentation.player_fx
		fx.refresh_might()
		fx.column(fx.dominant_color())
		var ring = Telegraph.ring(game, game.ctx.spawner.ground, Threat.Type.INSTANT, ball - back * 3, 2.5)
		ring.set_progress(0.78)
		game.events.enemy_struck.emit(enemy, "claw", 20.0)
		await _frames(3)
		await snap(id + "-effects", ball + back * 6 + Vector3.UP * 2.6, ball - back * 1.4)


func arena(stage: int) -> void:
	game.flow.enter_boss(Vector3.ZERO)
	await _ticks(30)
	var boss = game.ctx.boss
	var id: String = game.flow.boss_row(Parks.world_of(stage)).kind
	if id == "brindle":
		var centre: Vector3 = boss.arena.global_position
		await snap(id + "-open", centre + Vector3(0, 64, 95), centre)
		await snap(id + "-shade", centre + Vector3(15, 3, -22), centre + Vector3(0, 5, 0))
	else:
		var centre: Vector3 = boss.pad.global_position
		centre.y = boss.ground_height_at(centre)
		var core: Vector3 = boss.warden.global_position + Vector3.UP * 2
		await snap(id + "-open", centre + Vector3(12, 31, 55), core)
		await snap(id + "-shade", core + Vector3(-10, -1, -15), core)


func crater() -> void:
	game.events.stage_content_cleared.emit("lap")
	var lap := Lap.new()
	game.add_child(lap)
	if not lap.build(game.ctx):
		_fail("missing crater")
		return
	game.flow.lap = lap
	game.flow.state = game.flow.VICTORY
	game.flow.start_lap()
	await snap("crater-open", lap.entry_point() + Vector3.UP * 24, lap.centre() + Vector3.DOWN * 30)
	var vent := lap.centre() + Vector3.DOWN * Lap.DEPTH
	await snap("crater-shade", vent + Vector3(26, 6, -17), vent + Vector3.UP * 3)


func snap(id: String, eye: Vector3, target: Vector3) -> void:
	print(id, " ", eye, " -> ", target)
	var rows := await _snap_cam(out, [[id, eye, target, cam.fov]], 8)
	if not FileAccess.file_exists(out.path_join(rows[0].file)):
		_fail("missing " + id)
