extends "res://tools/capture_rig.gd"

# Draws Kest's counterweight rescue in the Pit. Needs a display.
#   godot --path sketches/core-loop --fixed-fps 60 --resolution 1600x900 \
#     --script res://tools/pit_kest_capture.gd -- --out=<absolute folder>
# saves the stills. Add `--write-movie <folder>/drive.avi` before `--` and `--film` after it for one drive
# from the bench; FILM lines give the frames the drive starts, hits and ends on.

const STAGE := 3
const RUN_UP := 34.0
const CRUISE := 14.0
# The game loads much in the background; starting a run or a stage on top of it can freeze it for good.
const SETTLE_MS := 20000

var film := false
var rig


func _initialize() -> void:
	_parse_out_arg()
	film = "--film" in OS.get_cmdline_user_args()
	if not _require_out_dir():
		return
	root.size = Vector2i(1600, 900)
	_run.call_deferred()


func _tool_tag() -> String:
	return "pit_kest_capture"


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await _settle("menu")
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()
	await _settle("first stage")
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _settle("the Pit")
	if game.hud.get("first_steps") != null:
		game.hud.first_steps.modulate.a = 0.0
	rig = game.world.rescue.cage("dig")
	if rig == null:
		_fail("the Pit stands no rescue")
		return
	cam = Camera3D.new()
	cam.far = 1800.0
	cam.near = 0.05
	cam.fov = 62.0
	game.add_child(cam)
	if not film:
		await _stills()
	await _drive()
	quit(0)


func _settle(what: String) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < SETTLE_MS:
		await process_frame
	print("CAPTURE settled at %s, %d ms" % [what, Time.get_ticks_msec()])


# A spot `back` metres behind the skip on its line, `across` to the side, on whatever ground is there.
func _spot(back: float, across := 0.0) -> Vector3:
	var at: Vector3 = rig.skip_top() - rig.forward() * back + rig.side() * across
	at.y = _gh(at.x, at.z) + 1.05
	return at


func _stills() -> void:
	for view in [["bench3", 110.0], ["bench4_far", 40.0], ["bench4_near", 13.0]]:
		var at := _spot(view[1])
		# The rig a little to one side, so the ball does not stand in front of it.
		await _place(at, _flat(rig.skip_top() - at).rotated(Vector3.UP, 0.22))
		await _save(view[0])
	var middle: Vector3 = (rig.cage_base() + rig.skip_top()) * 0.5 + Vector3.UP * 5.0
	await _free("side", middle - rig.side() * 34.0 + rig.forward() * 12.0 + Vector3.UP * 3.0, middle)
	await _free("from_the_floor", rig.cage_base() + rig.forward() * 34.0 + Vector3.UP * 5.0, middle)


func _drive() -> void:
	var fwd: Vector3 = rig.forward()
	var centre: Vector3 = rig.skip_top()
	var from := _spot(RUN_UP)
	game.player.body().freeze = false
	game.player.source.hold = {}
	game.player.reset_to(from)
	game.camera.snap(fwd)
	await _ticks(90)
	game.player.reset_to(from, fwd * CRUISE)
	print("FILM start %d" % Engine.get_process_frames())
	var jumped := -1.0
	var halfway := false
	var freed := -1.0
	var hit := false
	var hz := float(Engine.physics_ticks_per_second)
	for i in roundi(14.0 * hz):
		await physics_frame
		var clock := i / hz
		var ball: Vector3 = game.player.shown_position()
		var v: Vector3 = game.player.body().linear_velocity
		var along: float = (ball - centre).dot(fwd)
		var hold := {"move": Vector2(0, 1)} if rig.blows == 0 and along < 0.0 else {}
		if jumped < 0.0 and along > -maxf(5.0, Vector2(v.x, v.z).length() * 0.47):
			jumped = clock
			game.player.source.press["jump_pressed"] = true
		if jumped >= 0.0 and clock - jumped > 0.3 and rig.blows == 0:
			hold["brake_held"] = true
		game.player.source.hold = hold
		if rig.blows > 0 and not hit:
			hit = true
			print("FILM hit %d" % Engine.get_process_frames())
		if not film and not halfway and rig.rise >= rig.travel * 0.5:
			halfway = true
			await _save("halfway")
			await _free("halfway_side", rig.wheel_at() - rig.side() * 34.0 + rig.forward() * 8.0 + Vector3.DOWN * 8.0,
				rig.wheel_at() + Vector3.DOWN * 12.0)
		if rig.spent and freed < 0.0:
			freed = clock
			print("FILM top %d" % Engine.get_process_frames())
		if freed >= 0.0 and clock - freed > 3.5:
			break
	print("FILM end %d" % Engine.get_process_frames())
	if not rig.spent:
		_fail("the drive did not free Kest")
		return
	var landing: Vector3 = rig.get_node("CounterweightDress").landing()
	var seat: Vector3 = landing - rig.forward() * 7.0 + rig.side() * 4.0 + Vector3.UP * 3.0
	if not film:
		await _free("kest_out", seat, landing)
		return
	# The film turns back to the bench, to see what Kest does.
	var eye: Camera3D = root.get_camera_3d()
	cam.global_position = seat
	cam.look_at(landing)
	cam.make_current()
	for i in 180:
		await process_frame
	eye.make_current()


# What the player sees.
func _save(id: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(id + ".png"))
	print("STILL %s" % id)


# A look from somewhere else, the world held still and the screen's furniture off.
func _free(id: String, eye: Vector3, target: Vector3) -> void:
	var was_paused := paused
	paused = true
	var hidden: Array = []
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			hidden.append(layer)
			layer.visible = false
	var played := root.get_camera_3d()
	cam.global_position = eye
	cam.look_at(target)
	cam.make_current()
	await _frames(8)
	await _save(id)
	if played != null:
		played.make_current()
	for layer in hidden:
		layer.visible = true
	paused = was_paused
