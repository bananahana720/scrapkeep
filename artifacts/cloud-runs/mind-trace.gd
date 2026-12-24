extends "res://tests/enemy_mind_test.gd"
# Scratch: why the hand does or does not strike a second time. arg: plain | push (the first strike pushes the ball, as outside a calm field) | held (the ball stays where it was)
var _way := "plain"
var _home := Vector3.INF
var _tick := 0
func _physics_process(delta: float) -> bool:
	if _game.flow == null:
		return super(delta)
	if _tick == 0:
		_way = OS.get_cmdline_user_args()[0]
	var step := _step
	var done: bool = super(delta)
	if step == 0:
		_home = _game.player.ball_position()
	if _way == "push" and _step >= 1:
		_game.ctx.calm = _step != 1
	if _way == "held" and _step >= 2 and _game.player.ball_position().distance_to(_home) > 0.5:
		_game.player.reset_to(_home)
	_tick += 1
	if _step in [1, 2, 3] and _tick % 30 == 0 and is_instance_valid(_hand):
		var to: Vector3 = _game.player.ball_position() - _hand.global_position
		print("mind | %s | step %d %.1f s | ball %.1f m off its place, %.1f m/s | hand to ball %.1f m (attacks from %.0f), height %.1f | phase %s rest %.2f floor %s knocked %.1f stunned %s | top %s | hits %d" % [_way, _step, _clock,
			_game.player.ball_position().distance_to(_home), _game.player.planar_velocity().length(), Vector2(to.x, to.z).length(), _hand.attack_range, to.y, _hand.phase, _hand._rest, _hand.is_on_floor(), _hand._knocked_speed(), _hand.stunned(), _fleet.habits.top(), _hand.strikes_landed])
	return done
