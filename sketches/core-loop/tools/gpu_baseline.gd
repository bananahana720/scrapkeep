extends SceneTree

const SETTLE_DRAWS := 5
const WARMUP_GRACE_US := 120000000
const CampHub := preload("res://src/world/camp_hub.gd")
const Intent := preload("res://src/movement/intent.gd")
const Parts := preload("res://src/build/parts.gd")
const Game := preload("res://src/game.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Preset := preload("res://src/presentation/graphics_preset.gd")
const VictoryLap := preload("res://src/world/victory_lap.gd")
const Director := preload("res://src/world/director.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const LoadSlot := preload("res://tools/load_slot.gd")
const DrawKinds := preload("res://tools/draw_kinds.gd")
const FrameCost := preload("res://tools/frame_cost.gd")
const PictureParts := preload("res://tools/picture_parts.gd")
# What the driver has compiled so far. The first two after the canvas grow when something new enters the world, the
# fourth when a picture had to wait for it, and the last one in the background.
const PIPELINES := [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
	Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]
# How far along the way from the start to the beacon the overlook stands. Most of the Crown is built before its middle.
const OVERLOOK_SHARE := {"park_crown": 0.25}
# Horizontal and vertical offsets from the approach to clear the pier and crater rim.
const OVERLOOK_OFFSETS := {"park_flume": Vector2(250, 50), "park_sinkhole": Vector2(60, 200)}
const PACK_ORDER := ["grounded", "strung", "netted", "rebound", "reeled", "wobble", "flung", "cupped"]

var game
var spec: Dictionary
var stage: int
var view: Camera3D
var slots: Array[LoadSlot] = []
var frames: Array = []
var output: String
var warm_until: int
var uncovered_draws := 0
var warm_ticks := 0
var settled_draws := 0
var pipeline_count := -1
var bake_warm := {}
var warmer: Node
var warm_start: int
var first := 0
var last := 0
var drawn := 0
var sim_start := 0.0
var anchor: Vector3
var focus: Vector3
var coverage := {}
var fire_clock := 0.0
var shots := 0
var peak_bolts := 0
var physics_start := 0
var physics_usec := 0
var physics_ticks := 0
var vp: RID
var waited := 0.0
# How a crowd fights: "real" leaves the fallen down and lets the park's own director send whoever comes next.
# The other two are stress tests that never happen in play: "respawn" puts every fallen machine back at once, many in
# a second, and "undying" lets none fall.
var fight := "real"
var fallen := 0
var mobs_at_start := 0
var struck := 0
var sampling := false
# With "spy" in the target file, every picture that made the driver compile names what was new in it. The search
# itself takes time, so such a run is for names and not for times.
var spied := {}
var compiled: Array = []
var news: Array[Dictionary] = []
# With "ride" in the target file the picture is the player's own: the game's camera behind the ball, at stops along
# the park. The fullest of those pictures is timed, and then taken apart into what each group of things costs.
var ride := false
var cost: FrameCost
var surveyed := false


func _initialize() -> void:
	var input := OS.get_cmdline_user_args()[0]
	spec = JSON.parse_string(FileAccess.get_file_as_string(input))
	output = input.get_base_dir().path_join("frames.json")
	stage = int(spec.get("stage", 0))
	# Without a picture nothing is timed; a set number of steps then does the same work every time.
	SimClock.ticks = DisplayServer.get_name() == "headless"
	fight = String(spec.get("fight", fight))
	ride = bool(spec.get("ride", false))
	_setup.call_deferred()


func _setup() -> void:
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	Engine.max_fps = 0
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)
		vp = root.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp, true)
	process_frame.connect(_physics_end)
	seed(1)
	game = Game.new()
	game.table = String(spec.get("table", "park" if spec.get("counts_only", false) else ""))
	var counts: bool = spec.get("counts_only", false)
	# The warm-up and the camp behind the menu need more memory than a computer without a card has.
	if counts:
		var played: Game = game
		played.skip_bake_warm()
	game.test_mode = counts
	root.add_child(game)
	await process_frame
	if not counts:
		game.run_menu_modules()
	if spec.id == "camp":
		game.screens.toggle_camp()
		_look(CampHub.HUB_ORIGIN + Vector3(26, 16, 44), CampHub.HUB_ORIGIN + Vector3(-12, 5, -24))
	else:
		game.ctx.rng.seed = 1
		game.run.run_seed_override = 1
		game.flow.press_start()
		game.flow.choose_class(0)
		if stage != 1:
			game.flow.enter_stage(stage, Vector3.ZERO, false)
		if spec.has("packs") or ride:
			game.world.director.paused = true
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
		terrain.finish_scatter(stage)
		game.presentation.park_props.finish()
		if spec.has("boss"):
			game.flow.enter_boss(Vector3.ZERO)
			var boss = game.ctx.boss
			if spec.boss == "brindle":
				_look(game.player.shown_position() + Vector3.UP * 7, boss.arena.global_position + Vector3.UP * 3)
			else:
				var center: Vector3 = boss.pad.global_position
				center.y = boss.ground_height_at(center)
				var target: Vector3 = boss.warden.global_position + Vector3.UP * 2.5 if is_instance_valid(boss.warden) else center + Vector3.UP * 3
				_look(center + Vector3(12, 22, 31), target)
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
			if spec.has("packs"):
				await physics_frame
				await process_frame
			_park_view(terrain)
	game.player.set_frozen(slots.is_empty())
	await physics_frame
	await process_frame
	# The camp is built piece by piece over many frames.
	for wait in 3600 if spec.id == "camp" else 0:
		if _check_view():
			break
		await process_frame
	# Rock can hide the beacon of a deep park from the overlook: look from higher up, still at the same place.
	for lift in 6 if spec.has("map") and slots.is_empty() else 0:
		if _check_view():
			break
		view.look_at_from_position(view.global_position + Vector3.UP * 40, focus)
		await physics_frame
	if ride:
		_ride_along()
	if not _check_view() or not _active():
		_fail("scene setup failed")
		return
	if DisplayServer.get_name() == "headless":
		# The dummy renderer can verify setup but must never produce a timing receipt.
		_begin_combat_sample()
		for tick in int(spec.get("ticks", 900 if not slots.is_empty() else 90)):
			await physics_frame
		await process_frame
		if (slots.is_empty() or fight == "respawn") and not _still_active():
			_fail("scene did not stay active")
			return
		print("SETUP OK ", spec.id, " ", game.flow.state_name(), " ", _workload())
		# No receipt here either: without a card these tell only which scripts are dearer than others.
		var parts := await _outside_steps()
		if not parts.is_empty():
			print("SHARES ONLY ", JSON.stringify(parts))
		quit()
		return
	warm_start = Time.get_ticks_usec()
	warm_until = warm_start + ceili(spec.warmup_s * 1000000.0)
	if stage > 0 and not spec.get("counts_only", false):
		warmer = game.get_node_or_null("BakeWarm")
		if warmer == null:
			_fail("missing BakeWarm")
			return
	RenderingServer.frame_post_draw.connect(_sample)


func _look(eye: Vector3, target: Vector3) -> void:
	focus = target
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
		anchor = ball
		game.player.reset_to(ball)
		var source := Intent.Scripted.new()
		source.hold = {"fire_held": bool(spec.get("fire", true)), "move": Vector2(0.25, 0.25)}
		game.player.source = source
		game.events.shot_fired.connect(func(_weapon, _from, _to): shots += 1)
		game.events.enemy_killed.connect(func(_kind, _at, _scrap): fallen += 1)
		game.events.enemy_struck.connect(func(_enemy, _kind, _force): struck += 1)
		var pool := Parts.offer_pool(game.run.class_id(), ["common", "uncommon", "rare", "rare_plus"])
		for id in ["loose_trigger", "hot_rivets", "double_feed", "chain_arc", "cross_split", "spiral_wave"].slice(0, int(spec.get("parts", stage + 1))):
			if id in pool:
				game.run.add_part(id, "stress")
		_look(ball + back * 32 + Vector3.UP * 31, ball)
		var residents := get_nodes_in_group("enemy")
		# Count the stage's Warden and authored encounters toward the same body budget.
		for i in int(spec.packs):
			var pack: Dictionary = Director.PACKS[PACK_ORDER[i % PACK_ORDER.size()]]
			var kinds := [pack.controller, pack.punisher, "chaser", "chaser"]
			var ring := floori(i / 12.0)
			var angle := TAU * (i % 12) / mini(12, int(spec.packs) - ring * 12) + ring * 0.25
			var offset := Vector3(cos(angle), 0, sin(angle)) * (15 + 7 * ring)
			for k in kinds.size():
				var at := offset + Vector3.RIGHT * (k - 1.5) * 2.2
				var enemy: Node3D
				var kind: String = kinds[k]
				if not residents.is_empty():
					enemy = residents.pop_back()
					kind = game.combat.spawn_kind_of(enemy)
				else:
					enemy = game.ctx.spawner.spawn_enemy(kind, _ground(ball + at))
				slots.append(LoadSlot.new(enemy, kind, at))
	else:
		var approach := _ground(spawn.lerp(beacon, OVERLOOK_SHARE.get(spec.map, 0.5)))
		game.player.reset_to(approach)
		var eye := approach + back * 50
		eye.y = maxf(_ground(eye).y, beacon.y) + 85
		var offset: Vector2 = OVERLOOK_OFFSETS.get(spec.map, Vector2.ZERO)
		var vista := beacon.lerp(mark, 0.35)
		eye += (vista - eye).cross(Vector3.UP).normalized() * offset.x + Vector3.UP * offset.y
		_look(eye, eye.lerp(vista, 0.85))


# From here on the picture is the one the player has.
func _ride_along() -> void:
	view.queue_free()
	view = game.camera.cam
	view.make_current()
	cost = FrameCost.new(self, game, stage, int(spec.get("census_frames", 30)))


func _survey() -> void:
	var terrain: Terrain = game.ctx.terrain
	var spawn := terrain.spawn_point(stage)
	var beacon := terrain.beacon_point(stage)
	var back := Vector3(spawn.x - beacon.x, 0, spawn.z - beacon.z).normalized()
	# In a fight the camera turns with it, so each machine would count another view. There it holds the heaviest one.
	cost.held = not slots.is_empty()
	var stops := {"fight": anchor} if cost.held else {"start": spawn, "way": spawn.lerp(beacon, OVERLOOK_SHARE.get(spec.map, 0.5)), "goal": beacon + back * 22}
	for stop: String in stops:
		stops[stop] = _ground(stops[stop])
	await cost.survey(stops, -back)
	surveyed = true
	last = 0
	var _error := RenderingServer.frame_post_draw.connect(_sample)


func _ray(target: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(view.global_position, target, 1)
	return view.get_world_3d().direct_space_state.intersect_ray(query)


func _check_view() -> bool:
	var points: Array[Vector3] = []
	if spec.id == "camp":
		for piece in game.camp_hub.root.get_children():
			if piece is Node3D and (piece.name.begins_with("camp_") or piece.name.begins_with("Prop_")):
				points.append(piece.global_position)
		_count_props(points)
		return coverage.props_in_frustum >= 20
	var park := spec.has("map") and slots.is_empty() and not ride
	var arena: bool = spec.get("boss") in ["waking", "mind"]
	if not park and not arena:
		return true
	var ground := _ray(view.global_position + Vector3.DOWN * 1000)
	coverage.focus_los = _ray(focus).is_empty()
	coverage.focus_y = focus.y
	if ground.is_empty() or not coverage.focus_los:
		return false
	coverage.ground_y = ground.position.y
	if arena:
		var boss = game.ctx.boss
		coverage.floor_y = boss.ground_height_at(focus)
		var body: Vector3 = boss.warden.global_position if is_instance_valid(boss.warden) else focus
		coverage.boss_in_frustum = view.is_position_in_frustum(body)
		coverage.boss_los = _ray(body).is_empty()
		return coverage.boss_in_frustum and coverage.boss_los and focus.y > coverage.floor_y

	for inst in game.presentation.park_props.instances:
		points.append(inst.pos)
	_count_props(points)
	var beacon: Vector3 = game.ctx.terrain.beacon_point(stage)
	var mark: Vector3 = game.ctx.terrain.landmark_point(stage)
	coverage.landmark_in_frustum = view.is_position_in_frustum(mark)
	coverage.beacon_in_frustum = view.is_position_in_frustum(beacon)
	var hit := _ray(beacon + Vector3.UP * 2)
	coverage.beacon_center_los = hit.is_empty()
	coverage.beacon_los = hit.is_empty()
	# A landmark can enclose the beacon center. Check the playable ring on its near side.
	if not hit.is_empty() and hit.collider.get_parent().has_meta("landmark_kind"):
		var toward := view.global_position - beacon
		toward.y = 0
		var ring := _ground(beacon + toward.normalized() * game.flow.beacon.radius * 0.5)
		coverage.beacon_los = view.is_position_in_frustum(ring) and _ray(ring).is_empty()
	# A beacon with something built over it is hidden from every height; its place in the picture is enough.
	var over := PhysicsRayQueryParameters3D.create(beacon + Vector3.UP * 400, beacon + Vector3.UP * 2, 1)
	coverage.beacon_roofed = not view.get_world_3d().direct_space_state.intersect_ray(over).is_empty()
	return (coverage.beacon_los or coverage.beacon_roofed) and coverage.landmark_in_frustum and coverage.beacon_in_frustum \
			and coverage.props_total > 0 and coverage.props_in_frustum * 4 >= coverage.props_total


func _count_props(points: Array[Vector3]) -> void:
	coverage.props_total = points.size()
	coverage.props_in_frustum = points.filter(view.is_position_in_frustum).size()


func _begin_combat_sample() -> void:
	sim_start = game.combat.sim_clock()
	shots = 0
	peak_bolts = 0
	fallen = 0
	struck = 0
	mobs_at_start = LoadSlot.living(slots)
	sampling = true
	if fight == "real" and not slots.is_empty():
		game.world.director.stage_time = float(spec.get("stage_time", 180.0))
		game.world.director.paused = false


func _workload() -> Dictionary:
	var data := coverage.duplicate()
	data.merge({"mobs": LoadSlot.living(slots), "enemy_nodes": get_node_count_in_group("enemy"),
		"combat_s": game.combat.sim_clock() - sim_start, "shots": shots, "peak_bolts": peak_bolts,
		"fight": fight, "mobs_at_start": mobs_at_start, "standing": _standing(), "fallen": fallen, "struck": struck,
		"active_bolts": game.combat.live_projectiles()})
	return data


func _standing() -> int:
	return get_nodes_in_group("enemy").filter(func(enemy: Node) -> bool: return not enemy.call("is_dead")).size()


func _ground(at: Vector3) -> Vector3:
	return game.ctx.terrain.drop_point(at.x, at.z, 2.4)


func _physics_process(delta: float) -> bool:
	if cost != null and paused:
		return false
	physics_ticks += 1
	if physics_start == 0:
		physics_start = Time.get_ticks_usec()
	if view != null:
		game.run.hp = game.run.max_hp
		if slots.is_empty():
			return false
		fire_clock -= delta
		if fire_clock <= 0.0:
			game.player.source.press = {"fire_pressed": bool(spec.get("fire", true))}
			fire_clock += 0.2
		game.player.source.hold.fire_held = fire_clock > 0.05 and bool(spec.get("fire", true))
		game.player.grant_immunity(delta * 2)
		if is_instance_valid(game.flow.warden):
			game.flow.warden.hp = game.flow.warden.max_hp
		if fight == "undying":
			for enemy in get_nodes_in_group("enemy"):
				enemy.hp = 1.0e6
		peak_bolts = maxi(peak_bolts, game.combat.live_projectiles())
		var ball: Vector3 = game.player.shown_position()
		if ball.distance_to(anchor) > 6.0:
			game.player.reset_to(anchor)
			ball = anchor
		var nearest: Node3D = game.combat.nearest_enemy(ball, 40.0)
		if nearest != null and not (ride and cost != null and cost.held):
			game.camera.snap(nearest.global_position - ball)
	return false


func _outside_steps() -> Dictionary:
	var rounds := int(spec.get("switch_rounds", 0))
	if rounds == 0:
		return {}
	# No new machines arrive meanwhile, so it stays as calm as it was.
	game.world.director.paused = true
	var only: Array = spec.get("switch_only", [])
	return await PictureParts.new(self, _take_steps, rounds, only).measure(_standing)


func _take_steps() -> int:
	var usec := physics_usec
	physics_usec = 0
	return usec


# The interval from the first fixed step to idle includes all Jolt steps this frame.
func _physics_end() -> void:
	if physics_start != 0:
		physics_usec += Time.get_ticks_usec() - physics_start
		physics_start = 0
		if not slots.is_empty() and (fight != "real" or not sampling):
			var ball: Vector3 = game.player.shown_position()
			for slot in slots:
				slot.maintain(ball, game.ctx.spawner, _ground)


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
	# The last two parks have no file of props, so only the ground knows which park it is.
	var terrain: Terrain = game.ctx.terrain
	var ground: Dictionary = terrain.map_for(stage).get("park")
	return game.flow.state_name() in ["stage", "beacon"] and props.is_built() and props.is_visible_in_tree() \
			and ground.get("map") == spec.map and (props.map_id == spec.map or spec.get("table") == "beyond") and LoadSlot.living(slots) == int(spec.get("mobs", 0)) \
			and (slots.is_empty() or get_node_count_in_group("enemy") >= int(spec.mobs))


func _still_active() -> bool:
	return _active() and (slots.is_empty() or (game.combat.horde_active() and game.combat.sim_clock() > sim_start and shots > 0 and peak_bolts > 0))


func _stage_ready(now: int, calls: int, ticks: int) -> bool:
	if not warmer.is_warmed() or warmer.is_processing() or root.disable_3d or calls <= 0:
		uncovered_draws = 0
		settled_draws = 0
		warm_ticks = 0
		return false
	if uncovered_draws == 0:
		bake_warm["ready_ms"] = (now - warm_start) / 1000.0
	uncovered_draws += 1
	warm_ticks += ticks
	# Park and arena reveals can submit new pipelines several seconds after
	# entry. Count simulation time so a blocked render thread cannot skip them.
	var pipelines := int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))
	settled_draws = settled_draws + 1 if pipelines == pipeline_count else 0
	pipeline_count = pipelines
	if not slots.is_empty():
		return uncovered_draws > SETTLE_DRAWS
	return warm_ticks >= Engine.physics_ticks_per_second * 6 and settled_draws >= SETTLE_DRAWS


# How long the game's main thread has stood ready while other work had its core, in ms. -1 where the
# system does not say.
static func _core_wait() -> float:
	var file := FileAccess.open("/proc/self/schedstat", FileAccess.READ)
	var said := file.get_line().split(" ", false) if file != null else PackedStringArray()
	return float(said[1]) / 1000000.0 if said.size() > 1 else -1.0


static func _pipelines() -> Array:
	return PIPELINES.map(func(count: int) -> int: return int(Performance.get_monitor(count)))


func _name_news(asked: Array) -> void:
	var found := DrawKinds.of_tree(game)
	for kind: String in found:
		if not spied.has(kind):
			spied[kind] = true
			var part: Node3D = found[kind]
			news.append({"picture": frames.size(), "kind": kind, "at": str(game.get_path_to(part)), "seen": part.is_visible_in_tree()})
			print("spy: picture %d, %s, %s" % [frames.size(), game.get_path_to(part), kind])
	print("spy: picture %d compiled %s, before it %s" % [frames.size(), asked, compiled])


func _sample() -> void:
	var now := Time.get_ticks_usec()
	var elapsed := physics_usec
	var ticks := physics_ticks
	physics_ticks = 0
	physics_usec = 0
	var wait := _core_wait()
	var core_wait := wait - waited if wait >= 0.0 else -1.0
	waited = wait
	var calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if first == 0:
		if spec.get("spy", false) and warmer != null:
			spied.merge(DrawKinds.of_tree(warmer))
		if now > warm_until + WARMUP_GRACE_US * int(spec.get("patience", 1)):
			_fail("stage warmup timed out")
			return
		if warmer != null and not _stage_ready(now, calls, ticks):
			return
		if now < warm_until:
			return
		if ride and not surveyed:
			RenderingServer.frame_post_draw.disconnect(_sample)
			_survey.call_deferred()
			return
		if Engine.get_frames_drawn() <= 0 or calls <= 0 or not _active():
			_fail("no drawn scene after warmup")
			return
		if warmer != null:
			bake_warm.merge({"uncovered_draws": uncovered_draws - 1, "settled_draws": settled_draws,
				"elapsed_ms": (now - warm_start) / 1000.0, "warm_ticks": warm_ticks,
				"warmed": warmer.is_warmed(), "processing": warmer.is_processing(),
				"remaining_extras": warmer.extra_queue_tags().size()})
			print("BakeWarm at sample start ", bake_warm)
			if not bake_warm.has("ready_ms") or not bake_warm.warmed or bake_warm.processing:
				_fail("stage warmup incomplete")
				return
		_begin_combat_sample()
		compiled = _pipelines()
		if spec.get("spy", false):
			spied.merge(DrawKinds.of_tree(game))
		first = now
		last = now
		drawn = Engine.get_frames_drawn()
		return
	var asked := _pipelines()
	if spec.get("spy", false) and asked.slice(1, 4) != compiled.slice(1, 4):
		_name_news(asked)
	compiled = asked
	frames.append({"pipelines": asked, "frametime_ms": (now - last) / 1000.0, "draw_calls": calls,
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(vp),
		"render_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
		"physics_ms": elapsed / 1000.0, "physics_ticks": ticks, "core_wait_ms": core_wait,
		"machines": get_node_count_in_group("enemy"), "standing": _standing(), "bolts": game.combat.live_projectiles(), "fallen": fallen, "struck": struck})
	last = now
	if now - first < spec.sample_s * 1000000.0:
		return
	RenderingServer.frame_post_draw.disconnect(_sample)
	var kept := _still_active()
	if not kept and slots.is_empty():
		_fail("scene lost during sample")
		return
	print("crowd kept to the end: ", kept, ", living ", LoadSlot.living(slots), ", game seconds ", game.combat.sim_clock() - sim_start, " in ", (now - first) / 1000000.0)
	var drawn_frames := Engine.get_frames_drawn() - drawn
	var black := _black_share() if ride and not spec.get("counts_only", false) else 0.0
	var work := _workload()
	var scene: String = game.flow.state_name()
	var outside := await _outside_steps()
	if ride:
		# The picture to take apart is the full crowd's, so what fell in the timed part stands up again first.
		sampling = false
		game.world.director.paused = true
		await physics_frame
		await process_frame
		cost.report.standing = _standing()
		if spec.get("looks", false):
			await cost.compare()
			if spec.get("films", false):
				await cost.films(output.get_base_dir())
		else:
			await cost.take_apart()
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		_fail("cannot write " + output)
		return
	var receipt := {"id": spec.id, "drawn_frames": drawn_frames,
		"adapter": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"engine": Engine.get_version_info().string, "vsync": DisplayServer.window_get_vsync_mode(),
		"max_fps": Engine.max_fps, "size": [root.size.x, root.size.y], "profile": game.tuning.option("profile"),
		"preset": Preset.current, "scene": scene,
		"texture_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"view": str(view.global_transform), "frames": frames}
	if not outside.is_empty():
		receipt["outside_steps"] = outside
	if ride:
		receipt["cost"] = cost.report
		receipt["black_share"] = black
	if spec.get("spy", false):
		receipt["spy"] = news
	receipt.merge(work)
	if not bake_warm.is_empty():
		receipt["bake_warm"] = bake_warm
	file.store_string(JSON.stringify(receipt))
	file.close()
	quit()


# Keeps the picture beside the numbers. How much of it is black tells a picture that was never drawn right.
func _black_share() -> float:
	var picture := root.get_texture().get_image()
	if picture.save_png(output.get_base_dir().path_join("picture.png")) != OK:
		push_warning("gpu_baseline: the picture was not kept")
	picture.resize(160, 90, Image.INTERPOLATE_NEAREST)
	var black := 0
	for y in picture.get_height():
		for x in picture.get_width():
			if picture.get_pixel(x, y).get_luminance() < 0.02:
				black += 1
	return black / float(picture.get_width() * picture.get_height())


func _fail(reason: String) -> void:
	var props = game.presentation.park_props
	if view != null:
		print("workload ", _workload())
	print("probe state ", game.flow.state_name(), " stage=", game.run.stage, " paused=", paused,
		" camera=", root.get_camera_3d(), " expected=", view, " preset=", Preset.current, " map=", props.map_id,
		" built=", props.is_built(), " visible=", props.is_visible_in_tree(), " mobs=", LoadSlot.living(slots))
	push_error("gpu_baseline: %s: %s" % [spec.id, reason])
	quit(1)
