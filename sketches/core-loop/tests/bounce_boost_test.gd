extends SceneTree
# smoke: fixed-fps=60
# guards: src/movement/ball_rules.gd boost_way
# A boost pressed right after the ball has bounced off a wall goes with the bounce, though the key still holds towards the
# wall. It went back into the wall and cost nearly all the speed. A quarter of a second later the key wins again.
# PLANT --plant-forgets -> [a boost on the bounce goes with it]
const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const RATES := [60, 90, 120]
const SPEEDS := [12.0, 16.0, 28.0]
# How far off head-on the ball meets the wall, and the time from the bounce to the press.
const ASIDE_DEG := [0.0, 40.0]
const PRESSES_S := [0.0, 0.05, 0.1, 0.2]
const LATE_S := 0.4
const LEAST_GAIN := 4.0
const WALL_Z := -8.0

var t := T.new("bounce_boost_test")
var _player: PlayerBall
var _source := Intent.Scripted.new()
var _bounced := false


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	var _wired := events.bumped.connect(func(_at: Vector3, _normal: Vector3, _speed: float) -> void: _bounced = true)
	_player = PlayerBall.new()
	root.add_child(_player)
	_player.setup(Tuning.new(), events, Vector3.UP)
	_player.fit_class(ClassDef.by_id("pylon_engineer"))
	_player.source = _source
	_solid(Vector3(600.0, 2.0, 600.0), Vector3.DOWN)
	_solid(Vector3(600.0, 20.0, 2.0), Vector3(0.0, 10.0, WALL_Z - 1.0))
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			for aside: float in ASIDE_DEG:
				if speed * cos(deg_to_rad(aside)) < 11.0:
					continue
				var least := INF
				var said := ""
				for wait: float in PRESSES_S:
					var free := await _off_the_wall(hz, speed, aside, wait, false)
					var out := await _off_the_wall(hz, speed, aside, wait, true)
					least = minf(least, out.length() - free.length() if out.z > 0.0 else -INF)
					said += "  %.2f s: %.1f, without %.1f" % [wait, out.length(), free.length()]
				var _on := t.check("a boost on the bounce goes with it", least >= LEAST_GAIN, "%d Hz, %.0f m/s, %.0f degrees aside, m/s%s" % [hz, speed, aside, said])
		var late := await _off_the_wall(hz, 28.0, 0.0, LATE_S, true)
		var _back := t.check("later the held key wins", late.z < 0.0, "%d Hz: %.1f m/s off the wall" % [hz, late.z])
	quit(t.verdict())


# How it moves a tenth of a second after the press, with W held towards the wall all the while.
func _off_the_wall(hz: int, speed: float, aside: float, wait: float, boosts: bool) -> Vector3:
	_source.hold = {}
	_bounced = false
	_player.reset_to(Vector3(0.0, Tuning.RADIUS + 0.02, 2.0), Vector3(0.0, 0.0, -speed).rotated(Vector3.UP, deg_to_rad(aside)))
	_player.abilities.refill()
	_player.state.boost_cooldown = 0.0
	_source.hold = {"move": Vector2(0.0, 1.0)}
	for tick in 2 * hz:
		await physics_frame
		if _bounced:
			break
	for tick in roundi(wait * hz):
		await physics_frame
	if T.plant_active("--plant-forgets"):
		_player.state.bounce_off(Vector3.ZERO, 0.0)
	if boosts:
		_source.press = {"shift_pressed": true}
	for tick in roundi(0.1 * hz):
		await physics_frame
	return _player.state.velocity


func _solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
