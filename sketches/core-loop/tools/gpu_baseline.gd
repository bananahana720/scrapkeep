extends SceneTree

const Game := preload("res://src/game.gd")
const Preset := preload("res://src/presentation/graphics_preset.gd")
const VictoryLap := preload("res://src/world/victory_lap.gd")
const Director := preload("res://src/world/director.gd")
const LoadSlot := preload("res://tools/load_slot.gd")
const PACK_ORDER := ["grounded", "strung", "netted", "rebound", "reeled", "wobble", "flung", "cupped"]

var game
var spec: Dictionary
var stage: int
var view: Camera3D
var slots: Array[LoadSlot] = []
var frames: Array = []
var output: String
var warm_until: int
var first := 0
var last := 0
var drawn := 0
var sim_start := 0.0


func _initialize() -> void:
	var input := OS.get_cmdline_user_args()[0]
	spec = JSON.parse_string(FileAccess.get_file_as_string(input))
	output = input.get_base_dir().path_join("frames.json")
	stage = int(spec.get("stage", 0))
	_setup.call_deferred()


func _setup() -> void:
	seed(1)
	game = Game.new()
	root.add_child(game)
	await process_frame
	game.run_menu_modules()
	if spec.id == "camp":
		game.screens.toggle_camp()
		var spawn: Vector3 = game.camp_hub.spawn_position()
		_look(spawn + Vector3(0, 6, 6), spawn + Vector3.FORWARD * 12)
	else:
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
				_fail("initial kit unavailable")
				return
		game.flow.take_start_pick(0)
		var terrain = game.ctx.terrain
		while not terrain.is_ready(stage) or not terrain.rows_ready(stage):
			await process_frame
		game.presentation.park_props.finish()
		if spec.has("boss"):
			game.flow.enter_boss(Vector3.ZERO)
			var boss = game.ctx.boss
			var center: Vector3 = boss.arena.global_position if spec.boss == "brindle" else boss.pad.global_position
			_look(game.player.shown_position() + Vector3.UP * 7, center + Vector3.UP * 3)
		elif spec.id == "meteor_crater":
			game.events.stage_content_cleared.emit("lap")
			var lap := VictoryLap.new()
			game.add_child(lap)
			if not lap.build(game.ctx):
				_fail("crater build failed")
				return
			game.flow.lap = lap
			game.flow.state = game.flow.VICTORY
			game.flow.start_lap()
			_look(lap.entry_point() + Vector3.UP * 24, lap.centre() + Vector3.DOWN * 30)
		else:
			_park_view(terrain)
	game.player.set_frozen(true)
	await physics_frame
	await process_frame
	if not _active():
		_fail("scene setup failed")
		return
	if DisplayServer.get_name() == "headless":
		# The dummy renderer can verify setup but must never produce a timing receipt.
		sim_start = game.combat.sim_clock()
		for tick in (720 if not slots.is_empty() else 90):
			await physics_frame
		if not _still_active():
			_fail("scene did not stay active")
			return
		print("SETUP OK ", spec.id, " ", game.flow.state_name(), " mobs=", LoadSlot.living(slots), " view=", view.global_transform)
		quit()
		return
	warm_until = Time.get_ticks_usec() + ceili(spec.warmup_s * 1000000.0)
	RenderingServer.frame_post_draw.connect(_sample)


func _look(eye: Vector3, focus: Vector3) -> void:
	view = Camera3D.new()
	view.far = game.camera.cam.far
	view.fov = game.camera.cam.fov
	game.add_child(view)
	view.look_at_from_position(eye, focus)
	view.make_current()


func _park_view(terrain) -> void:
	var spawn: Vector3 = terrain.spawn_point(stage)
	var beacon: Vector3 = terrain.beacon_point(stage)
	var mark: Vector3 = terrain.landmark_point(stage)
	var back := Vector3(spawn.x - beacon.x, 0, spawn.z - beacon.z).normalized()
	if spec.has("packs"):
		var ball := _ground(beacon + back * 22)
		game.player.reset_to(ball)
		_look(ball + back * 32 + Vector3.UP * 31, ball)
		for i in int(spec.packs):
			var pack: Dictionary = Director.PACKS[PACK_ORDER[i % PACK_ORDER.size()]]
			var kinds := [pack.controller, pack.punisher, "chaser", "swarm_remnant" if i % 2 else "chaser"]
			var ring := floori(i / 12.0)
			var angle := TAU * (i % 12) / mini(12, int(spec.packs) - ring * 12) + ring * 0.25
			var offset := Vector3(cos(angle), 0, sin(angle)) * (15 + 7 * ring)
			for k in kinds.size():
				var at := offset + Vector3.RIGHT * (k - 1.5) * 2.2
				var enemy = game.ctx.spawner.spawn_enemy(kinds[k], _ground(ball + at))
				slots.append(LoadSlot.new(enemy, kinds[k], at))
	else:
		var approach := _ground(beacon + back * 210)
		game.player.reset_to(approach)
		var eye := approach + Vector3.UP * 45
		eye.y = maxf(eye.y, beacon.y + 65)
		var focus := beacon.lerp(mark, 0.35)
		focus.y = minf(focus.y, beacon.y + 25.0)
		_look(eye, focus)


func _ground(at: Vector3) -> Vector3:
	return game.ctx.terrain.drop_point(at.x, at.z, 2.4)


func _physics_process(_delta: float) -> bool:
	if view != null:
		game.run.hp = game.run.max_hp
		var ball: Vector3 = game.player.shown_position()
		for slot in slots:
			slot.maintain(ball, game.ctx.spawner, _ground)
	return false


func _active() -> bool:
	if paused or root.disable_3d or not view.is_current() or game.tuning.option("profile") != "default" or Preset.current != "high":
		return false
	if spec.id == "camp":
		return game.camp_hub.walking and game.camp_hub.root.is_visible_in_tree()
	if game.run.stage != stage:
		return false
	if spec.id == "meteor_crater":
		return game.flow.state_name() == "lap" and game.flow.lap.crater.is_visible_in_tree()
	if spec.has("boss"):
		var row: Dictionary = game.flow.boss_row(game.run.world)
		return game.flow.boss_active and game.ctx.boss.active() and row.kind == spec.boss and game.ctx.boss.get_script().resource_path == row.script
	var props = game.presentation.park_props
	return game.flow.state_name() in ["stage", "beacon"] and props.is_built() and props.is_visible_in_tree() \
			and props.map_id == spec.map and LoadSlot.living(slots) == int(spec.get("mobs", 0))


func _still_active() -> bool:
	return _active() and (slots.is_empty() or (game.combat.horde_active() and game.combat.sim_clock() > sim_start))


func _sample() -> void:
	var now := Time.get_ticks_usec()
	if now < warm_until:
		return
	var calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if first == 0:
		if Engine.get_frames_drawn() <= 0 or calls <= 0 or not _active():
			_fail("no drawn scene after warmup")
			return
		sim_start = game.combat.sim_clock()
		first = now
		last = now
		drawn = Engine.get_frames_drawn()
		return
	frames.append({"frametime_ms": (now - last) / 1000.0, "draw_calls": calls,
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0})
	last = now
	if now - first < spec.sample_s * 1000000.0:
		return
	RenderingServer.frame_post_draw.disconnect(_sample)
	if not _still_active():
		_fail("scene lost during sample")
		return
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		_fail("cannot write " + output)
		return
	file.store_string(JSON.stringify({"id": spec.id, "drawn_frames": Engine.get_frames_drawn() - drawn,
		"adapter": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"engine": Engine.get_version_info().string, "vsync": DisplayServer.window_get_vsync_mode(),
		"max_fps": Engine.max_fps, "size": [root.size.x, root.size.y], "profile": game.tuning.option("profile"),
		"preset": Preset.current, "scene": game.flow.state_name(), "mobs": LoadSlot.living(slots),
		"view": str(view.global_transform), "combat_s": game.combat.sim_clock() - sim_start, "frames": frames}))
	file.close()
	quit()


func _fail(reason: String) -> void:
	var props = game.presentation.park_props
	print("probe state ", game.flow.state_name(), " stage=", game.run.stage, " paused=", paused,
		" camera=", root.get_camera_3d(), " expected=", view, " preset=", Preset.current, " map=", props.map_id,
		" built=", props.is_built(), " visible=", props.is_visible_in_tree(), " mobs=", LoadSlot.living(slots))
	push_error("gpu_baseline: %s: %s" % [spec.id, reason])
	quit(1)
