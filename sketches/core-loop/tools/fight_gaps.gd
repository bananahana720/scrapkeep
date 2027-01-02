extends "res://tools/bot_run.gd"

# Every big fight of a computer player's run, opened the way the game opens it, and the stretches in it with nothing to do.
#   godot --headless --fixed-fps 90 --path . --script res://tools/fight_gaps.gd -- --out=<dir> --seeds=1 --from-stage=5 --until=5 --band=expert
# Takes every option of bot_run.gd. Writes fights-<seed>.ndjson: a row "gap" for each stretch of GAP_S or longer, a row "fight" for each fight.
# A moment has something to do while one of these holds:
#   danger   a mark that the ball is in or will be in within AHEAD_S, or whose middle is within NEAR_M, or a machine near it that strikes
#   hit      the ball struck a machine less than HIT_S ago, or a machine stands within REACH_M
#   shot     a load hangs on its rope within SHOT_M, in reach of a shot
#   skill    the ball flies, hangs on its hook or rides a cable, or the open boss is within OPEN_M
# Rolling to a far place with none of these is the gap we look for. Nobody's feeling is measured here.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const HungLoad := preload("res://src/combat/hung_load.gd")
const GAP_S := 3.0
const AHEAD_S := [0.0, 0.5, 1.0, 1.5]
const NEAR_M := 18.0
const STRIKER_M := 30.0
const HIT_S := 1.0
const REACH_M := 16.0
const OPEN_M := 60.0
const AIR_S := 0.4
const SHOT_M := 45.0

var _log: FileAccess
var _fight := {}
var _quiet_from := -1.0
var _quiet := {}
var _hit_at := -INF
var _air := 0.0
var _hp_was := 0.0


func _physics_process(delta: float) -> bool:
	var over := super(delta)
	if _game == null or _driver == null or _game.run == null or _game.flow == null:
		return over
	if _log == null:
		_log = FileAccess.open(_out.path_join("fights-%d.ndjson" % _seeds[_index]), FileAccess.WRITE)
		_game.events.enemy_struck.connect(func(_enemy: Node3D, _kind: String, _force: float) -> void: _hit_at = _now())
	if _game.flow.big_fight_on():
		_step(delta)
	elif not _fight.is_empty():
		_close()
	return over


func _before_game_free() -> void:
	super()
	if not _fight.is_empty():
		_close()
	if _log != null:
		_log.close()
		_log = null


func _now() -> float:
	return float(_driver.ticks) / float(Engine.physics_ticks_per_second)


func _step(delta: float) -> void:
	if _fight.is_empty():
		_fight = {"k": "fight", "stage": _game.run.stage, "map": _game.flow.stage_def().get("map", ""), "state": _game.flow.state_name(),
			"from": _now(), "quiet_s": 0.0, "gaps": 0, "hp": _game.run.hp, "why": {}, "lost": {}}
		_hp_was = _game.run.hp
		_quiet_from = -1.0
	var hurt: float = _hp_was - _game.run.hp
	if hurt > 0.0 and _hp_was > 0.0:
		var part: String = "part %s" % _scene().part
		_fight.lost[part] = snappedf(float(_fight.lost.get(part, 0.0)) + hurt, 0.1)
	_hp_was = _game.run.hp
	_air = 0.0 if _game.player.state.grounded else _air + delta
	var why := _why()
	for word: String in why:
		_fight.why[word] = float(_fight.why.get(word, 0.0)) + delta
	if not why.is_empty():
		_end_quiet()
	elif _quiet_from < 0.0:
		_quiet_from = _now()
		_quiet = _scene()


func _why() -> Array[String]:
	var out: Array[String] = []
	var ball: Vector3 = _game.player.ball_position()
	var v: Vector3 = _game.player.state.velocity
	for mark: Variant in _driver.hazards():
		if mark.has_method("seconds_until_live") and mark.seconds_until_live() > 3.0:
			continue
		if AHEAD_S.any(func(s: float) -> bool: return mark.contains(ball + v * s)) or (mark is Node3D and _flat(mark.global_position - ball) < NEAR_M):
			out.append("danger")
			break
	if out.is_empty():
		for enemy: Node in get_nodes_in_group(AttackBudget.ATTACKING):
			if enemy is Node3D and enemy.global_position.distance_to(ball) < STRIKER_M:
				out.append("danger")
				break
	if _now() - _hit_at < HIT_S or _machine_near(ball):
		out.append("hit")
	for hung: Node in get_nodes_in_group(HungLoad.TARGETS):
		if hung is Node3D and hung.global_position.distance_to(ball) < SHOT_M:
			out.append("shot")
			break
	if _air > AIR_S or _game.player.kit.hooked or (_game.world.ride != null) or _open_near(ball):
		out.append("skill")
	return out


func _machine_near(ball: Vector3) -> bool:
	for enemy: Node in get_nodes_in_group("enemy"):
		if enemy is Node3D and enemy != _game.flow.warden and enemy.global_position.distance_to(ball) < REACH_M:
			return true
	return false


func _foe() -> Node3D:
	return _game.ctx.boss if _game.flow.state_name() == "boss" else _game.flow.warden


func _open_near(ball: Vector3) -> bool:
	var who := _foe()
	if not is_instance_valid(who) or _flat(who.global_position - ball) > OPEN_M:
		return false
	if who.has_method("shows_open"):
		return who.shows_open()
	return who.get("weak") != null and who.weak.active()


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _scene() -> Dictionary:
	var ball: Vector3 = _game.player.ball_position()
	var who := _foe()
	var part: Variant = null
	if is_instance_valid(who):
		part = who.phase if _game.flow.state_name() == "boss" else who.chunks_left()
	return {"part": part, "goal": _driver.goal_now(), "at": [roundi(ball.x), roundi(ball.y), roundi(ball.z)], "speed": snappedf(_game.player.planar_velocity().length(), 0.1)}


func _end_quiet() -> void:
	if _quiet_from < 0.0:
		return
	var long := _now() - _quiet_from
	if long >= GAP_S:
		_fight.gaps += 1
		_fight.quiet_s += long
		var row := {"k": "gap", "stage": _fight.stage, "t": snappedf(_quiet_from - _fight.from, 0.1), "s": snappedf(long, 0.1), "began": _quiet, "ended": _scene()}
		_log.store_line(JSON.stringify(row))
	_quiet_from = -1.0


func _close() -> void:
	_end_quiet()
	_fight["s"] = snappedf(_now() - float(_fight.from), 0.1)
	_fight["hp_end"] = snappedf(_game.run.hp, 1.0)
	_fight["won"] = _game.run.hp > 0.0 and not _game.flow.big_fight_on()
	_log.store_line(JSON.stringify(_fight))
	_fight = {}
