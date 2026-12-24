extends SceneTree
# smoke: fixed-fps=60 timeout=1200s (one Warden's park for each of three pilots, and once more for a ball that leaves)

# The lamp that stays lit over the Warden's pool, in the real park. Nobody raises the moment by hand: the Warden dies,
# and from then on the lamp is there to be rolled past.
#   stay   the ball goes on rolling round the lamp: the pilot who has words about it says them once, when nobody else
#          speaks or waits to. The others have none, and none of their general remarks takes the place.
#   gone   the ball is away at once: nothing is heard of it, and nothing is owed.
#   --only=sable   plays one pilot, --part=gone one part
# PLANT --plant-at-once -> [sable, stay: nobody was speaking]

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const Intent := preload("res://src/movement/intent.gd")
const LineMemory := preload("res://src/core/line_memory.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const TraceSight := preload("res://src/presentation/trace_sight.gd")
const T := preload("res://tests/support/t.gd")

const PILOTS := {"sable": "pylon_engineer", "rivet": "runner_gunner", "cannon": "remembered_cannon"}
const STAGE := 4
const LAMP := "seventh_lamp"
const WATCHED_S := 75.0
const ROUND_M := 26.0
const PACE := 12.0
const AWAY_M := 220.0

var _t := T.new("seventh_lamp_test")
var _game
var _clock := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _physics_process(delta: float) -> bool:
	_clock += delta
	return false


func _run() -> void:
	var only := ""
	var part := ""
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--only="):
			only = word.trim_prefix("--only=")
		if word.begins_with("--part="):
			part = word.trim_prefix("--part=")
	for who in PILOTS:
		for each in ["stay", "gone"]:
			if only in ["", who] and part in ["", each] and (each == "stay" or who == "sable"):
				await _play(who, each)
	quit(_t.verdict())


func _play(who: String, part: String) -> void:
	var name := "%s, %s" % [who, part]
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.ctx.calm = true
	_heard_before(who)
	_game.player.source = Intent.Scripted.new()
	_game.flow.force_warden = true
	_game.flow.press_start()
	_game.flow.choose_class(BotDriver.class_index_for(1, PILOTS[who]))
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	var warden = null
	for i in 3000:
		await physics_frame
		warden = _game.flow.warden
		if i > 40 and _game.ctx.terrain.is_ready(STAGE) and is_instance_valid(warden) and warden.mount_driver.caisson != null:
			break
	if not _t.check("%s: the Warden's pool is there" % name, is_instance_valid(warden) and warden.mount_driver.caisson != null):
		return
	var lamp: Node3D = warden.mount_driver.caisson.rig.lantern
	var left: Array = []
	var seen: Array = []
	var picked: Array = []
	var lines = _game.ctx.lines
	var bubble = _game.get_node("Workshop").bubble
	_game.events.trace_left.connect(func(id: String, thing: Node3D): left.append([id, thing]))
	_game.events.moment_seen.connect(func(moment: String, detail: Dictionary):
		if moment == "trace_seen" and detail.id == LAMP:
			seen.append({"at": _clock, "over": bubble.showing()}))
	lines.director.picked.connect(func(id: String, moment: String):
		picked.append({"id": id, "moment": moment, "at": _clock}))
	if T.plant_active("--plant-at-once"):
		_game.presentation.get_node("TraceSight").free()
		var sight := AtOnce.new()
		_game.presentation.add_child(sight)
		sight.setup(_game.ctx)
	await _roll_round(lamp, 3.0)
	_t.eq("%s: in the fight it is no trace" % name, [left, seen], [[], []])
	warden.open_guard(60.0)
	warden.apply_posture_hit({"shatter": true, "take": warden.chunks_left(), "dealt": warden.max_hp})
	warden.take_damage(warden.max_hp)
	var from := _clock
	while left.is_empty() and _clock - from < 20.0:
		await _roll_round(lamp, 0.1)
	_t.eq("%s: it is there once the fight is won" % name, left, [[LAMP, lamp]])
	if part == "gone":
		var away: Vector3 = lamp.global_position + Vector3(0.0, 0.0, -AWAY_M)
		_game.player.reset_to(_game.ctx.terrain.drop_point(away.x, away.z, 2.0), Vector3.ZERO)
	while _clock - from < WATCHED_S:
		if part == "stay":
			await _roll_round(lamp, 0.1)
		else:
			await physics_frame
	var about := picked.filter(func(p): return _row(p.id).get("thing", "") == LAMP)
	var remarks := picked.filter(func(p): return p.moment == "trace_seen")
	print("LAMP %s: seen %s after the win, said %s" % [name, seen.map(func(s): return snappedf(s.at - from, 0.1)),
		picked.filter(func(p): return p.at >= from).map(func(p): return "%s %.1f" % [p.id, p.at - from])])
	if part == "gone":
		_t.eq("%s: nothing is heard of it" % name, [seen, remarks], [[], []])
	else:
		_t.eq("%s: seen once" % name, seen.size(), 1)
		_t.check("%s: nobody was speaking" % name, seen.all(func(s): return not s.over))
		_t.eq("%s: %s" % [name, "said once" if who == "sable" else "has no words for it"], about.size(), 1 if who == "sable" else 0)
		_t.eq("%s: and no other remark takes the place" % name, remarks.size(), about.size())
		if not about.is_empty():
			_t.eq("%s: nobody else had anything left to say" % name,
				picked.filter(func(p): return p.at >= seen[0].at and p.at < about[0].at), [])
			_t.check("%s: a change of heart goes first" % name,
				picked.all(func(p): return p.moment != "turn" or p.at < about[0].at), str(picked))
	_game.free()
	await process_frame


# Keeps the ball rolling past the lamp: whenever it is far off it comes back towards it.
func _roll_round(lamp: Node3D, seconds: float) -> void:
	var until := _clock + seconds
	while _clock < until:
		await physics_frame
		var ball: Vector3 = _game.player.shown_position()
		var off := Vector2(ball.x - lamp.global_position.x, ball.z - lamp.global_position.z)
		if off.length() > ROUND_M or absf(ball.y - lamp.global_position.y) > 14.0:
			var side := Vector3.RIGHT.rotated(Vector3.UP, _clock)
			_game.player.reset_to(lamp.global_position + side * (ROUND_M - 4.0) + Vector3.UP * 2.0, -side * PACE)


class AtOnce extends TraceSight:
	func look(at: Vector2, _speed: Vector2, _spent: float) -> void:
		for trace in _traces:
			if trace.has("thing") and not _seen.has(trace.id) and is_instance_valid(trace.thing) \
					and at.distance_to(Vector2(trace.thing.global_position.x, trace.thing.global_position.z)) < PAST_M:
				_seen[trace.id] = true
				_ctx.events.moment_seen.emit("trace_seen", {"by": trace.id, "beside": "", "id": trace.id, "only": trace.id})


# A save with runs behind it, the first of them a short one: of this pilot's opening only the first line was heard, and
# the rest can no longer be said.
func _heard_before(who: String) -> void:
	var memory := LineMemory.blank()
	memory.runs = 3
	memory.pilot_runs = {who: 3}
	var opened := false
	for row in LineRows.ROWS:
		if row.speaker == who and (row.moment == "pair_setup" or row.moment == "opening" and not opened):
			memory.heard[row.id] = 1
			opened = opened or row.moment == "opening"
	_game.ctx.profile.set_memory(memory)
	_game.ctx.profile.add_stat("deaths", 3)


func _row(id: String) -> Dictionary:
	for row in LineRows.ROWS:
		if row.id == id:
			return row
	return {}
