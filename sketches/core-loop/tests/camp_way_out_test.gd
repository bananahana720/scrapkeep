extends SceneTree

# Rule: there is one way out of Camp, and it is the one you see.
#   - whoever rolls out to the north, past the gate or far beside it, starts the run, and the ball keeps its
#     speed and its way; nothing pulls it into the gate;
#   - a ball that lies in the gate is thrown, however slowly it came;
#   - rolling about in Camp, all the way round the gate too, never starts a run, and neither does a ball that
#     slides over the line while its player steers it back;
#   - on every other side the ground climbs until the ball rolls back, at full boost and with jumps, and nobody is
#     put back at the start;
#   - a ball that does fall out of the world comes back behind a short dark, with the sound of a fall.
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Gate := preload("res://src/world/camp_gate.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")

const DRIVE_S := 9.0
# Where the ball is driven at the rock from, and which way: the south, its corners, both sides.
const AT_THE_ROCK := [[Vector2(-4.0, 95.0), 180.0], [Vector2(10.0, 95.0), 172.0], [Vector2(-25.0, 90.0), 200.0],
	[Vector2(35.0, 80.0), 150.0], [Vector2(60.0, 30.0), 90.0], [Vector2(-60.0, 30.0), 270.0]]
# A round through Camp, past everything and behind the gate.
const ROUND_MPS := 9.0
const ROUND := [Vector2(-14.0, -45.0), Vector2(-28.0, -84.0), Vector2(0.0, -92.0), Vector2(26.0, -84.0), Vector2(52.0, -62.0)]

var _t := T.new("camp_way_out_test")
var _game
var _hub
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	_game.ctx.calm = true
	_game.screens.prologue_enabled = false
	_game.player.source = _source
	_hub = _game.camp_hub
	_rule()
	_game.screen_key(KEY_K)
	for i in 3:
		await process_frame
	await _rock()
	await _round()
	await _turn_round()
	await _fall()
	await _way_out("beside the gate", Vector2(15.0, Gate.GONE_Z + 8.0), Vector3(3.0, 0.0, -19.0), false)
	await _way_out("far beside the gate, slowly", Vector2(48.0, Gate.GONE_Z + 2.0), Vector3(1.0, 0.0, -4.0), false)
	await _way_out("in the gate, slowly", Vector2(0.0, -70.0), Vector3(0.0, 0.0, -2.5), true)
	quit(_t.verdict())


func _rule() -> void:
	var out := Vector3(0.0, 1.0, Gate.GONE_Z - 1.0)
	_t.check("a ball out there that rolls on has left", Gate.leaves(out, Vector3(0.0, 0.0, -3.0)))
	_t.check("one that stands has not", not Gate.leaves(out, Vector3.ZERO))
	_t.check("one that comes back has not", not Gate.leaves(out, Vector3(0.0, 0.0, 20.0)))
	_t.check("one that crosses in front of the line has not", not Gate.leaves(Vector3(0.0, 1.0, -95.0), Vector3(5.0, 0.0, -30.0)))
	_t.check("one whose player steers on has left", Gate.leaves(out, Vector3(0.0, 0.0, -20.0), Vector3(0.6, 0.0, -0.8)))
	_t.check("one whose player turns it round has not", not Gate.leaves(out, Vector3(0.0, 0.0, -20.0), Vector3(0.9, 0.0, 0.3)))
	_t.check("but far enough out it has all the same", Gate.leaves(Vector3(0.0, 1.0, Gate.FAR_GONE_Z - 1.0), Vector3(0.0, 0.0, -20.0), Vector3.BACK))


func _set_down(at: Vector2, velocity := Vector3.ZERO) -> void:
	var spot: Vector3 = _hub.HUB_ORIGIN + Vector3(at.x, _hub.land.height(at.x, at.y) + 1.05, at.y)
	_game.player.reset_to(spot)
	_game.player.body().global_position = spot
	_game.player.set_velocity_now(velocity)


func _here() -> Vector3:
	return _hub.to_local_point(_game.player.ball_position())


# Boost and jumps against the rock.
func _rock() -> void:
	var thrown_back := []
	var too_far := []
	for row: Array in AT_THE_ROCK:
		var turn := deg_to_rad(row[1])
		var way := Vector3(sin(turn), 0.0, -cos(turn))
		_set_down(row[0], way * 30.0)
		await physics_frame
		var last := _here()
		for i in int(DRIVE_S * Engine.physics_ticks_per_second):
			_game.camera.snap(way)
			_source.hold = {"move": Vector2(0.0, 1.0), "shift_held": true, "jump_held": i % 60 < 10}
			_source.press = {"shift_pressed": true, "jump_pressed": i % 60 == 0} if i % 30 == 0 else {}
			await physics_frame
			if _here().distance_to(last) > 8.0:
				thrown_back.append([row, last.round()])
				break
			last = _here()
		if last.y < _hub.land.height(last.x, last.z) - 1.0 or maxf(absf(last.x), last.z) > _hub.land.SOLID_M - 3.0:
			too_far.append([row, last.round()])
	_source.hold = {}
	_t.check("nobody is put back at the sides", thrown_back.is_empty(), str(thrown_back))
	_t.check("the rock holds a ball at full boost", too_far.is_empty(), str(too_far))
	_t.eq("and none of that starts a run", _game.flow.state_name(), "title")


func _round() -> void:
	_set_down(ROUND[0])
	var reached := 0
	for i in int(40.0 * Engine.physics_ticks_per_second):
		var to := Vector3(ROUND[reached].x, 0.0, ROUND[reached].y) - _here()
		to.y = 0.0
		if to.length() < 6.0:
			reached += 1
			if reached == ROUND.size():
				break
			continue
		_game.camera.snap(to.normalized())
		_source.hold = {"move": Vector2(0.0, 1.0) if _game.player.planar_velocity().length() < ROUND_MPS else Vector2.ZERO}
		await physics_frame
		if _game.flow.state_name() != "title":
			break
	_source.hold = {}
	_t.check("a round behind the gate stays a round", reached == ROUND.size() and _game.flow.state_name() == "title", "%d of %d, at %s, %s" % [reached, ROUND.size(), _here().round(), _game.flow.state_name()])


# Over the bank at full roll, then steered back: the ball slides on beyond the line, and comes home.
func _turn_round() -> void:
	_set_down(Vector2(-8.0, -98.0), Vector3(0.0, 0.0, -22.0))
	var farthest := 0.0
	_source.hold = {"move": Vector2(0.0, 1.0)}
	for i in 8 * Engine.physics_ticks_per_second:
		_game.camera.snap(Vector3.FORWARD if _here().z > Gate.GONE_Z + 5.0 and farthest > Gate.GONE_Z + 5.0 else Vector3.BACK)
		await physics_frame
		farthest = minf(farthest, _here().z)
		if _game.flow.state_name() != "title" or _game.launch_take.busy() or farthest < Gate.GONE_Z and _here().z > Gate.GONE_Z + 20.0:
			break
	_source.hold = {}
	_t.check("a ball that is turned round beyond the line comes home", farthest < Gate.GONE_Z and _here().z > Gate.GONE_Z + 20.0
		and not _game.launch_take.busy() and _game.flow.state_name() == "title", "as far as %.0f, now %.0f" % [farthest, _here().z])


func _fall() -> void:
	_set_down(Vector2(0.0, 20.0))
	var audio = _game.audio()
	var mark: int = audio.cue_log_total
	_game.player.reset_to(_hub.HUB_ORIGIN + Vector3(0.0, -40.0, 20.0))
	_game.player.body().global_position = _hub.HUB_ORIGIN + Vector3(0.0, -40.0, 20.0)
	await physics_frame
	await physics_frame
	_t.check("a ball that fell out goes dark first", _hub.has_node("CampRescue") and _here().y < -20.0)
	_t.eq("and is heard once", audio.cues_since(mark).filter(func(cue: Array): return cue[1] == "ring_out_fall").size(), 1)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if not _hub.has_node("CampRescue"):
			break
	_t.check("and wakes at the start, in the light", not _hub.has_node("CampRescue")
		and _game.player.ball_position().distance_to(_hub.spawn_position()) < 6.0, str(_here()))


func _way_out(label: String, at: Vector2, velocity: Vector3, thrown: bool) -> void:
	var take = _game.launch_take
	take.force_live = true
	if not _hub.walking:
		_game.screen_key(KEY_K)
		for i in 3:
			await process_frame
	_set_down(at, velocity)
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		if take.busy():
			break
	take.set_process(false)
	_t.check("rolling out %s starts the run" % label, take.busy() and take.phase == LaunchTake.WIND)
	if thrown:
		await physics_frame
		await physics_frame
		_t.check("%s the ball is thrown" % label, _game.player.state.velocity.y > 5.0, str(_game.player.state.velocity))
	else:
		var before: Vector3 = _game.player.planar_velocity()
		for i in int(0.4 * Engine.physics_ticks_per_second):
			await physics_frame
		var after: Vector3 = _game.player.planar_velocity()
		_t.check("%s the ball keeps its speed" % label, absf(after.length() - before.length()) < maxf(1.0, before.length() * 0.1), "%.1f then %.1f" % [before.length(), after.length()])
		_t.check("%s it keeps its way" % label, before.angle_to(after) < deg_to_rad(6.0), "%.1f degrees" % rad_to_deg(before.angle_to(after)))
	for i in 600:
		if not take.busy():
			break
		take.advance(1.0 / Engine.physics_ticks_per_second)
		await process_frame
	_t.check("%s the run stands on stage 1" % label, _game.flow.in_stage() and _game.run.stage == 1 and not _hub.walking, _game.flow.state_name())
	_game.flow.show_title()
	for i in 3:
		await process_frame
