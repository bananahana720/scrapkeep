# smoke: solo timeout=900s fixed-fps=90
extends SceneTree

# A ball that is not lost but held gets away by itself or is fetched within ten seconds. Asked in the Sinkhole's fight as
# its later phases begin: the ball lies inside a water tube's hollow, or under the ground on the slab below the bowl.
# W and D are held in turn. After a fetch the ball lies where it can leave.
# `-- --phase=3` asks one phase, `--places=tubes` or `--places=slab` one kind, `--rate=60` sets the physics steps a second.
# PLANT --plant-still -> [gets away or is fetched], the ball lies on open ground and nobody steers

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 4
const TUBES := [Vector2(-44.90, 367.40), Vector2(-36.61, 366.39)]
const SLAB_Y := -103.0
const SLAB := [Vector2(-28.8, 351.4), Vector2(-30.0, 353.5), Vector2(-28.2, 355.9), Vector2(-28.4, 354.9), Vector2(-27.1, 359.9),
	Vector2(-27.6, 358.2), Vector2(-26.1, 362.9), Vector2(-26.6, 361.4), Vector2(-22.8, 366.5), Vector2(-25.2, 365.7),
	Vector2(-25.7, 364.3), Vector2(-25.5, 364.8), Vector2(-24.3, 367.6), Vector2(-23.8, 368.6), Vector2(-18.3, 371.6),
	Vector2(-21.2, 368.7), Vector2(-19.9, 370.1), Vector2(-16.3, 373.1), Vector2(-22.6, 369.6), Vector2(-10.9, 376.1),
	Vector2(-13.7, 374.8), Vector2(-15.1, 373.9), Vector2(-12.1, 375.6), Vector2(-8.4, 377.0), Vector2(-9.8, 376.6),
	Vector2(-6.0, 377.6), Vector2(-4.8, 377.7), Vector2(-7.1, 377.4), Vector2(-2.8, 378.2), Vector2(-1.3, 378.3),
	Vector2(1.7, 378.3), Vector2(5.1, 377.8), Vector2(4.1, 378.0), Vector2(8.1, 377.1), Vector2(7.0, 377.4),
	Vector2(10.4, 376.3), Vector2(13.2, 375.0), Vector2(17.7, 372.0), Vector2(16.6, 372.9), Vector2(18.9, 371.1),
	Vector2(21.2, 368.8), Vector2(23.4, 365.9), Vector2(24.9, 363.4), Vector2(26.4, 360.2), Vector2(28.0, 353.9),
	Vector2(27.6, 356.2), Vector2(27.3, 357.4)]
const OPEN := Vector2(14.0, 388.0)
const WITHIN_S := 10.0
const TURN_S := 1.25
const AWAY_M := 12.0
const LEAVES_M := 6.0
const CARRIED_M := 2.0
const BALL_MEETS := 1 | 4

var _t := T.new("park_net_held_test")
var _game
var _player
var _source := Intent.Scripted.new()
var _phase := 0
var _places := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("--rate="))
		if arg.begins_with("--phase="):
			_phase = int(arg.trim_prefix("--phase="))
		if arg.begins_with("--places="):
			_places = arg.trim_prefix("--places=")
	_run.call_deferred()


func _physics_process(_delta: float) -> bool:
	if _game != null and _game.run != null and _game.run.hp > 0.0:
		_game.run.hp = _game.run.max_hp
	return false


func _run() -> void:
	print("[held] physics at %d a second" % Engine.physics_ticks_per_second)
	for phase in [2, 3, 4] if _phase == 0 else [_phase]:
		if _places != "slab":
			for place: Vector2 in TUBES:
				await _enter(phase - 1)
				var at: Vector3 = _game.ctx.terrain.drop_point(place.x, place.y)
				await _asked("phase %d begins" % phase, [at], true)
				_game.free()
				await physics_frame
		if _places != "tubes":
			await _enter(phase - 1)
			await _asked("phase %d" % phase, SLAB.map(func(place: Vector2) -> Vector3: return Vector3(place.x, SLAB_Y, place.y)), true)
			_game.free()
			await physics_frame
	quit(_t.verdict())


# The Sinkhole's fight in one of its phases. The ball has rolled over the ground there, as every player's has.
func _enter(phase: int) -> void:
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
	await _roll_over_ground()
	for next in range(2, phase + 1):
		_strike()
		await _seconds(6.0)
	await _roll_over_ground()


func _roll_over_ground() -> void:
	_player.reset_to(_game.ctx.terrain.drop_point(OPEN.x, OPEN.y), Vector3.RIGHT * 18.0)
	_source.hold = {"move": Vector2.UP}
	await _seconds(2.0)
	_source.hold = {}


func _strike() -> void:
	var w = _game.flow.warden
	if w.receive_strike():
		return
	var worth: float = w.max_hp / w.chunk_count()
	if "contact" in w.posture_model():
		w.posture_model().contact = true
		w.apply_posture_hit({"shatter": true, "dealt": worth})
	else:
		w.open_guard(4.0)
		w.apply_posture_hit({"shatter": true, "take": 1, "dealt": worth})
		w.close_guard()


# The ball lies at the first of the places as the next phase begins, and at the others while it runs.
func _asked(where: String, places: Array, begins: bool) -> void:
	var held := []
	var shut := []
	var longest := 0.0
	var ways := {}
	var left: int = _game.flow.warden.chunks_left()
	for i in places.size():
		var at: Vector3 = places[i]
		if T.plant_active("--plant-still"):
			at = _game.ctx.terrain.drop_point(OPEN.x, OPEN.y, 1.1)
		_player.reset_to(at)
		await _seconds(0.3)
		if begins and i == 0:
			_strike()
		var end := await _until_away(at)
		longest = maxf(longest, end["after"])
		ways[end["by"]] = ways.get(end["by"], 0) + 1
		print("[held] %s: %s, %s after %.1f s, now %s, touched %s" % [where, at.snappedf(0.1), end["by"], end["after"], _player.ball_position().snappedf(0.1), end["touched"]])
		if end["by"] == "HELD":
			held.append(at)
		elif end["by"] == "fetched" and not await _leaves(_player.ball_position()):
			shut.append(at)
	_t.eq("%s: the fight has lost a piece" % where, _game.flow.warden.chunks_left(), left - 1)
	_t.check("%s: a ball held at %d places gets away or is fetched in %d s" % [where, places.size(), int(WITHIN_S)], held.is_empty(), "%s, longest %.1f s, held at %s" % [ways, longest, held])
	_t.check("%s: a ball fetched can leave" % where, shut.is_empty(), str(shut))


# W and D in turn until the ball is far off over the ground, or the game has set it down elsewhere.
func _until_away(at: Vector3) -> Dictionary:
	var last: Vector3 = _player.ball_position()
	var touched := _touching(last)
	var hz := Engine.physics_ticks_per_second
	for tick in roundi(WITHIN_S * hz):
		if not T.plant_active("--plant-still"):
			_source.hold = {"move": Vector2.UP if int(tick / (TURN_S * hz)) % 2 == 0 else Vector2.RIGHT}
		await physics_frame
		var here: Vector3 = _player.ball_position()
		var by := ""
		if here.distance_to(last) > CARRIED_M:
			by = "fetched"
		elif Vector2(here.x - at.x, here.z - at.z).length() > AWAY_M and here.y > _game.ctx.terrain.floor_height(here.x, here.z):
			by = "rolled away"
		if by != "":
			_source.hold = {}
			return {"by": by, "after": float(tick) / hz, "touched": touched}
		last = here
	_source.hold = {}
	return {"by": "HELD", "after": WITHIN_S, "touched": touched}


func _leaves(at: Vector3) -> bool:
	for k in 8:
		_player.reset_to(at)
		_source.hold = {"move": Vector2.UP.rotated(k * TAU / 8)}
		for tick in roundi(1.6 * Engine.physics_ticks_per_second):
			await physics_frame
			var off: Vector3 = _player.ball_position() - at
			if Vector2(off.x, off.z).length() > LEAVES_M:
				_source.hold = {}
				return true
	_source.hold = {}
	return false


func _seconds(s: float) -> void:
	for tick in roundi(s * Engine.physics_ticks_per_second):
		await physics_frame


func _touching(at: Vector3) -> Array:
	var ball := SphereShape3D.new()
	ball.radius = 1.1
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = BALL_MEETS
	query.transform.origin = at
	return root.get_world_3d().direct_space_state.intersect_shape(query, 4).map(func(hit: Dictionary) -> String:
		return "%s/%s" % [hit["collider"].get_parent().name, hit["collider"].name])
