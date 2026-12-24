extends "res://tools/capture_rig.gd"

# The sails of the islands' place to stay (world/stay_sail.gd) by the game's own camera: from about 40 m with no step to
# three, then with all three from beside the wheel, from near and from behind. Each picture alone and all on one sheet.
# The machines a step calls are taken away, so nothing stands in front of the cloth.
#   godot --path sketches/core-loop --script res://tools/stay_sail_stills.gd -- --out=<dir> [--row=<file with one stay row as JSON>]

const StayPlace := preload("res://src/world/stay_place.gd")
const STAGE := 5
# Where the ball is and what it looks at.
const VIEWS := {"40m": [Vector2(268, -44), Vector2(290, -15)], "beside": [Vector2(326.4, -39.8), Vector2(280, -5)],
	"near": [Vector2(300, -22), Vector2(284, -4)], "behind": [Vector2(262, 22), Vector2(282, -4)]}
const SHOTS := [["40m", 0], ["40m", 1], ["40m", 2], ["40m", 3], ["beside", 3], ["near", 3], ["behind", 3]]
const RAISED_S := 3.0
const CELL := Vector2i(960, 540)
const COLUMNS := 2


func _initialize() -> void:
	_parse_out_arg()
	if not _require_out_dir():
		return
	_set_viewport_1080p()
	_run.call_deferred()


func _run() -> void:
	if not await _boot_park():
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--row="):
			game.ctx.terrain.map_for(STAGE).park["stay_rows"] = [JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--row=")))]
	game.ctx.calm = false
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	game.ctx.calm = true
	await _ticks(30)
	var place: Node3D
	for child in game.world.get_children():
		if child is StayPlace and not child.is_queued_for_deletion():
			place = child
	var sheet := Image.create_empty(CELL.x * COLUMNS, CELL.y * ceili(float(SHOTS.size()) / COLUMNS), false, Image.FORMAT_RGB8)
	for i in SHOTS.size():
		var view: String = SHOTS[i][0]
		var steps: int = SHOTS[i][1]
		var from: Vector2 = VIEWS[view][0]
		var to: Vector2 = VIEWS[view][1]
		await _place(Vector3(from.x, _gh(from.x, from.y) + 1.2, from.y), Vector3(to.x - from.x, 0, to.y - from.y))
		if place.step < steps:
			place.raise()
			await _ticks(int(RAISED_S * Engine.physics_ticks_per_second))
		for enemy in get_nodes_in_group("enemy"):
			if enemy.has_meta("called_by"):
				enemy.queue_free()
		await _ticks(20)
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png(out.path_join("%s_%d.png" % [view, steps]))
		print("SAIL %s asked=%d step=%d" % [view, steps, place.step])
		image.convert(Image.FORMAT_RGB8)
		image.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, CELL), Vector2i(i % COLUMNS * CELL.x, floori(float(i) / COLUMNS) * CELL.y))
	sheet.save_png(out.path_join("sail_sheet.png"))
	print("SHEET %s" % out.path_join("sail_sheet.png"))
	quit(0)
