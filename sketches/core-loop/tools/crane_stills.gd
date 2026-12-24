extends "res://tools/rogue_film.gd"

# Stills of the gate crane's first fight from the player's own camera: its thrown boiler lying between the
# lens and the ball, beside the ball and from further off, and the ball standing still inside the crane.
#   -- --site=own --via=x,z;x,z --alone=1 --dir=<folder>
# Headless it saves nothing and only says what each picture would hold.

const BossSpot := preload("res://src/ui/boss_spot.gd")
const NearLens := preload("res://src/combat/near_lens.gd")

const THROWS_AT := 15.0

var _at := Vector3.ZERO


func _ride(way: Vector2, seconds: float) -> void:
	var rogue: Node3D = null
	while _clock < seconds:
		await _tick()
		rogue = _game.world.rogue
		if is_instance_valid(rogue) and rogue.in_the_fight() and not rogue.in_flight():
			break
		_drive(_along(way, _game.player.ball_position()), 1.0 / Engine.physics_ticks_per_second)
	if not is_instance_valid(rogue) or not rogue.in_the_fight():
		_note("no fight within %.0f s" % seconds)
		return
	_src.hold.clear()
	await _throw(rogue, way)
	await _boiler_stills(rogue)
	await _inside_still(rogue, way)


func _tick() -> void:
	await physics_frame
	_clock += 1.0 / Engine.physics_ticks_per_second
	_game.run.hp = _game.run.max_hp


# The ball held still at one spot, the camera looking along `look`.
func _hold(at: Vector3, look: Vector3) -> void:
	_game.player.reset_to(at, Vector3.ZERO)
	_game.camera.yaw = atan2(-look.x, -look.z)


# Holds the ball where the crane can throw its boiler at it.
func _throw(rogue: Node3D, way: Vector2) -> void:
	for side in [0.0, PI * 0.25, -PI * 0.25, PI * 0.5, -PI * 0.5, PI]:
		var back := Vector2(-way.x, -way.y).rotated(side) * THROWS_AT
		_at = _ground(Vector2(rogue.global_position.x, rogue.global_position.z) + back) + Vector3.UP * 1.05
		if rogue.ball_can_come(rogue.global_position, _at):
			break
	rogue.begin_act(rogue.Act.LIFT)


func _boiler_stills(rogue: Node3D) -> void:
	for _i in Engine.physics_ticks_per_second * 6:
		_hold(_at, rogue.global_position - _at)
		await _tick()
		if rogue.act == rogue.Act.OPEN:
			break
	rogue.set_physics_process(false)
	for _i in Engine.physics_ticks_per_second * 3:
		await _tick()
	var found := get_nodes_in_group(NearLens.STANDS).filter(func(node): return node is MeshInstance3D and not node.is_queued_for_deletion() \
		and node.mesh != null and node.mesh.get_surface_count() > 0 and node.mesh.surface_get_name(0) == "rogue_boiler")
	if found.is_empty():
		_note("no boiler lies there")
		return
	# The one it just threw: the one it swung while waiting lies where it waited.
	found.sort_custom(func(a, b): return a.global_position.distance_to(rogue.global_position) < b.global_position.distance_to(rogue.global_position))
	var boiler: Node3D = found[0]
	var back: Vector3 = _at - boiler.global_position
	back.y = 0.0
	back = back.normalized()
	var side := back.cross(Vector3.UP)
	for shot in [["boiler_between", -back * 1.6], ["boiler_beside", side * 1.6], ["boiler_far", back * 9.0]]:
		var spot: Vector3 = boiler.global_position + shot[1]
		var at := _ground(Vector2(spot.x, spot.z)) + Vector3.UP * 1.05
		# The lens is set where the ball is only once the ball is there.
		_hold(at, -back)
		await _tick()
		_game.camera.snap(-back)
		for _i in Engine.physics_ticks_per_second:
			_hold(at, -back)
			await _tick()
		_say(shot[0], rogue, "boiler %.1f m from the ball, %.1f m from the lens" % [
			at.distance_to(boiler.global_position), _game.camera.cam.global_position.distance_to(boiler.global_position)])
		await _save(shot[0])


# A ball that has stopped inside its body, as it stands for a moment before it is set beside it.
func _inside_still(rogue: Node3D, way: Vector2) -> void:
	var look := Vector3(way.x, 0.0, way.y).normalized()
	# Both on the flat ground the ball was thrown at from: after its throw it may stand on a wall or a rock.
	var at := _at
	rogue.global_position = at + Vector3.UP * (rogue.half_height - 1.05)
	_game.player.exceptions.hold(rogue)
	_hold(at, look)
	await _tick()
	_game.camera.snap(look)
	for _i in Engine.physics_ticks_per_second / 2:
		_hold(at, look)
		await _tick()
	_say("ball_inside", rogue, "the ball at the crane's middle, %.1f m from the lens" % _game.camera.cam.global_position.distance_to(at))
	await _save("ball_inside")
	# Looking up, as a player would, to have the crane's upper body in the picture.
	for pitch in [0.0, 0.2, 0.4]:
		_game.camera.snap(look, pitch)
		for _i in Engine.physics_ticks_per_second / 2:
			_hold(at, look)
			await _tick()
		var top: Vector3 = rogue.global_position + Vector3.UP * (rogue.half_height + 3.0)
		_say("ball_inside_up%d" % roundi(pitch * 10.0), rogue, "pitch %.2f, jib pivot on screen %s" % [
			_game.camera.pitch, _game.camera.cam.unproject_position(top).round()])
		await _save("ball_inside_up%d" % roundi(pitch * 10.0))


func _say(name: String, rogue: Node3D, more: String) -> void:
	var cam: Camera3D = _game.camera.cam
	var spot: Vector3 = BossSpot.spot_of(rogue)
	var ball: Vector3 = _game.player.ball_position()
	_note("%s: %s; ball on screen %s, the crane's spot %s, %.0f m apart" % [name, more, cam.unproject_position(ball).round(),
		cam.unproject_position(spot).round(), ball.distance_to(rogue.global_position)])


func _save(name: String) -> void:
	if String(_args.dir) == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_args.dir, name])
