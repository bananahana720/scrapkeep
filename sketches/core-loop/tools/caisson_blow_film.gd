# old map: only the rig's other start has one; this tool starts in the park (_boot_park)
extends "res://tools/capture_rig.gd"

# The blows that beat the Lamp Warden of the sinkhole, each flown out of a lit tube as a player does, as pictures at set
# times after the blow from the player's own camera, and how he looks on the way to him.
# A drawn run:
#   godot --path sketches/core-loop --script res://tools/caisson_blow_film.gd -- --out=<absolute dir> [--blows=1,2,3] [--times=0.4,0.85]
# Without a graphics card one run can lose lit parts in its later pictures: film a late time in a run of its own.
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")

const TUBES: Array[int] = [0, 1, 2]

var _blows: Array[int] = [1, 2, 3]
var _times: Array[float] = [0.0, 0.07, 0.25, 0.5, 0.85]
var _ball: Object
var _chase: Object
var _boss: Object
var _fight: Object
var _middle := Vector3.ZERO


func _tool_tag() -> String:
	return "caisson_blow_film"


func _initialize() -> void:
	_parse_out_arg()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--blows="):
			_blows.assign(Array(arg.trim_prefix("--blows=").split(",")).map(func(n: String) -> int: return int(n)))
		elif arg.begins_with("--times="):
			_times.assign(Array(arg.trim_prefix("--times=").split(",")).map(func(n: String) -> float: return float(n)))
	if not _require_out_dir():
		return
	root.size = Vector2i(960, 540)
	_run.call_deferred()


func _run() -> void:
	seed(1)
	physics_interpolation = false
	RenderingServer.render_loop_enabled = false
	if not await _boot_park(1):
		return
	if "llvmpipe" in RenderingServer.get_video_adapter_name().to_lower():
		var _low := GraphicsPreset.apply("low")
		root.msaa_3d = Viewport.MSAA_DISABLED
	var park: Node = game
	_ball = park.get("player")
	_chase = park.get("camera")
	var flow: Object = park.get("flow")
	flow.set("force_warden", true)
	flow.call("enter_stage", 4, Vector3.ZERO, false)
	var context: Object = park.get("ctx")
	var ground: Object = context.get("terrain")
	for tick in 2000:
		await physics_frame
		if tick > 40 and ground.call("is_ready", 4):
			break
	_boss = flow.get("warden")
	var driver: Object = _boss.get("mount_driver")
	for tick in 900:
		if driver.get("caisson") != null:
			break
		await physics_frame
	_fight = driver.get("caisson")
	_middle = _fight.get("centre")
	for blow in range(1, 4):
		await _fly(blow, blow in _blows)
	print("caisson_blow_film: done")
	quit(0)


func _left() -> int:
	return _boss.call("chunks_left") if is_instance_valid(_boss) else -1


func _set_down(from: Vector3, onward: Vector3, speed: float) -> void:
	_chase.call("snap", onward)
	_ball.call("reset_to", from, onward * speed)


func _across() -> void:
	var park: Node = game
	var context: Object = park.get("ctx")
	var ground: Object = context.get("terrain")
	var from: Vector3 = ground.call("drop_point", _middle.x + 4.0, _middle.z + 26.0, 1.05)
	_set_down(from, Vector3.FORWARD, 0.0)


func _fly(blow: int, drawn: bool) -> void:
	var hz := Engine.physics_ticks_per_second
	var source: Intent.Scripted = _ball.get("source")
	source.hold.clear()
	_across()
	for tick in hz * 12:
		if _fight.call("plate_claim") != "":
			break
		await physics_frame
	await _ticks(hz)
	var tube := TUBES[blow - 1]
	_fight.set("lit", tube)
	var ways: Array = _fight.get("ways")
	var way: Object = ways[tube]
	var total: float = way.get("total")
	var lip: Transform3D = way.call("frame", total - 14.0)
	var lift: float = way.call("lift", total - 14.0)
	var onward := lip.basis.z.slide(Vector3.UP).normalized()
	_chase.call("snap", onward)
	_ball.call("reset_to", lip.origin + lip.basis.y * lift, lip.basis.z * 30.0)
	source.hold = {"move": Vector2(0, 1)}
	var left := _left()
	var near: Array[float] = [22.0, 15.0]
	for tick in hz * 6:
		await physics_frame
		if _left() < left:
			break
		var at_boss: Vector3 = _boss.get("global_position")
		var at_ball: Vector3 = _ball.call("shown_position")
		if drawn and not near.is_empty() and at_boss.distance_to(at_ball) < near[0]:
			await _shoot("blow%d_coming_%02d" % [blow, roundi(near[0])])
			near.remove_at(0)
	print("BLOW %d left %d" % [blow, _left()])
	var t := 0.0
	for at in _times if drawn else ([] as Array[float]):
		while t < at - 0.001:
			await physics_frame
			t += 1.0 / hz
		print("AT %.2f ball %s boss %s" % [at, _ball.call("shown_position"), _boss.get("global_position")])
		await _shoot("blow%d_%03d" % [blow, roundi(at * 100.0)])
	source.hold.clear()
	if drawn:
		await _ticks(hz)


# The moment stands still while it is drawn.
func _shoot(shot: String) -> void:
	await process_frame
	paused = true
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await RenderingServer.frame_post_draw
	var saved := root.get_texture().get_image().save_png(out.path_join(shot + ".png"))
	if saved != OK:
		_fail("could not write " + shot)
	RenderingServer.render_loop_enabled = false
	paused = false
