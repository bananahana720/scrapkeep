extends Node

# Loaded by the normal boot path with --self-play-script. Use the same key events
# as self_play, then exercise a second entrance without playing an entire park.
var game: Node
var _last_draw := 0
var _playing_since := 0
var _worst := 0
var _samples := 0
var _render_start := 0
var _pipes := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.frame_pre_draw.connect(func(): _render_start = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(_drawn)
	_route.call_deferred()


func _drawn() -> void:
	var now := Time.get_ticks_usec()
	var gap := now - _last_draw
	var pipes := int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))
	if _last_draw and gap > 50000:
		print("LIVE_FRAME t=%d gap=%d draw=%d pipelines=%d heap_mb=%d textures_mb=%d buffers_mb=%d" % [
			now, gap, now - _render_start, pipes - _pipes, OS.get_static_memory_usage() >> 20,
			int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) >> 20,
			int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) >> 20])
	if _playing_since and now >= _playing_since + 3000000:
		_worst = maxi(_worst, gap)
		_samples += 1
	_pipes = pipes
	_last_draw = now


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame


func _route() -> void:
	game.run.run_seed_override = 1
	await _press(KEY_SPACE)
	while game.flow.state_name() != "class_select":
		await get_tree().process_frame
	while game.screens.prologue_showing():
		await get_tree().create_timer(0.5).timeout
		await _press(KEY_E)
	await get_tree().create_timer(1.0).timeout
	print("LIVE_PICK ms=%d" % Time.get_ticks_msec())
	await _press(KEY_1)
	await _play(1)
	print("LIVE_CHANGE ms=%d" % Time.get_ticks_msec())
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _play(2)
	print("LIVE_DONE ms=%d" % Time.get_ticks_msec())
	get_tree().quit()


func _play(stage: int) -> void:
	while not game.flow.in_stage() or game.run.stage != stage or game.launch_take.busy() or not game.ctx.terrain.is_ready(stage) or game.player.frozen() or get_tree().paused:
		if get_tree().paused:
			await _press(KEY_1)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_playing_since = Time.get_ticks_usec()
	_samples = 0
	_worst = 0
	print("LIVE_ROLL stage=%d ms=%d" % [stage, Time.get_ticks_msec()])
	var plant := "--plant-live-stall" in OS.get_cmdline_user_args() and stage == 1
	while Time.get_ticks_usec() - _playing_since < 5500000 or _samples < 2:
		await get_tree().process_frame
		if plant and _samples > 0:
			plant = false
			OS.delay_msec(1250)
	print("LIVE_PLAY stage=%d samples=%d max_us=%d" % [stage, _samples, _worst])
	_playing_since = 0
