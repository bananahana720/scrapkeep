# old map: only the rig's other start has one; this tool names the park itself
extends "res://tools/capture_rig.gd"

# Where a ball meets the Pit's and the Sinkhole's Warden: his real fight, the real ball, a picture from the side at the tick
# of the first contact, low on the hull, at the belly and at the crown, and two as the player's own camera shows it: from
# behind the ball, and with the ball behind him. The last contact has the ball under him: in the Pit rolled in under the hull
# as deep as it goes, in the Sinkhole thrown up from below. The Sinkhole adds the lens inside him and the last hit. A line for each picture says how far the
# ball's skin is from his solid body. Red: `--stage=` not 3 or 4, or a throw that met nothing from any side.
# A drawn run, one stage each:
#   godot --path sketches/core-loop --script res://tools/warden_contact_stills.gd -- --out=<absolute dir> --stage=3
const PictureLayers := preload("res://src/core/picture_layers.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# Name and height over his feet. The ball flies slower than a ram, which starts at 7.7 m/s, so it bumps into him.
const THROWS := [["low", 1.0], ["belly", 4.0], ["crown", 6.9]]
const SPEED := 6.0
const FROM := 6.0
const FEET := 1.6

var stage := 0
var _from_ball := Vector3.ZERO
var warden


func _tool_tag() -> String:
	return "warden_contact_stills"


func _initialize() -> void:
	_parse_out_arg()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
	if not _require_out_dir():
		return
	if stage != 3 and stage != 4:
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _run() -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in WAIT_TICKS:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(stage):
			break
	game.run.set_max_hp(999999.0)
	warden = game.flow.warden
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 1800.0
	game.add_child(cam)
	for i in 900:
		if warden.mount_driver.pit != null or warden.mount_driver.caisson != null:
			break
		await physics_frame
	for i in 90:
		_hold()
		await physics_frame
	# While he follows the ball he is beside it before the picture is taken. By the last lamp he waits in one place.
	if stage == 4:
		warden.mount_driver.caisson.lose(1)
		await _ticks(90)
	for throw: Array in THROWS:
		await _shoot(throw[0], throw[1])
	await _shoot("under", 0.0)
	if stage == 4:
		await _lens_inside()
		await _after_win()
	print("warden_contact_stills: done")
	quit(1 if failures > 0 else 0)


# The Pit's cage stands level, as it does for the seconds he is open.
func _hold() -> void:
	var pit = warden.mount_driver.pit
	if pit != null:
		pit.ore.clear()
		pit.hoist.phase = Hoist.Phase.SKIP
		pit.hoist.height = Hoist.LEVEL
		pit.hoist.speed = 0.0
		pit.hoist.open_left = 0.0


func _shoot(shot: String, height: float) -> void:
	for k in 8:
		var out := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 8.0)
		var met: bool = await _push_under(out) if shot == "under" else await _throw(out, height)
		if met:
			var ball: Vector3 = game.player.shown_position()
			var on: Vector3 = warden.nearest_point(ball)
			print("CONTACT stage %d %s: from %d deg, ball %.1f m over his feet, its skin %.2f m from his body" % [stage, shot, k * 45,
				ball.y - warden.global_position.y + FEET, ball.distance_to(on) - Tuning.RADIUS])
			var body: Node3D = warden.get_node("HeroWarden")
			var box := _aabb(body)
			print("  DRAWN %s, %d meshes, picture from %s to %s, he stands at %s" % [body.is_visible_in_tree(),
				body.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.is_visible_in_tree()).size(),
				(box.position - ball).snappedf(0.1), (box.end - ball).snappedf(0.1), (warden.global_position - ball).snappedf(0.1)])
			await _player_view(shot, ball, -out)
			await _player_view(shot + "_behind", warden.global_position - out * 6.0, -out)
			if shot == "low":
				await _player_view("low_lens", ball, -out, 0.35)
			var look := ball.lerp(warden.global_position + Vector3.UP * 2.4, 0.4)
			var eye := look + out.cross(Vector3.UP) * 13.0 + Vector3.UP * 1.0
			cam.global_position = eye
			cam.current = true
			game.player.reset_to(ball)
			await _ticks(2)
			game.player.body().freeze = true
			await _ticks(2)
			_show_whole()
			await _snap_cam(out_dir(), [[shot, eye, look, 42.0]])
			game.ctx.spawner.set_process(true)
			game.player.body().freeze = false
			game.camera.cam.current = true
			await _ticks(10)
			return
	failures += 1
	print("CONTACT stage %d %s: MISSED from every side" % [stage, shot])


# What the player's own camera shows with the ball held here. The game goes on, so it hides and opens what it would in play.
func _player_view(shot: String, at: Vector3, heading: Vector3, pitch := -0.30) -> void:
	game.camera.cam.current = true
	game.player.source.hold = {}
	game.player.body().freeze = false
	game.player.reset_to(at)
	await _ticks(2)
	game.player.body().freeze = true
	game.camera.snap(heading, pitch)
	for i in 40:
		_hold()
		await physics_frame
	await RenderingServer.frame_post_draw
	var parts: Array = warden.get_node("HeroWarden").find_children("*", "MeshInstance3D", true, false)
	var lens := root.get_camera_3d().global_position
	var box := _aabb(warden.get_node("HeroWarden"))
	print("  PLAYER %s: %s, %d of %d parts drawn, the lens %.1f m from his box and %.1f m from the ball, he stands at %s from it" % [shot,
		"gone near the lens" if game.ctx.spawner.near_lens.gone(warden) else "not gone near the lens",
		parts.filter(func(m): return m.is_visible_in_tree() and m.layers != 0).size(), parts.size(),
		lens.distance_to(lens.clamp(box.position, box.end)), lens.distance_to(at), (warden.global_position - at).snappedf(0.1)])
	_from_ball = lens - at
	_save(shot + "_player")
	game.player.body().freeze = false


func _save(shot: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir())
	root.get_texture().get_image().save_png(out_dir().path_join(shot + ".png"))


# The ball lies where the lens behind it would be in the middle of him.
func _lens_inside() -> void:
	var middle: Vector3 = _aabb(warden.get_node("HeroWarden")).get_center()
	await _player_view("inside", middle - _from_ball, Vector3(-_from_ball.x, 0.0, -_from_ball.z).normalized())


# The last hit with the ball on the floor below him, and what the player sees while he comes down on it.
func _after_win() -> void:
	var ready := false
	for i in 30:
		if not is_instance_valid(warden) or warden.is_dead():
			break
		if warden.chunks_left() == 1 and not ready:
			ready = true
			await _ticks(90)
			var at: Vector3 = warden.global_position + Vector3.RIGHT * 3.0
			at.y = game.ctx.terrain.height(at.x, at.z) + Tuning.RADIUS + 0.05
			game.player.reset_to(at)
			game.camera.snap(Vector3.LEFT)
			await _ticks(20)
		warden.open_guard(4.0)
		warden.fleet.combat.strike(warden, "ram", 60.0)
		await _ticks(27)
	print("  WIN: he is gone %s" % (not is_instance_valid(warden)))
	for k in 8:
		await _ticks(30)
		await RenderingServer.frame_post_draw
		_save("win_%d" % k)


# For a player a big body opens round the ball it hides. From the side it has to be seen whole.
func _show_whole() -> void:
	var fight = game.ctx.spawner
	fight.set_process(false)
	fight.view_cover.clear()
	fight.near_lens.clear()
	for part: GeometryInstance3D in warden.find_children("*", "GeometryInstance3D", true, false):
		if part.has_meta("clear_layers"):
			PictureLayers.put(part, part.get_meta("clear_layers"))
			part.remove_meta("clear_layers")


func out_dir() -> String:
	return out.path_join("stage%d" % stage)


func _throw(out: Vector3, height: float) -> bool:
	var fall: float = 0.5 * game.player.tuning.f("gravity") * pow((FROM - 3.5) / SPEED, 2.0)
	var aim: Vector3 = warden.global_position + Vector3.UP * (height - FEET)
	game.player.source.hold = {}
	game.camera.snap(-out)
	game.player.reset_to(aim + out * FROM + Vector3.UP * fall, -out * SPEED)
	return await _met(1.2)


func _push_under(out: Vector3) -> bool:
	if stage == 4:
		game.player.source.hold = {}
		game.player.reset_to(warden.global_position + out + Vector3.DOWN * 7.0, Vector3.UP * 22.0)
		return await _met(0.8)
	var from: Vector3 = warden.global_position + out * 4.4
	game.player.reset_to(Vector3(from.x, warden.mount_driver.pit.rig.surface(from.x, from.z) + Tuning.RADIUS + 0.05, from.z), -out * 2.0)
	game.player.source.hold = {"move": Vector2(0, 1)}
	game.camera.snap(-out)
	if not await _met(1.5):
		return false
	for i in roundi(0.4 * Engine.physics_ticks_per_second):
		_hold()
		await physics_frame
	return true


func _met(seconds: float) -> bool:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		_hold()
		await physics_frame
		if game.player.body().touching(warden):
			return true
	return false
