extends SceneTree
# The part of a cache that is open at both ends ("through": true) is taken across the whole lane, because the ball
# rolls through and does not come back. On the dam's level rim, at 60, 90 and 120 Hz:
# - A ball through the front, on the centre line or 2 m or 5 m beside it, gets the part once.
# - So does a ball from behind once the front is broken, and one that turns round inside and crosses twice.
# - A ball that stops beside the part gets it, as in every cache.
# - Nothing for a ball past the outside, over the top, against the sealed back, or put down on the other side.
# - A cache with a shut back wall keeps its reach round the part.
# - The part's sign is gone with it. The part flies to the ball and is gone; the ball is as fast one second later as
#   without the cache.
# Break the rule to see it red: WALL_HALF_W * 2.0 in _rolled_past_part gives the part past the outside, and a
# _watch_pickup that forgets the part is taken gives it twice.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Activities := preload("res://src/world/activities.gd")
const PartFlight := preload("res://src/build/part_flight.gd")
const T := preload("res://tests/support/t.gd")

# The rim's row stands under a name of its own, so the blocks and posts that dress the rim stay away from the lane.
const ROW := "rim_cache"
const OWN := "open_cache_part_test"
const FAST := 25.0
const HIGH := 1.05

var _t := T.new("open_cache_part_test")
var _game
var _acts
var _src := Intent.Scripted.new()
var _spec := {}
var _lane := Transform3D.IDENTITY
var _gained := 0
var _shown := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _src
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	_acts = _game.world.activities
	_acts.finish_build()
	await _ticks(3)
	_game.run.set_max_hp(99999.0)
	_game.events.part_gained.connect(func(_id: String, source: String): _gained += int(source == "activity_cache"))
	SignalWire.listen_part_shown(_game.events, func(_id: String, source: String): _shown += int(source == "activity_cache"))
	for one in _game.ctx.terrain.map().activity_sites:
		if String(one.row) == ROW:
			_spec = one.duplicate(true)
	if not _t.check("the dam has the cache on its rim", not _spec.is_empty()):
		_end()
		return
	_spec["row"] = OWN
	var usual := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _rides(hz)
	Engine.physics_ticks_per_second = usual
	_end()


func _end() -> void:
	_game.free()
	quit(_t.verdict())


func _rides(hz: int) -> void:
	for aside in [0.0, 2.0, -2.0, 5.0, -5.0]:
		var s = await _cache(true)
		var got := await _roll(s, Vector3(aside, 0.0, 9.0), -FAST, 1.0)
		_t.check("%d Hz: %+.0f m beside the middle, the part is taken once" % [hz, aside], s.done and got.parts == 1 and got.z < -Activities.WALL_DEPTH,
			"%d parts, ball ends %.1f m on" % [got.parts, -got.z])
		if aside == 5.0:
			_t.check("%d Hz: the part's sign is gone with it" % hz, s.pickup == null and s.find_child("Pay*", false, false) == null, "sign %s" % s.find_child("Pay*", false, false))
			_t.check("%d Hz: the part flies to the ball and is gone" % hz, got.flew and got.nearest < 1.5 and got.fly_s <= PartFlight.FLY_S + PartFlight.LATE_S + PartFlight.LATCH_S + 0.1,
				"flew %s, %.2f s, ended %.1f m from its place on the ball" % [got.flew, got.fly_s, got.nearest])
			_t.check("%d Hz: dashes behind it show where it comes from" % hz, got.dashes >= 3, "%d dashes" % got.dashes)
			_t.check("%d Hz: the part is held at once, its show waits for the arrival" % hz,
				got.held_s >= 0.0 and absf(got.shown_s - got.held_s - PartFlight.FLY_S) < 0.06, "held at %.2f s, shown at %.2f s" % [got.held_s, got.shown_s])
			_t.check("%d Hz: the ball wears the piece only once it has landed" % hz, not got.worn_early and got.worn, "early %s, after %s" % [got.worn_early, got.worn])
	var quick := await _roll(await _cache(true), Vector3(-5.0, 0.0, 9.0), -FAST * 2.0, 0.6)
	_t.check("%d Hz: the part lands on a ball twice as fast, and is shown once" % hz,
		quick.parts == 1 and quick.shows == 1 and quick.nearest < 1.5 and quick.shown_s - quick.held_s < PartFlight.FLY_S + 0.06,
		"%d parts, shown %d times after %.2f s, ended %.1f m from its place on the ball at %.1f m/s" % [quick.parts, quick.shows, quick.shown_s - quick.held_s, quick.nearest, quick.speed])

	_stand([])
	await _ticks(2)
	var bare := await _roll(null, Vector3(3.0, 0.0, 9.0), -FAST, 1.0)
	var open = await _cache(true)
	var ride := await _roll(open, Vector3(3.0, 0.0, 9.0), -FAST, 1.0)
	_t.check("%d Hz: one second later the ball is as fast as without the cache" % hz, ride.parts == 1 and ride.speed > bare.speed * 0.98,
		"%.2f m/s, %.2f without" % [ride.speed, bare.speed])

	open = await _cache(true, true)
	var back := await _roll(open, Vector3(3.0, 0.0, -14.0), FAST, 1.0)
	_t.check("%d Hz: from behind through the broken cache, once" % hz, back.parts == 1 and back.z > 0.0, "%d parts, ends at %.1f" % [back.parts, back.z])

	open = await _cache(true, true)
	var turned := await _roll(open, Vector3(3.5, 0.0, 2.0), -12.0, 1.4, -6.0)
	_t.check("%d Hz: in, round and out again, once" % hz, turned.parts == 1 and turned.crossed == 2, "%d parts, crossed %d times" % [turned.parts, turned.crossed])

	open = await _cache(true, true)
	var at_rest := await _roll(open, Vector3(1.0, 0.0, -Activities.PEDESTAL_BACK + 0.9), 0.0, 0.3)
	_t.check("%d Hz: a ball that stands beside the part has it" % hz, at_rest.parts == 1, "%d parts" % at_rest.parts)

	open = await _cache(true, true)
	for aside in [8.4, -8.4]:
		var outside := await _roll(open, Vector3(aside, 0.0, 9.0), -FAST, 1.0)
		_t.check("%d Hz: past the outside at %+.1f m, nothing" % [hz, aside], outside.parts == 0 and outside.crossed == 1 and open.pickup != null,
			"%d parts, crossed %d times" % [outside.parts, outside.crossed])
	var over := await _roll(open, Vector3(3.0, Activities.WALL_HEIGHT + 3.0, 4.0), -FAST, 0.45)
	_t.check("%d Hz: over the top, nothing" % hz, over.parts == 0 and over.crossed == 1, "%d parts, crossed %d times" % [over.parts, over.crossed])
	await _put(Vector3(4.0, 0.0, 3.0), 0.0)
	await _ticks(2)
	_gained = 0
	await _put(Vector3(4.0, 0.0, -9.5), 0.0)
	await _ticks(2)
	_t.check("%d Hz: put down on the other side, nothing" % hz, _gained == 0 and open.pickup != null, "%d parts" % _gained)

	var shut = await _cache(true)
	var sealed := await _roll(shut, Vector3(3.0, 0.0, -14.0), FAST, 1.0)
	_t.check("%d Hz: against the sealed back, nothing" % hz, sealed.parts == 0 and not shut.done and sealed.z < -Activities.WALL_DEPTH,
		"%d parts, done %s, ends at %.1f" % [sealed.parts, shut.done, sealed.z])

	var plain = await _cache(false, true)
	var beside := await _roll(plain, Vector3(4.0, 0.0, 2.0), -12.0, 0.6)
	_t.check("%d Hz: a cache with a shut back wall keeps its reach" % hz, beside.parts == 0 and beside.crossed >= 1 and plain.pickup != null,
		"%d parts, crossed %d times" % [beside.parts, beside.crossed])


# Rebuilds the park's jobs with only the lane under test among the park's own rows.
func _stand(rows: Array) -> void:
	_game.ctx.given.begin()
	_game.run.parts.clear()
	_game.build.recompute(true)
	_game.ctx.terrain.map().activity_sites = rows
	_acts.rebuild_stage_sites()
	_acts.finish_build()


# The ball waits far from the lane, so nothing is taken before the ride. `broken` opens the front with a slam.
func _cache(through: bool, broken := false):
	var spec := _spec.duplicate(true)
	spec["through"] = through
	_stand([spec])
	var own: Array = _acts.sites.filter(func(one) -> bool: return is_instance_valid(one) and one.row_id == OWN)
	var s = own[0]
	_lane = s.global_transform
	await _put(Vector3(0.0, 0.0, 30.0), 0.0)
	await _ticks(2)
	if broken:
		_game.events.slammed.emit(s.to_global(Vector3(0.0, 0.0, 3.0)), 2.0, 1.0)
		await _ticks(2)
	return s


func _put(local: Vector3, speed: float) -> void:
	var at := _lane * local
	var way := _lane.basis.z
	at.y = _game.ctx.terrain.height(at.x, at.z) + HIGH + local.y
	_game.player.reset_to(at, way * speed)
	if speed != 0.0:
		_game.camera.snap(way * signf(speed))
	await physics_frame


# Rolls straight from `from` for `seconds` after the ball has passed the line through the part. `turn_at` sends it back.
func _roll(s, from: Vector3, speed: float, seconds: float, turn_at := -INF) -> Dictionary:
	_gained = 0
	_shown = 0
	await _put(from, speed)
	var out := {"parts": 0, "crossed": 0, "z": 0.0, "speed": 0.0, "flew": false, "fly_s": 0.0, "nearest": INF, "dashes": 0, "held_s": -1.0, "shown_s": -1.0, "shows": 0, "worn_early": false, "worn": false}
	var hz := Engine.physics_ticks_per_second
	var side := 0.0
	var turned := false
	for tick in int((seconds + 9.0 / maxf(absf(speed), 25.0)) * hz):
		_src.hold = {"move": Vector2(0.0, 1.0)} if speed != 0.0 and turn_at == -INF and absf(speed) >= FAST else {}
		await physics_frame
		var ball: Vector3 = _lane.affine_inverse() * (_game.player.ball_position() as Vector3)
		var line: float = ball.z + Activities.PEDESTAL_BACK
		if side != 0.0 and signf(line) != side:
			out.crossed += 1
		side = signf(line)
		if not turned and ball.z < turn_at:
			turned = true
			_game.player.set_velocity_now(-_game.player.state.velocity)
		var part: Node3D = s.find_child("PartFlight*", false, false) if s != null else null
		if part != null and not part.is_queued_for_deletion():
			out.flew = true
			out.fly_s += 1.0 / hz
			out.dashes = maxi(out.dashes, part.dashes_shown())
			if not part.landed:
				out.nearest = part.metres_to_go()
				if _gained > 0:
					out.worn_early = out.worn_early or _worn()
		if out.held_s < 0.0 and _gained > 0:
			out.held_s = float(tick) / hz
		if out.shown_s < 0.0 and _shown > 0:
			out.shown_s = float(tick) / hz
		out.z = ball.z
	out.parts = _gained
	out.shows = _shown
	out.worn = _worn()
	out.speed = _game.player.planar_velocity().length()
	_src.hold = {}
	return out


func _worn() -> bool:
	var piece: Node3D = _game.ctx.build.accretion.piece_of(_game.run.parts.back()) if not _game.run.parts.is_empty() else null
	return piece != null and piece.visible


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
