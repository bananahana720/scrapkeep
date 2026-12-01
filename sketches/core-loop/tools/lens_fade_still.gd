extends "res://tools/capture_rig.gd"

const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Palette := preload("res://src/core/palette.gd")

const ROLL_TICKS := 360
const ROLL_SPEED := 9.0
const TONE_DISTANCE := 0.12
const MARK_TINT := Color("00e0ff")
const LENS_M := 2.0
const PLAY_M := 8.0

var stage := 1
var records := []


func _tool_tag() -> String:
	return "lens_fade_still"


func _initialize() -> void:
	_parse_out_arg()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
	if not _require_out_dir():
		return
	_run.call_deferred()


func _run() -> void:
	if not await _boot_park():
		return
	var source = game.player.source
	var ground = game.ctx.spawner.ground
	if stage > 0:
		game.player.body().freeze = false
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		await _ticks(180)
		ground = game.ctx.spawner.ground
		game.run.set_max_hp(999999.0)
	var vfx = game.presentation.vfx
	var spot: Vector3 = game.player.ball_position()
	var ahead := _flat(game.flow.beacon.global_position - spot) if is_instance_valid(game.flow.beacon) else Vector3.BACK
	game.camera.snap(ahead)
	await _frames(SETTLE)

	var roll_speed := 0.0
	for i in ROLL_TICKS:
		source.hold["move"] = Vector2(0.0, 1.0)
		await physics_frame
		roll_speed = game.player.planar_velocity().length()
		if i > 120 and roll_speed >= ROLL_SPEED and vfx._roll.emitting and i % 20 == 0:
			break
	if roll_speed < ROLL_SPEED or not vfx._roll.emitting:
		return _fail("roll: the ball is not fast with dust live (speed %.1f, emitting %s)" % [roll_speed, vfx._roll.emitting])
	await _shot("roll", {"speed": roll_speed}, FxLibrary.colour("roll_dust", "rolling"))
	source.hold = {}
	await _place(spot, ahead)

	var cam := root.get_camera_3d()
	var fwd := -cam.global_basis.z
	var dust := FxLibrary.build("roll_dust")
	root.add_child(dust)
	dust.amount_ratio = 1.0
	dust.set_instance_shader_parameter("tint", FxLibrary.colour("roll_dust", "rolling"))
	var tone := FxLibrary.colour("roll_dust", "rolling")
	dust.global_position = cam.global_position + fwd * LENS_M
	dust.emitting = true
	await _frames(30)
	if not dust.emitting:
		return _fail("dust_lens: the dust is not live")
	await _shot("dust_lens", {"m": LENS_M}, tone)
	dust.global_position = cam.global_position + fwd * PLAY_M
	dust.restart()
	await _frames(30)
	await _shot("dust_play", {"m": PLAY_M}, tone)
	dust.emitting = false
	dust.queue_free()

	var mark = vfx.kill_mark
	mark.fire(cam.global_position + fwd * LENS_M, 3.0, MARK_TINT)
	await _frames(6)
	if not (mark._slots[mark._next - 1 if mark._next > 0 else mark.POOL - 1]["t"] < 1.0):
		return _fail("mark_lens: the mark is not live")
	await _shot("mark_lens", {"m": LENS_M}, MARK_TINT)
	await _frames(40)
	vfx.kill_look(game.player.ball_position() - Vector3.UP * 0.2, 1.0, MARK_TINT)
	await _frames(6)
	var live := false
	for slot in mark._slots:
		if slot["t"] < 1.0:
			live = true
	if not live:
		return _fail("mark_play: the mark is not live")
	await _shot("mark_play", {}, MARK_TINT)
	if failed != "":
		return
	var size := root.get_visible_rect().size
	var lib: GDScript = FxLibrary
	if not _write_json(out.path_join("frames.json"), {"tool": "lens_fade_still.gd", "size": [size.x, size.y], "tone_distance": TONE_DISTANCE,
		"adapter": RenderingServer.get_video_adapter_name(), "lens_fade": str(lib.get_script_constant_map().get("LENS_FADE", "none")),
		"frames": records}):
		return
	quit(0)


func _shot(id: String, note: Dictionary, tone: Color) -> void:
	if failed != "":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := out.path_join("%s.png" % id)
	if image.save_png(path) != OK:
		return _fail("could not save %s" % path)
	var near := 0
	var w := image.get_width()
	var h := image.get_height()
	for y in range(0, h, 2):
		for x in range(0, w, 2):
			var c := image.get_pixel(x, y)
			if tone == MARK_TINT:
				if c.b > c.r + 0.2 and c.g > c.r + 0.15:
					near += 1
			elif Vector3(c.r - tone.r, c.g - tone.g, c.b - tone.b).length() < TONE_DISTANCE:
				near += 1
	var share := near / float((w / 2) * (h / 2))
	records.append({"id": id, "note": note, "tone": tone.to_html(false), "share": snappedf(share, 0.0001), "sha256": FileAccess.get_sha256(path)})
	print("PF53 shot %s share %.4f %s" % [id, share, str(note)])
