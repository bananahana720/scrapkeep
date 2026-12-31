extends SceneTree
# Stills of the Islands' last fight in the real game, into the folder in OUT_DIR. It is no test and has to be drawn:
#   godot --path sketches/core-loop --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy --script res://tools/isle_fight_look.gd
# sheet_ropeN.jpg: rope N, which that wheel calls, in grey. Rows 30, 60 and 120 m away. Columns: a lump low, a lump high,
# and the change from one lump to the next. both_*.jpg: the rope to cut beside slack ones, from a ball's height.
# gate_*_60.jpg: a starting wheel and its two posts from 60 m. wheel_*.jpg: from 30 m. bowl.jpg: all of it.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
# The gate is looked at from here.
const GATE_M := 60.0
var _g
var _out := OS.get_environment("OUT_DIR")
var _eye: Camera3D

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	StageLocks.active = false
	seed(1)
	_g = Game.new(); _g.test_mode = true; _g.table = "park"
	root.add_child(_g)
	await process_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start(); _g.flow.choose_class(0)
	for i in 20: await physics_frame
	_g.run.set_max_hp(99999.0)
	_g.flow.force_warden = true
	_g.ctx.calm = true
	_g.flow.enter_stage(5, Vector3.ZERO, false)
	for i in 900:
		await physics_frame
		if i > 100 and _g.ctx.terrain.is_ready(5) and is_instance_valid(_g.flow.warden): break
	for i in Engine.physics_ticks_per_second: await physics_frame
	_eye = Camera3D.new(); _eye.far = 3000.0; _eye.fov = 70.0
	root.add_child(_eye)
	for layer in root.find_children("*", "CanvasLayer", true, false): layer.visible = false
	var driver = _g.flow.warden.mount_driver
	for wheel in 2:
		var row: Dictionary = Islands.WHEELS[wheel]
		var way: Vector3 = row.way.normalized()
		var from: Vector3 = row.mouth - way * 30.0
		from.y = _g.ctx.terrain.height(from.x, from.z) + 1.1
		_g.player.reset_to(from, Vector3.ZERO)
		for k in 150: await process_frame
		var called: int = driver.rope_to_cut()
		print("WHEEL %s calls rope %d" % [row.first, called + 1])
		_eye.look_at_from_position(from - way * 3.0 + way.cross(Vector3.UP) * 6.0 + Vector3.UP * 3.0, row.mouth)
		(await _take()).save_jpg(_out.path_join("wheel_%s.jpg" % row.first), 0.93)
		for k in 90: await process_frame
		var back: Vector3 = row.mouth - way * GATE_M + way.cross(Vector3.UP) * 14.0
		back.y = _g.ctx.terrain.height(back.x, back.z) + 4.0
		_eye.look_at_from_position(back, row.mouth + Vector3.UP * 6.0)
		(await _take()).save_jpg(_out.path_join("gate_%s_60.jpg" % row.first), 0.93)
		if called < 0: continue
		var cords = driver.view().get_node("Braid%d/Cords" % (called + 1))
		var foot: Vector3 = cords.material_override.get_shader_parameter("foot")
		var head: Vector3 = cords.material_override.get_shader_parameter("head")
		var mark: Vector3 = Islands.slice_at(called, 90.0)
		var aside: Vector3 = (Islands.TOPS[called] - Islands.FEET[called]).slide(Vector3.UP).normalized().cross(Vector3.UP)
		if aside.dot(Vector3(0, 0, 520) - mark) < 0.0: aside = -aside
		var sheet := Image.create(1980, 1113, false, Image.FORMAT_RGB8)
		var cell := Vector2i.ZERO
		for far: float in [30.0, 60.0, 120.0]:
			var at: Vector3 = mark + aside * far + Vector3.UP * (-0.35 * far)
			at.y = maxf(at.y, _g.ctx.terrain.height(at.x, at.z) + 3.0)
			_eye.look_at_from_position(at, mark + Vector3.UP * 12.0)
			for moment: Array in [["low", 0.25], ["high", 0.55], ["change", 0.95]]:
				for k in 600:
					await process_frame
					if absf(inverse_lerp(foot.y, head.y, cords.lump_height()) - moment[1]) < 0.01: break
				var picture: Image = await _take()
				picture.save_jpg(_out.path_join("rope%d_%d_%s.jpg" % [called + 1, far, moment[0]]), 0.93)
				picture.convert(Image.FORMAT_L8); picture.convert(Image.FORMAT_RGB8)
				picture.save_jpg(_out.path_join("grey_rope%d_%d_%s.jpg" % [called + 1, far, moment[0]]), 0.93)
				picture.resize(660, 371, Image.INTERPOLATE_LANCZOS)
				sheet.blit_rect(picture, Rect2i(0, 0, 660, 371), cell * Vector2i(660, 371))
				cell.x += 1
			cell = Vector2i(0, cell.y + 1)
		sheet.save_jpg(_out.path_join("sheet_rope%d.jpg" % (called + 1)), 0.93)
	# The rope to cut beside a slack one, from the ball's own height.
	for from: Vector3 in [Vector3(-60, 48, 620), Vector3(60, 48, 380)]:
		_eye.look_at_from_position(from, Vector3(0, 105, 500))
		(await _take()).save_jpg(_out.path_join("both_%d.jpg" % from.x), 0.93)
	# All ropes in one look, from the bowl's far edge.
	_eye.look_at_from_position(Vector3(20, 60, 330), Vector3(0, 110, 500))
	(await _take()).save_jpg(_out.path_join("bowl.jpg"), 0.93)
	print("ALIVE_LOOK_DONE"); quit(0)

func _take() -> Image:
	_eye.current = true
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
