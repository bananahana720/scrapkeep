extends SceneTree

# How fast a slow or standing ball is after a chaser that jumps aside has hopped into it.
# Use: godot --headless --fixed-fps 90 --path sketches/core-loop -s res://tools/hop_shove_table.gd
# The hop is set off by a fast ball. In the lean the ball is put down beside the landing place, so the chaser
# hops as it does in play. "beyond" lies further along the hop, "beside" lies across it.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SideStep := preload("res://src/combat/side_step.gd")

const PACES := [0.0, 3.0]
const OFFS := [1.0, 1.5, 2.0, 2.5, 3.0]
const WATCH_S := 1.2

var _game
var _player
var _base := Vector3.ZERO


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 60:
		await physics_frame
	_game.run.set_max_hp(99999.0)
	_base = _game.ctx.terrain.spawn_point(1) + Vector3(20.0, 0.0, 40.0)
	print("hop | metres | ball lies | m from landing | ball m/s before | fastest in the hop | fastest after landing | at the end | moved m | nearest gap m")
	for pick in SideStep.WAYS.size():
		for where in ["beyond", "beside"]:
			for off in OFFS:
				for pace in PACES:
					await _hop(pick, where, off, pace)
	quit(0)


func _hop(pick: int, where: String, off: float, pace: float) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	SideStep.begin_stage(3, 1)
	_player.reset_to(_ground(_base - Vector3.RIGHT * 60.0, 1.1))
	for i in 5:
		await physics_frame
	var enemy: Node3D = _game.combat.spawn_enemy("chaser", _ground(_base, 1.6), "", Vector3.INF, 50.0)
	for i in 20:
		await physics_frame
	enemy.aside.plan(pick)
	_player.reset_to(_ground(enemy.global_position - Vector3.RIGHT * 30.0, 1.1), Vector3.RIGHT * 16.0)
	var hz := Engine.physics_ticks_per_second
	for i in 4 * hz:
		_player.set_velocity_now(Vector3.RIGHT * 16.0 + Vector3.UP * _player.state.velocity.y)
		await physics_frame
		if enemy.aside.phase == SideStep.Phase.LEAN:
			break
	if enemy.aside.phase != SideStep.Phase.LEAN:
		print("hop | no lean")
		return
	var way: Vector3 = enemy.aside.way
	var lands: Vector3 = enemy.global_position + way * float(enemy.aside.metres)
	var out := way if where == "beyond" else way.cross(Vector3.UP)
	# A slow ball rolls past the place and not into it.
	var rolls := way.cross(Vector3.UP) if where == "beyond" else way
	var from := _ground(lands + out * off - rolls * pace * (SideStep.LEAN_S + SideStep.HOP_S), 1.05)
	_player.reset_to(from, rolls * pace)
	var hop := 0.0
	var after := 0.0
	var gap := INF
	var before := -1.0
	for i in roundi((SideStep.LEAN_S + SideStep.HOP_S + WATCH_S) * hz):
		await physics_frame
		if not is_instance_valid(enemy) or enemy.is_dead():
			break
		var speed: float = _player.planar_velocity().length()
		if enemy.aside.phase == SideStep.Phase.LEAN:
			before = speed
		elif enemy.aside.phase == SideStep.Phase.HOP:
			hop = maxf(hop, speed)
		else:
			after = maxf(after, speed)
		var apart: Vector3 = enemy.global_position - _player.ball_position()
		gap = minf(gap, Vector2(apart.x, apart.z).length() - enemy.radius - 1.05)
	var moved: Vector3 = _player.ball_position() - from
	print("hop | %.1f | %s | %.1f | %.1f | %.1f | %.1f | %.1f | %.1f | %.2f" % [
		SideStep.WAYS[pick].metres, where, off, before, hop, after, _player.planar_velocity().length(), Vector2(moved.x, moved.z).length(), gap])


func _ground(at: Vector3, lift: float) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, lift)
