# smoke: solo timeout=600s fixed-fps=120
extends SceneTree

# A slam pressed on the way up a ramp waits for the lip as long as its key is held. In the air a press answers at once:
# what rises stops rising, all sideways speed stays, and near the ground it is a short slam and never nothing. A key held
# since before the climb, or pressed on the flat, stays a brake. A press on the climb keeps the brake off for SLAM_BRAKE_REST_S
# and no longer, so one close to the lip costs no speed. The slam itself waits up to SLAM_WAIT_S. A bump
# in level ground is no climb, and on a hill gentler than any kicker the key brakes at once. The real ball on a real ramp
# at 60, 90 and 120 Hz. The round crest of the Pit's hoist has its own test, slam_over_hoist_test.
# guards: src/movement/player_ball.gd _wait_for_slam _time_climb _read_ctrl
# guards: src/movement/augments.gd _slam
# slow: rides ramps, hills and hops of the real ball at three rates

const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Context := preload("res://src/core/context.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const HEADING := Vector3.FORWARD
const SPEED := 20.0
const FLAT := 14.0
const RAMP := 16.0
const PITCH := 20.0
const TRACK := Vector3(0.0, 210.0, 0.0)
# Over the track, so that both lie in the park: the game fetches a ball back that has left it.
const FLOOR := Vector3(0.0, 130.0, 0.0)
# A climb as gentle as a ramp gets, and so rounded at its end that the ball rolls on over it onto a flat top.
const HILL := Vector3(0.0, 170.0, 0.0)
const HILL_PITCH := 6.5
const HILL_CLIMB := FLAT + 20.0
const HILL_ROUND := 6.0
const HILL_TOP := HILL_CLIMB + HILL_ROUND
const HILL_END := HILL_TOP + 16.0
const HILL_PRESS := FLAT + 18.0
# Early on the climb, more than SLAM_BRAKE_REST_S before its end.
const HILL_EARLY := FLAT + 2.0
# Level ground with a bump every few metres. The ball rolls over the low ones, and every third is high enough for a hop.
const ROUGH := Vector3(0.0, 150.0, 0.0)
const BUMP := 0.04
const HIGH_BUMP := 0.1
const BUMP_GAP := 4.0
const ROUGH_END := 60.0
# Even climbs side by side, in degrees. On the first ones the key is the brake, and on the others it waits.
const SLOPES := Vector3(0.0, 230.0, 0.0)
const GENTLE: Array[float] = [3.0, 5.5]
const STEEP: Array[float] = [8.0, 12.0, 20.0]
const SLOPE_SPEED := 19.0

var _t := T.new("slam_from_ramp_test")
var _source := Intent.Scripted.new()
var _game: Game
var _ctx: Context
var _camera: ChaseCamera
var _player: PlayerBall
var _hz := 90
var _hits: Array[float] = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_ctx = _game.ctx
	_ctx.calm = true
	_camera = _game.camera
	_player = _game.player
	_player.source = _source
	var flow: Flow = _game.flow
	flow.press_start()
	flow.choose_class(0)
	for i in 30:
		await physics_frame
	var run: RunState = _game.run
	run.set_max_hp(99999.0)
	var events: GameEvents = _game.events
	@warning_ignore("return_value_discarded")
	events.slammed.connect(func(_at: Vector3, force: float, _flat: float) -> void: _hits.append(force))
	var rise := deg_to_rad(PITCH)
	_slab(TRACK + HEADING * (FLAT * 0.5 - 20.0), Vector3(12.0, 1.0, FLAT + 40.0), 0.0)
	var middle := HEADING * (FLAT + RAMP * 0.5 * cos(rise)) + Vector3.UP * RAMP * 0.5 * sin(rise)
	_slab(TRACK + middle, Vector3(12.0, 1.0, RAMP), rise)
	_slab(TRACK + HEADING * 74.0 + Vector3.DOWN * 2.0, Vector3(64.0, 1.0, 88.0), 0.0)
	_slab(FLOOR, Vector3(64.0, 1.0, 64.0), 0.0)
	_build_hill()
	_build_rough()
	for pitch: float in GENTLE + STEEP:
		_slab(_slope_foot(pitch) + _up_slope(pitch) * 25.0, Vector3(10.0, 1.0, 70.0), deg_to_rad(pitch))
	var only := T.own_words()
	for hz: int in [60, 90, 120]:
		if not only.is_empty() and not only.has("--hz=%d" % hz):
			continue
		_hz = hz
		Engine.physics_ticks_per_second = hz
		await _ramp()
		await _hill()
		# These two take the longest, and their rules count seconds: one rate is enough.
		if hz == 90:
			await _slopes()
			await _jump_beats_the_wait()
			await _rough()
		await _air()
		await _near_ground()
		await _with_a_jump()
	Engine.physics_ticks_per_second = 90
	_game.free()
	quit(_t.verdict())


# `at` is the middle of its upper face.
func _slab(at: Vector3, size: Vector3, pitch: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_ctx.root.add_child(body)
	var turned := Basis(Vector3.RIGHT, pitch)
	body.global_transform = Transform3D(turned, at - turned.y * size.y * 0.5)


# One surface without seams: flat, a climb, a round end to it, and a flat top.
func _build_hill() -> void:
	var faces := PackedVector3Array()
	var from := -20.0
	var low := 0.0
	while from < HILL_END:
		var to := minf(from + (0.5 if from >= HILL_CLIMB and from < HILL_TOP else FLAT + 20.0 if from < FLAT else 20.0), HILL_END)
		var steep := clampf((HILL_TOP - (from + to) * 0.5) / HILL_ROUND, 0.0, 1.0) if from >= FLAT else 0.0
		var high := low + tan(deg_to_rad(HILL_PITCH)) * steep * (to - from)
		var near := HEADING * from + Vector3.UP * low
		var far := HEADING * to + Vector3.UP * high
		var side := Vector3.RIGHT * 6.0
		faces.append_array([near - side, far - side, far + side, near - side, far + side, near + side])
		from = to
		low = high
	_strip(HILL, faces)


func _build_rough() -> void:
	var faces := PackedVector3Array()
	var side := Vector3.RIGHT * 6.0
	var rise := func(far: float) -> float:
		var high := HIGH_BUMP if posmod(floori(far / BUMP_GAP), 3) == 2 else BUMP
		return high * (1.0 - cos(TAU * maxf(0.0, far) / BUMP_GAP))
	var from := -20.0
	while from < ROUGH_END:
		var to := from + 0.25
		var near: Vector3 = HEADING * from + Vector3.UP * rise.call(from)
		var far: Vector3 = HEADING * to + Vector3.UP * rise.call(to)
		faces.append_array([near - side, far - side, far + side, near - side, far + side, near + side])
		from = to
	_strip(ROUGH, faces)


func _strip(at: Vector3, faces: PackedVector3Array) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var surface := ConcavePolygonShape3D.new()
	surface.backface_collision = true
	surface.set_faces(faces)
	shape.shape = surface
	body.add_child(shape)
	_ctx.root.add_child(body)
	body.global_position = at


func _put(at: Vector3, velocity: Vector3) -> void:
	_source.hold = {}
	_source.press = {}
	_player.reset_to(at, velocity)
	_camera.snap(HEADING)
	for i in 2:
		await physics_frame
	_hits.clear()


# One ride over the ramp from `start` metres along the track. `keys` says from the step's number what is held. Returns what happened.
func _ride(keys: Callable, start := 0.0) -> Dictionary:
	await _put(TRACK + HEADING * start + Vector3.UP * 1.02, HEADING * SPEED)
	var out := {"lip": -1, "slams": -1, "top": -INF, "at_lip": 0.0}
	for i in int(3.6 * _hz):
		_source.hold = {"move": Vector2(0.0, 1.0), "brake_held": keys.call(i)}
		await physics_frame
		var state := _player.state
		var far: float = (_player.ball_position() - TRACK).dot(HEADING)
		out.top = maxf(out.top, _player.ball_position().y - TRACK.y)
		if out.lip < 0 and far > FLAT + 4.0 and not state.grounded:
			out.lip = i
			# Along the ground: in this step a slam has already turned the ball down.
			out.at_lip = Vector2(state.velocity.x, state.velocity.z).length()
		if out.slams < 0 and _player.kit.slamming:
			out.slams = i
	out["hits"] = _hits.duplicate()
	return out


func _ramp() -> void:
	var free := await _ride(func(_i: int) -> bool: return false)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: premise: the ball leaves the lip and rises" % _hz, free.lip > 0 and free.top > RAMP * sin(deg_to_rad(PITCH)) + 1.1, "step %d, %.1f m/s, top %.1f m" % [free.lip, free.at_lip, free.top])
	@warning_ignore("return_value_discarded")
	_t.eq("%d Hz: premise: without a press no slam" % _hz, free.slams, -1)
	for early: float in [0.05, 0.2, 0.5]:
		var from: int = free.lip - roundi(early * _hz)
		var ride := await _ride(func(i: int) -> bool: return i >= from)
		var hits: Array[float] = ride.hits
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: pressed %.2f s before the lip and held, it slams in the first free step" % [_hz, early], ride.slams >= 0 and ride.slams - ride.lip in [0, 1], "lip %d, slam %d" % [ride.lip, ride.slams])
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: and lands as one slam with force" % _hz, hits.size() == 1 and hits[0] > 0.0, str(hits))
		print("held %.2f s on the ramp at %d Hz: %.2f m/s at the lip, free %.2f" % [early, _hz, ride.at_lip, free.at_lip])
		@warning_ignore("return_value_discarded")
		if early <= Tuning.SLAM_BRAKE_REST_S:
			@warning_ignore("return_value_discarded")
			_t.check("%d Hz: and so close to the lip it costs no speed and gives none" % _hz, ride.at_lip > free.at_lip * 0.97 and ride.at_lip < free.at_lip * 1.005, "%.2f m/s at the lip, free %.2f" % [ride.at_lip, free.at_lip])
		else:
			@warning_ignore("return_value_discarded")
			_t.check("%d Hz: and so early it brakes on the way" % _hz, ride.at_lip < free.at_lip * 0.95, "%.2f m/s at the lip, free %.2f" % [ride.at_lip, free.at_lip])
	var press: int = free.lip - roundi(0.3 * _hz)
	var tap := await _ride(func(i: int) -> bool: return i >= press and i < press + roundi(0.1 * _hz))
	@warning_ignore("return_value_discarded")
	_t.eq("%d Hz: let go on the way up, it does not slam" % _hz, tap.slams, -1)
	press = free.lip - roundi(0.05 * _hz)
	tap = await _ride(func(i: int) -> bool: return i >= press and i < press + 2)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: a tap right before the lip still slams" % _hz, tap.slams >= 0 and tap.slams - tap.lip in [0, 1], "lip %d, slam %d" % [tap.lip, tap.slams])
	var held := await _ride(func(_i: int) -> bool: return true, FLAT - 4.0)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: a key held since before the climb stays a brake" % _hz, held.slams == -1 and held.lip > 0, "lip %d, slam %d" % [held.lip, held.slams])
	free = await _ride(func(_i: int) -> bool: return false, FLAT - 4.0)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: and brakes on the climb too" % _hz, held.at_lip < free.at_lip * 0.9, "%.2f m/s at the lip, free %.2f" % [held.at_lip, free.at_lip])
	# The slab's near end, with nothing but air behind it.
	await _put(TRACK - HEADING * 34.0 + Vector3.UP * 1.02, -HEADING * SPEED)
	_source.hold = {"brake_held": true}
	var slammed := false
	var free_steps := 0
	for i in roundi(1.4 * _hz):
		await physics_frame
		slammed = slammed or _player.kit.slamming
		free_steps += int(not _player.state.grounded)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: pressed on the flat and held over an edge it stays a brake" % _hz, not slammed and free_steps > 10, "%d free steps" % free_steps)


# Over the hill with the key down from `press` metres along the track on. Returns the speed at the end of its top.
func _over_the_hill(press: float) -> Dictionary:
	await _put(HILL + Vector3.UP * 1.02, HEADING * SPEED)
	var out := {"crest": 0.0, "end": 0.0, "slammed": false, "free": 0, "hop": 0, "waits": INF, "climbs": false}
	var pressed := INF
	for i in int(7.0 * _hz):
		var far: float = (_player.ball_position() - HILL).dot(HEADING)
		_source.hold = {"move": Vector2(0.0, 1.0), "brake_held": far >= press}
		if far >= press:
			pressed = minf(pressed, i)
		await physics_frame
		var state := _player.state
		if out.waits == INF and _player.intent.brake_held:
			out.waits = (i - pressed) / _hz
			out.climbs = state.velocity.y > 0.5
		out.slammed = out.slammed or _player.kit.slamming
		if far > HILL_END + 1.0:
			out.free += int(not state.grounded)
			if out.free > _hz * 0.25:
				break
		elif far > HILL_PRESS and far < HILL_END and not state.grounded:
			out.hop += 1
		if far < HILL_CLIMB:
			out.crest = state.velocity.length()
		elif far < HILL_END:
			out.end = state.velocity.length()
	return out


func _hill() -> void:
	var free := await _over_the_hill(INF)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: premise: the ball rolls over the hill's end without leaving the ground" % _hz, free.hop == 0 and free.free > 0 and free.crest > 8.0, str(free))
	var ride := await _over_the_hill(HILL_PRESS)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: pressed on the climb, it does not brake there" % _hz, ride.crest > free.crest * 0.97 and ride.crest < free.crest * 1.005, "%.2f m/s, free %.2f" % [ride.crest, free.crest])
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: on the flat top the held key is the brake again" % _hz, ride.end < free.end * 0.9, "%.2f m/s at its end, free %.2f" % [ride.end, free.end])
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: and no later than SLAM_BRAKE_REST_S after the press" % _hz, absf(ride.waits - Tuning.SLAM_BRAKE_REST_S) < 2.5 / _hz, "%.3f s" % ride.waits)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: and over the edge behind it no slam" % _hz, not ride.slammed and ride.free > 0, str(ride))
	ride = await _over_the_hill(HILL_EARLY)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: a key held on a long climb is the brake again while the ball still climbs" % _hz,
		ride.climbs and absf(ride.waits - Tuning.SLAM_BRAKE_REST_S) < 2.5 / _hz and not ride.slammed, str(ride))


func _slope_foot(pitch: float) -> Vector3:
	return SLOPES + Vector3.RIGHT * 14.0 * ((GENTLE + STEEP).find(pitch) - 2)


func _up_slope(pitch: float) -> Vector3:
	return HEADING.rotated(Vector3.RIGHT, deg_to_rad(pitch))


# Uphill with no key but the slam's, down after a moment and held until the ball stands.
func _slopes() -> void:
	for pitch: float in GENTLE + STEEP:
		var up := _up_slope(pitch)
		await _put(_slope_foot(pitch) + Vector3.UP * (1.0 / cos(deg_to_rad(pitch)) + 0.01), up * SLOPE_SPEED)
		for i in roundi(0.3 * _hz):
			await physics_frame
		var from := _player.ball_position()
		var fast := _player.state.velocity.length()
		_source.hold = {"brake_held": true}
		var brakes := -1
		for i in 4 * _hz:
			await physics_frame
			if brakes < 0 and _player.intent.brake_held:
				brakes = i
			if _player.state.velocity.dot(up) < 0.3:
				break
		var far := (_player.ball_position() - from).dot(up)
		print("%.1f degrees at %d Hz: from %.1f m/s it brakes after %.2f s and stands after %.1f m" % [pitch, _hz, fast, float(brakes) / _hz, far])
		if GENTLE.has(pitch):
			@warning_ignore("return_value_discarded")
			_t.check("%d Hz: on a hill of %.1f degrees the key brakes at once" % [_hz, pitch], brakes == 0, "after %d steps" % brakes)
		else:
			@warning_ignore("return_value_discarded")
			_t.check("%d Hz: on a ramp of %.1f degrees it waits a moment first" % [_hz, pitch], absf(float(brakes) / _hz - Tuning.SLAM_BRAKE_REST_S) < 2.5 / _hz, "after %d steps" % brakes)
			@warning_ignore("return_value_discarded")
			_t.check("%d Hz: and on %.1f degrees it still stands within 10 m" % [_hz, pitch], far < 10.0, "%.1f m" % far)


# How high a jump on the climb rises over the ramp, with the slam's key held since `held_s` before it, below zero without.
func _jump_uphill(pitch: float, held_s: float) -> Dictionary:
	var up := _up_slope(pitch)
	var over := up.cross(Vector3.LEFT).normalized() if up.cross(Vector3.LEFT).y > 0.0 else up.cross(Vector3.RIGHT).normalized()
	await _put(_slope_foot(pitch) + Vector3.UP * (1.0 / cos(deg_to_rad(pitch)) + 0.01), up * SLOPE_SPEED)
	for i in roundi(0.3 * _hz):
		await physics_frame
	if held_s >= 0.0:
		_source.hold = {"brake_held": true}
		for i in roundi(held_s * _hz):
			await physics_frame
	var from := (_player.ball_position()).dot(over)
	_source.press = {"jump_pressed": true}
	var top := 0.0
	var slammed := false
	for i in roundi(0.6 * _hz):
		await physics_frame
		top = maxf(top, _player.ball_position().dot(over) - from)
		slammed = slammed or _player.kit.slamming
	return {"top": top, "slammed": slammed}


func _jump_beats_the_wait() -> void:
	for pitch: float in [8.0, 12.0]:
		var alone := await _jump_uphill(pitch, -1.0)
		for held_s: float in [0.1, 0.4, 0.75]:
			var ride := await _jump_uphill(pitch, held_s)
			@warning_ignore("return_value_discarded")
			_t.check("%d Hz: a jump on %.0f degrees, %.2f s after the slam's key went down, still rises" % [_hz, pitch, held_s],
				alone.top > 1.0 and not ride.slammed and ride.top > alone.top * 0.9, "%.2f m, alone %.2f" % [ride.top, alone.top])


# Pressed on the ground just past a bump: a brake, also when a later bump throws the ball up a little.
func _rough() -> void:
	for speed: float in [16.0, 25.0]:
		var after := 0
		var slams := 0
		for bump in 6:
			await _put(ROUGH - HEADING * 16.0 + Vector3.UP * 1.02, HEADING * speed)
			var rose := -1
			var met := 0
			var pressed := false
			for i in int(3.0 * _hz):
				_source.hold = {"move": Vector2(0.0, 1.0), "brake_held": pressed}
				await physics_frame
				var state := _player.state
				if (_player.ball_position() - ROUGH).dot(HEADING) > ROUGH_END - 4.0:
					break
				if state.grounded and state.velocity.y > 0.5:
					rose = i
				elif not pressed and state.grounded and rose >= 0 and i - rose <= maxi(1, roundi(_hz / 30.0)):
					rose = -1
					pressed = met == bump
					met += 1
				if pressed and _player.kit.slamming:
					slams += 1
					break
			after += int(pressed)
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: premise: at %.0f m/s there are bumps to press after" % [_hz, speed], after >= 4, "%d of 6" % after)
		@warning_ignore("return_value_discarded")
		_t.eq("%d Hz: at %.0f m/s a press right after a bump in level ground is a brake" % [_hz, speed], slams, 0)


func _air() -> void:
	for up: float in [12.0, 6.0, 0.0, -6.0]:
		await _put(FLOOR + Vector3.UP * 9.0, HEADING * 15.0 + Vector3.UP * up)
		var before: Vector3 = _player.state.velocity
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: premise: the ball flies at %.0f m/s upward" % [_hz, up], absf(before.y - up) < 2.0 and not _player.state.grounded, "%.1f" % before.y)
		_source.hold = {"brake_held": true}
		for i in 2:
			await physics_frame
		var after: Vector3 = _player.state.velocity
		var side := Vector2(after.x, after.z).length() / Vector2(before.x, before.z).length()
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: pressed in the air at %.0f m/s upward, it goes down at once" % [_hz, up], _player.kit.slamming and after.y < minf(0.0, before.y), "%.1f to %.1f m/s" % [before.y, after.y])
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: and keeps its sideways speed" % _hz, absf(side - 1.0) < 0.01, "%.3f" % side)
		for i in roundi(1.0 * _hz):
			await physics_frame
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: and lands as one slam" % _hz, _hits.size() == 1 and _hits[0] > 0.0, str(_hits))


# From a gap no wider than one, two or a few steps of falling.
func _near_ground() -> void:
	var full := 0.0
	await _put(FLOOR + Vector3.UP * 13.0, HEADING * 8.0)
	_source.hold = {"brake_held": true}
	for i in _hz:
		await physics_frame
	full = _hits[0] if _hits.size() == 1 else 0.0
	for gap: float in [0.14, 0.16, 0.2, 0.3, 0.5]:
		for up: float in [6.0, 2.0, 0.5]:
			# So low and so slow the ball still stands on the ground, and a press there is the brake.
			if gap < 0.2 and up < 1.0:
				continue
			_source.hold = {}
			_player.reset_to(FLOOR + Vector3.UP * (1.0 + gap), HEADING * 8.0 + Vector3.UP * up)
			_hits.clear()
			_source.hold = {"brake_held": true}
			var touched := -1
			for i in roundi(0.5 * _hz):
				await physics_frame
				if touched < 0 and not _hits.is_empty():
					touched = i
			@warning_ignore("return_value_discarded")
			_t.check("%d Hz: pressed %.2f m over the ground while rising at %.1f m/s, one short slam" % [_hz, gap, up],
				_hits.size() == 1 and _hits[0] > 0.0 and _hits[0] < full, "%s after %d steps, a full one %.1f" % [_hits, touched, full])
			_source.hold = {}
			for i in 3:
				await physics_frame


func _hop(jump_at: int, slam_at: int) -> Dictionary:
	await _put(FLOOR + Vector3.UP * 1.02, Vector3.ZERO)
	for i in roundi(0.15 * _hz):
		await physics_frame
	_hits.clear()
	var top := 0.0
	var slammed := false
	for i in _hz:
		if i == jump_at:
			_source.press = {"jump_pressed": true}
		_source.hold = {"brake_held": true} if slam_at >= 0 and i >= slam_at else {}
		await physics_frame
		top = maxf(top, _player.ball_position().y - FLOOR.y - 1.0)
		slammed = slammed or _player.kit.slamming
	return {"top": top, "slammed": slammed, "hits": _hits.duplicate()}


func _with_a_jump() -> void:
	var alone := await _hop(2, -1)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: premise: a jump alone rises" % _hz, alone.top > 1.5, "%.2f m" % alone.top)
	var later := roundi(0.05 * _hz)
	var after := await _hop(2, 2 + later)
	var hits: Array[float] = after.hits
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: slam right after the jump: down at once" % _hz, after.slammed and hits.size() == 1 and after.top < alone.top * 0.5, "%.2f m, alone %.2f, %s" % [after.top, alone.top, after.hits])
	var same := await _hop(2, 2)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: both in one step: the slam wins" % _hz, same.slammed and same.top < alone.top * 0.5, "%.2f m, alone %.2f, %s" % [same.top, alone.top, same.hits])
	var before := await _hop(2 + later, 2)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: a key held since before the jump takes nothing from it" % _hz, not before.slammed and before.top > alone.top * 0.97, "%.2f m, alone %.2f" % [before.top, alone.top])
	for order: Array in [[0, 0], [0, 1], [1, 0]]:
		await _put(FLOOR + Vector3.UP * 6.0, HEADING * 5.0)
		var start: float = _player.ball_position().y
		var highest := start
		for i in roundi(_hz * 0.5):
			if i == order[0]:
				_source.press = {"jump_pressed": true}
			_source.hold = {"brake_held": true} if i >= order[1] else {}
			await physics_frame
			highest = maxf(highest, _player.ball_position().y)
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: in the air, jump in step %d and slam in step %d, no climb" % [_hz, order[0], order[1]], highest - start < (0.3 if order[0] < order[1] else 0.05), "%.2f m up" % (highest - start))
