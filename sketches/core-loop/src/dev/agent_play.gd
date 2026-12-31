extends Node

const SimClock := preload("res://src/core/sim_clock.gd")
const RunState := preload("res://src/core/run_state.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const FightHand := preload("res://src/dev/fight_hand.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
# Without a graphics card one full picture takes about five seconds. So there the world is drawn smaller, with the
# low graphics setting, and only some pictures are drawn; the film repeats the last one in between. --sharp draws all.
const SOFT_SCALE := 0.5
const SOFT_EVERY := 6
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const OPENGL_NOTE := "OpenGL picture: good for shapes and places, not for brightness, colour, soft edges, contact shadows or a missing ground mark"
const BUTTONS := {"LMB": MOUSE_BUTTON_LEFT, "RMB": MOUSE_BUTTON_RIGHT, "MMB": MOUSE_BUTTON_MIDDLE}

var inbox: String
var _steps: Array = []
var _held: Array = []
var _left := 0
var _frame := -1
var _reply := ""
var _debug := false
var _point := Vector2.ZERO
var _heard: Array[String] = []
var _begin_stage := 0
var _trace := PackedStringArray(["frame,x,y,z,vx,vy,vz,speed,grounded,hooked,on_body,line_state,rewind,anchor_gap,target"])
var _events
var _fight: FightHand
var _ground := ""
var _by_processor := false
var _sharp := false
var _note: Label


func _ready() -> void:
	SimClock.movie_input = true
	_by_processor = "llvmpipe" in RenderingServer.get_video_adapter_name().to_lower()
	_sharp = AppShell.has_flag("--sharp")
	if _by_processor and not _sharp:
		get_window().scaling_3d_scale = SOFT_SCALE
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -1000
	DirAccess.make_dir_recursive_absolute(inbox.path_join("in"))
	DirAccess.make_dir_recursive_absolute(inbox.path_join("out"))
	_reply = inbox.path_join("ready.json")
	_begin_stage = AppShell.flag_value("--begin-stage=", "", true).to_int()
	_ground = AppShell.flag_value("--ground=", "", true)
	if _ground != "":
		var own := "res://src/dev/%s_yard.gd" % _ground.get_file()
		var node = load(own if ResourceLoader.exists(own) else "res://src/dev/ground_yard.gd").new()
		node.name = _ground.get_file()
		node.game = get_parent()
		get_parent().add_child.call_deferred(node)


func _exit_tree() -> void:
	SimClock.movie_input = false
	RenderingServer.render_loop_enabled = true


func _process(_delta: float) -> void:
	_note_on_picture()
	if not _by_processor:
		return
	if not _sharp and GraphicsPreset.current != "low":
		var _set := GraphicsPreset.apply("low")
	# Smooth edges take four fifths of a park picture without a graphics card.
	get_window().msaa_3d = Viewport.MSAA_DISABLED
	RenderingServer.render_loop_enabled = _worth_drawing()


# The last picture of an act is always a new one. Nobody looks before a yard has begun, before
# --stage has reached its park or while a park is built behind its cover. The cover lifts only after it has seen some pictures.
func _worth_drawing() -> bool:
	if _waiting():
		return false
	var cover: LaunchTake = get_parent().get("launch_take")
	if _begin_stage > 0:
		return cover != null and cover.covering()
	if _sharp or _left <= 1 or (cover != null and cover.covering()):
		return true
	return Engine.get_process_frames() % SOFT_EVERY == 0 and (cover == null or not cover.busy())


# Some shaders still show less with OpenGL. Whoever gets only the picture has to know.
func _park_by_opengl() -> bool:
	var flow: Object = get_parent().get("flow")
	return RenderingServer.get_rendering_device() == null and AppShell.flag_value("--yard=", "", true) == "" and flow != null and flow.call("in_play")


func _note_on_picture() -> void:
	if _note != null or not _park_by_opengl():
		return
	var layer := CanvasLayer.new()
	layer.layer = 128
	_note = Label.new()
	_note.text = OPENGL_NOTE
	_note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD
	_note.add_theme_font_size_override("font_size", 18)
	_note.add_theme_constant_override("outline_size", 6)
	_note.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_note)
	add_child(layer)


func _waiting() -> bool:
	return get_parent().has_meta(&"intro_hold") or get_parent().has_meta(&"yard_wait")


# Block the main loop before the first physics tick of the next movie frame.
# The movie mixer advances only when the engine writes a frame.
func _physics_process(_delta: float) -> void:
	_note_ball()
	var flow = get_parent().flow
	if _begin_stage > 0 and flow != null and flow.in_play():
		flow.enter_stage(_begin_stage, Vector3.ZERO, false)
		_begin_stage = 0
	_watch_fight()
	if _waiting() or Engine.get_process_frames() == _frame:
		return
	_frame = Engine.get_process_frames()
	var game = get_parent()
	if game.player != null and game.camera != null and game.run != null:
		print("DRIVE ",_frame," ",game.run.stage_time," ",game.player.shown_position()," ",game.player.state.velocity," ",game.player.state.velocity.length()," ",rad_to_deg(game.camera.yaw)," ",rad_to_deg(game.camera.pitch)," ",game.run.hp)
		if game.flow != null and is_instance_valid(game.flow.warden):
			var tender = game.flow.warden
			if tender.mount_driver != null and tender.mount_driver.get("caisson") != null:
				var machine = tender.mount_driver.caisson
				print("BYHAND ",game.run.stage_time," ",tender.chunks_left()," ",machine.job()," ",machine.riding," ",machine.flying," ",machine.lit," ",machine.alternate)
	var events = get_parent().events
	if events != null and not events.line_state_changed.is_connected(_note_line):
		events.line_state_changed.connect(_note_line)
	if _left == 0:
		if not _steps.is_empty():
			_steps.pop_front()
		if _steps.is_empty() and not _receive():
			return
		var next: Dictionary = _steps.front()
		_left = int(next.frames)
		if next.has("click"):
			_keys([])
			_point = Vector2(next.click[0], next.click[1])
			_motion(Vector2.ZERO)
		_keys(next.keys)
	var step: Dictionary = _steps.front()
	_left -= 1
	if step.has("aim") and get_parent().camera != null:
		step["look"] = _turn_to(Vector2(step.aim[0], step.aim[1]))
		step.erase("aim")
	if step.has("look") and get_parent().camera != null:
		var count := float(step.frames)
		var portion := smoothstep(0, count, count - _left) - smoothstep(0, count, count - _left - 1)
		var angle := Vector2(step.look[0], step.look[1]) * (PI / 180.0)
		var pixels: Vector2 = angle * portion / get_parent().camera.mouse_sensitivity
		_motion(get_viewport().get_screen_transform().basis_xform(pixels))


# The great ball's fight in a run of its own: the log says where both balls are, and no key does anything to them.
func _watch_fight() -> void:
	var boss = get_parent().ctx.get("boss") if _ground == "" and get_parent().ctx != null else null
	if _fight != null and is_instance_valid(_fight.fight):
		_fight.tell_where()
	elif is_instance_valid(boss) and is_instance_valid(boss.get("fight")):
		_fight = FightHand.new(get_parent(), boss.fight)


func _note_ball() -> void:
	var player = get_parent().player
	if player == null or not is_instance_valid(player):
		return
	if _events != player.events:
		_events = player.events
		_events.line_state_changed.connect(func(state: String, target: Node3D, _at: Vector3, cause: String):
			_trace.append("# %d line %s %s %s" % [Engine.get_process_frames(), state, target.name if target != null else "", cause]))
		_events.harpoon_smashed.connect(func(enemy: Node3D, _at: Vector3, speed: float):
			_trace.append("# %d smashed %s %.1f" % [Engine.get_process_frames(), enemy.name if enemy != null else "gone", speed]))
	var kit = player.kit
	var at: Vector3 = player.ball_position()
	var v: Vector3 = player.state.velocity
	var target: String = String(kit.anchor_body.name) if kit.hooked and is_instance_valid(kit.anchor_body) else ""
	_trace.append("%d,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%.2f,%.2f,%s" % [Engine.get_process_frames(),
		at.x, at.y, at.z, v.x, v.y, v.z, v.length(), int(player.state.grounded), int(kit.hooked), int(kit.on_body),
		kit.line_state, kit.rewind_left, at.distance_to(kit.anchor) if kit.hooked else 0.0, target])


# Degrees right and down that bring a pixel of the film to the middle of the view.
func _turn_to(pixel: Vector2) -> Array:
	var camera := get_viewport().get_camera_3d()
	var to := camera.project_ray_normal(get_viewport().get_screen_transform().affine_inverse() * pixel)
	var from: Vector3 = -ChaseCamera.sight_view(camera).global_basis.z
	var yaw := wrapf(atan2(to.x, -to.z) - atan2(from.x, -from.z), -PI, PI)
	return [rad_to_deg(yaw), rad_to_deg(asin(clampf(from.y, -1.0, 1.0)) - asin(clampf(to.y, -1.0, 1.0)))]


func _note_line(state: String, target: Node3D, _at: Vector3, cause: String) -> void:
	_heard.append("%s %s %s" % [state, target.name if is_instance_valid(target) else "-", cause])


# What a person at the keys would feel or see: speed, the line, the chain and who stands near.
func _read() -> Dictionary:
	var game := get_parent()
	var ball: Vector3 = game.player.shown_position()
	var line: Dictionary = game.player.grapple_rig_state()
	var lens := get_viewport().get_camera_3d()
	var near: Array = []
	if game.combat != null:
		for enemy in game.combat.spatial_hash.query_radius(ball, 60.0, 0.5):
			if is_instance_valid(enemy) and enemy.is_inside_tree():
				near.append([enemy.name, str(enemy.global_position.snappedf(0.1))])
	return {
		"yaw_deg": rad_to_deg(PI - game.camera.yaw) if game.camera != null else 0.0,
		"eye": str(lens.global_position) if lens != null else "",
		"look": str(-lens.global_basis.z) if lens != null else "",
		"speed": (line["velocity"] as Vector3).length(),
		"hooked": line["hooked"], "on_body": line["on_body"], "anchor": str(line["anchor"]),
		"chain": line["chain"], "heard": _heard.duplicate(), "near": near,
		"hp": game.run.hp, "cogs": game.run.cogs, "parts": game.run.parts.size(),
		"held": game.run.parts.duplicate(), "rack": game.build.racks.near(ball, 70.0) if game.build != null else [],
	}


func _receive() -> bool:
	SafeStore.write_atomic(inbox.path_join("trace.csv"), "\n".join(_trace) + "\n")
	var response := {"ready": true, "pid": OS.get_process_id()}
	if _debug and get_parent().player != null:
		response["ball"] = str(get_parent().player.shown_position())
		response["near"] = _near()
		if get_parent().camera != null:
			response["heading"] = rad_to_deg(get_parent().camera.yaw)
			response["pitch"] = rad_to_deg(get_parent().camera.pitch)
		var flow = get_parent().flow
		response["state"] = "stage %d %s" % [get_parent().run.stage, flow.state_name()]
		if is_instance_valid(flow.warden):
			response["state"] += ", Warden %s%s" % [flow.warden.global_position.round(), " open" if flow.warden.staggered() else ""]
		var world = get_parent().world
		var stone = world.great_ball if world != null else null
		if is_instance_valid(stone):
			response["state"] += ", great ball %s %.0f m/s%s" % [stone.centre().round(), stone.now.speed, " waits" if stone.waiting() else ""]
		var run: RunState = get_parent().get("run")
		response["state"] += ", health %d of %d" % [roundi(run.hp), roundi(run.max_hp)]
		response["play"] = _read()
	if _begin_stage > 0:
		response["note"] = "Not in park %d yet: use wait 4 again." % _begin_stage
	elif _park_by_opengl():
		response["note"] = OPENGL_NOTE
	_heard.clear()
	SafeStore.write_atomic(_reply, JSON.stringify(response))
	var dir := inbox.path_join("in")
	while true:
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".req.json"):
				continue
			var req: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(file)))
			DirAccess.remove_absolute(dir.path_join(file))
			_reply = inbox.path_join("out").path_join(String(req.id).get_file() + ".res.json")
			if req.cmd.has("stop"):
				_keys([])
				SafeStore.write_atomic(_reply, "{}")
				get_tree().quit()
				return false
			if req.cmd.has("warp"):
				_warp(req.cmd.warp)
			_steps = req.cmd.steps
			_debug = req.cmd.debug
			return true
		OS.delay_msec(15)
	return false


# Which way the ball rolls and looks, and the eight nearest machines, so a script can steer at them.
func _near() -> Dictionary:
	var game := get_parent()
	var ball: Vector3 = game.player.shown_position()
	var speed: Vector3 = game.player.planar_velocity()
	var aim: Vector3 = game.ctx.aim_forward()
	var machines := []
	for enemy in game.combat.nearest_enemies(ball, 120.0, 8) if game.combat != null else []:
		var at: Vector3 = enemy.global_position
		machines.append({"kind": enemy.get("kind"), "at": [at.x, at.y, at.z]})
	var eye: Vector3 = get_viewport().get_camera_3d().global_position
	var hook: Dictionary = game.player.kit.aim
	var body = hook.get("body")
	var boss = game.ctx.get("boss")
	var asks: Dictionary = boss.plate_reading() if is_instance_valid(boss) and boss.has_method("plate_reading") else {}
	if not asks.is_empty() and boss.get("beat") != null:
		asks["count"] = boss.beat.position
	return {"boss": asks, "at": [ball.x, ball.y, ball.z], "speed": [speed.x, speed.z], "aim": [aim.x, aim.z], "tilt": rad_to_deg(asin(clampf(aim.y, -1.0, 1.0))),
		"eye": [eye.x, eye.y, eye.z], "hook": body.get("kind") if is_instance_valid(body) else null, "hooked": game.player.kit.hooked, "machines": machines}


# Sets the ball down near a thing to test one contact: x, z, heading, height or null, starting speed. A film with a warp is no proof of normal play.
func _warp(to: Array) -> void:
	var game := get_parent()
	var at: Vector3 = game.ctx.terrain.drop_point(float(to[0]), float(to[1]), 2.0)
	if to.size() > 3 and to[3] != null:
		at.y = float(to[3])
	var turn := deg_to_rad(float(to[2]))
	var speed := float(to[4]) if to.size() > 4 else 0.0
	game.player.reset_to(at, Vector3(-sin(turn), 0.0, cos(turn)) * speed)
	if game.camera != null:
		game.camera.yaw = PI - turn


func _keys(keys: Array) -> void:
	for key in _held:
		if not keys.has(key):
			_send(key, false)
	for key in keys:
		if not _held.has(key):
			_send(key, true)
	_held = keys


func _send(key: String, down: bool) -> void:
	if BUTTONS.has(key):
		var button := InputEventMouseButton.new()
		button.button_index = BUTTONS[key]
		button.position = _point
		button.global_position = _point
		button.pressed = down
		Input.parse_input_event(button)
	else:
		var event := InputEventKey.new()
		event.keycode = OS.find_keycode_from_string(key)
		event.physical_keycode = event.keycode
		event.pressed = down
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func _motion(relative: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = _point
	motion.global_position = _point
	motion.relative = relative
	motion.screen_relative = relative
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
