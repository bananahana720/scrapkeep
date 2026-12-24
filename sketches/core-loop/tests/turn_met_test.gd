extends SceneTree
# smoke: fixed-fps=60 timeout=1800s (one park ridden eight times with everything in it)

# The turn on the way a player takes through its park, with the machines, the Warden and a part really picked up just
# before the room. The ball is led along the points of a recorded ride, there and back, at a slow and a fast pace.
#   played   a save with runs behind it: the pilot's first words have been heard
#   cut      a new save whose first words were taken down before anybody could read them
#   skipped  a new save that never came to them
# It goes up with no machine within 40 m, behind the find's card, and stands until it was read. Only a warning or a
# fight at the ball may take it down, and then it comes again.
#   --only=sable   plays one pilot, --save=cut one save, --speed=14 one pace
#
# PLANT --plant-old-calm -> [sable, played, 22 m/s has the turn on the way]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const FightWatch := preload("res://src/core/fight_watch.gd")
const LineMemory := preload("res://src/core/line_memory.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const MomentRows := preload("res://src/core/moment_rows.gd")
const MomentWatch := preload("res://src/core/moment_watch.gd")
const T := preload("res://tests/support/t.gd")

const PILOTS := {"sable": "pylon_engineer", "rivet": "runner_gunner", "cannon": "remembered_cannon"}
const RIDES := [["sable", "played", 14.0], ["sable", "played", 22.0], ["sable", "cut", 14.0], ["sable", "cut", 22.0],
	["sable", "skipped", 14.0], ["sable", "skipped", 22.0], ["rivet", "played", 22.0], ["cannon", "played", 14.0]]
const STAGE := 4
const WAY: Array[Vector3] = [Vector3(-182, -81, -503), Vector3(-178, -78, -474), Vector3(-158, -83, -416), Vector3(-151, -80, -408),
	Vector3(-120, -80, -381), Vector3(-91, -81, -346), Vector3(-86, -85, -340), Vector3(-81, -86, -328), Vector3(-78, -82, -321),
	Vector3(-49, -85, -219), Vector3(-53, -87, -144), Vector3(-49, -88, -90), Vector3(-44, -89, -63), Vector3(-27, -90, -22),
	Vector3(24, -92, 26), Vector3(17, -92, 35), Vector3(-18, -93, 74), Vector3(-30, -93, 89), Vector3(-29, -94, 104),
	Vector3(-17, -98, 127), Vector3(4, -101, 153), Vector3(48, -101, 196), Vector3(78, -101, 204), Vector3(107, -97, 214),
	Vector3(158, -95, 231), Vector3(164, -92, 226), Vector3(171, -96, 209), Vector3(177, -95, 202), Vector3(182, -86, 197),
	Vector3(181, -89, 180), Vector3(182, -94, 168), Vector3(197, -94, 138), Vector3(201, -90, 129), Vector3(196, -90, 105)]
const PART := "load_dividend"
const FIND_BEFORE_M := 60.0
const LIMIT_S := 300.0
const AFTER_S := 20.0
const OPENING_WITHIN_S := 90.0
const LEAD_S := 0.1
const OFF_M := 6.0
const FRAME_S := 0.05
const HULL := 99999.0

var _t := T.new("turn_met_test")
var _game
var _bubble
var _clock := 0.0
var _speed := 0.0
var _along := 0.0
var _length := 0.0
var _riding := false


class OldCalm extends MomentWatch:
	func _machine_near(within := FightWatch.NEAR_M) -> bool:
		return super(within) or _drawer.in_combat()


func _initialize() -> void:
	for i in WAY.size() - 1:
		_length += WAY[i].distance_to(WAY[i + 1])
	_run.call_deferred()


func _run() -> void:
	var want := {"only": "", "save": "", "speed": ""}
	for word in OS.get_cmdline_user_args():
		for key in want:
			if word.begins_with("--%s=" % key):
				want[key] = word.trim_prefix("--%s=" % key)
	for ride in RIDES:
		if want.only in ["", ride[0]] and want.save in ["", ride[1]] and (want.speed == "" or float(want.speed) == ride[2]):
			await _ride(ride[0], ride[1], ride[2])
	quit(_t.verdict())


func _physics_process(delta: float) -> bool:
	if _game == null or _game.flow == null or not _game.flow.in_play() or paused:
		return false
	_clock += delta
	if not _riding:
		return false
	_along += _speed * delta
	var ball = _game.player
	var at: Vector3 = ball.shown_position()
	var here := _point(_along)
	var next := _point(_along + _speed * LEAD_S)
	if at.distance_to(here) > OFF_M:
		ball.reset_to(here + Vector3.UP * 0.3, (next - here) / LEAD_S)
	else:
		ball.set_velocity_now((next - at) / LEAD_S)
	return false


# The point this far along the way, which is ridden there and back.
func _point(along: float) -> Vector3:
	var left := pingpong(along, _length)
	for i in WAY.size() - 1:
		var step := WAY[i].distance_to(WAY[i + 1])
		if left <= step:
			return WAY[i].lerp(WAY[i + 1], left / step)
		left -= step
	return WAY.back()


func _start(who: String, save: String) -> void:
	_riding = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	if save == "played":
		var memory := LineMemory.blank()
		memory.runs = 3
		memory.pilot_runs = {who: 3}
		for row in LineRows.ROWS:
			if row.speaker == who and row.moment in ["opening", "pair_setup"]:
				memory.heard[row.id] = 1
		_game.ctx.profile.set_memory(memory)
		_game.ctx.profile.add_stat("deaths", 3)
		_game.ctx.profile.unlock_pilot(PILOTS[who])
	_game.ctx.calm = false
	_game.bot_driven = false
	_game.player.source = Intent.Scripted.new()
	_bubble = _game.get_node("Workshop").bubble
	_game.presentation.banner.now_ms = func() -> int: return int(_clock * 1000.0)
	_game.flow.press_start()
	_game.flow.choose_class(ClassDef.all().find_custom(func(def): return def.id == PILOTS[who]))


# The first words go up in the first park and are gone before anybody could read them.
func _cut_first_words() -> bool:
	var up := [false]
	_game.ctx.calm = true
	_game.ctx.lines.director.picked.connect(func(_id: String, moment: String): up[0] = up[0] or moment == "opening")
	var until := _clock + OPENING_WITHIN_S
	while _clock < until and not up[0]:
		var ball = _game.player
		if ball.state.velocity.length() < 6.0:
			ball.set_velocity_now(Vector3(cos(_clock * 0.5), 0.0, sin(_clock * 0.5)) * 12.0)
		await process_frame
	for i in 10:
		await process_frame
	_bubble.stand_down()
	for i in 5:
		await process_frame
	_game.ctx.calm = false
	return up[0] and _game.ctx.lines.director.told_of("opening", "sable") == 0


func _ride(who: String, save: String, speed: float) -> void:
	var name := "%s, %s, %.0f m/s" % [who, save, speed]
	await _start(who, save)
	if save == "cut":
		_t.check("%s: the first words were cut" % name, await _cut_first_words())
	if T.plant_active("--plant-old-calm"):
		var old: Node = _game.ctx.lines
		var watch := OldCalm.new()
		old.get_parent().add_child(watch)
		watch.setup(_game, _bubble)
		old.set_physics_process(false)
		_game.ctx.lines = watch
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_game.run.set_max_hp(HULL)
	_game.run.heal(HULL)
	var lines = _game.ctx.lines
	var busy = _game.ctx.screen_busy
	var said: Array = []
	var cuts: Array = []
	lines.director.picked.connect(func(id: String, moment: String):
		if moment == "turn":
			said.append({"id": id, "at": _clock, "near": _nearest(), "card": busy.find_waiting(), "up": 0.0, "whole": 0.0, "ball": _game.player.shown_position()}))
	lines.director.dropped.connect(func(moment: String, why: String):
		if moment == "turn":
			cuts.append(why))
	_speed = speed
	_along = 0.0
	_riding = true
	_game.player.reset_to(WAY[0] + Vector3.UP * 0.5, Vector3.ZERO)
	var start := _clock
	var room_at := -1.0
	var found := false
	var waits := 0.0
	var longest := 0.0
	var fought := 0.0
	var until := start + LIMIT_S
	var warned := false
	while _clock < until and _game.flow.in_play():
		var was := _clock
		await process_frame
		var step := _clock - was
		var ball: Vector3 = _game.player.shown_position()
		var off := Vector2(ball.x, ball.z).distance_to(MomentRows.TURN.at)
		if not found and off <= float(MomentRows.TURN.within) + FIND_BEFORE_M:
			found = true
			_game.run.add_part(PART, "cache")
		if room_at < 0.0 and off <= float(MomentRows.TURN.within):
			room_at = _clock
		waits = waits + step if busy.find_waiting() else 0.0
		longest = maxf(longest, waits)
		fought += step if _bubble.in_combat() else 0.0
		if said.is_empty():
			continue
		var last: Dictionary = said.back()
		var words: String = _row(last.id).text
		if _bubble.still_up(words):
			last.up += step
			last.whole = MomentWatch.READ_S + MomentWatch.READ_WORD_S * words.split(" ").size() - FRAME_S
			warned = _bubble.danger_due() or lines.director.is_waiting("low_health")
		elif last.up > 0.0 and not last.has("ended"):
			last.ended = "warning" if warned or _bubble.danger_due() else ("fight" if _bubble.in_duel() or _bubble.in_combat() and _nearest() <= FightWatch.NEAR_M + 1.0 else "")
		if not _bubble.still_up(words) and last.up > 0.0 and lines.director.said_now("turn"):
			until = minf(until, _clock + AFTER_S)
	_riding = false
	print("MET %s: room %.1f s, said %s, cut %s, fight %.1f s of %.1f, a card waited %.1f s at most" % [name, room_at - start,
		said.map(func(s): return "%s %.1f s after the room at %s, %.1f s up of %.1f, nearest machine %.0f m, ended by '%s'" % [
			s.id, s.at - room_at, s.ball.snappedf(1.0), s.up, s.whole, s.near, s.get("ended", "")]), cuts, fought, _clock - start, longest])
	_t.check("%s has the turn on the way" % name, not said.is_empty(), "%.0f s ridden, the room at %.1f s" % [_clock - start, room_at - start])
	if not said.is_empty():
		_t.check("%s: with no machine near" % name, said.all(func(s): return s.near > MomentWatch.TURN_CLEAR_M - 1.0), "")
		_t.check("%s: and no card waiting for it" % name, said.all(func(s): return not s.card), "")
		_t.check("%s: it stands until it was read" % name, said.back().up >= said.back().whole, "%.1f s of %.1f" % [said.back().up, said.back().whole])
		_t.check("%s: begun once, or again after a warning or a fight at the ball" % name,
			said.slice(0, -1).all(func(s): return s.get("ended", "") != ""), "%d times, %s, %s" % [said.size(), said.map(func(s): return s.get("ended", "")), cuts])
	_game.bot_driven = true
	_game.free()
	_game = null
	await process_frame


# The nearest machine, by its real distance.
func _nearest() -> float:
	var ball: Vector3 = _game.player.shown_position()
	return _game.combat.spatial_hash.query_radius(ball, 200.0).filter(func(enemy): return "kind" in enemy) \
		.reduce(func(least, enemy): return minf(least, enemy.global_position.distance_to(ball)), 200.0)


func _row(id: String) -> Dictionary:
	for row in LineRows.ROWS:
		if row.id == id:
			return row
	return {}
