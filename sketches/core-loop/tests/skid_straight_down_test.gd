extends "res://tests/machine_on_ball_test.gd"
# smoke: solo fixed-fps=60 timeout=120s

# A smash straight down skids where the player looks, however the ball lies and though the ground here leans a little. One that comes down on a way of its own keeps
# that way.

const ClassDef := preload("res://src/core/class_def.gd")
const Ball := preload("res://src/movement/player_ball.gd")
const Events := preload("res://src/core/game_events.gd")
const Scripted := preload("res://src/movement/intent.gd")

const LOOKS: Array[float] = [0.0, 1.9, -2.5]
const LIES: Array[Vector3] = [Vector3(0.0, 0.7, 0.0), Vector3(2.0, 1.0, -0.6)]
const HEIGHT := 9.0

var _smashed := false


func _suite() -> String:
	return "skid_straight_down_test"


func _all() -> void:
	var ball: Ball = _game.player
	ball.fit_class(ClassDef.by_id("runner_gunner"))
	var events: Events = _game.events
	var _linked := events.skid_smashed.connect(func(_at: Vector3, _pushed: int) -> void: _smashed = true)
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		for look: float in LOOKS:
			var seen := Vector3.FORWARD.rotated(Vector3.UP, look)
			for lie: Vector3 in LIES:
				var way := await _smash(look, lie, Vector3.ZERO)
				var _ok: Variant = _t.check("%d Hz, looking %.1f, lying %s: it skids where the player looks" % [hz, look, lie], way.length() > 3.0 and way.normalized().dot(seen) > 0.99, str(way))
			for along: float in [2.0, 14.0]:
				var kept := await _smash(look, LIES[1], Vector3.RIGHT * along)
				var _kept: Variant = _t.check("%d Hz, looking %.1f: a smash with %.0f m/s of its own keeps its way" % [hz, look, along], kept.normalized().dot(Vector3.RIGHT) > 0.99, str(kept))


func _smash(look: float, lie: Vector3, along: Vector3) -> Vector3:
	var ball: Ball = _game.player
	var keys: Scripted.Scripted = ball.source
	keys.hold = {}
	ball.reset_to(_spot("open") + Vector3.UP * HEIGHT, along)
	var body: Node3D = ball.body()
	body.global_basis = Basis.from_euler(lie)
	_game.camera.yaw = look
	_smashed = false
	for i in 3:
		await physics_frame
	keys.hold = {"brake_held": true}
	for i in Engine.physics_ticks_per_second * 2:
		await physics_frame
		if _smashed:
			break
	for i in 3:
		await physics_frame
	keys.hold = {}
	return ball.planar_velocity()
