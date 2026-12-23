extends "res://tools/capture_rig.gd"

# Pictures of a park's place to stay (world/stay_place.gd) at every step: from play height beside it, and from far off,
# where each step still has to be countable.
#   --out=<dir> --stage=5 --far=x,y,z [--near=x,y,z]

const StayPlace := preload("res://src/world/stay_place.gd")
const SHOW_S := 3.0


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
	var stage := int(_arg("stage", "5"))
	game.ctx.calm = false
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	game.ctx.calm = true
	for i in SETTLE:
		await physics_frame
	var place: Node3D
	for child in game.world.get_children():
		if child is StayPlace:
			place = child
	for node in root.find_children("*", "CanvasLayer", true, false):
		node.visible = false
	var hit: Vector3 = place.hit_at()
	game.player.reset_to(hit + Vector3(-9, 1.5, 9), Vector3.ZERO)
	var show: Dictionary = game.ctx.terrain.map().park.stay_rows[0].steps[-1].piece
	var top := Vector3(show.at[0], hit.y + float(show.high) * 0.7, show.at[1])
	var camera := Camera3D.new()
	camera.fov = 62.0
	camera.far = 3000.0
	root.add_child(camera)
	camera.make_current()
	var views := {"near": [_point(_arg("near", ""), hit + Vector3(-26, 9, 26)), hit.lerp(top, 0.45)], "far": [_point(_arg("far", ""), hit + Vector3(-160, 6, -160)), top]}
	for step in place.steps() + 1:
		if step > 0:
			place.raise()
			for i in int(SHOW_S * Engine.physics_ticks_per_second):
				await physics_frame
		for view in views:
			camera.global_position = views[view][0]
			camera.look_at(views[view][1])
			for i in 3:
				await process_frame
			var path := out.path_join("stage%d_%s_step%d.png" % [stage, view, step])
			root.get_texture().get_image().save_png(path)
			print("STILL %s step=%d" % [path, place.step])
	quit(0)


func _point(text: String, other: Vector3) -> Vector3:
	var parts := text.split_floats(",")
	return Vector3(parts[0], parts[1], parts[2]) if parts.size() == 3 else other


func _arg(key: String, other: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % key):
			return arg.get_slice("=", 1)
	return other
