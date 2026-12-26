# old map: only the tool it extends can start one; this one is started with --table=park
extends "res://tools/look_walk.gd"

# Draws each rail and cable of a park as the player's lens has it two seconds before the hop at 30 m/s (rail_views.json:
# lens position and turn in radians, field of view, ball).
#   godot --path . --script res://tools/rail_views.gd -- --table=park --out=<folder> --stage=1..6 --pilot=runner_gunner --size=1920x1080

const VIEWS := "res://tools/rail_views.json"
# The park settles in a small picture, which costs less.
const SMALL := Vector2i(64, 36)


func _tool_tag() -> String:
	return "rail_views"


func _run() -> void:
	var full := root.size
	_resize(SMALL)
	if not await _start():
		return
	var parks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VIEWS))
	for row: Dictionary in parks[str(stage)]:
		var at := _vector(row["lens"], 0)
		var turn := _vector(row["lens"], 3)
		var ball := _vector(row["ball"], 0)
		_clear_view()
		await _place(ball + Vector3.UP * 0.1, Basis.from_euler(Vector3(0.0, turn.y, 0.0)) * Vector3.FORWARD, 12, -0.2)
		var free := _free_camera(PackedStringArray(["0", "0", "0", "0", "0", str(row["fov"])]), game.ctx.terrain)
		free.global_transform = Transform3D(Basis.from_euler(turn), at)
		await _frames(6)
		_resize(full)
		await _frames(4)
		_clear_view()
		await RenderingServer.frame_post_draw
		if paused or game.workshop().held():
			_fail("a card is open in the picture of %s" % row["rail"])
			return
		root.get_texture().get_image().save_jpg(out.path_join("%d-%s.jpg" % [stage, row["rail"]]), 0.94)
		print("rail_views: ", row["rail"])
		_resize(SMALL)
		_put_away(free)
	quit()


# An upgrade that is still owed opens its card over the picture and stops the game. The display goes as well, but not the
# signs' own words, so only what lies flat on the screen.
func _clear_view() -> void:
	game.workshop().put_off()
	for layer in root.find_children("*", "CanvasLayer", true, false):
		layer.visible = false


func _resize(size: Vector2i) -> void:
	root.size = size
	root.content_scale_size = size


func _vector(row: Array, from: int) -> Vector3:
	return Vector3(row[from], row[from + 1], row[from + 2])
