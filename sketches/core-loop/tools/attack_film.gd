extends SceneTree

# Films one machine's attack from the player's camera: on a standing ball, then on one that rolls past at
# speed and carves away. With --side the camera stands beside a jaw or a magnet, the crowd strikes no blow of
# its own, and the ball's speed across and up, before and after the strike, stands under the picture.
# With --front the camera stands before the machine and goes slowly from one side of its front to the other. Only that
# shot is drawn, one picture for each frame into --pictures. Without a graphics card it is one for every fourth, at the
# low graphics setting.
# Use: node scripts/attack-film.mjs <kind>

const Game := preload("res://src/game.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")

const FROM := Vector2(-55.0, -30.0)
const SPEEDS := [0.0, 25.0]
const SIDE_SPEEDS := {"pit_jaw": [6.5, 20.0], "mag_trapper": [0.0, 20.0]}
const SIDE_EYE := Vector3(0.0, 4.0, 17.0)
const SETTLED := 3
# Where the crowd begins behind the machine, how far apart they stand and how far beside the ball's line.
const CROWD := Vector3(22.0, 7.0, 2.5)
const CROWD_AT := {"mag_trapper": Vector3(-12.0, 5.0, 5.0)}
const BESIDE := 7.0
const CARVE_AFTER_S := 2.6
const CARVE := 0.8
const EYE_TURN := 2.5
const FRONT_SWING_DEG := 40.0
const FRONT_FOV := 40.0
const BY_PROCESSOR_EVERY := 4
const BY_PROCESSOR_SCALE := 0.6


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var game
var kind := "pit_jaw"
var shot_s := 5.4
var crowd := 0
var _source := Intent.Scripted.new()
var _unit
var _was := ""
var _side: Camera3D
var _front: Camera3D
var _front_far := 0.0
var _pictures := ""
var _drawn := 0
var _every := 1
var _filming := false
var _frame := 0
var _words: Label
var _before := Vector3.ZERO
var _since := -1


func _initialize() -> void:
	SimClock.ticks = true
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--kind": kind = value
			"--crowd": crowd = int(value)
			"--shot": shot_s = float(value)
			"--side": _side = Camera3D.new()
			"--pictures":
				_pictures = value
				_front = Camera3D.new()
				RenderingServer.render_loop_enabled = false
	_run.call_deferred()


func _run() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_hooker")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.player.source = _source
	game.run.set_max_hp(99999.0)
	if _side != null:
		_stand_beside()
	var speeds: Array = SIDE_SPEEDS.get(kind, SPEEDS) if _side != null else SPEEDS
	if _front != null:
		_front.fov = FRONT_FOV
		root.add_child(_front)
		for layer: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
			layer.visible = false
		speeds = [0.0]
		var _connected := RenderingServer.frame_post_draw.connect(_keep)
		if "llvmpipe" in RenderingServer.get_video_adapter_name().to_lower():
			_every = BY_PROCESSOR_EVERY
			var _set := GraphicsPreset.apply("low")
			root.msaa_3d = Viewport.MSAA_DISABLED
			root.scaling_3d_scale = BY_PROCESSOR_SCALE
			var _ticking := process_frame.connect(_pace)
		print("film picks one picture in %d" % _every)
	for speed: float in speeds:
		await _shot(speed)
	quit()


func _stand_beside() -> void:
	game.add_child(_side)
	var layer := CanvasLayer.new()
	layer.layer = 100
	_words = Label.new()
	_words.add_theme_font_size_override("font_size", 30)
	_words.add_theme_color_override("font_outline_color", Color.BLACK)
	_words.add_theme_constant_override("outline_size", 8)
	_words.position = Vector2(40.0, 640.0)
	layer.add_child(_words)
	game.add_child(layer)


func _pace() -> void:
	RenderingServer.render_loop_enabled = _filming and _frame % _every == 0
	if _filming:
		_frame += 1


func _keep() -> void:
	var _saved := root.get_texture().get_image().save_jpg(_pictures.path_join("%05d.jpg" % _drawn), 0.92)
	_drawn += 1


func _face(share: float) -> void:
	if not is_instance_valid(_unit):
		return
	var machine: Node3D = _unit
	if _front_far == 0.0:
		_front_far = _reach(machine) / tan(deg_to_rad(FRONT_FOV * 0.5)) * 0.95
	var middle := machine.global_position
	# Its front is the side it shows the ball; the node itself does not turn with every machine's body.
	var ball := _ball()
	var ahead := (ball - middle).slide(Vector3.UP).normalized()
	var way := ahead.rotated(Vector3.UP, deg_to_rad(lerpf(-FRONT_SWING_DEG, FRONT_SWING_DEG, share)))
	_front.make_current()
	_front.look_at_from_position(middle + (way + Vector3.UP * 0.25).normalized() * _front_far, middle)


static func _reach(machine: Node3D) -> float:
	var far := 1.0
	for view: MeshInstance3D in machine.find_children("*", "MeshInstance3D", true, false):
		if not view.is_visible_in_tree() or view.mesh == null:
			continue
		var box := view.global_transform * view.get_aabb()
		for i in 8:
			far = maxf(far, box.get_endpoint(i).distance_to(machine.global_position))
	return minf(far, 12.0)


func _watch() -> void:
	var ball: Vector3 = game.player.ball_position()
	_side.make_current()
	_side.global_position = Vector3(ball.x, _ground(ball.x, FROM.y).y, FROM.y) + SIDE_EYE
	_side.look_at(Vector3(ball.x, _side.global_position.y - 1.5, FROM.y))
	var motion: Vector3 = game.player.body().linear_velocity
	if _since < 0 and not _struck():
		_before = motion
		_words.text = "before: " + _speeds(motion)
	elif _since < SETTLED:
		_since += 1
		if _since == SETTLED:
			_words.text = "before: %s     after: %s" % [_speeds(_before), _speeds(motion)]
			print("film ", _words.text)


func _struck() -> bool:
	if not is_instance_valid(_unit):
		return false
	match kind:
		"pit_jaw": return _unit.bitten > 0 or _unit.is_stuck()
		"mag_trapper": return _unit.piles_taken > 0
	return false


static func _speeds(motion: Vector3) -> String:
	return "%.1f m/s across, %.1f m/s up" % [Vector2(motion.x, motion.z).length(), motion.y]


func _shot(speed: float) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_source.hold = {}
	game.player.reset_to(_ground(FROM.x, FROM.y))
	game.camera.snap(Vector3.RIGHT)
	for i in 60:
		await physics_frame
	var ahead := 9.0 if speed == 0.0 else speed * 1.3
	_unit = _spawn(kind, FROM.x + ahead, FROM.y + (BESIDE if speed > 0.0 else 2.0))
	var place: Vector3 = CROWD_AT.get(kind, CROWD)
	for i in crowd:
		var extra = _spawn("chaser", FROM.x + ahead + place.x + place.y * i, FROM.y + (place.z if i % 2 == 0 else -place.z))
		if _side != null:
			AttackBudget.clock_out(extra, 2.0 * shot_s)
	await physics_frame
	if speed > 0.0:
		game.player.reset_to(_ground(FROM.x, FROM.y), Vector3(speed, 0.0, 0.0))
	print("film shot %.0f m/s at frame %d" % [speed, Engine.get_frames_drawn()])
	_was = ""
	_since = -1
	var step := 1.0 / Engine.physics_ticks_per_second
	var clock := 0.0
	var fired := false
	while clock < shot_s:
		if is_instance_valid(_unit):
			# A chaser has no phases: it only drives at the ball.
			if not "phase" in _unit:
				fired = true
			elif not fired and _unit.phase == _unit.Phase.ROAM:
				_unit.prime_attack()
			else:
				fired = fired or _unit.phase != _unit.Phase.ROAM
			_note(clock)
		if _front != null:
			_face(clock / shot_s)
			_filming = true
			if _every == 1:
				RenderingServer.render_loop_enabled = true
		elif _side != null:
			_watch()
		elif speed > 0.0:
			_drive(clock, step)
		await physics_frame
		clock += step


func _drive(clock: float, step: float) -> void:
	var way: Vector3 = game.player.planar_velocity().normalized()
	if way == Vector3.ZERO:
		return
	game.camera.yaw = rotate_toward(game.camera.yaw, atan2(-way.x, -way.z), EYE_TURN * step)
	if clock > CARVE_AFTER_S:
		way = way.rotated(Vector3.UP, CARVE)
	var basis: Basis = game.camera.yaw_basis()
	_source.hold = {"move": Vector2(way.dot(basis.x), way.dot(-basis.z))}


func _note(clock: float) -> void:
	var state: String = (_unit.state_name() if _unit.has_method("state_name") else "drives") + (" in tow" if _unit.has_method("towing") and _unit.towing() else "") \
		+ (" stuck" if _unit.has_method("is_stuck") and _unit.is_stuck() else "")
	if state == _was:
		return
	_was = state
	var ball := _ball()
	print("film %.2f s %s, ball %.1f m/s at %s, machine at %s" % [clock, state, game.player.planar_velocity().length(), ball.round(), _unit.global_position.round()])


func _ball() -> Vector3:
	return game.player.ball_position()


func _ground(x: float, z: float) -> Vector3:
	return game.ctx.terrain.drop_point(x, z, 1.05)


func _spawn(what: String, x: float, z: float):
	var at := _ground(x, z)
	at.y = game.ctx.terrain.height(x, z) + 1.2
	return game.combat.spawn_enemy(what, at)
