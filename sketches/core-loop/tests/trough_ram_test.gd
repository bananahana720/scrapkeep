# smoke: solo timeout=360s (the ball's speed is read tick by tick)
extends SceneTree
# guards: src/world/trough_burst.gd burst
# guards: src/world/trough_course.gd _rammed _break_up _ram _step_falls blow_takes

# Speed is never lost on what has come down of the Flume's trough. The running game, the real ball, at 60, 90 and 120
# steps a second. `-- hz=60 mps=25` takes one rate and one speed, `mps=0` only (c), at 10, 12, 18, 25 and 35 m/s. On its
# own it takes the slowest that breaks at 90, and 25 m/s at every rate.
# (a) A ball that comes at the end of a half at 12 m/s or more keeps at least four fifths of its speed: the half goes to
#     pieces, or the ball rolls over it and loses nothing worth it;
# (b) under a ball at 10 m/s it stays a body, seen and solid;
# (c) a ball that comes down together with its own span keeps its speed as well;
# (d) the dust of what breaks goes up beside the ball's way, not on it.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const SEED := 31
const RATES: Array[int] = [60, 90, 120]
const SPEEDS: Array[float] = [10.0, 12.0, 18.0, 25.0, 35.0]
const BREAKS_MPS := 12.0
const USUAL_MPS := 25.0
const KEEPS := 0.8
# These land whole: the span and its half.
const WHOLE := [[0, 1], [1, 0], [5, 0]]
const RUN_UP_M := 6.0
# This near the wood the ball is left alone.
const LETS_GO_M := 0.4
const HIT_S := 1.2
const FALL_S := 4.0
# A blow shows inside this time. A slope or the roll alone takes nothing like a fifth in it.
const BLOW_S := 0.1
const ROLLS_OVER := 0.9
const DUST_M := 6.0
const AWAY := Vector3(230.0, 1.05, 480.0)
const AWAY_TICKS := 12

var _game
var _course
# What stood beside the ball in the worst blow.
var _blow := ""
# How near its way the dust went up. INF: there was none.
var _dust := INF
var _t := preload("res://tests/support/t.gd").new("trough_ram_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	var rate := Engine.physics_ticks_per_second
	var only := {}
	for arg in OS.get_cmdline_user_args():
		only[arg.get_slice("=", 0)] = float(arg.get_slice("=", 1))
	for hz: int in RATES:
		if only.get("hz", hz) != hz:
			continue
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			if only.get("mps", speed) != speed or only.is_empty() and speed != USUAL_MPS and (hz != 90 or speed != BREAKS_MPS):
				continue
			await _build()
			for row: Array in WHOLE:
				await _bring_down(row[0], row[1])
				await _hit(row[0], row[1], speed)
		if only.get("mps", 0.0) == 0.0 and (hz == 90 or not only.is_empty()):
			await _build()
			for row: Array in WHOLE:
				await _fall_with(row[0], row[1])
	Engine.physics_ticks_per_second = rate
	_game.free()
	await physics_frame
	quit(_t.verdict())


func _build() -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, _course != null)
	for i in 4:
		await physics_frame
	_course = _game.world.activities.site("surge_run").course
	while not _course.ready_to_ride():
		await physics_frame


# The ball out of the way, and the lens with it: a half does not stay whole over either.
func _go_away() -> void:
	_game.player.reset_to(AWAY, Vector3.ZERO)
	_game.camera.snap(Vector3.FORWARD)
	for tick in AWAY_TICKS:
		_game.player.reset_to(AWAY, Vector3.ZERO)
		await physics_frame


func _bring_down(i: int, half: int) -> void:
	await _go_away()
	_course.bring_down(i)
	for tick in int(FALL_S * Engine.physics_ticks_per_second):
		_game.player.reset_to(AWAY, Vector3.ZERO)
		await physics_frame
		if _solid(i, half):
			return


func _half(i: int, half: int) -> Node3D:
	return _course.get_node("Span%d/Half%d" % [i + 1, half + 1])


func _solid(i: int, half: int) -> bool:
	return not (_course.get_node("Span%d/Wreck%d" % [i + 1, half + 1]).get_child(0) as CollisionShape3D).disabled


# The middle of the half along the trough, and half its length.
func _middle(i: int, half: int) -> Vector2:
	var reach: Vector2 = _course.trough.spans[i]
	var share := (reach.y - reach.x) * 0.2
	return Vector2(reach.x + share if half == 0 else reach.y - share, share)


func _hit(i: int, half: int, speed: float) -> void:
	var name := "%d Hz, span %d half %d, %.0f m/s: " % [Engine.physics_ticks_per_second, i, half, speed]
	if not _t.check(name + "it lies whole before", _half(i, half).visible and _solid(i, half)):
		return
	var mid := _middle(i, half)
	var way: Vector3 = _course.trough.line.tangent(mid.x) * Vector3(1.0, 0.0, 1.0)
	way = way.normalized()
	var from: Vector3 = _half(i, half).global_position - way * (mid.y + RUN_UP_M)
	from.y = _game.ctx.terrain.height(from.x, from.z) + 1.05
	_game.player.reset_to(from, way * speed)
	var puffs := _puffs()
	# It is this fast when it gets there, whatever the slope takes on the way.
	while _solid(i, half) and _beside(_game.player.ball_position(), LETS_GO_M, true).is_empty() \
			and (_half(i, half).global_position - _game.player.ball_position()).dot(way) > -mid.y:
		var v: Vector3 = _game.player.state.velocity
		_game.player.set_velocity_now((v if v.length() > 1.0 else way).normalized() * speed)
		await physics_frame
	var kept := await _least_kept(int(HIT_S * Engine.physics_ticks_per_second), puffs)
	var gone: bool = not _half(i, half).visible and not _solid(i, half)
	if speed < BREAKS_MPS:
		_t.check("(b) " + name + "it stays a body", _half(i, half).visible and _solid(i, half), "kept %.0f %% %s" % [kept * 100.0, _blow])
	else:
		_t.check("(a) " + name + "it goes to pieces, or the ball rolls over it", gone or kept >= ROLLS_OVER, "gone" if gone else "still there")
		_t.check("(d) " + name + "the dust goes up beside its way", _dust > DUST_M and (_dust < INF or not gone), "%.1f m" % _dust)
		_t.check("(a) " + name + "the ball keeps its speed", kept >= KEEPS, "%.0f %% %s" % [kept * 100.0, _blow])


func _fall_with(i: int, half: int) -> void:
	var mid := _middle(i, half)
	var line = _course.trough.line
	_game.player.reset_to(line.at(mid.x) + Vector3.UP * 1.05, line.tangent(mid.x) * 25.0)
	await physics_frame
	_course.bring_down(i)
	var kept := await _least_kept(int(FALL_S * Engine.physics_ticks_per_second), _puffs())
	_t.check("(c) %d Hz, span %d half %d: falling with its span the ball keeps its speed" % [Engine.physics_ticks_per_second, i, half], kept >= KEEPS, "%.0f %% %s" % [kept * 100.0, _blow])


# The smallest share of its speed over ground the ball kept through any BLOW_S of these ticks in which it was beside a
# piece of the trough. What it hits elsewhere on the map is not asked here, nor the legs of a span that still stands:
# they end the look.
func _least_kept(ticks: int, puffs: Dictionary) -> float:
	var back := int(ceil(BLOW_S * Engine.physics_ticks_per_second))
	var speeds := PackedFloat32Array([_speed()])
	var least := 1.0
	var touched := 0
	_blow = ""
	_dust = INF
	for tick in range(1, ticks + 1):
		await physics_frame
		speeds.append(_speed())
		_see_dust(puffs)
		var beside := _beside(_game.player.ball_position(), LETS_GO_M, true)
		if beside.any(func(name: String) -> bool: return name.ends_with("/Legs")):
			_blow = "%s; then at the legs of the next span" % _blow
			break
		if not beside.is_empty():
			touched = tick
		var before := maxi(tick - back, 0)
		if touched < before or speeds[before] <= 5.0:
			continue
		var kept := speeds[tick] / speeds[before]
		if kept < least:
			least = kept
			_blow = "from %.1f m/s, beside %s" % [speeds[before], _beside(_game.player.ball_position(), LETS_GO_M, false)]
	return least


# Where each cloud of the trough's dust went up last: those of the pieces, and those of the event that says it broke.
func _puffs() -> Dictionary:
	var out := {}
	var pieces: Node = _course.get_node("Burst")
	var dust: Material = pieces.find_children("*", "GPUParticles3D", true, false)[0].process_material
	for puff: GPUParticles3D in _game.find_children("*", "GPUParticles3D", true, false):
		if puff.process_material == dust:
			out[puff.get_instance_id()] = puff.global_position
	return out


func _see_dust(before: Dictionary) -> void:
	var way: Vector3 = _game.player.state.velocity.slide(Vector3.UP).normalized()
	var now := _puffs()
	for cloud: int in now:
		if now[cloud] != before.get(cloud, Vector3.ZERO):
			_dust = minf(_dust, absf((now[cloud] - _game.player.ball_position()).dot(way.cross(Vector3.UP))))
	before.merge(now, true)


func _speed() -> float:
	var v: Vector3 = _game.player.state.velocity
	return Vector2(v.x, v.z).length()


# The names of the bodies this near the ball, all of them or only what belongs to the trough.
func _beside(spot: Vector3, near_m: float, of_trough: bool) -> Array:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = 1.0 + near_m
	query.transform.origin = spot
	var names := {}
	for hit: Dictionary in _game.get_world_3d().direct_space_state.intersect_shape(query, 256):
		if not of_trough or _course.is_ancestor_of(hit.collider):
			names["%s/%s" % [hit.collider.get_parent().name, hit.collider.name]] = true
	return names.keys()
