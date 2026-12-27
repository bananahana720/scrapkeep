extends Node

# Which textures, models and sounds are in memory at the title, in the pilot pick and in each park.
# godot --headless --path sketches/core-loop -- --self-play --self-play-script=res://tools/asset_memory.gd --stages=1,2,3
# Each line that starts with ASSET_MEMORY is one place. The files are right without a screen, the bytes need one.

var game: Node
var _files: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_gather("res://assets")
	_route.call_deferred()


func _gather(dir: String) -> void:
	for file in ResourceLoader.list_directory(dir):
		if file.ends_with("/"):
			_gather(dir.path_join(file.trim_suffix("/")))
		else:
			_files.append(dir.path_join(file))


func _tell(at: String) -> void:
	for i in 3:
		await get_tree().process_frame
	var live: Array = _files.filter(func(f: String) -> bool: return ResourceLoader.has_cached(f))
	print("ASSET_MEMORY ", JSON.stringify({
		"at": at,
		"adapter": RenderingServer.get_video_adapter_name(),
		"size": get_viewport().get_texture().get_size(),
		"textures": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
		"buffers": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),
		"video": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"files": live,
	}))


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame


func _play(stage: int) -> void:
	while not game.flow.in_stage() or game.run.stage != stage or game.launch_take.busy() \
			or not game.ctx.terrain.is_ready(stage) or get_tree().paused:
		if get_tree().paused:
			await _press(KEY_1)
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	await _tell("stage%d" % stage)


func _route() -> void:
	while game.has_meta(&"intro_hold") or not game.gameplay_ready():
		await get_tree().process_frame
	await _tell("title")
	await _press(KEY_P)
	while game.flow.state_name() != "class_select":
		await get_tree().process_frame
	game.run.run_seed_override = 1
	while not game.screens.roster_visible():
		await get_tree().process_frame
	while game.screens.prologue_showing():
		await get_tree().create_timer(0.5).timeout
		await _press(KEY_E)
	await _tell("pilots")
	await _press(KEY_1)
	var stages := [1]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stages="):
			stages = Array(arg.get_slice("=", 1).split(",")).map(func(s: String) -> int: return int(s))
	await _play(1)
	for stage: int in stages:
		if stage > 1:
			game.flow.enter_stage(stage, Vector3.ZERO, false)
			await _play(stage)
	get_tree().quit()
