extends SceneTree

# A drawn session that stays open: it boots the real game and then runs every order file put into its folder, so
# a panel can be redrawn after an edit without another start.
#   <godot> --path sketches/core-loop -s res://tools/makers/bench.gd -- --orders=<absolute folder> [--idle=600]
# An order is a .gd file with `func run(bench) -> void`. It ends as <name>.done, with what it said inside.

var game
var folder := ""
var idle_s := 600.0
var _idle := 0.0
var _busy := false
var _said := PackedStringArray()


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--orders="):
			folder = arg.trim_prefix("--orders=")
		elif arg.begins_with("--idle="):
			idle_s = float(arg.trim_prefix("--idle="))
	if folder == "" or DisplayServer.get_name() == "headless":
		printerr("bench: needs a drawn display and -- --orders=<absolute folder>")
		quit(2)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_begin.call_deferred()


func _begin() -> void:
	# old map: an order names the park it draws, a page outside a fight needs none
	game = load("res://src/game.gd").new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or not game.gameplay_ready():
		await process_frame
	for i in 30:
		await process_frame
	print("BENCH READY ms=%d" % Time.get_ticks_msec())
	_take()


func _take() -> void:
	while true:
		await create_timer(0.25, true, false, true).timeout
		_idle += 0.25
		var names := Array(DirAccess.get_files_at(folder)).filter(func(f): return f.ends_with(".gd"))
		names.sort()
		for file: String in names:
			_idle = 0.0
			await _run(folder.path_join(file))
		if _idle > idle_s:
			print("BENCH idle, ends")
			quit(0)
			return


func _run(path: String) -> void:
	_said.clear()
	var order := GDScript.new()
	order.source_code = FileAccess.get_file_as_string(path)
	DirAccess.rename_absolute(path, path + ".taken")
	if order.reload() == OK:
		await order.new().run(self)
	else:
		say("does not compile")
	var out := FileAccess.open(path.trim_suffix(".gd") + ".done", FileAccess.WRITE)
	out.store_string("\n".join(_said) + "\n")


func say(words: Variant) -> void:
	_said.append(str(words))
	print(words)


func frames(count: int) -> void:
	for i in count:
		await process_frame


func seconds(length: float) -> void:
	await create_timer(length, true, false, true).timeout


# Takes the edited source of scripts and shaders without a new start. Name what others are built from first.
func renew(paths: Array) -> void:
	for path: String in paths:
		var res = load(path)
		var text := FileAccess.get_file_as_string(path)
		if res is GDScript:
			if res.source_code != text:
				res.source_code = text
				say("%s %s" % [path.get_file(), error_string(res.reload(true))])
		elif res is Shader:
			res.code = text


func screen(size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	root.size = size
	await frames(6)


func shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	image.save_png(path)
	say("%s %s" % [path.get_file(), image.get_size()])


func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await frames(2)
