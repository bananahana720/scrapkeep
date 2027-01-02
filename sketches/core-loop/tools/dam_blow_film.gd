# old map: only the rig's other start has one; this tool starts in the park (_boot_park)
extends "res://tools/capture_rig.gd"

# The three blows that beat the first park's Warden, each ridden up the water as a player does, as pictures at set times
# after the blow: what the player's own camera shows, and the same moment from the side. Then the Warden from the run-up.
# A drawn run:
#   godot --path sketches/core-loop --script res://tools/dam_blow_film.gd -- --out=<absolute dir> [--blows=1,2,3] [--times=0.4,0.85]
#     [--push=<m/s>]
# The OpenGL renderer can lose lit parts after its first picture of a blow, the gates and the drum among them, while the
# game still has them. If a part is missing, film that one time in a run of its own before you believe the picture.
const Count := preload("res://src/combat/dam_count.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")

# The side lens is slow without a graphics card, so it draws only these.
const SIDE_AFTER: Array[float] = [0.07, 0.4, 0.85]
const SIDE_EYE := Vector3(-34.0, 15.0, -34.0)
const SIDE_LOOK := Vector3(6.0, 16.0, 6.0)
const SIDE_FOV := 62.0

var _blows: Array[int] = [1, 2, 3]
var _times: Array[float] = [0.0, 0.07, 0.14, 0.25, 0.4, 0.6, 0.85, 1.15, 1.6]
# Speed a ball starts its run-up with. 0: from rest.
var _push := 0.0
var _ball: Object
var _chase: Object
var _ground: Object
var _boss: Object
var _fight: Object
var _home := Vector3.ZERO


func _tool_tag() -> String:
	return "dam_blow_film"


func _initialize() -> void:
	_parse_out_arg()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--blows="):
			_blows.assign(Array(arg.trim_prefix("--blows=").split(",")).map(func(n: String) -> int: return int(n)))
		elif arg.begins_with("--times="):
			_times.assign(Array(arg.trim_prefix("--times=").split(",")).map(func(n: String) -> float: return float(n)))
		elif arg.begins_with("--push="):
			_push = float(arg.trim_prefix("--push="))
	if not _require_out_dir():
		return
	root.size = Vector2i(960, 540)
	_run.call_deferred()


func _run() -> void:
	seed(1)
	# A paused park between two steps loses what moves, and a still needs no smoothing.
	physics_interpolation = false
	RenderingServer.render_loop_enabled = false
	if not await _boot_park(1):
		return
	# Without a graphics card a picture in full takes minutes.
	if "llvmpipe" in RenderingServer.get_video_adapter_name().to_lower():
		var _low := GraphicsPreset.apply("low")
		root.msaa_3d = Viewport.MSAA_DISABLED
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 1800.0
	var park: Node = game
	park.add_child(cam)
	var context: Object = park.get("ctx")
	_ground = context.get("terrain")
	_ball = park.get("player")
	_chase = park.get("camera")
	var flow: Object = park.get("flow")
	flow.set("force_warden", true)
	flow.call("enter_stage", 1, Vector3.ZERO, false)
	await _ticks(30)
	_boss = flow.get("warden")
	_home = _boss.get("home")
	_fight = _boss.get("mount_driver")
	for blow in range(1, 4):
		await _ride(blow, blow in _blows)
	print("dam_blow_film: done")
	quit(0)


func _set_down(x: float, z: float, velocity: Vector3) -> void:
	_ball.call("reset_to", _ground.call("drop_point", x, z, 1.05), velocity)


func _look_ahead() -> void:
	_chase.call("snap", Vector3.BACK)


func _left() -> int:
	return _boss.call("chunks_left") if is_instance_valid(_boss) else -1


func _ride(blow: int, drawn: bool) -> void:
	var hz := Engine.physics_ticks_per_second
	var source: Intent.Scripted = _ball.get("source")
	var count: Count = _fight.get("count")
	_set_down(0.0, _home.z - 72.0, Vector3.BACK * 3.0)
	for tick in hz * 30:
		_look_ahead()
		await physics_frame
		if count.lit_steps() > 0 and count.time < Count.COUNT:
			break
	if drawn:
		await _shoot("blow%d_before_yard" % blow, false)
	var base: Vector3 = _fight.call("foot", _boss)
	while not count.live():
		_set_down(base.x, base.z - Count.LAMP_RUN, Vector3.BACK * _push)
		await physics_frame
	_set_down(base.x, base.z - Count.LAMP_RUN, Vector3.BACK * _push)
	_look_ahead()
	source.hold = {"move": Vector2.UP * -1.0}
	var left := _left()
	for tick in hz * 6:
		await physics_frame
		if _left() < left:
			break
	print("BLOW %d left %d" % [blow, _left()])
	var t := 0.0
	for at in _times if drawn else ([] as Array[float]):
		while t < at - 0.001:
			await physics_frame
			t += 1.0 / hz
		await _shoot("blow%d_%03d" % [blow, roundi(at * 100.0)], at in SIDE_AFTER)
	source.hold.clear()
	if drawn and blow < 3:
		await _ticks(hz)
		_set_down(0.0, _home.z - 72.0, Vector3.ZERO)
		_look_ahead()
		await _ticks(hz)
		await _shoot("blow%d_after_yard" % blow, false)


# The moment stands still while each lens draws it.
func _shoot(shot: String, side: bool) -> void:
	await process_frame
	paused = true
	RenderingServer.render_loop_enabled = true
	await _still(shot + "_player")
	if side:
		var chase: Camera3D = _chase.get("cam")
		cam.fov = SIDE_FOV
		cam.look_at_from_position(_home + SIDE_EYE, _home + SIDE_LOOK)
		cam.current = true
		await _still(shot + "_side")
		chase.current = true
	RenderingServer.render_loop_enabled = false
	paused = false


func _still(shot: String) -> void:
	for i in 2:
		await RenderingServer.frame_post_draw
	var saved := root.get_texture().get_image().save_png(out.path_join(shot + ".png"))
	if saved != OK:
		_fail("could not write " + shot)
