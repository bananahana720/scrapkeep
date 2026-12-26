# smoke: timeout=300s fixed-fps=60
extends SceneTree

# A strike along a lane at a ball that stands is begun only from where it reaches the ball, at 60, 90 and 120 physics
# ticks a second. A machine that arrives further off comes nearer first, and then its strike lands. Steering alone, begun 0.45 s after the mark shows, takes the ball out
# of it, from a stand and from a roll up the lane.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const STRIKES := {"drill_crew": "core_jet", "lamp_swarm": "flash_beam", "burrower": "wall_skim"}
const FROM_M := 19.5
const WAIT_S := 14.0
const REACT_S := 0.45
const ROLL := 5.0


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var game
var _t := T.new("strike_reach_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_chaser", 11)
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.player.source.hold = {"brake_held": true}
	game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var before := Engine.physics_ticks_per_second
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		for kind: String in STRIKES:
			await _strike("%d Hz, %s" % [rate, kind], kind)
			for roll: float in [0.0, ROLL]:
				for side: float in [-1.0, 1.0]:
					await _strike("%d Hz, %s" % [rate, kind], kind, side, roll)
	Engine.physics_ticks_per_second = before
	quit(_t.verdict())


# `side` is where the stick goes once the player has seen the mark, 0 for a ball that is left standing.
func _strike(label: String, kind: String, side := 0.0, roll := 0.0) -> void:
	AttackBudget.reset_tree(self)
	game.player.source.hold = {"brake_held": true}
	var ball: Vector3 = game.ctx.terrain.drop_point(-60.0, -40.0, 1.05)
	game.player.reset_to(ball)
	while not LandingBook.stopped():
		await physics_frame
	var unit = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(ball.x + FROM_M, ball.z, 1.5))
	unit.next_attack = STRIKES[kind]
	var hits := []
	unit.hit_player.connect(func(amount: float, _shove: Vector3): hits.append(amount))
	var began := -1.0
	var seen := 0
	for i in ceili(WAIT_S * Engine.physics_ticks_per_second):
		await physics_frame
		if began < 0.0 and unit.telegraph() != null:
			began = Vector2(unit.global_position.x - game.player.ball_position().x, unit.global_position.z - game.player.ball_position().z).length()
			if roll > 0.0:
				game.player.reset_to(game.player.ball_position(), (unit.global_position - game.player.ball_position()).slide(Vector3.UP).normalized() * roll)
		if began >= 0.0 and unit.telegraph() == null:
			break
		seen += int(began >= 0.0)
		if side != 0.0 and seen > 0:
			var lane: Vector3 = (unit.global_position - ball).slide(Vector3.UP).normalized()
			game.player.source.hold = {"move": _stick(lane.cross(Vector3.UP) * side)} if seen >= REACT_S * Engine.physics_ticks_per_second else {}
	if side != 0.0:
		_t.check(label + ": seen at %.0f m/s and steered to one side, it misses" % roll, began > 0.0 and hits.is_empty(), "begun at %.1f m, %d hits" % [began, hits.size()])
		unit.free()
		return
	_t.check(label + ": from %.1f m it comes near enough to strike" % FROM_M, began > 0.0, "began at %.1f m" % began)
	_t.check(label + ": the strike it begins lands", not hits.is_empty(), "begun at %.1f m, %d hits" % [began, hits.size()])
	unit.free()


func _stick(way: Vector3) -> Vector2:
	var frame: Basis = game.camera.yaw_basis()
	return Vector2(way.dot(frame.x), way.dot(-frame.z)).normalized()
