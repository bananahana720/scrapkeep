extends SceneTree

# One machine on the yard's flat ground, drawn through its whole blow. Only the pictures asked for are drawn, so it runs
# without a graphics card: about a second a picture with --rendering-method gl_compatibility.
#   --kind=tail_loader  --with=burrower (stands in the way of the blow)  --out=DIR (absolute)
#   --view=side,front,nose,top,play   --every=6 (ticks between pictures)  --for=2.6 (seconds)  --from=0 (first tick drawn)
#   --ball=still|cross|nose  what the ball does   --dist=11   --size=480x270
# Writes VIEW-NNN.jpg and notes.txt: tick, phase, pose, how far the blow is, and what was hit.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const MIDDLE := Vector2(0.0, -40.0)
const VIEWS := {"side": Vector3(12.0, 3.4, 1.5), "front": Vector3(0.0, 2.2, 10.5), "nose": Vector3(4.0, 3.4, -7.5), "top": Vector3(8.0, 13.0, 5.0)}


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var opt := {"kind": "chaser", "with": "", "out": "", "view": "side", "every": "6", "for": "2.6", "ball": "still", "dist": "11", "from": "0", "size": "480x270"}
var game
var lines: Array[String] = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		opt[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(opt.out)
	var size := Vector2i(int(opt.size.get_slice("x", 0)), int(opt.size.get_slice("x", 1)))
	root.size = size
	root.content_scale_size = size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	seed(7)
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_chaser", 11)
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.ctx.calm = true
	var source := Intent.Scripted.new()
	game.player.source = source
	game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	for node in root.find_children("*", "CanvasLayer", true, false):
		node.visible = false
	var at: Vector3 = game.ctx.terrain.drop_point(MIDDLE.x, MIDDLE.y, 1.5)
	var ball: Vector3 = game.ctx.terrain.drop_point(MIDDLE.x, MIDDLE.y + float(opt.dist) * (-1.0 if opt.ball == "nose" else 1.0), 1.05)
	game.player.reset_to(ball)
	var enemy = game.combat.spawn_enemy(opt.kind, at)
	enemy.recover_left = 99.0
	if opt["with"] != "":
		var other = game.combat.spawn_enemy(opt["with"], at + Vector3(1.2, 0.0, float(opt.dist) * 0.65))
		other.recover_left = 99.0
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.fov = 42.0
	var hp: float = game.run.hp
	for i in 70:
		await physics_frame
	enemy.prime_attack()
	var ticks := int(float(opt["for"]) * 60.0)
	var shot := 0
	for tick in ticks:
		if not is_instance_valid(enemy):
			note("tick %d: it is gone" % tick)
			break
		if opt.ball == "cross" and tick == 20:
			game.player.set_velocity_now(Vector3(22.0, 0.0, 0.0), "lab")
		elif opt.ball == "nose" and enemy.state_name() == "warn" and enemy.attack_progress() > 0.35:
			game.player.set_velocity_now((enemy.global_position - game.player.ball_position()).normalized() * 26.0, "lab")
		await physics_frame
		if game.run.hp != hp:
			note("tick %d: the ball loses %.1f" % [tick, hp - game.run.hp])
			hp = game.run.hp
		if tick % int(opt.every) != 0 or tick < int(opt.from) or not is_instance_valid(enemy):
			continue
		var machine = enemy.machine
		note("%03d tick %d %s %.2f %s turn %.0f" % [shot, tick, enemy.state_name(), enemy.attack_progress(), machine.clip if machine != null else "-", rad_to_deg(enemy.rotation.y)] + (" bell %.0f" % rad_to_deg(enemy.turned) if "turned" in enemy else ""))
		if DisplayServer.get_name() != "headless":
			for view: String in opt.view.split(","):
				var middle: Vector3 = enemy.global_position + (Vector3(0.0, 0.7, 4.0) if view in ["side", "top"] else Vector3.UP * 1.2)
				if view != "play":
					camera.look_at_from_position(middle + VIEWS[view], middle)
				camera.current = view != "play"
				camera.force_update_transform()
				RenderingServer.force_draw(false)
				root.get_texture().get_image().save_jpg(opt.out.path_join("%s-%03d.jpg" % [view, shot]), 0.9)
		shot += 1
	FileAccess.open(opt.out.path_join("notes.txt"), FileAccess.WRITE).store_string("\n".join(lines) + "\n")
	quit()


func note(text: String) -> void:
	lines.append(text)
	print(text)
