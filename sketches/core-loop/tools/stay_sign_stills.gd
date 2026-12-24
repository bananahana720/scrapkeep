extends "res://tools/capture_rig.gd"

# The sign on the wheel of a place to stay (world/stay_place.gd) by the game's own camera: open with no step raised, and
# closed after the last one, from in front of it and from behind. Both parks on one sheet, and each picture alone.
#   godot --path sketches/core-loop --script res://tools/stay_sign_stills.gd -- --out=<dir>

const StayPlace := preload("res://src/world/stay_place.gd")
# Where the ball is and what it looks at. On the islands the deck ends 11 m in front of the wheel.
const SPOTS := {
	5: {"front": [Vector2(329, -35), Vector2(320, -35)], "behind": [Vector2(308, -38), Vector2(320, -35)]},
	6: {"front": [Vector2(28, 80), Vector2(28, 70)], "behind": [Vector2(20, 60), Vector2(28, 70)]},
}
const SHOWN_S := 3.5
const CELL := Vector2i(960, 540)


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
	var sheet := Image.create_empty(CELL.x * 3, CELL.y * SPOTS.size(), false, Image.FORMAT_RGB8)
	var row := 0
	for stage in SPOTS:
		game.ctx.calm = false
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		game.ctx.calm = true
		await _ticks(20)
		var place: Node3D
		for child in game.world.get_children():
			if child is StayPlace and not child.is_queued_for_deletion():
				place = child
		var column := 0
		for shot in [["front", 0], ["front", place.steps()], ["behind", place.steps()]]:
			var from: Vector2 = SPOTS[stage][shot[0]][0]
			var to: Vector2 = SPOTS[stage][shot[0]][1]
			await _place(Vector3(from.x, _gh(from.x, from.y) + 1.2, from.y), Vector3(to.x - from.x, 0, to.y - from.y))
			while place.step < shot[1] and place.raise():
				pass
			await _ticks(int(SHOWN_S * Engine.physics_ticks_per_second))
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.save_png(out.path_join("stage%d_%s_step%d.png" % [stage, shot[0], shot[1]]))
			print("SIGN stage=%d %s asked=%d step=%d closed=%.2f" % [stage, shot[0], shot[1], place.step, place.closed()])
			image.convert(Image.FORMAT_RGB8)
			image.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, CELL), Vector2i(column * CELL.x, row * CELL.y))
			column += 1
		row += 1
	sheet.save_png(out.path_join("sign_sheet.png"))
	print("SHEET %s" % out.path_join("sign_sheet.png"))
	quit(0)
