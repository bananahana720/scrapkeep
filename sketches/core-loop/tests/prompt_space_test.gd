extends SceneTree

const AimReticle := preload("res://src/ui/aim_reticle.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const T := preload("res://tests/support/t.gd")


class Controls:
	signal prompt_shown(verb: String)
	var cam: Camera3D
	var ball := Vector3.ZERO

	func in_play() -> bool:
		return true

	func uses(_verb: String) -> int:
		return 0

	func shown_position() -> Vector3:
		return ball


class Display:
	var stop_warning = null


class Play:
	var camera := Controls.new()
	var hud := Display.new()
	var flow := camera
	var player := camera
	var events := camera


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("prompt_space_test")
	var game := Play.new()
	var viewport := SubViewport.new()
	root.add_child(viewport)
	var cam := Camera3D.new()
	game.camera.cam = cam
	viewport.add_child(cam)
	var prompts := KeyGlyphs.new()
	prompts.game = game
	prompts.profile = game.camera
	prompts.new_run()
	for resolution in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		viewport.size = resolution
		var area := viewport.get_visible_rect()
		var centre := area.get_center()
		var aim := Rect2(centre, Vector2.ZERO).grow(AimReticle.meter_radius() + AimReticle.METER_WIDTH)
		for depth in [3.8, 6.0, 12.0]:
			var ball := cam.project_position(centre + Vector2.DOWN * 32.0, depth)
			game.player.ball = ball
			var at := cam.unproject_position(ball)
			var radius := at.distance_to(cam.unproject_position(ball + Vector3.RIGHT))
			var hull := Rect2(at, Vector2.ZERO).grow(radius * 1.30)
			for anchor in [centre, at, Vector2(area.end.x - 4.0, at.y), Vector2(4.0, 4.0), area.end - Vector2(4, 4)]:
				var hook := cam.project_position(anchor, 8.0)
				# One plate at a time: on the thing, or beside the ball.
				for verb in ["harpoon", "interact"]:
					prompts.new_run()
					prompts.step(0.016, {"ready": {verb: true}, "line": "", "charging": false, "mounted": false, "airborne": false, "winching": false,
						"points": {"harpoon": hook, "interact": ball}})
					var rects := prompts.word_rects()
					var clear := rects.size() == 1 and not rects[0].intersects(hull) and not rects[0].intersects(aim) and area.encloses(rects[0])
					t.check("%s clears the hull and sight at %s, %.1f m, hook %s" % [verb, resolution, depth, anchor], clear, str(rects))
	prompts.free()
	viewport.free()
	quit(t.verdict())
