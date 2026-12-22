# smoke: solo (the ride's siren and water run at wall pace)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

# The flume's ride in the running game (activities.gd surge_run on a trough row, the park's sluice_surge row).
# (a) the flume builds the trough with six marks, each on the trough's own floor, and the way below it on the ground;
# (b) rolling into the mouth lets the water go from close behind the ball, and the park row that calls it comes with it,
#     never before it;
# (c) passing the marks in order wins it: one progress step per mark, the ride's own event ends won, the sluice row
#     ends early and the win pays one part;
# (d) on a stage retry, a ball that leaves the canyon altogether loses the ride and nothing else: the sluice row ends,
#     and it does not re-open inside retry_s.
# (f) the fight at the end takes the held spans, one a call and no more, leaves nothing solid of them, and finds them
#     standing again on a retry.
# (e) the islands chute has no sluice. Its ring starts the course in time for the first pass.

const SEED := 31
const SLUICE_ID := "head_gate_sluice"
const FLOOR_TOL_M := 0.3
# The way below rounds the bumps off, and comes down to the ground over its first metres.
const GROUND_TOL_M := 3.0
const GROUND_FROM_M := 40.0
# Off the ride and off the way below it.
const OUTSIDE := Vector3(150.0, 0.0, -150.0)
# Where the Warden is fought, and how long three spans take to come down.
const DRUM := Vector3(230.0, 14.0, 480.0)
const FALL_SECONDS := 8.0
const OPEN_SECONDS := 12.0
const GATE_FRAMES := 30
const LOSE_SECONDS := 5.0
const EXPECTED_CHECKS := 20

var _game
var _t := preload("res://tests/support/t.gd").new("surge_course_park_test")
var _log: Array = []


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = Intent.Scripted.new()
	for sig in ["event_announced", "event_started", "event_ended", "event_progress"]:
		_game.events.connect(sig, func(a = null, b = null, _c = null): _log.append([sig, a, b]))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)


func _seen(sig: String, id: String) -> Array:
	return _log.filter(func(e): return e[0] == sig and e[1] == id)


func _hold(at: Vector3) -> void:
	_game.player.reset_to(at + Vector3(0.0, 1.05, 0.0), Vector3.ZERO)
	_game.player.set_velocity_now(Vector3.ZERO)
	await physics_frame


func _run() -> void:
	await _boot()
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(4)
	_log.clear()
	await _win()
	await _held_spans()
	_log.clear()
	_game.flow.enter_stage(2, Vector3.ZERO, true)
	await _frames(4)
	await _lose()
	_game.flow.enter_stage(5, Vector3.ZERO, false)
	await _frames(4)
	_log.clear()
	await _chute()
	_t.eq("expected check count", _t.checks + 1, EXPECTED_CHECKS)
	_game.free()
	await _frames(2)
	quit(_t.verdict())


func _open(s) -> bool:
	var ring: Vector3 = s.course.trough.line.at(s.course.trough.mouth_m + 8.0)
	for frame in int(OPEN_SECONDS * Engine.physics_ticks_per_second):
		await _hold(ring)
		if s.surge_live:
			return true
	return false


func _win() -> void:
	var s = _game.world.activities.site("surge_run")
	_t.check("(a) the flume builds the ride", s != null and s.course != null and s.course.model.gates.size() == 6, "no ride")
	if s == null or s.course == null:
		return
	while not s.course.ready_to_ride():
		await physics_frame
	await _frames(2)
	var m = s.course.model
	var off := []
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	for i in m.gates.size():
		var mark: Vector3 = Vector3(m.gates[i].x, m.gate_heights[i], m.gates[i].y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(mark + Vector3.UP * 4.0, mark + Vector3.DOWN * 4.0))
		if hit.is_empty() or hit.collider.name != "TroughDeck" or absf(hit.position.y - mark.y) > FLOOR_TOL_M:
			off.append([i, mark, hit.get("collider"), hit.get("position")])
	_t.check("(a) every mark stands on the trough's floor", off.is_empty(), str(off))
	var below = s.course.trough.ground_line
	var worst := 0.0
	for d in range(int(s.course.trough.spans[0].x + GROUND_FROM_M), int(below.total), 5):
		var p: Vector3 = below.at(d)
		worst = maxf(worst, absf(p.y - _game.ctx.terrain.height(p.x, p.z)))
	_t.check("(a) the water below runs on the canyon's floor", worst < GROUND_TOL_M, "%.1f m off it" % worst)
	var live := await _open(s)
	var let_go_m: float = s.course.trough.line.locate(_game.player.ball_position()).x - m.front
	for i in 5:
		await _hold(s.course.trough.line.at(s.course.trough.mouth_m + 8.0))
	var announced := _seen("event_announced", SLUICE_ID)
	var started := _seen("event_started", "surge_run")
	_t.check("(b) the mouth lets the water go and the call comes with it", live and announced.size() == 1
		and started.size() == 1 and _log.find(started[0]) < _log.find(announced[0]), str(_log))
	_t.check("(b) the water starts close behind the ball", let_go_m > 40.0 and let_go_m < 60.0, "%.0f m" % let_go_m)
	var parts_before: int = _game.run.parts.size()
	for gate in s.course.model.gates.size():
		for frame in GATE_FRAMES:
			await _hold(s.course.next_gate_point())
			if s.course.model.next_gate > gate or s.done:
				break
	await _frames(3)
	_t.check("(c) the marks in order win it", s.done and _seen("event_ended", "surge_run").map(func(e): return e[2]) == ["won"], str(_seen("event_ended", "surge_run")))
	_t.check("(c) one progress step per mark", _seen("event_progress", "surge_run").size() >= 6, str(_seen("event_progress", "surge_run").size()))
	_t.check("(c) the sluice row ends early", _seen("event_ended", SLUICE_ID).size() == 1, str(_seen("event_ended", SLUICE_ID)))
	_t.eq("(c) the win pays one part", _game.run.parts.size() - parts_before, 1)


func _held_spans() -> void:
	var course = _game.world.activities.site("surge_run").course
	var first: int = course.trough.spans.size() - course.trough.held_spans
	var last: Vector3 = course.trough.line.at(course.trough.line.total - 20.0)
	var facts := {}
	var count := func(kind: String, _at: Vector3) -> void: facts[kind] = int(facts.get(kind, 0)) + 1
	_game.events.world_fact.connect(count)
	for i in first:
		course.model.fallen[i] = 1
	for i in 2:
		course.model.fallen[first + i] = 1
	course.drop_next_span()
	for frame in 30:
		await _hold(last)
	_t.eq("(f) the last one waits while the player is on it", course.model.held_standing(), 1)
	for i in 2:
		course.model.fallen[first + i] = 0
	for i in 5:
		course.drop_next_span()
	for frame in int(FALL_SECONDS * Engine.physics_ticks_per_second):
		await _hold(DRUM)
	_t.eq("(f) then all three are down", course.model.held_standing(), 0)
	var solid := []
	for i in range(first, course.trough.spans.size()):
		for shape in course.get_node("Span%d" % (i + 1)).find_children("*", "CollisionShape3D", true, false):
			if not shape.disabled:
				solid.append(shape.get_path())
	_t.check("(f) and nothing solid is left of them", solid.is_empty(), str(solid))
	_game.events.world_fact.disconnect(count)
	_t.check("(f) a fallen trestle is heard and pays nothing a cracked wall pays", facts.get("trestle_wrecked", 0) >= 6 and not facts.has("wall_crumbled"), str(facts))


func _lose() -> void:
	var s = _game.world.activities.site("surge_run")
	if s == null or s.course == null:
		_t.check("(d) the retry builds the ride", false, "no ride")
		return
	while not s.course.ready_to_ride():
		await physics_frame
	_t.eq("(f) on a retry the held spans stand again", s.course.model.held_standing(), 3)
	await _open(s)
	var outside: Vector3 = s.course.next_gate_point() + OUTSIDE
	for frame in int(LOSE_SECONDS * Engine.physics_ticks_per_second):
		await _hold(outside)
		if not _seen("event_ended", "surge_run").is_empty():
			break
	_t.check("(d) leaving the canyon loses the ride", _seen("event_ended", "surge_run").map(func(e): return e[2]) == ["lost"] and not s.done,
		str(_seen("event_ended", "surge_run")))
	_t.check("(d) the sluice row ends with it", _seen("event_ended", SLUICE_ID).size() == 1, str(_seen("event_ended", SLUICE_ID)))
	for frame in int((float(s.rule.retry_s) - 1.0) * Engine.physics_ticks_per_second):
		await _hold(s.course.trough.line.at(s.course.trough.mouth_m + 8.0))
	_t.check("(d) it does not re-open inside retry_s", not s.started and _seen("event_announced", SLUICE_ID).size() == 1, str(_seen("event_announced", SLUICE_ID)))


func _chute() -> void:
	var s = _game.world.activities.site("surge_run")
	if s == null or s.course == null:
		_t.check("(e) the islands build the chute", false, "no course")
		return
	await _hold(s.global_position)
	await _frames(2)
	_t.check("(e) crossing the chute ring starts the course", s.surge_live and _seen("event_started", "surge_run").size() == 1, str(_log))
	await _hold(s.course.next_gate_point())
	await _frames(2)
	_t.eq("(e) the first pass counts", s.course.model.next_gate, 1)
