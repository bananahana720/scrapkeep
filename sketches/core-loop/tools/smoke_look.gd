extends SceneTree

# Stills of the Warden's column over the Dam, from 600, 250 and 60 m, asleep and woken, and twelve
# frames of its motion from 250 m at ten frames a second.
#   godot --path sketches/core-loop -s res://tools/smoke_look.gd -- --out=<folder>

const Game := preload("res://src/game.gd")

const RANGES := [600.0, 250.0, 60.0]
const EYE_M := 7.0
const STRIP := 12
const STRIP_HZ := 10.0

var _game: Game
var _out := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _still(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, label])


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _wait(240)
	var column = root.find_child("WardenSmoke", true, false)
	if column == null:
		print("LOOK no Warden smoke")
		quit(1)
		return
	# Time is stepped by hand, so the strip's frames are exactly a tenth of a second apart.
	column.process_mode = Node.PROCESS_MODE_DISABLED
	var home: Vector3 = column.home

	var camera := Camera3D.new()
	camera.far = _game.camera.cam.far
	camera.fov = _game.camera.cam.fov
	root.add_child(camera)
	camera.current = true
	var world: Node = _game.world
	var away: Vector3 = _game.player.shown_position() - home
	away.y = 0.0
	away = away.normalized()
	for woken: bool in [false, true]:
		if woken:
			_game.events.warden_engaged.emit(_game.run.stage)
			column.advance(2.0)
		for reach: float in RANGES:
			var at := home + away * reach
			at.y = maxf(float(world.terrain.height(at.x, at.z)) + EYE_M, home.y - 30.0)
			camera.global_position = at
			camera.look_at(home + Vector3.UP * minf(reach * 0.33, 150.0))
			column.show_for(at, camera.far)
			await _wait(20)
			await _still("%s_%dm" % ["woken" if woken else "asleep", int(reach)])
			if woken and reach == 250.0:
				for i in STRIP:
					column.advance(1.0 / STRIP_HZ)
					await _wait(2)
					await _still("strip_%02d" % i)
	print("LOOK home %s away %s" % [home, away])
	quit()
