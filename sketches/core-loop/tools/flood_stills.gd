extends SceneTree
# The flood round the drum in the Flume, drawn in the real park: a still every 0.3 s from the first water until it is over,
# for six directions from the drum, seen from a ball 16 m out that looks at the bank, then at the drum.
#   HOME=<empty absolute folder> SHOTS=<absolute folder that exists> godot --path sketches/core-loop --resolution 1920x1080 \
#     --fixed-fps 60 --script res://tools/flood_stills.gd -- --table=park
# (Linux: XDG_DATA_HOME in place of HOME.) It needs a drawn picture: offscreen, but not --headless. 204 stills are named
# dir<0-5>_<bank|pump>_<seconds>s.png. What they should prove:
#   0.0 to 0.9 s  the water can be seen to come before it burns, from the bank side as well as from the drum side.
#   every dir     where the water ends is a clear edge on the ground, and the dry bank behind it can be seen from the ball.
#   dir0          the drum's outlet: the flaps do not stand between the ball and the dry ground while the water is there.
#   both views    red is only where the water burns, and its shape tells it too, without the colour.
#   last stills   the floor is dry again, and nothing red is left lying.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
var game


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		game.run.hp = game.run.max_hp


func _run() -> void:
	var folder := OS.get_environment("SHOTS")
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(120)
	var warden = game.flow.warden
	var driver = warden.mount_driver
	game.ctx.spawner.strike(warden, "ram", 1.0)
	await _frames(3)
	driver.swing.phase = 3
	var middle: Vector3 = driver.pressure.origin
	var hz := Engine.physics_ticks_per_second
	for turn in 6:
		for back in 2:
			var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * turn / 6.0)
			game.player.source.hold = {}
			game.player.reset_to(game.ctx.terrain.drop_point(middle.x + out.x * 16.0, middle.z + out.z * 16.0, 1.05), Vector3.ZERO)
			game.camera.snap(-out if back else out)
			var pressure := Pressure.new()
			pressure.origin = middle
			driver.pressure = pressure
			pressure.change(game.world.activities.pump_loop(middle))
			for k in 17:
				if folder != "":
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("%s/dir%d_%s_%.1fs.png" % [folder, turn, "pump" if back else "bank", k * 0.3])
				await _frames(roundi(hz * 0.3))
			print("STILLS direction %d %s done" % [turn, "pump" if back else "bank"])
	quit()
