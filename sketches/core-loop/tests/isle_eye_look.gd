extends SceneTree
# Stills of the light in the eye of the Islands' Warden in the real game, into the folder in OUT_DIR. It is no test and has
# to be drawn:
#   godot --path sketches/core-loop --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy --script res://tests/isle_eye_look.gd
# eye_40.jpg and eye_15.jpg: through the player's own lens, the ball so many metres before him while he waits. *_plain.jpg:
# without the signs of the screen. *_grey.jpg: that in grey. blow.jpg: a fifth of a second after the blow, when it is out.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const FROM_M := 66.0
const SPEED := 28.0

var _g
var _out := OS.get_environment("OUT_DIR")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	StageLocks.active = false
	seed(1)
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	await process_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start()
	_g.flow.choose_class(0)
	for i in 20:
		await physics_frame
	_g.run.set_max_hp(99999.0)
	_g.flow.force_warden = true
	_g.ctx.calm = true
	_g.flow.enter_stage(5, Vector3.ZERO, false)
	for i in 900:
		await physics_frame
		if i > 100 and _g.ctx.terrain.is_ready(5) and is_instance_valid(_g.flow.warden):
			break
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	var hand = _g.flow.warden
	var driver = hand.mount_driver
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(29.2))
	_g.player.reset_to(Islands.slice_at(2, 84.0) - way * 30.0, way * SPEED + Vector3.UP * 14.0)
	_g.camera.snap(way, 0.0)
	for i in 600:
		await physics_frame
		if driver.stands_ready():
			break
	print("EYE cuts %d hits %d ready %s" % [driver.cuts(), driver.hits, driver.stands_ready()])
	var wait: Dictionary = driver.meets()
	var from: Vector3 = wait.at - wait.way * FROM_M
	from.y = _g.ctx.terrain.height(from.x, from.z) + 1.0
	_g.player.reset_to(from, wait.way * SPEED)
	_g.camera.snap(wait.way, 0.0)
	for metres: float in [40.0, 15.0]:
		for i in 300:
			await process_frame
			if _before_him(hand) <= metres:
				break
		await _take("eye_%d" % metres)
		var layers := root.find_children("*", "CanvasLayer", true, false).filter(func(layer: CanvasLayer) -> bool: return layer.visible)
		for layer: CanvasLayer in layers:
			layer.visible = false
		var plain := await _take("eye_%d_plain" % metres)
		plain.convert(Image.FORMAT_L8)
		plain.save_jpg(_out.path_join("eye_%d_grey.jpg" % metres), 0.93)
		for layer: CanvasLayer in layers:
			layer.visible = true
		print("EYE %.1f m before him, lit %s" % [_before_him(hand), driver.view().eye_lit()])
	for i in 300:
		await process_frame
		if driver.hits > 0:
			break
	for i in 12:
		await process_frame
	await _take("blow")
	print("EYE hits %d, lit %s" % [driver.hits, driver.view().eye_lit()])
	print("EYE_LOOK_DONE")
	quit(0)


func _before_him(hand: Node3D) -> float:
	return (hand.global_position - _g.player.shown_position()).slide(Vector3.UP).length()


func _take(file: String) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	picture.save_jpg(_out.path_join(file + ".jpg"), 0.93)
	return picture
