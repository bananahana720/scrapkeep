extends Node

const BuildBudget := preload("res://src/core/build_budget.gd")
const FrameArrivals := preload("res://src/dev/frame_arrivals.gd")

# Loaded by the normal boot path with --self-play-script. Use the same key events
# as self_play, then exercise a second entrance without playing an entire park.
var game: Node
var _last_draw := 0
var _playing_since := 0
var _worst := 0
var _samples := 0
var _render_start := 0
var _pipes := Vector4i.ZERO
var _specializations := 0
var _materials: Node
var _unshipped: Node
var _arrived: Array[WeakRef] = []
var _arrived_before: Array[WeakRef] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("LIVE_PIPELINES per_frame=1")
	get_tree().node_added.connect(func(node: Node):
		if node is GeometryInstance3D:
			_arrived.append(weakref(node)))
	RenderingServer.frame_pre_draw.connect(func(): _render_start = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(_drawn)
	if "--collect-materials" in OS.get_cmdline_user_args():
		_materials = load("res://tools/code_materials.gd").new()
		add_child(_materials)
		if OS.has_feature("template"):
			_unshipped = load("res://tools/unshipped_shaders.gd").new()
			add_child(_unshipped)
	_route.call_deferred()


func _drawn() -> void:
	var now := Time.get_ticks_usec()
	var gap := now - _last_draw
	var pipes := Vector4i(
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW))
	var specializations := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION)
	var compiled := pipes - _pipes
	if _last_draw and (gap > 50000 or compiled != Vector4i.ZERO or specializations != _specializations):
		print("LIVE_FRAME t=%d gap=%d draw=%d canvas=%d mesh=%d surface=%d on_demand=%d background=%d build_us=%d heap_mb=%d textures_mb=%d buffers_mb=%d" % [
			now, gap, now - _render_start, compiled.x, compiled.y, compiled.z, compiled.w, specializations - _specializations,
			BuildBudget.spent_usec(),
			OS.get_static_memory_usage() >> 20, int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) >> 20,
			int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) >> 20])
	if _playing_since and compiled.z > 0:
		_name_arrivals()
	_arrived_before = _arrived
	_arrived = []
	_specializations = specializations
	if _playing_since and now >= _playing_since + 3000000:
		_worst = maxi(_worst, gap)
		_samples += 1
	_pipes = pipes
	_last_draw = now


# A new material in play is one that no cover warmed. Say who brought it.
func _name_arrivals() -> void:
	var said := {}
	for ref in _arrived_before + _arrived:
		var view: GeometryInstance3D = ref.get_ref()
		if view == null or not view.is_inside_tree():
			continue
		var mat: Material = view.material_override
		if mat == null and view is MeshInstance3D and view.mesh != null and view.mesh.get_surface_count() > 0:
			mat = view.get_active_material(0)
		var path := "" if mat == null else mat.resource_path
		if mat is ShaderMaterial and mat.shader != null and path == "":
			path = mat.shader.resource_path
		said["%s [%s %s]" % [view.get_path(), "none" if mat == null else mat.get_class(), path]] = true
	print("LIVE_NEW %d views: %s" % [said.size(), ", ".join(said.keys().slice(0, 12))])


func _totals(phase: String) -> void:
	print("LIVE_TOTAL %s canvas=%d mesh=%d surface=%d draw=%d background=%d" % [
		phase, _pipes.x, _pipes.y, _pipes.z, _pipes.w, _specializations])


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame


func _seed_run() -> void:
	while game.run == null:
		await get_tree().process_frame
	game.run.run_seed_override = 1


# A pick runs every listener of a new run and a new stage in one frame. Say which ones are slow.
func _time_listeners(each: Signal) -> void:
	for row in each.get_connections():
		var listener: Callable = row.callable
		each.disconnect(listener)
		var timed := func(...values: Array) -> void:
			var from := Time.get_ticks_usec()
			listener.callv(values)
			var spent := Time.get_ticks_usec() - from
			if spent > 2000:
				var owner: Object = listener.get_object()
				var script: Script = owner.get_script() if owner != null else null
				print("LIVE_LISTENER %s us=%d %s %s" % [each.get_name(), spent, script.resource_path.get_file() if script != null else owner, listener.get_method()])
		each.connect(timed, row.flags)


func _route() -> void:
	while game.has_meta(&"intro_hold"):
		await get_tree().process_frame
	print("LIVE_PRESS ms=%d pending_load=%d" % [Time.get_ticks_msec(), int(not game.gameplay_ready())])
	await _press(KEY_SPACE)
	if game.play_pending() or game.flow.state_name() == "class_select":
		print("LIVE_ACCEPTED ms=%d" % Time.get_ticks_msec())
	while game.flow.state_name() != "class_select":
		await get_tree().process_frame
	_seed_run()
	await RenderingServer.frame_post_draw
	while not game.screens.roster_visible():
		await RenderingServer.frame_post_draw
	_totals("pilot")
	if _materials != null:
		var meshes := preload("res://tools/first_meshes.gd").new()
		meshes.take_files(FrameArrivals.trace.scene_files())
		meshes.save()
	print("LIVE_PILOT ms=%d" % Time.get_ticks_msec())
	while game.screens.prologue_showing():
		await get_tree().create_timer(0.5).timeout
		await _press(KEY_E)
	await get_tree().create_timer(1.0).timeout
	if "--plant-menu-stall" in OS.get_cmdline_user_args():
		print("LIVE_MENU_PLANT ms=%d" % Time.get_ticks_msec())
		OS.delay_msec(850)
		await RenderingServer.frame_post_draw
	_totals("pick")
	if "--time-listeners" in OS.get_cmdline_user_args():
		for each: Signal in [game.events.run_started, game.events.stage_entered]:
			_time_listeners(each)
	print("LIVE_PICK ms=%d" % Time.get_ticks_msec())
	await _press(KEY_1)
	await _play(1)
	var stage := 2
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--live-stage="):
			stage = int(arg.get_slice("=", 1))
	_totals("first_park")
	if "--live-ride" in OS.get_cmdline_user_args():
		_ride_out()
	else:
		print("LIVE_CHANGE ms=%d" % Time.get_ticks_msec())
		game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _play(stage)
	if "--live-boss" in OS.get_cmdline_user_args():
		print("LIVE_AHEAD finished=%d" % int(not game.ctx.boss.is_processing()))
		print("LIVE_BOSS ms=%d" % Time.get_ticks_msec())
		game.flow.enter_boss(Vector3.ZERO)
		await _play(stage, true)
	_totals("before_retry")
	if _materials != null:
		_materials.save()
	if _unshipped != null:
		await _unshipped.tell()
	print("LIVE_RETRY ms=%d" % Time.get_ticks_msec())
	game.flow.retry_stage()
	await RenderingServer.frame_post_draw
	print("LIVE_RETRIED ms=%d" % Time.get_ticks_msec())
	await get_tree().create_timer(0.5).timeout
	print("LIVE_RETURN ms=%d" % Time.get_ticks_msec())
	game.flow.show_title()
	await RenderingServer.frame_post_draw
	print("LIVE_TITLE ms=%d" % Time.get_ticks_msec())
	await get_tree().create_timer(0.5).timeout
	print("LIVE_DONE ms=%d" % Time.get_ticks_msec())
	get_tree().quit()


# Start at the foot of the Dam. Time the actual handoff from the crest,
# excluding the player's ride up the face.
func _ride_out() -> void:
	var player = game.player
	print("LIVE_RIDE ms=%d" % Time.get_ticks_msec())
	player.reset_to(game.ctx.terrain.drop_point(0.0, 581.0, player.tuning.RADIUS + 0.05), Vector3.BACK * 30)
	game.events.launched.connect(func(_v): print("LIVE_CHANGE ms=%d" % Time.get_ticks_msec()), CONNECT_ONE_SHOT)
	game.flow.unseal()
	game.build.gates.close()
	game.events.reward_chosen.emit("")


func _play(stage: int, boss := false) -> void:
	while not (game.flow.in_arena if boss else game.flow.in_stage()) or game.run.stage != stage \
			or game.launch_take.busy() or not game.ctx.terrain.is_ready(stage) or game.player.frozen() or get_tree().paused:
		if get_tree().paused:
			await _press(KEY_1)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_totals("boss" if boss else "stage%d" % stage)
	_playing_since = Time.get_ticks_usec()
	_samples = 0
	_worst = 0
	print("LIVE_%s stage=%d ms=%d" % ["ARENA" if boss else "ROLL", stage, Time.get_ticks_msec()])
	var plant := "--plant-live-stall" in OS.get_cmdline_user_args() and stage == 1
	var duration := 30000000 if stage == 1 and "--cold-30" in OS.get_cmdline_user_args() else 5500000
	# The arena is built during the park before it, so how long that park lasts decides what is left.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--live-before-boss=") and stage > 1 and not boss:
			duration = int(arg.get_slice("=", 1)) * 1000000
	while Time.get_ticks_usec() - _playing_since < duration or _samples < 2:
		await get_tree().process_frame
		if get_tree().paused:
			print("LIVE_CHOICE ms=%d" % Time.get_ticks_msec())
			await _press(KEY_1)
		if plant and _samples > 0:
			plant = false
			print("LIVE_PLANT ms=%d" % Time.get_ticks_msec())
			OS.delay_msec(1250)
	print("LIVE_PLAY stage=%d samples=%d max_us=%d" % [stage, _samples, _worst])
	_playing_since = 0
