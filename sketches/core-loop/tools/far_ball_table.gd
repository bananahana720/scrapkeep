extends SceneTree

# What a yard pack does when the ball lies or rolls far from it: who moves how far, and when anybody fires.
# Use: godot --headless --fixed-fps 90 --path sketches/core-loop -s res://tools/far_ball_table.gd -- --yard=flap_run

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const FAR := [35.0, 65.0]
const PACES := [0.0, 12.0]
const WATCH_S := 10.0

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
	_game.player.source = Intent.Scripted.new()
	print("far | ball at m | rolls m/s | who | walked m | nearer by m | ends m off | what it did, at s")
	for far in FAR:
		for pace in PACES:
			await _watch(far, pace)
	quit(0)


# The ball lies to the pack's side, or runs round it at that distance.
func _watch(far: float, pace: float) -> void:
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(9999.0)
	var mid: Vector2 = YardMap.MIDDLE
	var hz := Engine.physics_ticks_per_second
	_game.player.reset_to(_game.ctx.terrain.drop_point(mid.x + far, mid.y, 1.0))
	var rows := []
	for enemy in _yard.pack:
		rows.append({"enemy": enemy, "who": enemy.kind, "at": enemy.global_position, "walked": 0.0, "from": _off(enemy), "did": [], "state": ""})
	var shots := {}
	for i in roundi(WATCH_S * hz):
		if pace > 0.0:
			var out: Vector3 = _game.player.ball_position() - Vector3(mid.x, 0.0, mid.y)
			out.y = 0.0
			var v := out.normalized().cross(Vector3.UP) * pace
			_game.player.set_velocity_now(Vector3(v.x, _game.player.state.velocity.y, v.z))
		await physics_frame
		for shot in get_nodes_in_group("enemy_shot"):
			if not shots.has(shot.get_instance_id()):
				shots[shot.get_instance_id()] = "%.1f" % (i / float(hz))
		for row in rows:
			var enemy = row.enemy
			if not is_instance_valid(enemy) or enemy.is_dead():
				continue
			row.walked += Vector2(enemy.global_position.x - row.at.x, enemy.global_position.z - row.at.z).length()
			row.at = enemy.global_position
			row.ends = _off(enemy)
			var state: String = enemy.state_name() if enemy.has_method("state_name") else ""
			if state != row.state:
				row.state = state
				row.did.append("%s@%.1f" % [state, i / float(hz)])
	for row in rows:
		print("far | %.0f | %.0f | %s | %.1f | %.1f | %.1f | %s" % [far, pace, row.who, row.walked, row.from - row.ends, row.ends, ", ".join(row.did.slice(0, 14))])
	print("far | %.0f | %.0f | shells at s: %s" % [far, pace, ", ".join(shots.values())])
	_yard.pack.clear()
	_game.flow.retry_stage()


func _off(enemy: Node3D) -> float:
	var off: Vector3 = enemy.global_position - _game.player.ball_position()
	return Vector2(off.x, off.z).length()
