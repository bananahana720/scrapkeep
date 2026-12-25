extends SceneTree

# A ball that rolls straight on into the real parks meets the machine that runs off (runner.gd) without looking for it.
# (a) the machine crosses the ball's way ahead of it, and the camera has it in plain sight for three seconds before that;
# (b) so it is for a ball that rolls and one that boosts, also right after the last fight on the way in;
# (c) so it is with all enemies there, for a ball that comes from the park's own door, at 60, 90 and 120 Hz: one that boosts
#     all the way and one that only rolls have it in the picture for two seconds, see it cross ahead, and ram it within
#     25 seconds of its start;
# (d) what it wears moves with it: the part never leaves its place on the body, in bends, on slopes and after a ram;
# (e) it rattles while it runs, and only then;
# (f) it does not start behind the back of a ball that has rolled past.
# Planted: one that is as slow as a snail crosses behind the ball, also from the door.
# smoke: solo timeout=1200s

const Game := preload("res://src/game.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Runner := preload("res://src/world/runner.gd")
const RunnerLook := preload("res://src/world/runner_look.gd")
const RunnerRows := preload("res://src/world/runner_rows.gd")
const RunnerChase := preload("res://tests/support/runner_chase.gd")

const RATES := [60, 90, 120]
# By machine: from where the ball comes, and how fast. The Pit's last fight on the way in ends at z -152. The Islands
# throw a ball over the gap before the deck: there it is in the air, as fast as it comes there, or it has just landed.
const WAYS := {
	"bench_cart": [[Vector3(0, INF, -152), 25.0], [Vector3(0, INF, -152), 14.0], [Vector3(0, INF, -60), 25.0], [Vector3(0, INF, -60), 14.0]],
	"deck_bucket": [[Vector3(0, 112, -183), 36.0], [Vector3(0, INF, -120), 14.0]],
}
# How fast a ball comes from the door: one that boosts whenever it can, and one that only rolls.
const DOORS := [25.0, 14.0]
const DOOR_SEEN_S := 2.0
const FIRST_RAM_S := 25.0
const PAST_M := 30.0
const PAST_S := 2.0
const DOOR_S := 60.0
const THROWN := Vector3(0.0, 0.45, 0.89)
const ROLL_MPS := 14.0
const RIDE_S := 20.0
const SEEN_S := 3.0
const AHEAD_M := 8.0
const SNAIL_MPS := 3.0
const STRAY_M := 0.05
# Threads in a wooden frame, 9 m wide: the eye sees through it, a ray does not. Everything else hides what is behind it.
const OPEN_FRAME := "loom_frames"

var _t := preload("res://tests/support/t.gd").new("runner_cross_test")
var _game
var _rider: RunnerChase


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_rider = RunnerChase.new(_game)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.force_warden = true
	_game.ctx.calm = true
	var hz := Engine.physics_ticks_per_second
	for stage in range(1, ParkDefs.COUNT + 1):
		for row: Dictionary in RunnerRows.of(String(ParkDefs.DEFS[stage - 1].get("map", ""))):
			for rate: int in RATES:
				Engine.physics_ticks_per_second = rate
				for way: Array in WAYS[row.id]:
					var met := await _straight(row, stage, way, 0.0)
					var label := "%s before a ball at %.0f m/s from z %.0f at %d Hz" % [row.id, way[1], way[0].z, rate]
					_t.check(label + " crosses ahead of it", met.ahead >= AHEAD_M, "%.0f m" % met.ahead)
					_t.check(label + " is in sight before that", met.seen >= SEEN_S, "%.1f s" % met.seen)
					print("  %s: %.0f m ahead, %.1f s in sight" % [label, met.ahead, met.seen])
			Engine.physics_ticks_per_second = RATES[0]
			var late := await _straight(row, stage, WAYS[row.id][0], SNAIL_MPS)
			_t.check("planted: %s at %.0f m/s crosses behind the ball" % [row.id, SNAIL_MPS], late.ahead < 0.0, "%.0f m" % late.ahead)
			for rate: int in RATES:
				Engine.physics_ticks_per_second = rate
				for speed: float in DOORS:
					await _from_the_door(row, stage, speed)
			Engine.physics_ticks_per_second = RATES[0]
			await _from_the_door(row, stage, DOORS[0], SNAIL_MPS)
			await _past(row, stage)
			await _worn(row, stage)
	_t.check("machines were met", _t.checks > 0)
	Engine.physics_ticks_per_second = hz
	_game.free()
	quit(_t.verdict())


func _enter(row: Dictionary, stage: int) -> Runner:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	_game.run.stage_time = Runner.PARK_S
	return _game.world.get_node("Runner_" + String(row.id))


# How far ahead of the ball the machine is when it crosses the ball's line, and how long it was in the picture until then.
func _straight(row: Dictionary, stage: int, way: Array, slow: float) -> Dictionary:
	var runner := await _enter(row, stage)
	if slow > 0.0:
		runner.pace = [slow, slow, slow]
	var from: Vector3 = way[0]
	var speed: float = way[1]
	_rider.boosts = speed > ROLL_MPS
	_rider.place(Vector2(from.x, from.z), Vector2(from.x, from.z + 100.0), speed)
	if is_finite(from.y):
		_game.player.reset_to(from, THROWN * speed)
	var tick := 1.0 / Engine.physics_ticks_per_second
	var out := {"ahead": -INF, "seen": 0.0}
	var side := signf(runner.global_position.x - from.x)
	for i in int(RIDE_S / tick):
		_rider.steer(Vector2(from.x, _rider.at().y + 30.0), speed)
		# Held, the jump carries a ball in the air farther, as a player does it over the gap.
		if is_finite(from.y) and not _game.player.state.grounded:
			_game.player.source.hold["jump_held"] = true
		await physics_frame
		if _in_picture(runner):
			out.seen += tick
		if signf(runner.global_position.x - from.x) != side:
			out.ahead = runner.global_position.z - _rider.at().y
			break
		if _rider.at().y > runner.global_position.z + AHEAD_M:
			out.ahead = runner.global_position.z - _rider.at().y
			break
	_game.player.source.hold = {}
	_rider.boosts = true
	return out


func _from_the_door(row: Dictionary, stage: int, speed: float, slow := 0.0) -> void:
	_game.ctx.calm = false
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	await physics_frame
	var runner: Runner = _game.world.get_node("Runner_" + String(row.id))
	if slow > 0.0:
		runner.pace = [slow, slow, slow]
	var side := signf(runner.global_position.x)
	var tick := 1.0 / Engine.physics_ticks_per_second
	_rider.boosts = speed > ROLL_MPS
	var ahead := -INF
	var seen := 0.0
	var began := INF
	for i in int(DOOR_S / tick):
		_rider.steer(Vector2(0.0, _rider.at().y + 30.0), speed)
		# Held, the jump carries it over the last gap.
		if row.id == "deck_bucket" and _rider.at().y < -100.0 and not _game.player.state.grounded:
			_game.player.source.hold["jump_held"] = true
		await physics_frame
		if _in_picture(runner):
			seen += tick
		if runner.state == Runner.RUNNING and began == INF:
			began = _game.run.stage_time
		if signf(runner.global_position.x) != side or _rider.at().y > runner.global_position.z + AHEAD_M:
			ahead = runner.global_position.z - _rider.at().y
			break
	var label := "%s, with enemies, before a ball at %.0f m/s from the door at %d Hz" % [row.id, speed, Engine.physics_ticks_per_second]
	if slow > 0.0:
		_t.check("planted: at %.0f m/s %s crosses behind it" % [slow, label], ahead < 0.0, "%.0f m" % ahead)
	else:
		_t.check(label + " crosses ahead of it", ahead >= AHEAD_M, "%.0f m, at %.1f s" % [ahead, _game.run.stage_time])
		_t.check(label + " is in the picture before that", seen >= DOOR_SEEN_S, "%.1f s" % seen)
		var crossed: float = _game.run.stage_time
		_rider.cuts = true
		await _rider.chase(runner, RunnerRows.road(row), speed, FIRST_RAM_S, func(): return runner.rams >= 1)
		_rider.cuts = false
		var took: float = _game.run.stage_time - began
		_t.check(label + " is rammed soon after its start", runner.rams >= 1 and took >= 0.0 and took <= FIRST_RAM_S, "%.1f s, %d rams" % [took, runner.rams])
		print("  %s: starts at %.1f s, crosses %.0f m ahead at %.1f s, %.1f s in the picture, rammed %.1f s after its start (%d), rival %s" % [
			label, began, ahead, crossed, seen, took, runner.rams, _game.world.rogue != null])
	_game.player.source.hold = {}
	_rider.boosts = true
	_game.ctx.calm = true


func _past(row: Dictionary, stage: int) -> void:
	var runner := await _enter(row, stage)
	var at := Vector2(runner.global_position.x, runner.global_position.z)
	var way := (Vector2(0.0, at.y) - at).normalized()
	_rider.place(at + way * PAST_M, at + way * PAST_M * 2.0, ROLL_MPS)
	for i in int(PAST_S * Engine.physics_ticks_per_second):
		await physics_frame
	_t.eq("%s waits behind a ball that rolls away" % row.id, runner.state, Runner.STANDING)
	_rider.place(at + way * PAST_M * 1.5, at, ROLL_MPS)
	for i in 3:
		await physics_frame
	_t.eq("%s runs when it comes back" % row.id, runner.state, Runner.RUNNING)


func _in_picture(runner: Runner) -> bool:
	var camera := root.get_camera_3d()
	var part: Vector3 = runner.get_node("WornPart").global_position
	if camera == null or not camera.is_position_in_frustum(part) or camera.global_position.distance_to(part) > Runner.SIGHT_M + 20.0:
		return false
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, part, 1)
	while true:
		var hit := root.world_3d.direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return true
		if not OPEN_FRAME in String(hit.collider.name):
			return false
		ray.exclude = ray.exclude + [hit.rid]
	return false


# The part's place, measured from the body it stands in, tick by tick over the whole road and through a ram.
func _worn(row: Dictionary, stage: int) -> void:
	var audio = _game.presentation.audio
	var runner := await _enter(row, stage)
	var mark: int = audio.cue_log_total
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	_t.eq("%s is silent while it stands" % row.id, _heard(mark), 0)
	runner.set_off(0.0)
	var look: RunnerLook = runner.get_node("Look")
	var body: Node3D = look.get_child(0).get_child(0)
	var place := Vector3(0.0, float(row.seat) - float(row.pivot), 0.0)
	var stray := 0.0
	var leaned := 0.0
	var lies := Vector3.ZERO
	mark = audio.cue_log_total
	for i in int(route_s(row)) * Engine.physics_ticks_per_second:
		if i == 60:
			lies = runner.global_position + Vector3(0.0, 1.0, 2.0)
		# It lies where it rammed the machine, or it would roll down the slope and meet it again.
		if i >= 60:
			_game.player.reset_to(lies)
		await physics_frame
		stray = maxf(stray, body.to_local(runner.get_node("WornPart").global_position).distance_to(place))
		leaned = maxf(leaned, Vector2(body.rotation.x, body.rotation.z).length())
	_t.check("%s keeps its part in its place on the body" % row.id, stray <= STRAY_M, "%.3f m" % stray)
	_t.eq("%s was rammed on the way" % row.id, runner.rams, 1)
	_t.check("%s leans and is thrown about" % row.id, leaned > 0.1, "%.2f rad" % leaned)
	_t.check("%s rattles as it runs" % row.id, _heard(mark) > 40, "%d knocks" % _heard(mark))


func route_s(row: Dictionary) -> float:
	return minf(30.0, preload("res://src/world/route.gd").new(RunnerRows.road(row)).total / Runner.PACE[1])


func _heard(mark: int) -> int:
	return _game.presentation.audio.cues_since(mark).filter(func(cue: Array) -> bool: return cue[0] == RunnerLook.RATTLE).size()
