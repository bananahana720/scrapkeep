# smoke: solo timeout=600s fixed-fps=60
extends SceneTree

# A ball that rolls over a body in a park, and is then lost, comes back to a place it can leave, near where it was lost
# and moving. Asked in a fight round whose floor water tubes stand, in each phase after its first, over places
# inside two of the tubes: the park says that none has room, and the player's ball rolls over each from four sides.
# How often the stage's start is the way out is counted.
# `-- --rate=120` sets how many physics steps a second has.
# PLANT --plant-open -> [has no room], the places are asked 40 m further in, on open ground

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WholePark := preload("res://tests/support/whole_park.gd")

const STAGE := 4
const PLACES := [Vector2(-44.90, 367.40), Vector2(-36.61, 366.39), Vector2(-41.0, 320.0)]
# By the index of a place: where the ball rolls beside that place's tube before it gets to it, and which way.
const BESIDE := {0: [Vector2(-52.2, 357.7), Vector2(0.96, 0.28)], 2: [Vector2(-20.0, 330.0), Vector2(0.71, 0.71)]}
const OPEN := Vector2(40.0, 0.0)
const PHASES := [2, 3, 4]
const SPEED := 18.0
const RUN_UP := 12.0
const ROLL_S := 1.8
const WAYS := 8
const AWAY_M := 6.0
const NEAR_M := 50.0
const SLOWEST := 13.5
const BALL_MEETS := 1 | 4

var _t := T.new("park_net_room_test")
var _game
var _player
var _source := Intent.Scripted.new()


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("--rate="))
	_run.call_deferred()


func _physics_process(_delta: float) -> bool:
	if _game != null and _game.run != null and _game.run.hp > 0.0:
		_game.run.hp = _game.run.max_hp
	return false


func _run() -> void:
	print("[net] physics at %d a second" % Engine.physics_ticks_per_second)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	var ticks := 0
	while ticks < 40 or not _game.ctx.terrain.is_ready(STAGE) and ticks < 4000:
		await physics_frame
		ticks += 1
	_game.flow.open_warden_fight()
	var only := Array(OS.get_cmdline_user_args()).filter(func(arg: String) -> bool: return arg.begins_with("--phase="))
	for phase in range(2, _game.flow.warden.chunk_count() + 1):
		await _next_phase()
		if phase in PHASES and (only.is_empty() or "--phase=%d" % phase in only):
			await _phase(phase)
	_game.free()
	quit(_t.verdict())


func _next_phase() -> void:
	var w = _game.flow.warden
	if not w.receive_strike():
		var worth: float = w.max_hp / w.chunk_count()
		if "contact" in w.posture_model():
			w.posture_model().contact = true
			w.apply_posture_hit({"shatter": true, "dealt": worth})
		else:
			w.open_guard(4.0)
			w.apply_posture_hit({"shatter": true, "take": 1, "dealt": worth})
			w.close_guard()
	# Nobody gets to a fight without having rolled over its ground.
	_player.reset_to(_game.ctx.terrain.drop_point(14.0, 388.0), Vector3.RIGHT * SPEED)
	_source.hold = {"move": Vector2.UP}
	await _seconds(2.0)
	_source.hold = {}
	await _seconds(4.3)


func _phase(phase: int) -> void:
	var terrain = _game.ctx.terrain
	var w = _game.flow.warden
	_t.eq("phase %d: the fight has lost %d pieces" % [phase, phase - 1], w.chunk_count() - w.chunks_left(), phase - 1)
	for place: Vector2 in PLACES:
		var asked := place + (OPEN if T.plant_active("--plant-open") else Vector2.ZERO)
		print("[body] %s: %s" % [asked, _touching(terrain.drop_point(asked.x, asked.y))])
		_t.check("phase %d: %s has no room for a ball" % [phase, place], terrain.has_method("has_room") and not terrain.has_room(asked))
	var start: Vector2 = terrain.map().spawn
	var starts := 0
	var rolls := 0
	var caught := []
	var far := 0.0
	var slow := INF
	var answers: Array[Vector3] = []
	var asked_before := WholePark.asked(terrain)
	for place: Vector2 in PLACES:
		# A ball that gets to a tube has come over the ground beside it.
		if BESIDE.has(PLACES.find(place)):
			var from: Vector2 = BESIDE[PLACES.find(place)][0]
			var along: Vector2 = BESIDE[PLACES.find(place)][1]
			_player.reset_to(terrain.drop_point(from.x, from.y), Vector3(along.x, 0.0, along.y) * SPEED * 0.5)
			await _seconds(ROLL_S)
			print("[net] beside %s: the newest place kept is %.1f m off" % [place, place.distance_to(terrain.kept_places()[0]) if terrain.has_method("kept_places") and not terrain.kept_places().is_empty() else INF])
		for k in 4:
			var way := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 4.0)
			var top := _under(terrain.drop_point(place.x, place.y) - way * RUN_UP + Vector3.UP * 8.0)
			if not top.is_finite():
				continue
			rolls += 1
			_player.reset_to(top + Vector3.UP * (Tuning.RADIUS + 0.1), way * SPEED)
			for tick in roundi(ROLL_S * Engine.physics_ticks_per_second):
				await physics_frame
				if tick % 9 == 0:
					var at: Vector3 = terrain.way_back(_player.ball_position(), _player.state.velocity)["at"]
					if answers.all(func(other: Vector3) -> bool: return other.distance_to(at) > 1.0):
						answers.append(at)
			var lost: Vector3 = _player.ball_position()
			_player.reset_to(lost + Vector3.DOWN * 400.0, _player.state.velocity)
			var ticks := 0
			while _player.ball_position().y < lost.y - 100.0 and ticks < 30:
				await physics_frame
				ticks += 1
			var there: Vector3 = _player.ball_position()
			var back_m := Vector2(there.x - lost.x, there.z - lost.z).length()
			print("[back] phase %d: lost at %s, back at %s, %.1f m off" % [phase, lost, there, back_m])
			starts += int(Vector2(there.x, there.z).distance_to(start) < NEAR_M)
			far = maxf(far, back_m)
			slow = minf(slow, Vector2(_player.state.velocity.x, _player.state.velocity.z).length())
			if not await _leaves(there):
				caught.append(there)
	var asks := WholePark.asked(terrain) - asked_before
	for at in answers:
		if not await _leaves(at):
			caught.append(at)
	print("[net] phase %d: %d rolls, %d places given back, %d times the start, farthest %.1f m, slowest %.1f m/s" % [phase, rolls, answers.size(), starts, far, slow])
	_t.check("phase %d: the net asked for room, and looked" % phase, asks > 0, "%d times" % asks)
	_t.check("phase %d: a ball lost over the body gets away from where it comes back" % phase, rolls > 0 and caught.is_empty(), str(caught))
	_t.check("phase %d: it comes back near where it was lost" % phase, far <= NEAR_M and starts == 0, "%.1f m, %d times to the start" % [far, starts])
	_t.check("phase %d: and moving" % phase, slow >= SLOWEST, "%.1f m/s" % slow)


# The player's own ball from there, with every stick direction.
func _leaves(at: Vector3) -> bool:
	for k in WAYS:
		_player.reset_to(at)
		_source.hold = {"move": Vector2.UP.rotated(k * TAU / WAYS)}
		for tick in roundi(1.6 * Engine.physics_ticks_per_second):
			await physics_frame
			var off: Vector3 = _player.ball_position() - at
			if Vector2(off.x, off.z).length() > AWAY_M:
				_source.hold = {}
				return true
	_source.hold = {}
	return false


func _seconds(s: float) -> void:
	for tick in roundi(s * Engine.physics_ticks_per_second):
		await physics_frame


func _under(at: Vector3) -> Vector3:
	var hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 40.0, BALL_MEETS))
	return hit.get("position", Vector3.INF)


func _touching(at: Vector3) -> Array:
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = BALL_MEETS
	query.transform.origin = at
	return root.get_world_3d().direct_space_state.intersect_shape(query, 4).map(func(hit: Dictionary) -> String:
		var body: CollisionObject3D = hit["collider"]
		return "%s %s" % [body.get_path(), body.shape_owner_get_shape(body.shape_find_owner(hit["shape"]), 0).get_class()])
