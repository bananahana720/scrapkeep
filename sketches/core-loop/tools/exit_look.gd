extends SceneTree
## The way out of the second park on its river, looking up from low, as two players did. Every picture is taken three
## times of one frozen moment: with the cure, with the old rule, and with no river. For looking; never to be joined.
##   -- --out=<absolute folder> [--pitch=0.25] [--speed=20] [--lane=0] [--front=1] [--at=337,376]
## --front=1 turns the lens to look at the ball from ahead of it.
## `ball` is the share of the ball's place in the picture that the river changes; the lens height over the bed is printed too (the water is 0.75 m deep).

const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const Ball := preload("res://src/movement/player_ball.gd")
const Lens := preload("res://src/movement/chase_camera.gd")
const Ground := preload("res://src/world/terrain.gd")
const Events := preload("res://src/core/game_events.gd")
const Gates := preload("res://src/build/reward_gates.gd")
const Intent := preload("res://src/movement/intent.gd")
const NEW := "falls_m > 0.0 ? -0.04 : 0.0"
const OLD := "-2.0"
const ALL: Array[float] = [337.0, 350.0, 363.0, 376.0, 389.0, 402.0, 415.0]
const DIFFERS := 0.06

var _out := ""
var _places := ALL.duplicate()
var _args := {"pitch": 0.25, "speed": 20.0, "lane": 0.0, "front": 0.0}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=")
		if pair[0] == "out":
			_out = pair[1]
		elif pair[0] == "at":
			_places.assign(Array(pair[1].split_floats(",")))
		elif _args.has(pair[0]):
			_args[pair[0]] = float(pair[1])
	@warning_ignore("return_value_discarded")
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	var small := OS.get_cmdline_user_args().has("--cloud")
	if small:
		RenderingServer.render_loop_enabled = false
	var game: Game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	var player: Ball = game.player
	var flow: Flow = game.flow
	var lens: Lens = game.camera
	var ground: Ground = game.ctx.terrain
	player.source = Intent.Scripted.new()
	game.ctx.calm = true
	flow.press_start()
	flow.choose_class(1)
	flow.enter_stage(2, Vector3(0.0, 0.0, 14.0), false)
	for i in 10:
		await physics_frame
	player.reset_to(ground.drop_point(300.0, 480.0 + _args.lane, 1.05), Vector3.RIGHT * _args.speed)
	lens.snap(Vector3.RIGHT, _args.pitch)
	flow.unseal()
	var gates: Gates = game.build.gates
	gates.close()
	var events: Events = game.events
	events.reward_chosen.emit("")
	var landmark: Node = ground.park_rows(2).get("landmark")
	# No river is built where nothing is drawn: then only the way of the ball is told.
	var drawn := DisplayServer.get_name() != "headless"
	var sheet: MeshInstance3D = landmark.get_node("ExitRiver") if drawn else null
	var water: ShaderMaterial = sheet.mesh.surface_get_material(0) if drawn else null
	var cured: Shader = water.shader if drawn else null
	var before := Shader.new()
	var text := FileAccess.get_file_as_string("res://src/world/park/river_water.gdshaderinc")
	if text.count(NEW) != 1:
		push_error("the cure is not in this checkout")
	before.code = "shader_type spatial;\nrender_mode cull_disabled, depth_draw_always;\n" + text.replace(NEW, OLD)
	var next := 0
	for i in 90 * 20:
		await physics_frame
		var ball: Vector3 = player.shown_position()
		if i % 90 == 0:
			print("LOOK %d s, ball %s, %s" % [roundi(i / 90.0), ball.snapped(Vector3.ONE * 0.1), flow.state_name()])
		lens.pitch = _args.pitch
		lens.yaw = (Basis(Vector3.UP, PI * _args.front) * Basis.looking_at(Vector3.RIGHT)).get_euler().y
		if ball.x < _places[next]:
			continue
		if not drawn:
			print("LOOK x%03d reached, ball %s" % [int(_places[next]), ball.snapped(Vector3.ONE * 0.1)])
			next += 1
			if next == _places.size():
				break
			continue
		paused = true
		var cam: Camera3D = lens.cam
		var bed_m: float = ground.height(cam.global_position.x, cam.global_position.z)
		var label := "%s_x%03d" % ["front" if _args.front > 0.0 else "back", int(_places[next])]
		# The ground's rings follow the lens only on a drawn physics tick: a machine that draws only these moments has to ask.
		for ground_mesh: Terrain3D in root.find_children("*", "Terrain3D", true, false):
			ground_mesh.process_mode = Node.PROCESS_MODE_ALWAYS
			ground_mesh.set_camera(cam)
			ground_mesh.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
			print("LOOK ground %s seen %s, at %s" % [ground_mesh.name, ground_mesh.is_visible_in_tree(), ground_mesh.get_snapped_position()])
		var shots: Dictionary[String, Image] = {}
		for kind: String in ["cured", "before", "dry"]:
			water.shader = before if kind == "before" else cured
			sheet.visible = kind != "dry"
			RenderingServer.render_loop_enabled = true
			for k in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			shots[kind] = shot
			@warning_ignore("return_value_discarded")
			shot.save_jpg(_out.path_join("%s_%s.jpg" % [label, kind]), 0.85)
		RenderingServer.render_loop_enabled = not small
		water.shader = cured
		sheet.visible = true
		var dry: Image = shots["dry"]
		var scale: float = dry.get_width() / root.get_visible_rect().size.x
		var at := cam.unproject_position(ball) * scale
		var r := cam.unproject_position(ball + cam.global_basis.y).distance_to(at / scale) * scale * 0.7
		var box := Rect2i(int(at.x - r), int(at.y - r), int(r * 2.0), int(r * 2.0)).intersection(Rect2i(Vector2i.ZERO, dry.get_size()))
		print("LOOK %s ball %s lens %s, %.2f m over the bed; ball: cured %.2f before %.2f" % [label, ball.snapped(Vector3.ONE * 0.1), cam.global_position.snapped(Vector3.ONE * 0.1),
			cam.global_position.y - bed_m, _share(dry, shots["cured"], box), _share(dry, shots["before"], box)])
		paused = false
		next += 1
		if next == _places.size():
			break
	print("LOOK end, %d of %d places" % [next, _places.size()])
	game.free()
	quit()


func _share(a: Image, b: Image, box: Rect2i) -> float:
	var changed := 0
	for x in range(box.position.x, box.end.x):
		for y in range(box.position.y, box.end.y):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			changed += int(maxf(absf(p.r - q.r), maxf(absf(p.g - q.g), absf(p.b - q.b))) > DIFFERS)
	return float(changed) / maxi(1, box.get_area())
