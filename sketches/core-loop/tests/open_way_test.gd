# smoke: fixed-fps=60 timeout=240s
extends SceneTree
# guards: src/world/open_way.gd find marks look_back
# guards: src/ui/last_hit.gd _see_way_out show_hit

@warning_ignore_start("return_value_discarded")

# After a lost run the held picture shows the way out of the mark that was open.
#   (a) out of a ring it leads to ground that no mark covers, and sooner ahead of the roll than behind it;
#   (b) out of a lane it leads sideways; where a second mark lies it leads the other way;
#   (c) none is claimed where walls stand all round, where the warning was too short, or where no mark hit;
#   (d) a wave and a mark that has not landed yet are none of it;
#   (e) the blow that ends the run leaves it on the picture, an earlier blow and the next picture do not;
#   (f) a place that hurts the ball without a full fight in it claims none, and nothing breaks.

const Context := preload("res://src/core/context.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const NextMorning := preload("res://src/ui/next_morning.gd")
const Player := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const OpenWay := preload("res://src/world/open_way.gd")
const T := preload("res://tests/support/t.gd")

const WARN_S := 1.5

var _t := T.new("open_way_test")
var _ctx: Context
var _terrain: Terrain
var _ball := Vector3.ZERO
var _made: Array[Telegraph] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null or not game.gameplay_ready():
		await process_frame
	var flow: Flow = game.flow
	flow.press_start()
	flow.choose_class(0)
	await _ticks(30)
	_ctx = game.ctx
	_terrain = _ctx.terrain
	var player: Player = _ctx.player
	_ball = player.ball_position()
	_ball.y = _terrain.ground_below(_ball) + 1.0
	player.reset_to(_ball)

	var ring := _ring(_ball, 4.0)
	var ahead := _way(Vector3.RIGHT * 14.0)
	_t.check("(a) out of a ring", ahead.size() > 2 and not ring.contains(ahead[-1] + Vector3.UP), str(ahead))
	_t.check("(a) no farther than it must", ahead.size() > 2 and _flat(ahead).length() < 4.0 + OpenWay.CLEAR_M + 2.0 * OpenWay.STEP_M, str(_flat(ahead)))
	_t.check("(a) ahead of the roll", _flat(ahead).normalized().x > 0.6, str(_flat(ahead)))
	_t.check("(a) and the other way for a roll the other way", _flat(_way(Vector3.LEFT * 14.0)).normalized().x < -0.6)
	_ring(_ball + _flat(ahead), 3.0)
	var round_it := _way(Vector3.RIGHT * 14.0)
	_t.check("(b) clear of a second mark", round_it.size() > 2 and _made.all(func(mark: Telegraph) -> bool: return not mark.contains(round_it[-1] + Vector3.UP)), str(round_it))
	_clear()
	_lane(_ball - Vector3.RIGHT * 6.0, Vector3.RIGHT, 20.0, 3.0)
	var side := _flat(_way(Vector3.RIGHT * 6.0)).normalized()
	_t.check("(b) out of a lane sideways", absf(side.z) > 0.6, str(side))
	_clear()

	_t.check("(c) no mark, no way", _way(Vector3.RIGHT * 14.0).is_empty())
	_ring(_ball, 4.0, OpenWay.BLINK_S)
	_t.check("(c) no time, no way", _way(Vector3.RIGHT * 14.0).is_empty())
	_clear()
	_ring(_ball, 4.0)
	var cage := _cage()
	await _ticks(2)
	_t.check("(c) walls all round, no way", _way(Vector3.RIGHT * 14.0).is_empty())
	cage.free()
	await _ticks(2)
	_clear()

	_ring(_ball, 4.0).progress = 0.5
	_t.check("(d) a mark that has not landed hit nobody", _way(Vector3.RIGHT * 14.0).is_empty())
	_clear()
	var wave := _ring(_ball, 4.0)
	wave.type = Threat.Type.WAVE
	_t.check("(d) a wave is jumped, not left", not OpenWay.marks(self).has(wave))
	_clear()

	var morning: NextMorning = game.next_morning
	var hit := morning.hit
	var run: RunState = _ctx.run
	player.reset_to(_ball)
	_ring(_ball, 4.0)
	run.damage(1.0, "lobber", {"from": _ball})
	_t.check("(e) an earlier blow leaves none", hit.way_out.is_empty())
	run.hp = 1.0
	run.damage(50.0, "lobber", {"from": _ball})
	_t.check("(e) the last one does", hit.way_out.size() > 2)
	var blow: Dictionary = _ctx.spawner.get("last_player_hit")
	# The end of a run closes what stood open before it shows the hit.
	hit.clear()
	hit.show_hit({"by": "lobber"}, blow)
	_t.check("(e) and it is on the picture", hit.way_out.size() > 2)
	hit.show_hit({"by": "chaser"}, blow)
	_t.check("(e) not on the picture of another", hit.way_out.is_empty())
	hit.clear()
	_clear()

	var fight := _ctx.spawner
	_ctx.spawner = Node.new()
	var told := [0]
	_ring(_ball, 4.0)
	OpenWay.look_back({"frame": 1}, _ctx, func(_path: PackedVector3Array, _frame: int) -> void: told[0] += 1)
	_ctx.spawner.free()
	_ctx.spawner = fight
	_t.check("(f) no way is claimed without a fight that knows where the ball can roll", run.took_last_health() and told[0] == 0)
	_clear()
	game.free()
	quit(_t.verdict())


func _way(velocity: Vector3) -> PackedVector3Array:
	return OpenWay.find(OpenWay.marks(self), _terrain, _ball, velocity, Callable(_ctx.spawner, "ball_can_roll"))


func _flat(path: PackedVector3Array) -> Vector3:
	return (path[-1] - path[0]).slide(Vector3.UP) if path.size() > 1 else Vector3.ZERO


func _ring(at: Vector3, radius: float, warn := WARN_S) -> Telegraph:
	return _landed(Telegraph.ring(_ctx.root, _terrain, Threat.Type.INSTANT, at, radius) as Telegraph, warn)


func _lane(from: Vector3, way: Vector3, length: float, width: float) -> Telegraph:
	return _landed(Telegraph.lane(_ctx.root, _terrain, Threat.Type.LANE, from, way, length, width) as Telegraph, WARN_S)


func _landed(mark: Telegraph, warn: float) -> Telegraph:
	mark.warn_seconds = warn
	mark.progress = 1.0
	_made.append(mark)
	return mark


func _clear() -> void:
	for mark: Telegraph in _made:
		mark.free()
	_made.clear()


func _cage() -> Node3D:
	var cage := StaticBody3D.new()
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var wall := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(5.0, 6.0, 5.0) - side.abs() * 4.6
		wall.shape = box
		wall.position = side * 2.4
		cage.add_child(wall)
	_ctx.root.add_child(cage)
	cage.global_position = _ball
	return cage


func _ticks(count: int) -> void:
	for i: int in count:
		await physics_frame
