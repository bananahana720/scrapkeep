extends "res://tools/bot_run.gd"

# Every big fight of a computer player's run, opened the way the game opens it, and the stretches in it with nothing to do.
#   godot --headless --fixed-fps 90 --path . --script res://tools/fight_gaps.gd -- --out=<dir> --seeds=1 --from-stage=5 --until=5 --band=expert
# Takes every option of bot_run.gd, but one seed a run. Writes fights-<seed>.ndjson: a row "gap" for each stretch of GAP_S or longer, a row "fight" for each fight.
# A moment has something to do while one of these holds:
#   danger   a mark that the ball is in or will be in within AHEAD_S, or whose middle is within NEAR_M, or a machine near it that strikes
#   hit      the ball struck a machine less than HIT_S ago, or a machine stands within REACH_M
#   shot     a load hangs on its rope within SHOT_M, in reach of a shot
#   skill    the ball flies, hangs on its hook or rides a cable, or the open boss is within OPEN_M
# Rolling to a far place with none of these is the gap we look for. Nobody's feeling is measured here.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Context := preload("res://src/core/context.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const World := preload("res://src/world/world.gd")
const HungLoad := preload("res://src/combat/hung_load.gd")
const GAP_S := 3.0
const AHEAD_S := [0.0, 0.5, 1.0, 1.5]
const NEAR_M := 18.0
const STRIKER_M := 30.0
const HIT_S := 1.0
const REACH_M := 16.0
const OPEN_M := 60.0
const AIR_S := 0.4
const SOON_S := 3.0
const SHOT_M := 45.0

var _log: FileAccess
var _fight := {}
# Seconds of the fight with each reason to act, and health lost at each part of it.
var _why_s: Dictionary[String, float] = {}
var _lost: Dictionary[String, float] = {}
var _from := 0.0
var _gaps := 0
var _quiet_s := 0.0
var _quiet_from := -1.0
var _quiet := {}
var _hit_at := -INF
var _air := 0.0
var _hp_was := 0.0


func _physics_process(delta: float) -> bool:
	var over := super(delta)
	if _game == null or _driver == null or _run() == null or _flow() == null:
		return over
	if _log == null:
		_log = FileAccess.open(_out.path_join("fights-%d.ndjson" % _seeds[_index]), FileAccess.WRITE)
		var game: Game = _game
		var events: GameEvents = game.events
		var _told := events.enemy_struck.connect(func(_enemy: Node3D, _kind: String, _force: float) -> void: _hit_at = _now())
	if _flow().big_fight_on():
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


func _bot() -> BotDriver:
	return _driver


func _flow() -> Flow:
	var game: Game = _game
	return game.flow


func _run() -> RunState:
	var game: Game = _game
	return game.run


func _ball() -> PlayerBall:
	var game: Game = _game
	return game.player


func _now() -> float:
	return float(_bot().ticks) / float(Engine.physics_ticks_per_second)


func _step(delta: float) -> void:
	var hp := _run().hp
	if _fight.is_empty():
		_from = _now()
		_fight = {"k": "fight", "stage": _run().stage, "map": _flow().stage_def().get("map", ""), "state": _flow().state_name(), "from": _from, "hp": hp}
		_why_s.clear()
		_lost.clear()
		_gaps = 0
		_quiet_s = 0.0
		_hp_was = hp
		_quiet_from = -1.0
	if hp < _hp_was and _hp_was > 0.0:
		var part := "part %s" % _scene()["part"]
		var before: float = _lost.get(part, 0.0)
		_lost[part] = snappedf(before + _hp_was - hp, 0.1)
	_hp_was = hp
	_air = 0.0 if _ball().state.grounded else _air + delta
	var why := _why()
	for word: String in why:
		var before: float = _why_s.get(word, 0.0)
		_why_s[word] = before + delta
	if not why.is_empty():
		_end_quiet()
	elif _quiet_from < 0.0:
		_quiet_from = _now()
		_quiet = _scene()


func _why() -> Array[String]:
	var out: Array[String] = []
	var at := _ball().ball_position()
	if _marked(at) or _near(AttackBudget.ATTACKING, at, STRIKER_M):
		out.append("danger")
	if _now() - _hit_at < HIT_S or _near("enemy", at, REACH_M):
		out.append("hit")
	if _near(HungLoad.TARGETS, at, SHOT_M):
		out.append("shot")
	var game: Game = _game
	var world: World = game.world
	if _air > AIR_S or _ball().kit.hooked or world.ride != null or _open_near(at):
		out.append("skill")
	return out


func _marked(at: Vector3) -> bool:
	var v := _ball().state.velocity
	# A Warden's ring, or a boss's own mark: both say `contains`, each its time in its own words.
	for mark: Object in _bot().hazards():
		if _left(mark) > SOON_S:
			continue
		var body := mark as Node3D
		if AHEAD_S.any(func(s: float) -> bool: return mark.call("contains", at + v * s)) or (body != null and _flat(body.global_position - at) < NEAR_M):
			return true
	return false


func _left(mark: Object) -> float:
	for said: String in ["seconds_until_live", "remaining_warn"]:
		if mark.has_method(said):
			return mark.call(said)
	return 0.0


# Whether one of a group is this near. A Warden counts only as the open boss.
func _near(group: StringName, at: Vector3, reach: float) -> bool:
	for node: Node in get_nodes_in_group(group):
		var body := node as Node3D
		if body != null and (group != &"enemy" or body != _flow().warden) and body.global_position.distance_to(at) < reach:
			return true
	return false


func _boss() -> Object:
	var game: Game = _game
	var context: Context = game.ctx
	return context.boss if _flow().state_name() == "boss" and is_instance_valid(context.boss) else null


# Where a blow counts now: the open Warden, or what lies open on a park's end boss.
func _openings() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var boss := _boss()
	var who := _flow().warden
	if boss != null and boss.has_method("weak_open"):
		var ids: Array = boss.call("weak_open")
		for id: String in ids:
			var part: Node3D = boss.call("weak_part", id)
			if part != null:
				out.append(part.global_position)
		who = boss.get("warden")
		if boss.has_method("shows_open") and is_instance_valid(who) and boss.call("shows_open"):
			out.append(who.global_position)
	elif boss != null:
		if boss.call("staggered"):
			var marks: Array = boss.call("plate_targets")
			for mark: Dictionary in marks:
				out.append(mark["at"])
	elif is_instance_valid(who) and who.has_method("shows_open") and who.call("shows_open"):
		out.append(who.global_position)
	return out


func _open_near(at: Vector3) -> bool:
	return _openings().any(func(open: Vector3) -> bool: return _flat(open - at) < OPEN_M)


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _scene() -> Dictionary:
	var at := Vector3i(_ball().ball_position().round())
	var boss := _boss()
	var part: Variant = null
	if boss != null:
		part = boss.get("phase")
	elif is_instance_valid(_flow().warden):
		part = _flow().warden.call("chunks_left")
	return {"part": part, "goal": _bot().goal_now(), "at": [at.x, at.y, at.z], "speed": snappedf(_ball().planar_velocity().length(), 0.1)}


func _end_quiet() -> void:
	if _quiet_from < 0.0:
		return
	var long := _now() - _quiet_from
	if long >= GAP_S:
		_gaps += 1
		_quiet_s += long
		_write({"k": "gap", "stage": _fight["stage"], "t": snappedf(_quiet_from - _from, 0.1), "s": snappedf(long, 0.1), "began": _quiet, "ended": _scene()})
	_quiet_from = -1.0


func _write(row: Dictionary) -> void:
	var _stored := _log.store_line(JSON.stringify(row))


func _close() -> void:
	_end_quiet()
	var hp := _run().hp
	_fight.merge({"s": snappedf(_now() - _from, 0.1), "hp_end": snappedf(hp, 1.0), "won": hp > 0.0 and not _flow().big_fight_on(),
		"gaps": _gaps, "quiet_s": snappedf(_quiet_s, 0.1), "why": _why_s.duplicate(), "lost": _lost.duplicate()})
	_write(_fight)
	_fight = {}
