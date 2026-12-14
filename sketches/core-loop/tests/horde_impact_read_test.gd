extends SceneTree

const T := preload("res://tests/support/t.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const MachineFx := preload("res://src/presentation/machine_fx.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const Palette := preload("res://src/core/palette.gd")
const WayOut := preload("res://src/presentation/way_out_paint.gd")

var _t := T.new("horde_impact_read_test")


class Ball:
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at


class Room:
	extends Node

	func word_gate_open(_force: bool) -> bool:
		return true

	func spot_free(_rect: Rect2) -> bool:
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var cam := Camera3D.new()
	cam.position.z = 5.5
	stage.add_child(cam)
	cam.make_current()
	var ball := Ball.new()
	var room := Room.new()
	stage.add_child(room)
	room.add_to_group(PlayerFx.ROOM_GROUP)
	var fx := MachineFx.new()
	stage.add_child(fx)
	fx.setup({"root": stage, "events": stage, "player": ball})
	stage.set_meta("horde_active", true)
	await process_frame
	var at := cam.unproject_position(ball.at)
	var radius := at.distance_to(cam.unproject_position(ball.at + Vector3.RIGHT))
	var reserve := Rect2(at, Vector2.ZERO).grow(radius * 1.1)
	_t.check("Heavy impacts keep a readable accent in a horde", fx.word("KLANG", ball.at, Palette.BRASS))
	var drawn := fx.word_rects(cam)
	_t.check("The first pop stays compact and off the rolling ball", drawn.size() == 1
		and drawn[0].size.x < root.get_visible_rect().size.y * 0.27 and not reserve.intersects(drawn[0]), str(drawn))
	if not drawn.is_empty():
		ball.at = cam.project_position(drawn[0].get_center(), cam.position.z)
		await process_frame
		await process_frame
		var after := fx.word_rects(cam)
		_t.check("A roll beneath old lettering keeps the ball clear", after.is_empty() or not after[0].has_point(cam.unproject_position(ball.at)), str(after))
	fx.clear()
	stage.set_meta("horde_active", false)
	fx.word("KLANG", Vector3.ZERO, Palette.BRASS, true)
	drawn = fx.word_rects(cam)
	_t.check("Ordinary impacts retain their full-size pop", drawn.size() == 1 and drawn[0].size.x > root.get_visible_rect().size.y * 0.45, str(drawn))
	stage.free()
	_guide()
	if DisplayServer.get_name() != "headless":
		await _render_guide()
	quit(_t.verdict())


func _guide() -> void:
	var at := Vector3(8.0, 0.0, -5.0)
	for way in [Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK]:
		var strokes := WayOut.strokes_for(at, way, 0.45, 0.25, true)
		_t.check("A short escape has two swept arms pointing %s" % way, strokes.size() == 2
			and strokes[0].to.is_equal_approx(strokes[1].to)
			and strokes.all(func(s): return (s.from - at).dot(way) > 1.4 and (s.to - s.from).dot(way) > 0.0))
	var long := WayOut.strokes_for(at, Vector3.LEFT, 8.0, 0.25, true)
	_t.check("A long escape still paints the route over the floor", long.size() > 4 and long.any(
		func(s): return (s.to - at).dot(Vector3.LEFT) > 5.0))


func _render_guide() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.environment = Environment.new()
	cam.environment.background_mode = Environment.BG_COLOR
	cam.environment.background_color = Color.BLACK
	var paint := WayOut.new()
	root.add_child(paint)
	paint.set_process(false)
	paint.ground = func(_x, _z): return 0.0
	cam.position = Vector3(0.0, 2.0, 6.6)
	cam.look_at(Vector3.UP)
	# The camera can see the floor behind the player through the rolling shell.
	# Move the displayed ball between floor samples and check the drawn pixels.
	for way in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]:
		paint.paint({"dir": way, "metres": 0.45}, Vector3.UP, true)
		var ball := Vector3(0.65, 1.0, 0.0)
		ModelKit.set_ball_silhouette(ball, 1.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var centre := cam.unproject_position(ball) * scale
		var radius := centre.distance_to(cam.unproject_position(ball + Vector3.RIGHT) * scale)
		var heading := Vector2(way.x, way.z)
		var clear := true
		var lit := 0
		for y in range(0, image.get_height(), 3):
			for x in range(0, image.get_width(), 3):
				if image.get_pixel(x, y).r > 0.5:
					lit += 1
					if (Vector2(x, y) - centre).dot(heading) < 1.35 * radius:
						clear = false
		_t.check("At a grazing angle the cue stays beyond the rim toward %s" % way, clear and lit > 10, str(lit))
	ModelKit.set_ball_silhouette(Vector3.ZERO, 0.0)
	paint.free()
	cam.free()
