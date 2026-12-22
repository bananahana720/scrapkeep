extends SceneTree

# Stills of the grapple's mark in the drawn game: the live one on a wall from far, near and
# over the ball, hooked and let go, and the four states side by side.
#   godot --path sketches/core-loop -s res://tools/grapple_mark_look.gd -- --out=<folder>

const Game := preload("res://src/game.gd")
const Augments := preload("res://src/movement/augments.gd")
const GrappleMark := preload("res://src/presentation/grapple_mark.gd")

var _game: Game
var _out := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame
	await process_frame


func _still(label: String, marks: Array = []) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, label])
	var cam := root.get_camera_3d()
	var spots := []
	for mark in marks:
		if mark != null and mark.visible:
			spots.append("%s d=%.1f rim=%s" % [Vector2i(cam.unproject_position(mark.global_position)),
				cam.global_position.distance_to(mark.global_position), mark.thin])
	print("LOOK %s ball=%s %s" % [label, Vector2i(cam.unproject_position(_game.player.shown_position())), spots])


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [_game.player.active_body().get_rid()]
	return _game.player.active_body().get_world_3d().direct_space_state.intersect_ray(query)


# The nearest steep face between 14 and 34 m from the ball.
func _wall() -> Dictionary:
	var from: Vector3 = _game.player.shown_position() + Vector3.UP * 1.5
	var best := {}
	for i in 72:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 72.0)
		var hit := _ray(from, from + way * 34.0)
		if hit.is_empty() or absf(hit.normal.y) > 0.35 or from.distance_to(hit.position) < 14.0:
			continue
		if best.is_empty() or from.distance_to(hit.position) < from.distance_to(best.position):
			best = hit
	return best


func _face(toward: Vector3, pitch: float) -> void:
	var way: Vector3 = toward - _game.player.shown_position()
	_game.camera.yaw = atan2(-way.x, -way.z)
	_game.camera.pitch = pitch


func _hold_ball(at: Vector3, frames: int, toward: Vector3, pitch: float) -> void:
	for i in frames:
		_game.player.reset_to(at, Vector3.ZERO)
		_face(toward, pitch)
		_game.run.hp = 99999.0
		await physics_frame
	await process_frame


func _socket() -> Node3D:
	return _game.presentation.find_child("FieldSocket", true, false) as Node3D


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _wait(240)
	var home: Vector3 = _game.player.shown_position()
	var wall := _wall()
	if wall.is_empty():
		print("LOOK no wall near the start")
		quit(1)
		return
	var spot: Vector3 = wall.position
	var out: Vector3 = Vector3(wall.normal.x, 0.0, wall.normal.z).normalized()
	print("LOOK wall at %s normal %s from %s" % [spot, wall.normal, home])
	await _hold_ball(home, 90, spot, -0.08)
	await _still("game_far", [_socket()])
	var near := spot + out * 6.0
	near.y = home.y
	await _hold_ball(near, 90, spot, -0.05)
	await _still("game_near", [_socket()])
	await _hold_ball(home, 60, spot, -0.55)
	await _still("game_low", [_socket()])

	await _hold_ball(home, 60, spot, -0.08)
	Augments.attach(_game.player.kit, _game.player.shown_position(), spot, wall.normal)
	for i in 3:
		await _wait(2)
		await _still("game_flight_%d" % i, [_socket()])
	await _wait(30)
	await _still("game_hold", [_socket()])
	_game.player.kit.drop_line()
	_face(home + (home - spot), -0.08)
	await _wait(3)
	await _still("game_letgo", [_socket()])

	await _hold_ball(home, 90, spot, -0.08)
	_game.player.active_body().freeze = true
	var cam := root.get_camera_3d()
	var side := out.cross(Vector3.UP).normalized()
	var states: Array = []
	for index in 4:
		var mark := GrappleMark.new()
		root.add_child(mark)
		var at := spot + side * (index - 1.5) * 2.4 + Vector3.UP * 3.0
		var hit := _ray(at + out * 6.0, at - out * 6.0)
		mark.seat(hit.position if not hit.is_empty() else at, hit.normal if not hit.is_empty() else wall.normal)
		states.append(mark)
	var ball: Vector3 = _game.player.shown_position()
	for i in 40:
		for index in 4:
			states[index].step(1.0 / 60.0, true, index == 2, ball, false)
		await process_frame
	states[1].step(1.0 / 60.0, true, true, ball, false)
	states[3].step(0.06, false, false, ball, false)
	await _still("states", states)
	for mark in states:
		mark.queue_free()

	# A wall point the camera sees through the ball: the mark as it is, then slid aside.
	var lens := cam.global_position
	var through := _ray(ball + (ball - lens).normalized() * 1.6, ball + (ball - lens).normalized() * 60.0)
	if not through.is_empty():
		var rim := GrappleMark.new()
		root.add_child(rim)
		rim.seat(through.position, through.normal)
		for i in 20:
			rim.step(1.0 / 60.0, true, false, ball, false)
			await process_frame
		await _still("over_ball_rim", [rim])
		var free := {}
		for way: Vector3 in [cam.global_basis.x, -cam.global_basis.x, cam.global_basis.y]:
			var aside: Vector3 = way.slide(through.normal).normalized()
			for reach in range(1, 120):
				var at: Vector3 = through.position + aside * (reach * 0.25)
				var hit := _ray(at + through.normal * 1.5, at - through.normal * 1.5)
				if hit.is_empty():
					continue
				rim.seat(hit.position, hit.normal)
				rim.step(1.0 / 60.0, true, false, ball, false)
				if not rim.thin:
					var off: float = hit.position.distance_to(through.position)
					if free.is_empty() or off < free.off:
						free = {"at": hit.position, "normal": hit.normal, "off": off}
					break
		print("LOOK nearest free spot %s" % free)
		if not free.is_empty():
			rim.seat(free.at, free.normal)
		for i in 20:
			rim.step(1.0 / 60.0, true, false, ball, false)
			await process_frame
		await _still("over_ball_slid", [rim])
	quit()
