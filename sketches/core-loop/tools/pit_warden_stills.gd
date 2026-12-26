extends "res://tools/capture_rig.gd"

# Draws the Pit Warden's ramps, skips, cage and falling ore, each still in colour and in grey. Needs a renderer.
#   godot --path sketches/core-loop --fixed-fps 60 --resolution 1600x900 \
#     --script res://tools/pit_warden_stills.gd -- --out=<absolute folder>
# FRAME lines give what the hoist costs to draw: the same view with it shown and hidden, turn about.
# `--cost` after `--` prints only those.

const STAGE := 3
# The game loads much in the background; starting a run or a stage on top of it can freeze it for good.
const SETTLE_MS := 5000
const READY_FRAMES := 3000
const COST_TURNS := 8
const COST_FRAMES := 30

var pit
var rig


func _initialize() -> void:
	_parse_out_arg()
	if not _require_out_dir():
		return
	root.size = Vector2i(1600, 900)
	_run.call_deferred()


func _tool_tag() -> String:
	return "pit_warden_stills"


func _run() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await _settle()
	game.ctx.calm = true
	game.flow.force_warden = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()
	await _settle()
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in READY_FRAMES:
		if game.ctx.terrain.is_ready(STAGE):
			break
		await process_frame
	await _settle()
	if game.hud.get("first_steps") != null:
		game.hud.first_steps.modulate.a = 0.0
	var warden = game.flow.warden
	if not is_instance_valid(warden) or warden.mount_driver == null or warden.mount_driver.pit == null:
		_fail("the Pit stands no hoist")
		return
	pit = warden.mount_driver.pit
	pit.begin_with_cage(warden, false)
	rig = pit.rig
	cam = Camera3D.new()
	cam.far = 1800.0
	cam.near = 0.05
	cam.fov = 62.0
	game.add_child(cam)
	if "--cost" in OS.get_cmdline_user_args():
		await _cost()
	else:
		await _stills()
	quit(0)


func _settle() -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < SETTLE_MS:
		await process_frame


# A spot `r` metres out along ramp `i` and `off` to its side, on the iron or the land there.
func _spot(i: int, r: float, off := 0.0) -> Vector3:
	var out_way: Vector3 = rig.bearings[i]
	var at: Vector3 = rig.global_position + out_way * r + out_way.cross(Vector3.UP) * off
	at.y = maxf(_gh(at.x, at.z), rig.surface(at.x, at.z)) + 1.05
	return at


func _stills() -> void:
	var foot: float = rig.FOOT
	for i in rig.skips.size():
		var way: Vector3 = -rig.bearings[i]
		for view in [["60m", foot + 60.0], ["20m", foot + 20.0], ["on_ramp", 60.0]]:
			await _place(_spot(i, view[1], 3.0), way)
			await _save("%d_%s" % [i, view[0]])
		for hand in [-1.0, 1.0]:
			var from := _spot(i, 56.0, 42.0 * hand)
			await _place(from, _flat(_spot(i, 50.0) - from))
			await _save("%d_side_%s" % [i, "left" if hand < 0.0 else "right"])
	var ramp := _spot(0, 52.0)
	var side: Vector3 = rig.bearings[0].cross(Vector3.UP)
	await _free("side_low", ramp + side * 46.0 + Vector3.UP * 4.0, ramp)
	await _free("above", ramp + side * 40.0 + rig.bearings[0] * 30.0 + Vector3.UP * 34.0, ramp)
	await _cost()
	await _place(_spot(0, 36.0), -rig.bearings[0])
	await _cage("cage_low", 0.0)
	await _cage("cage_half", 4.5)
	await _cage("cage_level", rig.Hoist.LEVEL)
	await _place(_spot(0, 58.0), -rig.bearings[0])
	pit.ore.clear()
	pit.ore.shake()
	for i in 600:
		await physics_frame
		if not pit.ore.falls.is_empty() and pit.ore.falls[0]["age"] > 0.55:
			break
	paused = true
	await _frames(4)
	await _save("ore")
	if not pit.ore.falls.is_empty():
		var lump: Vector3 = pit.ore.falls[0]["rock"].global_position
		await _free("ore_lump", lump + rig.bearings[0].rotated(Vector3.UP, 1.0) * 20.0, lump)
	paused = false
	await _opening()
	await _props()


# One real run: up the ramp, a slam on the skip, and the ram as the cage comes up. What is new over the picture is named.
func _opening() -> void:
	var out_way: Vector3 = rig.bearings[0]
	var from: Vector3 = rig.global_position + out_way * 90.0
	from.y = _gh(from.x, from.z) + 1.05
	game.player.body().freeze = false
	game.player.source.hold = {"move": Vector2(0, 1)}
	game.player.reset_to(from, -out_way * 24.0)
	game.camera.snap(-out_way)
	var before := _wide_things()
	var hopped := false
	var clock := -1
	for i in 900:
		await physics_frame
		var along: float = (game.player.shown_position() - rig.global_position).dot(out_way)
		if not hopped and along < 45.6:
			hopped = true
			game.player.source.press["jump_pressed"] = true
		game.player.source.hold = {"move": Vector2(0, 1)}
		if clock < 0 and along < 41.0 and along > 24.0:
			game.player.source.hold["brake_held"] = true
		if pit.slams > 0 and clock < 0:
			clock = 0
		if clock < 0:
			continue
		if clock % 14 == 0:
			await _save("open_%03d" % clock)
			for thing in _wide_things():
				if not thing in before:
					before.append(thing)
					print("OPEN %d ticks: %s" % [clock, thing])
		clock += 1
		if clock > 200:
			break
	game.player.source.hold = {}


# Everything drawn within 30 m of the hoist that is wider than 6 m, by path.
func _wide_things() -> Array:
	var out_rows := []
	for node in root.find_children("*", "VisualInstance3D", true, false):
		if not node.is_visible_in_tree() or node.global_position.distance_to(rig.global_position) > 30.0:
			continue
		var size: Vector3 = (node.global_transform * node.get_aabb()).size
		if maxf(size.x, size.z) > 6.0:
			var owner_script: Script = node.get_script() if node.get_script() != null else node.get_parent().get_script()
			out_rows.append("%s %s %.0f m" % [node.get_path(), owner_script.resource_path if owner_script != null else "", maxf(size.x, size.z)])
	return out_rows


# The last part: the timbers whole, after one blow and after two.
func _props() -> void:
	pit.on_chunk_lost(game.flow.warden, 1)
	for i in 900:
		await physics_frame
		if pit.hoist.hanging():
			break
	for blow in 3:
		if blow > 0:
			pit.hoist.hit_prop(1.0, 1.0)
			for i in 270:
				await physics_frame
		await _place(_spot(0, 15.0), -rig.bearings[0])
		await _save("props_%d" % blow)
		await _free("props_%d_side" % blow, rig.global_position + rig.bearings[0].rotated(Vector3.UP, 0.35) * 17.0 + Vector3.UP * 5.0,
			rig.global_position + Vector3.UP * 7.0)


func _cage(id: String, height: float) -> void:
	for i in 20:
		pit.hoist.height = height
		pit.hoist.speed = 0.0
		await physics_frame
	pit.hoist.height = height
	rig.pose()
	paused = true
	await _frames(8)
	await _save(id)
	await _free(id + "_side", rig.global_position + rig.bearings[0].rotated(Vector3.UP, 0.7) * 30.0 + Vector3.UP * 7.0,
		rig.global_position + Vector3.UP * (height + 5.0))
	paused = false


func _cost() -> void:
	paused = true
	var played := root.get_camera_3d()
	cam.global_position = _spot(0, 96.0) + Vector3.UP * 5.0
	cam.look_at(_spot(0, 40.0))
	cam.make_current()
	var view := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var times := {true: [], false: []}
	var calls := {}
	for turn in COST_TURNS * 2:
		var shown := turn % 2 == 0
		rig.visible = shown
		await _frames(6)
		for i in COST_FRAMES:
			var from := Time.get_ticks_usec()
			await process_frame
			times[shown].append([(Time.get_ticks_usec() - from) / 1000.0, RenderingServer.viewport_get_measured_render_time_cpu(view),
				RenderingServer.viewport_get_measured_render_time_gpu(view)])
		calls[shown] = [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
	rig.visible = true
	RenderingServer.viewport_set_measure_render_time(view, false)
	for shown in [true, false]:
		print("FRAME hoist %s: wall %.2f ms, cpu %.2f ms, gpu %.2f ms, %d draws, %d triangles" % ["shown" if shown else "hidden",
			_middle(times[shown], 0), _middle(times[shown], 1), _middle(times[shown], 2), calls[shown][0], calls[shown][1]])
	if played != null:
		played.make_current()
	paused = false


static func _middle(rows: Array, column: int) -> float:
	var values: Array = rows.map(func(row: Array) -> float: return row[column])
	values.sort()
	return values[values.size() / 2]


func _save(id: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.save_png(out.path_join(id + ".png"))
	var colour := image.get_data()
	var grey := PackedByteArray()
	grey.resize(colour.size() / 3)
	for i in grey.size():
		grey[i] = roundi(0.2126 * colour[i * 3] + 0.7152 * colour[i * 3 + 1] + 0.0722 * colour[i * 3 + 2])
	Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_L8, grey).save_png(out.path_join(id + "_grey.png"))
	print("STILL %s" % id)


# A look from somewhere the ball is not, the world held still and the screen's furniture off.
func _free(id: String, eye: Vector3, target: Vector3) -> void:
	var was_paused := paused
	paused = true
	var hidden: Array = root.find_children("*", "CanvasLayer", true, false).filter(func(layer): return layer.visible)
	for layer in hidden:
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
