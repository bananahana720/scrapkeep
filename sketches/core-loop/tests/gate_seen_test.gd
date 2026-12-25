# smoke: fixed-fps=60 timeout=340s (six parks and the Slag Bowl; waits are counted in physics ticks)
extends SceneTree

# A free gate takes only a choice that was seen. In every park the Warden breaks with the ball rolling at the middle
# gate: no gate takes anything before it has stood drawn READY_S, a ball that only rolls on is never carried out of
# the park without a part, a ball that passes the arches without a choice rolls on as fast as its climb allows, and
# a ball that wants one gets one. In the Slag Bowl Brindle's two gates rise off the ball's line, both in view and
# apart, stay where they stood, and are taken by a ball that steers at them. Rows give the seconds from the win to
# the take, rolling on and wanting one, and the speeds around the arches.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Arena := preload("res://src/boss/arena.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const T := preload("res://tests/support/t.gd")

const STAGES := [1, 2, 3, 4, 5, 6]
const RATES := [60, 90, 120]
# Metres in front of the middle gate and speed when the Warden breaks.
const BREAKS := [[4.0, 25.0], [20.0, 15.0], [40.0, 30.0]]
# The parks whose every break also runs at the other clocks: the river that hides its gates and a plain one.
const CLOCK_STAGES := [1, 3]
const ROLL_S := 8.0
const WANT_S := 14.0
const LAND_S := 12.0
const WIN_HELD_S := 3600.0
const BOWL_SPEED := 30.0
const BOWL_HEADINGS := 8
const BOWL_RINGS := [12.0, 24.0]
# Both gates in the picture: within this angle of the ball's heading.
const VIEW_DEG := 50.0
const APART_M := 12.0
const LIFT := 1.05
# Past the arches without a choice the ball keeps at least this share of the energy its climb leaves it.
const KEPT_SHARE := 0.7
# The gates' rules, read by name so the same test also runs, and goes red, on code from before them.
var READY_S: float = (RewardGates as Script).get_script_constant_map().get("READY_S", 1.0)
var COURSE_M: float = (RewardGates as Script).get_script_constant_map().get("COURSE_M", 8.0)

var _t := T.new("gate_seen_test")
var _game
var _build
var _source := Intent.Scripted.new()
var _taken := ""
# The Slag Bowl cases in which the ball rolled through a gate whose bar was still down.
var _met_shut: Array[String] = []


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	await _frames(2)
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_build = _game.ctx.build
	_game.ctx.events.reward_chosen.connect(func(part: String) -> void: _taken = part)
	await _frames(3)
	for stage in STAGES:
		for r in RATES.size():
			if r > 0 and not stage in CLOCK_STAGES:
				continue
			Engine.physics_ticks_per_second = RATES[r]
			for c in BREAKS:
				for wants in [false, true]:
					await _park_break(stage, c[0], c[1], wants)
	for r in RATES.size():
		Engine.physics_ticks_per_second = RATES[r]
		await _bowl(RATES[r])
	Engine.physics_ticks_per_second = RATES[0]
	quit(_t.verdict())


func _enter(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	for i in 600:
		if _game.run.stage == stage and _game.ctx.terrain.is_ready(stage):
			break
		await physics_frame
	await _ticks(3)


# The Warden breaks with the ball rolling at the middle gate.
func _park_break(stage: int, before_m: float, speed: float, wants: bool) -> void:
	await _enter(stage)
	var hz := Engine.physics_ticks_per_second
	var name: String = _game.ctx.terrain.map().title
	var label := "%s %dHz %.0f m before the gates at %.0f m/s, %s" % [name, hz, before_m, speed, "wanting one" if wants else "rolling on"]
	var slots: Array = _game.ctx.terrain.map().gate_slots
	var slot: Dictionary = slots[slots.size() >> 1]
	var facing: Vector3 = slot["facing"]
	_place_ball(Vector3(slot["at"].x, 0.0, slot["at"].y) - facing * before_m, facing, speed)
	await _ticks(1)
	_taken = ""
	var parts: int = _game.run.parts.size()
	_game.flow.unseal()
	var shown_tick := -1
	var shut_when_shown := false
	var took_tick := -1
	var stood := 0.0
	var left := false
	var line_at := Vector3(slot["at"].x, 0.0, slot["at"].y)
	var trail: Array[Dictionary] = []
	var passed_tick := -1
	for i in roundi((WANT_S if wants else ROLL_S) * hz):
		var gates = _build.gates
		if wants and gates.is_open():
			_want(gates)
		await physics_frame
		gates = _build.gates
		if not is_instance_valid(gates):
			left = _game.run.stage != stage
			break
		trail.append({"speed": _game.player.state.velocity.length(), "at": _game.player.shown_position(), "flat": _game.player.planar_velocity()})
		if passed_tick < 0 and _taken == "" and (_game.player.shown_position() - line_at).dot(facing) >= 0.0:
			passed_tick = i
		if not wants and passed_tick >= 0 and i == passed_tick + hz:
			_passed(label, trail, passed_tick, hz)
		if shown_tick < 0 and gates.is_open() and gates.visible:
			shown_tick = i
			shut_when_shown = range(gates.offers.size()).all(func(k: int) -> bool: return gates.gate_state(k) == "locked")
		if _taken != "":
			took_tick = i
			stood = float(i - shown_tick) / hz if shown_tick >= 0 else -1.0
			break
		if _game.run.stage != stage:
			left = true
			break
	_t.check("%s: the gates stand up locked" % label, shown_tick >= 0 and shut_when_shown)
	_t.check("%s: no gate takes before it stood drawn %.1f s" % [label, READY_S],
		took_tick < 0 or stood >= READY_S - 1.0 / hz, "taken after it stood %.2f s" % stood)
	_t.check("%s: the park is not left without a part" % label, not left or _game.run.parts.size() > parts)
	if wants:
		_t.check("%s: a ball that wants one gets one" % label, took_tick >= 0)
	_row("%s: win to take %s" % [label, "%.2f s" % (float(took_tick + 1) / hz) if took_tick >= 0 else "none in %.0f s" % (WANT_S if wants else ROLL_S)])
	_source.hold = {}


# Speeds one second before, at and after the arch line of a ball that crossed it without a choice.
func _passed(label: String, trail: Array[Dictionary], at: int, hz: int) -> void:
	var before: Dictionary = trail[maxi(0, at - hz)]
	var cross: Dictionary = trail[at]
	var after: Dictionary = trail[at + hz]
	var gravity: float = _game.player.tuning.f("gravity")
	var climb: float = (after["at"] as Vector3).y - (cross["at"] as Vector3).y
	var left := maxf(0.0, cross["speed"] * cross["speed"] - 2.0 * gravity * climb)
	var turned := rad_to_deg((cross["flat"] as Vector3).angle_to(after["flat"])) if (after["flat"] as Vector3).length() > 0.5 else 180.0
	_t.check("%s: past the arches without a choice the ball rolls on as fast as its climb allows" % label,
		after["speed"] * after["speed"] >= KEPT_SHARE * left, "%.1f m/s at the arches, %.1f a second later, climbed %.1f m" % [cross["speed"], after["speed"], climb])
	_row("%s: passed the arches without a choice, %.1f m/s a second before, %.1f at them, %.1f a second after, climbed %.1f m, turned %.0f deg" % [
		label, before["speed"], cross["speed"], after["speed"], climb, turned])


# Brindle's gates on the Slag Bowl's floor, opened as the rout opens them: at the ball, along its rolling.
func _bowl(hz: int) -> void:
	var arena = await _slag_bowl()
	if not _t.check("%dHz: the Slag Bowl stands" % hz, is_instance_valid(arena)):
		return
	var took_roll: Array[String] = []
	var took_want: Array[String] = []
	for ring in BOWL_RINGS:
		for k in BOWL_HEADINGS:
			var angle := TAU * float(k) / BOWL_HEADINGS
			for wants in [false, true]:
				if not is_instance_valid(arena):
					arena = await _slag_bowl()
				var centre: Vector3 = arena.global_position
				var at: Vector3 = arena.point_at(angle, ring)
				# Round the bowl and across it, as a ball does after the last hit.
				var heading: Vector3 = Vector3(-sin(angle), 0.0, cos(angle)) if ring > BOWL_RINGS[0] else (centre - at).normalized()
				heading.y = 0.0
				var label := "Slag Bowl %dHz at %.0f m, %.0f deg, %s" % [hz, ring, rad_to_deg(angle), "wanting one" if wants else "rolling on"]
				var took: float = await _bowl_case(label, arena, at, heading.normalized(), wants)
				(took_want if wants else took_roll).append("%.2f" % took if took >= 0.0 else "-")
	_row("Slag Bowl %dHz: win to take rolling on [%s] s" % [hz, ", ".join(PackedStringArray(took_roll))])
	_row("Slag Bowl %dHz: win to take wanting one [%s] s" % [hz, ", ".join(PackedStringArray(took_want))])


# The Slag Bowl as Brindle's win leaves it: the hull he rode out of stands as part of the world and the win's own
# gates are never offered. The win's clock is held, so that every case rolls in the same win.
# `hull_turn` stands the hull at that angle round the bowl, where the fight could have left it.
func _slag_bowl(hull_turn := NAN):
	await _enter(_game.ctx.stages.last_of(1))
	_game.flow.victory_plan = func() -> Dictionary: return {"hold": WIN_HELD_S}
	_game.flow.enter_boss(Vector3(16.0, 0.0, 0.0))
	await _ticks(3)
	var boss = _game.boss
	if is_finite(hull_turn):
		boss.ship.move_to(boss.arena.point_at(hull_turn, Rules.CIRCLE_RADIUS), Arena.tangent(hull_turn))
	boss.jump_to_phase(4)
	for i in roundi(LAND_S * Engine.physics_ticks_per_second):
		if boss.scooter_landed():
			break
		await physics_frame
	if not _t.check("%dHz: Brindle's scooter lands" % Engine.physics_ticks_per_second, boss.scooter_landed()):
		return null
	var at: Vector3 = boss.scooter.global_position
	_game.player.reset_to(at, Vector3.FORWARD * 50.0)
	_game.player.body().global_position = at
	_game.player.touch_body(boss.scooter, Vector3.BACK)
	if not _t.check("%dHz: the catch wins the Slag Bowl" % Engine.physics_ticks_per_second, _game.flow.state_name() == "victory", _game.flow.state_name()):
		return null
	boss.brindle_cobalt_offers = []
	await _ticks(3)
	return boss.arena


func _row(text: String) -> void:
	print(text)


# Gates from before the take rule also wanted the tick's length.
# Gates from before free gates stepped with the ball's heading as well.
func _step(gates, ball: Vector3) -> void:
	if gates.get_method_argument_count("step") > 1:
		gates.step(ball, _game.player.planar_velocity().normalized())
	else:
		gates.step(ball)


func _bowl_case(label: String, arena, at: Vector3, heading: Vector3, wants: bool) -> float:
	var hz := Engine.physics_ticks_per_second
	_place_ball(at, heading, BOWL_SPEED, arena.ground_query())
	await _ticks(1)
	var gates = RewardGates.new()
	arena.add_child(gates)
	gates.setup(arena.ground_query())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(label)
	var picks := RewardGates.roll_cobalt_boss_picks(rng, _game.run.class_id(), _game.run.parts, 2)
	var ball: Vector3 = _game.player.shown_position()
	var velocity: Vector3 = _game.player.planar_velocity()
	gates.open(picks, ball, velocity.normalized(), _game.run.parts)
	# Where no place will do the gates wait for one, and rise as the ball rolls on.
	var rose := 0.0 if gates.is_open() else -1.0
	if rose >= 0.0:
		_placed_clear(label + ", rising", gates.offers, ball, velocity.normalized())
	var stood_at: Array = gates.offers.map(func(offer: Dictionary) -> Vector3: return offer["at"])
	var moved := false
	var was_at := ball
	var took := -1.0
	var chose := [""]
	gates.chosen.connect(func(id: String) -> void: chose[0] = id)
	for i in roundi((WANT_S if wants else ROLL_S) * hz):
		if wants and gates.is_open():
			_want(gates)
		await physics_frame
		if not is_instance_valid(gates):
			break
		var now: Vector3 = _game.player.shown_position()
		for k in gates.offers.size():
			var at_gate: Vector3 = gates.offers[k]["at"]
			var facing: Vector3 = gates.offers[k]["facing"]
			if not _open(gates, k) and (was_at - at_gate).dot(facing) < 0.0 and (now - at_gate).dot(facing) >= 0.0 \
					and RewardGates.inside_arch(now - at_gate, facing) and not label in _met_shut:
				_met_shut.append(label)
		was_at = now
		if chose[0] == "":
			_step(gates, now)
		if rose < 0.0 and gates.is_open():
			rose = float(i + 1) / hz
			stood_at = gates.offers.map(func(offer: Dictionary) -> Vector3: return offer["at"])
			_placed_clear(label + ", rising late", gates.offers, _game.player.shown_position(), _game.player.planar_velocity().normalized())
		if gates.is_open():
			moved = moved or gates.offers.map(func(offer: Dictionary) -> Vector3: return offer["at"]) != stood_at
		if chose[0] != "":
			took = float(i + 1) / hz
			_t.check("%s: taken only after the gate stood %.1f s" % [label, READY_S], float(i) / hz - rose >= READY_S - 1.0 / hz)
			break
	if not _t.check("%s: the Slag Bowl stands through the case" % label, is_instance_valid(gates)):
		_source.hold = {}
		return -1.0
	_t.check("%s: the gates stay where they stood" % label, not moved)
	if wants:
		_t.check("%s: a ball that wants one gets one" % label, took >= 0.0)
	gates.close()
	gates.queue_free()
	_source.hold = {}
	return took


# Off the ball's straight line, both in view and far enough apart to choose.
func _placed_clear(label: String, offers: Array, ball: Vector3, heading: Vector3) -> void:
	if not _t.check("%s: two gates" % label, offers.size() == 2):
		return
	var side := heading.cross(Vector3.UP).normalized()
	var worst_side := INF
	var widest := 0.0
	for offer in offers:
		var rel: Vector3 = offer["at"] - ball
		rel.y = 0.0
		worst_side = minf(worst_side, absf(rel.dot(side)) if rel.dot(heading) > 0.0 else INF)
		widest = maxf(widest, rad_to_deg(absf(atan2(rel.dot(side), rel.dot(heading)))))
	var apart: float = Vector2(offers[0]["at"].x - offers[1]["at"].x, offers[0]["at"].z - offers[1]["at"].z).length()
	_t.check("%s: no gate on the ball's line" % label, worst_side >= COURSE_M, "nearest %.1f m beside it" % worst_side)
	_t.check("%s: both in view, %.0f m or more apart" % [label, APART_M], widest <= VIEW_DEG and apart >= APART_M,
		"widest %.0f deg, %.1f m apart" % [widest, apart])


# Steer as a player who wants a part does: at the nearest gate that stands open, else the nearest. A gate the
# ball stood in when it rose stays shut until the ball rolls out of its mouth, so out to the front first.
func _want(gates) -> void:
	var offers: Array = gates.offers
	var ball: Vector3 = _game.player.shown_position()
	var best := 0
	var best_cost := INF
	for i in offers.size():
		var cost: float = ball.distance_to(offers[i]["at"]) + (0.0 if _open(gates, i) else 1000.0)
		if cost < best_cost:
			best_cost = cost
			best = i
	var at: Vector3 = offers[best]["at"]
	var facing: Vector3 = offers[best]["facing"]
	# Through the front when in front of it, else back round to the front first.
	var aim := at + facing * 4.0 if (ball - at).dot(facing) < 0.0 else at - facing * 16.0
	if not _open(gates, best) and gates.in_mouth(ball - at, facing):
		aim = at - facing * 16.0
	var to := aim - ball
	to.y = 0.0
	var velocity: Vector3 = _game.player.planar_velocity()
	var push: Vector3 = to.normalized() * maxf(BOWL_SPEED, velocity.length()) - velocity
	_game.camera.snap((push if push.length() > 1.0 else to).normalized())
	_source.hold = {"move": Vector2(0.0, 1.0)}


# Older gates take on any crossing and have no arming.
func _open(gates, index: int) -> bool:
	return not gates.has_method("armed") or gates.armed(index)


func _place_ball(at: Vector3, dir: Vector3, speed: float, ground = null) -> void:
	var foot: Vector3 = ground.drop_point(at.x, at.z, LIFT) if ground != null else _game.ctx.terrain.drop_point(at.x, at.z, LIFT)
	_game.player.reset_to(foot, dir * speed)
	_game.player.body().global_position = foot
	_game.camera.snap(dir)
	_source.hold = {"move": Vector2(0.0, 1.0)} if speed > 0.0 else {}


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
