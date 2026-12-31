extends SceneTree
# guards: src/combat/tarn_claw.gd _step_pendulum_guard step
# guards: src/combat/weapons.gd burst
# smoke: timeout=120s fixed-fps=90
# PLANT --plant-push-at-once -> [the key against a swing of 12 m/s never throws the ball, 90 Hz]

# Tarn hangs on a hook in the air and holds a side key for 0.6 s. Against the swing the ball turns and settles at the
# speed of the strafe; with the swing a faster ball keeps what it has. At 60, 90 and 120 Hz, with the real ball.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEEDS := [12.0, 30.0]
const TARN := "tarn"
const HOLD_S := 0.6
const ROPE_M := 11.0
const HIGH := Vector3(0.0, 400.0, 0.0)
const OVER := 4.0
# What the rope and gravity take from the ball meanwhile.
const KEEPS := 0.9

var t := T.new("tarn_swing_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(ClassDef.all().find_custom(func(pilot) -> bool: return String(pilot.id) == TARN))
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	t.eq("Tarn plays", String(_game.player.class_def.id), TARN)
	var original := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
			await physics_frame
		for speed: float in SPEEDS:
			var against := await _swing(speed, -1.0, hz)
			var label := "a swing of %d m/s" % speed
			t.check("the key against %s never throws the ball, %d Hz" % [label, hz], against["most"] < maxf(speed, Weapons.TARN_PENDULUM_STRAFE_SPEED) + OVER, str(against))
			t.check("and turns it, after %s, %d Hz" % [label, hz], against["end"] < 0.0, str(against))
			var along := await _swing(speed, 1.0, hz)
			t.check("the key with %s takes nothing, %d Hz" % [label, hz], along["end"] > KEEPS * speed, str(along))
	Engine.physics_ticks_per_second = original
	_game.free()
	quit(t.verdict())


# The ball swings across the rope at `speed`; `key` is +1 for the side it goes to. Speeds are along the swing.
func _swing(speed: float, key: float, hz: int) -> Dictionary:
	var player = _game.player
	player.reset_to(HIGH)
	await physics_frame
	player.body().set_velocity_now(Vector3.RIGHT * speed)
	player.grapple_to(HIGH + Vector3.FORWARD * ROPE_M, Vector3.BACK)
	_game.combat.get_node("TarnClaw").on_world(player.kit.anchor, 1.0, 1.0)
	player.source.hold = {"move": Vector2(key, 0.0)}
	var out := {"most": 0.0, "end": 0.0, "hooked": true}
	for i in roundi(HOLD_S * hz):
		if T.plant_active("--plant-push-at-once"):
			_push_at_once(key)
		await physics_frame
		var way: Vector3 = (player.kit.anchor - player.ball_position()).slide(Vector3.UP).normalized().cross(Vector3.UP)
		var now: float = player.planar_velocity().dot(way)
		out["most"] = maxf(out["most"], player.planar_velocity().length())
		out["end"] = now
		out["hooked"] = out["hooked"] and player.kit.hooked
	player.source.hold = {}
	return out


func _push_at_once(key: float) -> void:
	var player = _game.player
	var way: Vector3 = (player.kit.anchor - player.ball_position()).slide(Vector3.UP).normalized().cross(Vector3.UP) * key
	player.add_external_accel(way * maxf(0.0, Weapons.TARN_PENDULUM_STRAFE_SPEED - player.state.velocity.dot(way)) / 0.016)
