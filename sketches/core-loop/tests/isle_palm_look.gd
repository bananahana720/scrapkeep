extends SceneTree
# Stills of the light on the palm of the Islands' Warden in the real game, into the folder in OUT_DIR. It is no test and has
# to be drawn:
#   godot --path sketches/core-loop --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy --script res://tests/isle_palm_look.gd
# palm_40.jpg and palm_15.jpg: through the player's own lens, the ball so many metres before him while he waits. lens_*.jpg:
# the light on the eye he holds out before his palm. *_plain_*.jpg: without the signs of the screen. *_blow.jpg: a fifth of
# a second after the blow, when it is out.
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
	# Once on his palm, once on the eye he holds out before it.
	for place: Array in [["palm", 2, 29.2, driver.gap_bone, driver.gap_at], ["lens", 0, 8.1, "Lens", Vector3(0.0, -0.3, -1.6)]]:
		driver.gap_bone = place[3]
		driver.gap_at = place[4]
		var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(place[2]))
		_g.player.reset_to(Islands.slice_at(place[1], 84.0) - way * 30.0, way * SPEED + Vector3.UP * 14.0)
		_g.camera.snap(way, 0.0)
		var hits: int = driver.hits
		for i in 600:
			await physics_frame
			if driver.stands_ready():
				break
		print("PALM %s: cuts %d hits %d ready %s" % [place[0], driver.cuts(), driver.hits, driver.stands_ready()])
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
			await _take("%s_%d" % [place[0], metres])
			var layers := root.find_children("*", "CanvasLayer", true, false).filter(func(layer: CanvasLayer) -> bool: return layer.visible)
			for layer: CanvasLayer in layers:
				layer.visible = false
			await _take("%s_plain_%d" % [place[0], metres])
			for layer: CanvasLayer in layers:
				layer.visible = true
			print("PALM %.1f m before him, lit %s" % [_before_him(hand), driver.view().palm_lit()])
		var light := Vector3.INF
		var struck := Vector3.INF
		var from_him := []
		for i in 300:
			light = hand.family_point_at()
			struck = hand.nearest_point(_g.player.shown_position())
			from_him = [hand.global_position, hand.bone_place("Palm").origin, hand.bone_place("Lens").origin].map(func(at: Vector3) -> float: return at.distance_to(struck))
			await physics_frame
			if driver.hits > hits:
				break
		print("PALM %s: hits %d, light %.2f m from the blow; the blow %.2f m from his middle, %.2f m from the palm's bone, %.2f m from the eye's" % [place[0], driver.hits, light.distance_to(struck),
				from_him[0], from_him[1], from_him[2]])
		for i in 12:
			await process_frame
		await _take("%s_blow" % place[0])
		print("PALM after the blow lit %s" % driver.view().palm_lit())
		for i in 5 * Engine.physics_ticks_per_second:
			await physics_frame
	print("PALM_LOOK_DONE")
	quit(0)


func _before_him(hand: Node3D) -> float:
	return (hand.global_position - _g.player.shown_position()).slide(Vector3.UP).length()


func _take(file: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_out.path_join(file + ".jpg"), 0.93)
