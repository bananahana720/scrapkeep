extends "res://tools/capture_rig.gd"

# Where a ball meets the Pit's and the Sinkhole's Warden: his real fight, the real ball, a picture from the side at the tick
# of the first contact, low on the hull, at the belly and at the crown, and one as the player's own camera shows it. The last picture has the ball under him: in the Pit
# rolled in under the hull as deep as it goes, in the Sinkhole thrown up from below. A line for each picture says how far the
# ball's skin is from his solid body. Red: `--stage=` not 3 or 4, or a throw that met nothing from any side.
# A drawn run, one stage each:
#   godot --path sketches/core-loop --script res://tools/warden_contact_stills.gd -- --out=<absolute dir> --stage=3
const StageLocks := preload("res://src/world/stage_locks.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")

# Name and height over his feet. The ball flies slower than a ram, which starts at 7.7 m/s, so it bumps into him.
const THROWS := [["low", 1.0], ["belly", 4.0], ["crown", 6.9]]
const SPEED := 6.0
const FROM := 6.0
const FEET := 1.6

var stage := 0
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
	for throw: Array in THROWS:
		await _shoot(throw[0], throw[1])
	await _shoot("under", 0.0)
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
			await _player_view(shot)
			_show_whole()
			var look := ball.lerp(warden.global_position + Vector3.UP * 2.4, 0.4)
			await _snap_cam(out_dir(), [[shot, look + out.cross(Vector3.UP) * 13.0 + Vector3.UP * 1.0, look, 42.0]])
			game.ctx.spawner.set_process(true)
			return
	failures += 1
	print("CONTACT stage %d %s: MISSED from every side" % [stage, shot])


# The game stands still while its own camera takes the picture.
func _player_view(shot: String) -> void:
	paused = true
	game.camera.cam.current = true
	for i in 3:
		await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out_dir())
	root.get_texture().get_image().save_png(out_dir().path_join(shot + "_player.png"))
	paused = false


# For a player a big body opens round the ball it hides. From the side it has to be seen whole.
func _show_whole() -> void:
	var fight = game.ctx.spawner
	fight.set_process(false)
	fight.view_cover.clear()
	for part in get_nodes_in_group(HordeCover.HULL_GROUP):
		if warden.is_ancestor_of(part):
			part.remove_from_group(HordeCover.HULL_GROUP)


func out_dir() -> String:
	return out.path_join("stage%d" % stage)


func _throw(out: Vector3, height: float) -> bool:
	var fall: float = 0.5 * game.player.tuning.f("gravity") * pow((FROM - 3.5) / SPEED, 2.0)
	var aim: Vector3 = warden.global_position + Vector3.UP * (height - FEET)
	game.player.source.hold = {}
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
