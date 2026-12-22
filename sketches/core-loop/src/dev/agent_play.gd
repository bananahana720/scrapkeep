extends Node

const SimClock := preload("res://src/core/sim_clock.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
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


func _ready() -> void:
	SimClock.movie_input = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -1000
	DirAccess.make_dir_recursive_absolute(inbox.path_join("in"))
	DirAccess.make_dir_recursive_absolute(inbox.path_join("out"))
	_reply = inbox.path_join("ready.json")


func _exit_tree() -> void:
	SimClock.movie_input = false


# Block the main loop before the first physics tick of the next movie frame.
# The movie mixer advances only when the engine writes a frame.
func _physics_process(_delta: float) -> void:
	if get_parent().has_meta(&"intro_hold") or Engine.get_process_frames() == _frame:
		return
	_frame = Engine.get_process_frames()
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
	if step.has("look") and get_parent().camera != null:
		var count := float(step.frames)
		var portion := smoothstep(0, count, count - _left + 1) - smoothstep(0, count, count - _left)
		var angle := Vector2(step.look[0], step.look[1]) * (PI / 180.0)
		var pixels: Vector2 = angle * portion / get_parent().camera.mouse_sensitivity
		_motion(get_viewport().get_screen_transform().basis_xform(pixels))
	_left -= 1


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
	var response := {"ready": true, "pid": OS.get_process_id()}
	if _debug and get_parent().player != null:
		response["ball"] = str(get_parent().player.shown_position())
		if get_parent().camera != null:
			response["heading"] = rad_to_deg(get_parent().camera.yaw)
		response["play"] = _read()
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
