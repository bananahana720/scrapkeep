extends SceneTree
const Continued := preload("res://tests/support/continued_run.gd")
var _c
var game
var fwd := Vector3.FORWARD
func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_c = Continued.new(self, "hits")
	_run.call_deferred()
func snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true # needs --fixed-fps
	for i in 2: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s-%s.png" % [OS.get_environment("OUT"), n])
	print("SHOT ", n)
	RenderingServer.render_loop_enabled = false
func ready_up() -> Array:
	for e in get_nodes_in_group("enemy"): e.free()
	var at: Vector3 = game.ctx.terrain.drop_point(home.x, home.z, 1.0)
	game.player.reset_to(at, fwd * 22.0)
	game.camera.snap(fwd)
	var out := []
	for i in 4:
		var p := at + fwd * (17.0 + 3.0 * (i % 2)) + fwd.cross(Vector3.UP) * (i * 4.0 - 6.0)
		var e = game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(p.x, p.z, 1.5))
		e.live = func() -> bool: return false
		e.max_hp = 9999.0; e.hp = 9999.0
		out.append(e)
	return out
var home := Vector3.ZERO
func _run() -> void:
	RenderingServer.render_loop_enabled = false
	await _c.start(int(OS.get_environment("ST")))
	game = _c.game
	await _c.built()
	for i in 200: await physics_frame
	game.tuning.set_option("actives", "on")
	home = game.player.ball_position()
	fwd = -game.camera.global_basis.z if game.camera is Node3D else Vector3.FORWARD
	fwd.y = 0.0; fwd = fwd.normalized()
	ready_up()
	for i in 50: await physics_frame
	var at: Vector3 = game.player.ball_position()
	game.player._on_slammed(at, 30.0, 1.0)
	for i in 4: await physics_frame
	await snap("slam1")
	for i in 10: await physics_frame
	await snap("slam2")
	for id in ["quake_knock", "scrap_rockets", "silo_battery"]:
		ready_up()
		for i in 20: await physics_frame
		game.combat.actives.rack(id)
		for i in 10: await physics_frame
		game.player.source.press = {"active_pressed": true}
		for i in (52 if id == "quake_knock" else 22): await physics_frame
		await snap(id)
	_c.close()
	quit(0)
