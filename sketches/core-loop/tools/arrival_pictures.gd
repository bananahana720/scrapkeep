extends "res://tools/look_walk.gd"

# Draws the pictures of assets/arrival from the game itself: the park or the arena as the player's own camera
# sees it on arrival, without instruments, goal marks or the ball. scripts/arrival-pictures.mjs starts it.
#   --names=park_dam,park_pit   one boss at a time, and none beside a park
const Record := preload("res://tools/arrival_record.gd")

const DRAWN := Vector2i(2560, 1440)
const SAVED := Vector2i(1280, 720)
const QUALITY := 0.88
# Marks that lead the player. They stand in the park, but they are not the park.
const MARKS := ["AncientBeam", "GoalMast", "SiteMarkers"]
const BOSS_WAKES := 90
# A picture whose brightness hardly varies shows a wall, the sky or nothing.
const LEAST_SPREAD := 0.04

var names := PackedStringArray()


func _tool_tag() -> String:
	return "arrival_pictures"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--names="):
			names = arg.trim_prefix("--names=").split(",", false)
	if names.is_empty() or Array(names).any(func(name): return Record.stage_of(name) == 0):
		_fail("unknown or no names: %s" % ",".join(names))
		return
	stage = Record.stage_of(names[0])
	super()
	root.size = DRAWN
	root.content_scale_size = DRAWN


func _run() -> void:
	if not await _start():
		return
	var drawn := {}
	for name in names:
		if Record.ARENAS.has(name):
			await _meet_boss()
		else:
			var number := Record.stage_of(name)
			if number != stage and (await _to_stage(number, game.ctx.terrain)).begins_with("failed"):
				_fail("%s never finished loading" % name)
				return
			_go_on()
			var at: Vector3 = game.ctx.terrain.spawn_point(number)
			await _place(at, game.ctx.terrain.entry_heading(number))
		if not await _shoot(name):
			return
		drawn[name] = Record.shows(name)
	_write_json(out.path_join("record-%s.json" % names[0]), drawn)
	print("arrival_pictures: done ", ",".join(names))
	game.queue_free()
	await _frames(4)
	quit()


func _meet_boss() -> void:
	_go_on()
	game.flow.enter_boss(Vector3.ZERO)
	await _frames(2)
	game.player.body().freeze = true
	await _frames(BOSS_WAKES)


func _shoot(name: String) -> bool:
	_hide_overlay()
	for mark: String in MARKS:
		for node in root.find_children(mark, "", true, false):
			node.visible = false
	if game.flow.beacon != null:
		game.flow.beacon.visible = false
	game.player.visible = false
	for i in 3:
		await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	picture.resize(SAVED.x, SAVED.y, Image.INTERPOLATE_LANCZOS)
	var spread := _spread(picture)
	print("arrival_pictures: %s stage %d camera %s brightness spread %.3f" % [name, game.run.stage, game.camera.cam.global_position, spread])
	if spread < LEAST_SPREAD:
		_fail("%s shows nothing" % name)
		return false
	picture.save_jpg(out.path_join(name + ".jpg"), QUALITY)
	return true


static func _spread(picture: Image) -> float:
	var small := picture.duplicate() as Image
	small.resize(32, 18, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	var squares := 0.0
	for y in 18:
		for x in 32:
			var light := small.get_pixel(x, y).get_luminance()
			sum += light
			squares += light * light
	return sqrt(maxf(0.0, squares / 576.0 - pow(sum / 576.0, 2.0)))
