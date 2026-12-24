extends SceneTree

# A chaser behind a ball that rolls away at 7 m/s: what keeps it from striking, three times a second.
const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")

var _game
var _yard


func _initialize() -> void:
	SimClock.ticks = true
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _yard == null:
		await physics_frame
		_yard = Yard.open(_game)
	while _yard.pack.is_empty():
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	for speed in [3.0, 6.0, 7.0, 9.0]:
		for enemy in get_nodes_in_group("enemy"):
			enemy.queue_free()
		for i in 20:
			await physics_frame
		var at: Vector3 = _game.ctx.terrain.drop_point(YardMap.MIDDLE.x - 40.0, YardMap.MIDDLE.y, 1.2)
		_game.player.reset_to(at)
		var enemy: Node3D = _game.combat.spawn_enemy("chaser", at + Vector3(-6, 0.5, 0))
		var begun := 0
		var was := ""
		print("rest | ball %.0f m/s, chaser runs %.1f" % [speed, enemy.run_speed])
		for i in 9 * 90:
			_game.player.set_velocity_now(Vector3(speed, _game.player.state.velocity.y, 0))
			await physics_frame
			if not is_instance_valid(enemy) or enemy.is_dead():
				print("rest | gone")
				break
			if enemy.state_name() != was:
				was = enemy.state_name()
				begun += int(was == "windup")
				print("rest | %.2f s -> %s" % [i / 90.0, was])
			if i % 30 == 0:
				var lead: float = PackPressure.lead_now(enemy.pressure, enemy.target)
				var off: Vector3 = _game.player.ball_position() - enemy.global_position
				print("rest | %.2f s | %s | ball %.1f m off | aims %.1f m off | lead %.2f | floor %s | slow %s | cap %d, attacking %d | clocked out %s" % [
					i / 90.0, was, Vector2(off.x, off.z).length(), _aim(enemy, lead), lead, enemy.is_on_floor(),
					LandingBook.slow(), AttackBudget.cap_for(enemy), AttackBudget.attackers(self), AttackBudget.clocked_out(enemy)])
		print("rest | ball %.0f m/s: %d attacks in 9 s" % [speed, begun])
	quit(0)


# How far off the spot is that a chaser with this lead lunges at. It only starts below its own range.
func _aim(enemy: Node3D, lead: float) -> float:
	var ball: Vector3 = _game.player.ball_position()
	var seconds := Chaser.WINDUP + Vector2(ball.x - enemy.global_position.x, ball.z - enemy.global_position.z).length() / Chaser.LUNGE_SPEED
	var at := ball.lerp(PackPressure.predict(enemy.target, seconds), lead) - enemy.global_position
	return Vector2(at.x, at.z).length()
