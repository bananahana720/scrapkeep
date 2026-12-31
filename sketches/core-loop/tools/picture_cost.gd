extends SceneTree
# What a picture of an empty park costs, part by part. The ball stands, nobody comes. One part after another is taken out
# of the picture and put back, and the picture without it is held against the full ones just before and after it.
# godot --path . --script tools/picture_cost.gd -- --stage=1 --out=/abs/file.json [--take=90] [--full-only]
# --watch=60 takes nothing out: it says every two seconds what the picture costs, from the first one of the park on.
# --cap=90 holds the pictures to that many a second, as in play; "drawing" then holds the wait too.
# "tick" is one step of the game, "rest" the picture without its steps. Only drawn numbers count. Give it a save folder of its own.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const SETTLE_TICKS := 270
const SKIP := 12
# A part with fewer drawn nodes than this is not taken out by itself.
const LEAST_DRAWN := 25
# One that holds more than this share of all is looked into.
const LARGE := 0.3

var _game: Game
var _stage := 1
var _out := ""
var _full_only := false
var _watch_s := 0.0
var _cap := 0
var _take := 90
var _tick_at := 0
var _picture_at := 0
var _ticks_us := 0
var _rows := {}


class Last extends Node:
	var at := 0

	func _process(_delta: float) -> void:
		at = Time.get_ticks_usec()


var _last := Last.new()


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_cast", "untyped_declaration", "integer_division", "unsafe_call_argument")
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--stage": _stage = int(value)
			"--out": _out = value
			"--take": _take = maxi(3, int(value))
			"--full-only": _full_only = true
			"--watch": _watch_s = float(value)
			"--cap": _cap = int(value)
			_:
				printerr("picture_cost: unknown switch " + arg)
				quit(2)
				return
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = _cap
	OS.low_processor_usage_mode_sleep_usec = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	physics_frame.connect(func() -> void:
		_close_tick()
		_tick_at = Time.get_ticks_usec())
	process_frame.connect(_on_picture)
	_last.process_priority = 1 << 30
	_last.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child.call_deferred(_last)
	_run.call_deferred()


func _close_tick() -> void:
	if _tick_at > 0:
		var tick := Time.get_ticks_usec() - _tick_at
		_ticks_us += tick
		_note("tick", tick / 1000.0)
	_tick_at = 0


# From one process_frame to the next: the scripts of a picture, its drawing, then the steps before the next one.
func _on_picture() -> void:
	_close_tick()
	var now := Time.get_ticks_usec()
	if _picture_at > 0:
		var scripts := maxi(0, _last.at - _picture_at)
		_note("picture", (now - _picture_at) / 1000.0)
		_note("rest", (now - _picture_at - _ticks_us) / 1000.0)
		_note("scripts", scripts / 1000.0)
		_note("drawing", (now - _picture_at - _ticks_us - scripts) / 1000.0)
		_note("render_cpu", RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		_note("setup_cpu", RenderingServer.get_frame_setup_time_cpu())
		_note("gpu", RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		_note("draws", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_note("objects", Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		_note("triangles", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_picture_at = now
	_ticks_us = 0


func _note(key: String, value: float) -> void:
	if not _rows.has(key):
		_rows[key] = []
	(_rows[key] as Array).append(value)


func _measure() -> Dictionary:
	for _i in SKIP:
		await process_frame
	_rows = {}
	for _i in _take:
		await process_frame
	return _middles()


func _middles() -> Dictionary:
	var out := {}
	for key: String in _rows:
		var values: Array = _rows[key]
		values.sort()
		out[key] = snappedf(values[values.size() / 2], 0.01)
	return out


func _run() -> void:
	seed(1)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	if _stage > 1:
		_game.flow.enter_stage(_stage, Vector3.ZERO, false)
	_game.world.director.paused = true
	if _watch_s > 0.0:
		await _watch()
		return
	for _i in SETTLE_TICKS:
		await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	for _i in SETTLE_TICKS:
		await physics_frame
	var before := await _measure()
	_say("full picture", before)
	var report := [{"part": "full", "row": before}]
	var parts := [] if _full_only else _parts()
	for part: Array in parts:
		var undo: Callable = part[1].call()
		var row := await _measure()
		undo.call()
		var after := await _measure()
		var less := {}
		for key: String in row:
			if before.has(key) and after.has(key):
				less[key] = snappedf((before[key] + after[key]) * 0.5 - row[key], 0.01)
		_say("saves without " + part[0], less)
		report.append({"part": part[0], "saves": less, "without": row})
		before = after
	_say("full picture at the end", before)
	_write(report)
	_game.free()
	quit(0)


func _write(report: Array) -> void:
	if _out != "":
		var file := FileAccess.open(_out, FileAccess.WRITE)
		file.store_string(JSON.stringify({"stage": _stage, "drawn": DisplayServer.get_name() != "headless", "cap": _cap, "rows": report}, "\t"))
		file.close()


func _watch() -> void:
	var report := []
	var began := Time.get_ticks_msec()
	var ended := began + int(_watch_s * 1000.0)
	while Time.get_ticks_msec() < ended:
		_rows = {}
		var until := Time.get_ticks_msec() + 2000
		while Time.get_ticks_msec() < until:
			await process_frame
		var row := _middles()
		row.seconds = snappedf((Time.get_ticks_msec() - began) / 1000.0, 0.1)
		report.append(row)
		_say("after %.0f s, %d nodes" % [row.seconds, get_node_count()], row)
	_write(report)
	_game.free()
	quit(0)


func _say(what: String, row: Dictionary) -> void:
	print("PICTURE park %d | picture %.2f tick %.2f rest %.2f = scripts %.2f drawing %.2f (render %.2f setup %.2f) gpu %.2f draws %d objects %d | %s" % [
		_stage, row.picture, row.get("tick", 0.0), row.rest, row.scripts, row.drawing, row.render_cpu, row.setup_cpu, row.gpu, row.draws, row.objects, what])


# Name, and a call that takes the part out and gives back the call that puts it in again.
func _parts() -> Array:
	var parts := [
		["the 3D picture", func() -> Callable:
			root.disable_3d = true
			return func() -> void: root.disable_3d = false],
		["any script between steps", _without_scripts],
		["shadows", func() -> Callable: return _set_all("Light3D", "shadow_enabled", false)],
		["lamps", func() -> Callable: return _set_all("OmniLight3D", "visible", false, _set_all("SpotLight3D", "visible", false))],
		["signs and pages", func() -> Callable: return _set_all("CanvasLayer", "visible", false)],
		["decals", func() -> Callable: return _set_all("Decal", "visible", false)],
		["particles", func() -> Callable: return _set_all("GPUParticles3D", "visible", false)],
		["other viewports", _without_viewports],
	]
	var all := _drawn_under(_game)
	var open: Array[Node] = [_game]
	while not open.is_empty():
		var node: Node = open.pop_back()
		for child in node.get_children():
			var drawn := _drawn_under(child)
			if drawn < LEAST_DRAWN:
				continue
			if drawn > all * LARGE or not child is Node3D or child.get_child_count() == 1:
				open.append(child)
			elif (child as Node3D).visible:
				parts.append(["%s (%d drawn nodes)" % [_game.get_path_to(child), drawn], _without.bind(child)])
	return parts


func _drawn_under(node: Node) -> int:
	var n := 1 if node is GeometryInstance3D and (node as Node3D).is_visible_in_tree() else 0
	for child in node.get_children():
		n += _drawn_under(child)
	return n


func _without(node: Node3D) -> Callable:
	node.visible = false
	return func() -> void:
		if is_instance_valid(node):
			node.visible = true


func _set_all(type: String, property: String, value: bool, then := Callable()) -> Callable:
	var changed: Array[Node] = []
	for node in root.find_children("*", type, true, false):
		if bool(node.get(property)) != value:
			node.set(property, value)
			changed.append(node)
	return func() -> void:
		for node in changed:
			if is_instance_valid(node):
				node.set(property, not value)
		if then.is_valid():
			then.call()


func _without_viewports() -> Callable:
	var was := {}
	for view: SubViewport in root.find_children("*", "SubViewport", true, false):
		was[view] = view.render_target_update_mode
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return func() -> void:
		for view: SubViewport in was:
			view.render_target_update_mode = was[view]


func _without_scripts() -> Callable:
	var stopped: Array[Node] = []
	for node in root.find_children("*", "", true, false):
		if node.is_processing() and node != _last:
			node.set_process(false)
			stopped.append(node)
	return func() -> void:
		for node in stopped:
			if is_instance_valid(node):
				node.set_process(true)
