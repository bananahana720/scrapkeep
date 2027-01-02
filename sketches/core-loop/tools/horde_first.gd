extends "res://tools/horde_cost.gd"
# Which picture of a horde is slow, and what came with it: each picture over SLOW_MS with its moment, what was compiled,
# what was hung up since the last one and how far the park's warm-up was.
# godot --path . --script res://tools/horde_first.gd -- --stage=2 --seconds=40 --warm
# --warm first waits until the warm-up is done, as it is for a player who came through an opening. Without it the
# horde comes one second after the park stands. Give it a save folder of its own.

const SLOW_MS := 50.0
const WARM_PATIENCE_S := 120.0
const KINDS_SHOWN := 12
const PIPES := [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
	Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]

var _wait_warm := false
var _began := 0
var _last := 0
var _pipes := [0, 0, 0, 0, 0]
var _hung := {}
var _slow := 0


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_cast", "untyped_declaration", "integer_division")
func _run() -> void:
	node_added.connect(_on_added)
	await super()


# The switch is ours alone; the rest goes to the tool below.
func _switches() -> PackedStringArray:
	var out := PackedStringArray()
	for arg in super():
		if arg == "--warm":
			_wait_warm = true
		else:
			out.append(arg)
	return out


func _before_horde() -> void:
	var start := Time.get_ticks_msec()
	if _wait_warm:
		while not _warmed() and Time.get_ticks_msec() - start < WARM_PATIENCE_S * 1000.0:
			await physics_frame
	_began = Time.get_ticks_usec()
	_last = 0
	print("FIRST park %d, warm-up %s after a wait of %.1f s" % [_stage, "done" if _warmed() else "NOT done", (Time.get_ticks_msec() - start) / 1000.0])


func _warmed() -> bool:
	var warm = _game.get_node_or_null("BakeWarm")
	return warm != null and warm.is_warmed()


func _on_added(node: Node) -> void:
	var script: Script = node.get_script()
	var key := script.resource_path.get_file() if script != null and script.resource_path != "" else node.scene_file_path.get_file()
	if key == "":
		key = node.get_class()
	_hung[key] = int(_hung.get(key, 0)) + 1


func _on_picture() -> void:
	super()
	if _began == 0 or not is_instance_valid(_game):
		_hung.clear()
		return
	var now := Time.get_ticks_usec()
	var made := []
	for i in PIPES.size():
		var all := int(Performance.get_monitor(PIPES[i]))
		made.append(all - int(_pipes[i]))
		_pipes[i] = all
	if _last > 0 and now - _last >= SLOW_MS * 1000.0:
		_slow += 1
		var names := _hung.keys()
		# A file says more than a kind of node.
		names.sort_custom(func(a, b) -> bool: return _hung[a] > _hung[b] if a.contains(".") == b.contains(".") else a.contains("."))
		var shown := names.slice(0, KINDS_SHOWN).map(func(key) -> String: return "%s %d" % [key, _hung[key]])
		var rhythm = _game.world.director.rhythm
		print("FIRST %.2f s: %.0f ms, drawing %.0f on the processor, %s, %d came, %d living, warm-up %s, compiled canvas/mesh/surface/draw/special %s, hung up %s" % [
			(now - _began) / 1e6, (now - _last) / 1000.0, RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
			+ RenderingServer.get_frame_setup_time_cpu(), Rhythm.Phase.keys()[rhythm.phase], _came.size(), _packs().size(), "done" if _warmed() else "NOT done",
			made, ", ".join(shown)])
	_last = now
	_hung.clear()
