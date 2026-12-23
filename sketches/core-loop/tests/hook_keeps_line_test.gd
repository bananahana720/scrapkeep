extends SceneTree

# Where the fight wants the ball to roll through the Warden, a hook on it may add speed but never turns the ball.
# PLANT --plant-old-pull -> [the hook never turns the ball]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Augments := preload("res://src/movement/augments.gd")
const Intent := preload("res://src/movement/intent.gd")
const Warden := preload("res://src/combat/warden.gd")

const RATES := [60, 90, 120]
const SPACING := 90.0
const SETTLE_S := 0.1
const RUN_S := 2.0
# Speed, how far beside the way the Warden hangs, how high, and when the hook lets go (never: 9).
const RUNS := [[8.0, 8.0, 9.0, 9.0], [20.0, 8.0, 9.0, 9.0], [32.0, 5.0, 6.0, 9.0], [20.0, 0.0, 9.0, 9.0], [20.0, 8.0, 9.0, 0.02], [20.0, 8.0, 9.0, 0.5]]


class Big extends StaticBody3D:
	var radius := 2.8
	var kind := "warden"
	var threat_level := 1.0
	var spec := {}
	var open := true

	func anchor_point(_point: Vector3, _from = null) -> Vector3:
		return global_position

	func anchor_velocity() -> Vector3:
		return Vector3.ZERO

	func draws_hook() -> bool:
		return open

	func hook_keeps_line() -> bool:
		return not T.plant_active("--plant-old-pull")


class Fight:
	func laid_open() -> bool:
		return true


var t := T.new("hook_keeps_line_test")
var _rate := -1
var _tick := 0
var _balls := []


func _initialize() -> void:
	var warden := Warden.new()
	t.check("the hook pulls on every other Warden as before", not warden.hook_keeps_line())
	warden.mount_driver = Fight.new()
	t.check("one the ball rolls through says so", warden.hook_keeps_line())
	warden.free()
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	root.add_child(ground)


func _ball(lane: int, run: Array, hooks: bool, closes := false) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var events := GameEvents.new()
	world.add_child(events)
	var player := PlayerBall.new()
	world.add_child(player)
	player.setup(Tuning.new(), events, Vector3.ZERO)
	var source := Intent.Scripted.new()
	player.source = source
	var at := Vector3(SPACING * (lane - 3), 1.02, 0)
	var big := Big.new()
	big.add_to_group("enemy")
	big.add_to_group(Augments.ANCHOR_GROUP)
	big.collision_layer = Augments.ENEMY_MASK
	world.add_child(big)
	big.global_position = at + Vector3(run[1], run[2], -24.0)
	player.drive_basis = Basis.IDENTITY
	player.reset_to(at, Vector3(0, 0, -run[0]))
	_balls.append({"player": player, "source": source, "world": world, "big": big, "run": run, "hooks": hooks, "closes": closes,
		"aside": 0.0, "swing": 0.0, "from_x": at.x, "slowest": INF, "ended": ""})


func _physics_process(_delta: float) -> bool:
	if _balls.is_empty():
		_rate += 1
		if _rate >= RATES.size():
			quit(t.verdict())
			return true
		Engine.physics_ticks_per_second = RATES[_rate]
		_tick = 0
		for lane in RUNS.size():
			_ball(lane, RUNS[lane], true)
			_ball(lane, RUNS[lane], false)
		_ball(RUNS.size(), RUNS[1], true, true)
	_tick += 1
	var hz: int = RATES[_rate]
	var settle := roundi(SETTLE_S * hz)
	for ball in _balls:
		_step(ball, hz, settle)
	if _tick < settle + roundi(RUN_S * hz):
		return false
	_judge(hz)
	for ball in _balls:
		ball["world"].queue_free()
	_balls = []
	return false


func _step(ball: Dictionary, hz: int, settle: int) -> void:
	var player = ball["player"]
	if _tick < settle:
		return
	var let_go: int = settle + roundi(ball["run"][3] * hz)
	if _tick == settle and ball["hooks"]:
		player.grapple_to(ball["big"].global_position, Vector3.UP, ball["big"])
	if _tick == settle + roundi(0.3 * hz) and ball["closes"]:
		ball["big"].open = false
	ball["source"].hold = {"harpoon_held": ball["hooks"] and _tick < let_go}
	if _tick == let_go:
		ball["source"].press = {"harpoon_released": true}
	var v: Vector3 = player.state.velocity
	ball["aside"] = maxf(ball["aside"], maxf(absf(v.x), v.y))
	ball["slowest"] = minf(ball["slowest"], v.length())
	ball["swing"] = maxf(ball["swing"], player.state.swing)
	if ball["ended"] == "" and ball["hooks"] and _tick > settle and not player.kit.hooked:
		ball["ended"] = player.kit.line_end
		ball["ended_z"] = player.ball_position().z
		ball["ended_s"] = float(_tick - settle) / hz


func _judge(hz: int) -> void:
	for i in RUNS.size():
		var with: Dictionary = _balls[i * 2]
		var free: Dictionary = _balls[i * 2 + 1]
		var run: Array = RUNS[i]
		var name := "%d Hz, %.0f m/s, Warden %.0f m aside, let go at %.2f s" % [hz, run[0], run[1], run[3]]
		t.check("the hook never turns the ball", with["aside"] <= free["aside"] + 0.02, "%s: %.2f m/s aside, %.2f without" % [name, with["aside"], free["aside"]])
		t.check("nor slows it", with["slowest"] >= free["slowest"] - 0.02, "%s: %.2f m/s, %.2f without" % [name, with["slowest"], free["slowest"]])
		t.check("W steers as without a rope", with["swing"] == 0.0, "%s: %.2f" % [name, with["swing"]])
		if run[3] > RUN_S and run[0] > 15.0:
			t.check("the line ends where the ball has passed", with["ended"] == "passed" and absf(with["ended_z"] + 24.0) < 1.5,
				"%s: %s at %.1f m" % [name, with["ended"], -with.get("ended_z", 0.0)])
	t.check("a slow ball is pulled up to speed", _balls[0]["player"].state.velocity.length() > _balls[1]["player"].state.velocity.length() + 3.0,
		"%d Hz: %.1f m/s, %.1f without" % [hz, _balls[0]["player"].state.velocity.length(), _balls[1]["player"].state.velocity.length()])
	var closed: Dictionary = _balls[-1]
	t.check("the line ends when the Warden is no target any more", closed["ended"] == "passed" and absf(closed.get("ended_s", 0.0) - 0.3) < 0.05,
		"%d Hz: %s after %.2f s" % [hz, closed["ended"], closed.get("ended_s", 0.0)])
