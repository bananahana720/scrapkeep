extends "res://tools/capture_rig.gd"

const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const RADIUS := 5.0
const AHEAD := 12.0
const SIDE := 7.0
const CHANGE_DISTANCE := 0.06
const LOOKS := ["clear", "tape"]


func _tool_tag() -> String:
	return "tape_cover_still"


func _initialize() -> void:
	_parse_out_arg()
	if not _require_out_dir():
		return
	_run.call_deferred()


func _run() -> void:
	if not await _boot_park():
		return
	var ground = game.ctx.spawner.ground
	var spot: Vector3 = game.player.ball_position()
	var ahead := _flat(game.flow.beacon.global_position - spot) if is_instance_valid(game.flow.beacon) else Vector3.BACK
	await _place(spot, ahead)
	await _ticks(600)
	var side := ahead.cross(Vector3.UP)
	var at := spot + ahead * AHEAD
	var base := await _grab(spot, ahead)
	var noise := _share(await _grab(spot, ahead), base)
	var records := []
	var clear_image: Image = null
	var clear_changed := 0.0
	for look in LOOKS:
		Threat.set_look(look)
		Threat.Painter._warmed = false
		var ring = Telegraph.ring(game.ctx.root, ground, Threat.Type.INSTANT, at, RADIUS)
		ring.lands_on_live = false
		ring.set_progress(1.0)
		await _frames(3)
		if not is_instance_valid(ring) or not ring.is_hostile() or ring.progress < 1.0:
			return _fail("%s: the hostile warning is not live" % look)
		var image := await _grab(spot, ahead)
		ring.free()
		var changed := _share(image, base)
		var stripe := 0.0
		if look == "clear":
			clear_image = image
			clear_changed = changed
		else:
			stripe = _share(image, clear_image)
		var path := out.path_join("%s.png" % look)
		if image.save_png(path) != OK:
			return _fail("could not save %s" % path)
		records.append({"id": look, "look": Threat.look(), "changed_share": snappedf(changed, 0.0001),
			"stripe_share": snappedf(stripe, 0.0001), "stripe_added": snappedf(changed - clear_changed, 0.0001),
			"png": path, "sha256": FileAccess.get_sha256(path)})
		print("COVER noise %.4f" % noise)
		print("COVER %s changed_share %.4f stripe_share %.4f" % [look, changed, stripe])
		var own = Telegraph.ring(game.ctx.root, ground, Threat.Type.INSTANT, at - side * SIDE, RADIUS, 3.5, Palette.AMBER)
		var foe = Telegraph.ring(game.ctx.root, ground, Threat.Type.INSTANT, at + side * SIDE, RADIUS)
		own.lands_on_live = false
		foe.lands_on_live = false
		own.set_progress(0.6)
		foe.set_progress(0.6)
		await _frames(3)
		var pair := await _grab(spot, ahead)
		own.free()
		foe.free()
		var pair_path := out.path_join("pair_%s.png" % look)
		if pair.save_png(pair_path) != OK:
			return _fail("could not save %s" % pair_path)
		records.append({"id": "pair_%s" % look, "look": Threat.look(), "png": pair_path, "sha256": FileAccess.get_sha256(pair_path)})
	var size := root.get_visible_rect().size
	if not _write_json(out.path_join("frames.json"), {"tool": "tape_cover_still.gd", "size": [size.x, size.y], "change_distance": CHANGE_DISTANCE,
		"radius_m": RADIUS, "noise_share": snappedf(noise, 0.0001), "adapter": RenderingServer.get_video_adapter_name(), "frames": records}):
		return
	Threat.set_look("clear")
	quit(0)


func _grab(spot: Vector3, ahead: Vector3) -> Image:
	await _place(spot, ahead, 10)
	paused = true
	await _frames(3)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	paused = false
	return image


func _share(a: Image, b: Image) -> float:
	var changed := 0
	var total := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var c := a.get_pixel(x, y)
			var o := b.get_pixel(x, y)
			if Vector3(c.r - o.r, c.g - o.g, c.b - o.b).length() > CHANGE_DISTANCE:
				changed += 1
			total += 1
	return float(changed) / maxf(1.0, total)
