extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const DrawnBy := preload("res://src/dev/drawn_by.gd")

const SETTLE := 45
const WAIT_TICKS := 2400
const LANDED := 1.6

var game
var out := ""
var failed := ""
var cam: Camera3D
var failures := 0


func _tool_tag() -> String:
	return "capture_rig"


func _parse_out_arg() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")


func _require_out_dir(require_display := true, mkdir := true) -> bool:
	if out.is_empty() or (require_display and DisplayServer.get_name() == "headless"):
		quit(2)
		return false
	if require_display and DrawnBy.stands_in():
		printerr("%s: %s" % [_tool_tag(), DrawnBy.REFUSED])
		quit(2)
		return false
	if mkdir and DirAccess.make_dir_recursive_absolute(out) != OK:
		quit(3)
		return false
	return true


func _set_viewport_1080p() -> void:
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT


func _boot_park(class_idx := 0, hide_first_steps := true) -> bool:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	var waited := 0
	while game.flow == null and waited < 600:
		waited += 1
		await physics_frame
	if game.flow == null:
		_fail("the game never built its flow")
		return false
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(class_idx)
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()
	var ground = game.ctx.spawner.ground
	var down := 0
	for i in WAIT_TICKS:
		await physics_frame
		var p: Vector3 = game.player.ball_position()
		down = down + 1 if p.y - Telegraph.ground_under(ground, p) < LANDED else 0
		if down >= 30:
			break
	if down < 30:
		_fail("the ball never landed")
		return false
	if hide_first_steps and game.hud.get("first_steps") != null:
		game.hud.first_steps.modulate.a = 0.0
	return true


func _boot_alpha(class_idx := 1, warden := false) -> void:
	seed(280928)
	game = Game.new()
	game.name = "Game"
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await process_frame
	game.ctx.calm = true
	game.flow.force_warden = warden
	game.flow.press_start()
	game.flow.choose_class(class_idx)
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()
	cam = Camera3D.new()
	cam.far = 1800.0
	cam.near = 0.05
	game.add_child(cam)


func _enter_stage_frozen(stage_idx: int, ticks := 40) -> void:
	game.flow.enter_stage(stage_idx, Vector3.ZERO, false)
	await _ticks(ticks)
	game.player.body().freeze = true


func _hide_overlay() -> void:
	for n in root.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for l in root.find_children("*", "Label3D", true, false):
		l.visible = false


func _snap_cam(dir: String, shots: Array, settle_frames := 12, ui := false) -> Array:
	DirAccess.make_dir_recursive_absolute(dir)
	var was_paused := paused
	if not ui:
		paused = true
		_hide_overlay()
	var recs: Array = []
	for s in shots:
		if not ui:
			cam.global_position = s[1]
			cam.look_at(s[2], Vector3.UP)
			cam.fov = s[3]
			cam.current = true
		for i in settle_frames:
			await RenderingServer.frame_post_draw
		var png := dir.path_join(String(s[0]) + ".png")
		root.get_texture().get_image().save_png(png)
		recs.append({"id": s[0], "eye": [s[1].x, s[1].y, s[1].z], "target": [s[2].x, s[2].y, s[2].z], "fov": s[3], "file": String(s[0]) + ".png", "sha256": FileAccess.get_sha256(png)})
	if not ui:
		paused = was_paused
	return recs


func _write_json(path: String, doc: Variant) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		quit(3)
		return false
	file.store_string(JSON.stringify(doc, "\t"))
	file.close()
	return true


func _place(point: Vector3, heading: Vector3, settle := SETTLE, pitch := NAN) -> void:
	var body = game.player.body()
	body.freeze = false
	game.player.reset_to(point)
	await _ticks(2)
	body.freeze = true
	if is_nan(pitch):
		game.camera.snap(heading)
	else:
		game.camera.snap(heading, pitch)
	await _frames(settle)


func _gh(x: float, z: float) -> float:
	return game.ctx.terrain.height(x, z)


func _aabb(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		var b: AABB = m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _fail(why: String) -> void:
	if failed != "":
		return
	failed = why
	push_error("%s: %s" % [_tool_tag(), why])
	paused = false
	quit(4)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


static func _on(ground, point: Vector3) -> Vector3:
	return Vector3(point.x, Telegraph.ground_under(ground, point), point.z)
