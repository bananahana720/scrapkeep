extends SceneTree
# smoke: solo timeout=240s fixed-fps=15 (every wait is counted in physics frames)

# The real ball on the bank of the Flume's drum, with no line and no push from the fight, at 60, 90 and 120 Hz.
#   round  sent along the bank at 15, 20, 25 and 30 m/s with the stick held along the bank, it comes half way round, stays
#          below the drum's edge and keeps four fifths of the speed the flat floor would have left it in the same time
#   corner sent along the bank through the corner beside the way out, from either side, it never falls below three fifths
#          of the speed it was sent with: the end of the bank is no hole that it drops into and has to climb out of
#   foot   rolled straight at the bank it keeps its energy where the floor starts to curve: no kink
#   back   rolled straight up the bank at 30 m/s it comes back down to the floor
#   zip    the line from the yard lets go outside the rim, and the ball drops into the drum past the pump's foot

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEEDS := [15.0, 20.0, 25.0, 30.0]
const START := deg_to_rad(75.0)
const START_M := 31.0
const KEEPS := 0.8
# From where the bank starts beside the way out to past the corner.
const CORNER := [deg_to_rad(0.0), deg_to_rad(105.0)]
const CORNER_MPS := 20.0
const CORNER_KEEPS := 0.6
const GRAVITY := 26.0
const ZIP := "forecourt_headhouse_zip"
const PUMP_FOOT := 7.8
# The ball with its shell, 1.15 m, and half a metre of air.
const PASSES := 1.65
# Where the boarded gate's ramp lets a ball go.
const RAMP_EXIT := Vector2(222.0, 432.0)

var _t: T
var _game
var _source := Intent.Scripted.new()
var _middle: Vector2
var _floor := 0.0


func _initialize() -> void:
	_t = T.new("flume_drum_ride_test")
	if _t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	_t.eq("the Flume is up", _game.ctx.terrain.map().title, "park_flume")
	for row: Dictionary in _game.ctx.terrain.map().park.park_rows:
		if row["id"] == "head_house_drum":
			_middle = Vector2(row["at"][0], row["at"][1])
	_floor = _game.ctx.terrain.height(_middle.x, _middle.y)
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		for speed: float in SPEEDS:
			await _round(rate, speed)
			await _foot(rate, speed)
		await _corner(rate, CORNER[0], CORNER[1])
		await _corner(rate, CORNER[1], CORNER[0])
		await _back(rate)
		await _zip(rate)
	Engine.physics_ticks_per_second = 90
	_game.free()
	quit(_t.verdict())


func _place(angle: float, radius: float, way: Vector2, speed: float) -> void:
	var at := _middle + Vector2.from_angle(angle) * radius
	var ground: float = _game.ctx.terrain.height(at.x, at.y)
	_game.player.reset_to(Vector3(at.x, ground + 1.02, at.y), Vector3(way.x, 0.0, way.y) * speed)


func _from_middle() -> Vector2:
	var ball: Vector3 = _game.player.ball_position()
	return Vector2(ball.x, ball.z) - _middle


func _hold(way: Vector2) -> void:
	var yaw: float = _game.camera.yaw
	var want := Vector3(way.x, 0.0, way.y)
	_source.hold = {"move": Vector2(want.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), want.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).normalized()}


func _speed() -> float:
	return _game.player.body().linear_velocity.length()


func _round(rate: int, speed: float) -> void:
	_place(START, START_M, Vector2.from_angle(START + PI * 0.5), speed)
	var turned := 0.0
	var before := _from_middle()
	var top := -INF
	var widest := 0.0
	var ticks := 0
	while turned < PI and ticks < rate * 12:
		_hold(before.normalized().rotated(PI * 0.5))
		await physics_frame
		ticks += 1
		var now := _from_middle()
		turned += before.angle_to(now)
		before = now
		top = maxf(top, _game.player.ball_position().y - _floor)
		widest = maxf(widest, now.length())
	_source.hold = {}
	var left := _speed()
	var flat := await _flat(rate, speed, ticks)
	print("  round %d Hz %.0f m/s: %.0f deg in %.2f s, out to %.1f m, up to %.1f m, leaves with %.1f m/s, flat floor %.1f m/s" % [
			rate, speed, rad_to_deg(turned), float(ticks) / rate, widest, top, left, flat])
	_t.check("%d Hz, %.0f m/s: half way round" % [rate, speed], turned >= PI, "%.0f degrees" % rad_to_deg(turned))
	_t.check("%d Hz, %.0f m/s: below the edge" % [rate, speed], top < 13.0, "%.1f m up" % top)
	_t.check("%d Hz, %.0f m/s: keeps its speed" % [rate, speed], left >= flat * KEEPS, "%.1f m/s left, %.1f on the flat" % [left, flat])


func _corner(rate: int, from: float, to: float) -> void:
	var hand := signf(to - from)
	_place(from, START_M, Vector2.from_angle(from + hand * PI * 0.5), CORNER_MPS)
	var turned := 0.0
	var before := _from_middle()
	var slowest := INF
	var ticks := 0
	while turned < absf(to - from) and ticks < rate * 6:
		_hold(before.normalized().rotated(hand * PI * 0.5))
		await physics_frame
		ticks += 1
		var now := _from_middle()
		turned += before.angle_to(now) * hand
		before = now
		slowest = minf(slowest, _speed())
	_source.hold = {}
	var case := "%d Hz: through the corner from %.0f to %.0f degrees" % [rate, rad_to_deg(from), rad_to_deg(to)]
	_t.check(case, turned >= absf(to - from) and slowest >= CORNER_MPS * CORNER_KEEPS, "%.0f degrees in %.2f s, slowest %.1f m/s" % [rad_to_deg(turned), float(ticks) / rate, slowest])


# What a ball sent off at `speed` still has after that many ticks straight on over the flat floor. The floor is short,
# so it starts again on the near side with the speed it had.
func _flat(rate: int, speed: float, ticks: int) -> float:
	_place(PI, 24.0, Vector2.RIGHT, speed)
	for tick in ticks:
		_hold(Vector2.RIGHT)
		await physics_frame
		if _from_middle().x > 24.0:
			_place(PI, 24.0, Vector2.RIGHT, _speed())
	_source.hold = {}
	_t.check("%d Hz, %.0f m/s: the reference stays on the flat" % [rate, speed], _from_middle().length() < 27.0)
	return _speed()


func _foot(rate: int, speed: float) -> void:
	_place(PI, 20.0, Vector2.LEFT, speed)
	var entry := -1.0
	for tick in rate * 3:
		await physics_frame
		var out := _from_middle().length()
		var energy: float = 0.5 * _speed() * _speed() + GRAVITY * _game.player.ball_position().y
		if entry < 0.0 and out >= 26.5:
			entry = energy
		if out >= 32.0:
			var lost := (entry - energy) / (0.5 * speed * speed)
			print("  foot %d Hz %.0f m/s: loses %.1f %% of its energy from 26.5 to 32 m" % [rate, speed, lost * 100.0])
			_t.check("%d Hz, %.0f m/s: no kink at the foot" % [rate, speed], lost < 0.12, "%.3f lost" % lost)
			return
	_t.check("%d Hz, %.0f m/s: reaches the bank" % [rate, speed], false, "%.1f m out" % _from_middle().length())


func _back(rate: int) -> void:
	_place(PI + 0.75, 20.0, Vector2.from_angle(PI + 0.75), 30.0)
	var top := -INF
	for tick in rate * 12:
		await physics_frame
		top = maxf(top, _game.player.ball_position().y - _floor)
		if tick > rate and _from_middle().length() < 27.0:
			break
	print("  back %d Hz: up to %.1f m, then %.1f m from the middle" % [rate, top, _from_middle().length()])
	_t.check("%d Hz: a ball sent into the corner comes back" % rate, top < 13.0 and _from_middle().length() < 27.0,
			"%.1f m up, %.1f m out" % [top, _from_middle().length()])


func _zip(rate: int) -> void:
	for ticks in rate * 3:
		await physics_frame
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	for cable: Dictionary in _game.world.contraptions[_game.ctx.terrain.stage].cables:
		if cable["spec"]["id"] == ZIP:
			from = cable["from"]
			to = cable["to"]
	var mast := Vector2(to.x, to.z)
	_t.check("the line's tower stands outside the drum", absf(mast.x - _middle.x) > 39.0 or absf(mast.y - _middle.y) > 39.0, str(mast))
	_t.check("and clear of the ramp's exit", mast.distance_to(RAMP_EXIT) >= 12.0)
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
	_game.player.reset_to(from, way * 22.0)
	var nearest := INF
	var landed := Vector2.INF
	var lost := 0.0
	var before := 22.0
	for tick in rate * 9:
		await physics_frame
		var out := _from_middle()
		var fast := Vector2(_game.player.body().linear_velocity.x, _game.player.body().linear_velocity.z).length()
		if landed == Vector2.INF:
			lost = maxf(lost, before - fast)
			if out.length() < 45.0 and _game.player.ball_position().y < _floor + 6.0 and _game.player.state.grounded:
				landed = out
		before = fast
		nearest = minf(nearest, out.length())
		if landed != Vector2.INF and out.length() > nearest + 4.0:
			break
	print("  zip %d Hz: lands %.1f m from the middle at %s, passes at %.1f m, biggest loss in one tick %.1f m/s" % [rate, landed.length(), str(landed), nearest, lost])
	_t.check("%d Hz: the line drops the ball into the drum" % rate, landed != Vector2.INF)
	_t.check("%d Hz: nothing stands in its way" % rate, lost < 6.0, "%.1f m/s lost" % lost)
	_t.check("%d Hz: it rolls past the pump with half a metre of air" % rate, nearest >= PUMP_FOOT + PASSES, "%.2f m from the foot" % (nearest - PUMP_FOOT))
