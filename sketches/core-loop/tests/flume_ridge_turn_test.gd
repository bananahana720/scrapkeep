extends SceneTree
# smoke: timeout=1500s fixed-fps=90 --table=park (the real Flume, 60, 90 and 120 Hz)

# The north end of the Flume's east ridge (park_flume.json weir_wall_ne_plug and weir_wall_ne_turn). A ball that rolled
# off the start plateau's north-east corner and on along the map's edge slipped over the ridge's low end, onto empty land
# with no way back. The ridge now runs on past the edge, and its foot is a long curve.
# - From four places on the plateau, at two speeds, steered straight at the ridge or left alone, no ball gets behind it.
# - The curve leads every steered ball round, out towards the valley, and none is put back by the game.
# - It keeps its speed: at least KEEPS of what the same ball has after the same time on level ground.
# Planted by hand: the ground before this change (git checkout of the park's layout and its baked maps) -> balls end behind the ridge.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 2
const RATES := [60, 90, 120]
const FROM_X := -385.0
const LINES_Z := [-764.0, -770.0, -776.0, -779.0]
const SPEEDS := [14.0, 26.0]
const KEEPS := 0.95
const ROLL_S := 16.0
# The crest is at x -205 and more all along the turn. Whoever is past it is on his way to the empty land.
const CREST_X := -205.0
# Where the curve is behind the ball: it goes south, clear of the map's edge.
const TURNED_Z := -735.0
const LEVEL_Y := 69.0 + Tuning.RADIUS
const LEVEL_M := 0.15
const JUMPED_M := 5.0

var _t := T.new("flume_ridge_turn_test")
var _src := Intent.Scripted.new()
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var before := Engine.physics_ticks_per_second
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _src
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 300:
		await physics_frame
	_game.run.set_max_hp(999999.0)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			for z: float in LINES_Z:
				for steered: bool in [true, false]:
					await _line(hz, speed, z, steered)
	Engine.physics_ticks_per_second = before
	_game.free()
	await process_frame
	quit(_t.verdict())


func _line(hz: int, speed: float, z: float, steered: bool) -> void:
	var who := "%d Hz, %.0f m/s, z %.0f, %s" % [hz, speed, z, "steered at the ridge" if steered else "left alone"]
	_src.hold = {}
	var way := Vector3.RIGHT * speed
	_game.player.reset_to(_game.ctx.terrain.drop_point(FROM_X, z, Tuning.RADIUS + 0.05), way)
	_game.player.set_velocity_now(way)
	_game.camera.snap(way)
	var last: Vector3 = _game.player.shown_position()
	var far := last.x
	var fetched := false
	var level := []
	var turned := -1
	for tick in int(ROLL_S * hz):
		_src.hold = {"move": _stick(Vector3.RIGHT)} if steered else {}
		await physics_frame
		var at: Vector3 = _game.player.shown_position()
		fetched = fetched or at.distance_to(last) > JUMPED_M
		last = at
		far = maxf(far, at.x)
		var pace: float = _game.player.state.velocity.length()
		if at.x > -330.0 and at.z < TURNED_Z and absf(at.y - LEVEL_Y) < LEVEL_M and _game.player.state.velocity.x > absf(_game.player.state.velocity.z) * 4.0:
			level.append([tick, pace])
		if at.z > TURNED_Z:
			turned = tick
			break
	_t.check(who + ": stays on this side of the ridge", far < CREST_X and not fetched, "got to x %.0f, ends at %s, put back %s" % [far, last.round(), fetched])
	# A ball left alone from the slow start has run out before it is round.
	if turned < 0:
		_t.check(who + ": comes round the curve", not steered and speed < SPEEDS[-1], "ends at %s" % last.round())
		return
	# What a second on level ground costs this ball, from the stretch before the curve.
	var first: Array = level[0]
	var end: Array = level[-1]
	var share := pow(end[1] / first[1], 1.0 / maxf(1.0, end[0] - first[0]))
	# Height is speed put by: it comes back when the ball rolls down.
	var fall := maxf(0.0, last.y - LEVEL_Y)
	var pace_now := sqrt(pow(_game.player.state.velocity.length(), 2.0) + 2.0 * _game.ctx.tuning.f("gravity") * fall)
	var due: float = end[1] * pow(share, turned - end[0])
	_t.check(who + ": keeps its speed round the curve", pace_now >= due * KEEPS, "%.1f m/s, %.1f on level ground, %.1f m up" % [pace_now, due, fall])


func _stick(wish: Vector3) -> Vector2:
	var yaw: float = _game.camera.yaw
	return Vector2(wish.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), wish.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).normalized()
