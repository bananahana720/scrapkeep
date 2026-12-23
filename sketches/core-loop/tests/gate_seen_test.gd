# smoke: fixed-fps=60 timeout=340s (six parks and the Slag Bowl; waits are counted in physics ticks)
extends SceneTree

# A free gate takes only a choice that was seen. In every park the Warden breaks with the ball rolling at the middle
# gate: no gate takes anything before it has stood drawn READY_S, a ball that only rolls on is never carried out of
# the park without a part, and a ball that wants one gets one. In the Slag Bowl Brindle's two gates rise off the
# ball's line, both in view and apart, are placed again only every REPLACE_S and never on its nose, and are taken by
# a ball that steers at them. Rows give the seconds from the win to the take, rolling on and wanting one.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const T := preload("res://tests/support/t.gd")

const STAGES := [1, 2, 3, 4, 5, 6]
const RATES := [60, 90, 120]
# Metres in front of the middle gate and speed when the Warden breaks.
const BREAKS := [[4.0, 25.0], [20.0, 15.0], [40.0, 30.0]]
# The parks whose every break also runs at the other clocks: the river that hides its gates and a plain one.
const CLOCK_STAGES := [1, 3]
const ROLL_S := 8.0
const WANT_S := 14.0
const BOWL_SPEED := 30.0
const BOWL_HEADINGS := 8
const BOWL_RINGS := [12.0, 24.0]
# Both gates in the picture: within this angle of the ball's heading.
const VIEW_DEG := 50.0
const APART_M := 12.0
const LIFT := 1.05
# The gates' rules, read by name so the same test also runs, and goes red, on code from before them.
var READY_S: float = (RewardGates as Script).get_script_constant_map().get("READY_S", 1.0)
var REPLACE_S: float = (RewardGates as Script).get_script_constant_map().get("REPLACE_S", 3.0)
var COURSE_M: float = (RewardGates as Script).get_script_constant_map().get("COURSE_M", 8.0)

var _t := T.new("gate_seen_test")
var _game
var _build
var _source := Intent.Scripted.new()
var _rows: Array[String] = []
var _taken := ""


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
	for row in _rows:
		print(row)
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
	for i in roundi((WANT_S if wants else ROLL_S) * hz):
		var gates = _build.gates
		if wants and gates.is_open():
			_want(gates.offers)
		await physics_frame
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
	_rows.append("%s: win to take %s" % [label, "%.2f s" % (float(took_tick + 1) / hz) if took_tick >= 0 else "none in %.0f s" % (WANT_S if wants else ROLL_S)])
	_source.hold = {}


# Brindle's gates on the Slag Bowl's floor, opened as the rout opens them: at the ball, along its rolling.
func _bowl(hz: int) -> void:
	_game.ctx.run.enter_stage(_game.ctx.stages.last_of(1))
	_game.boss.enter_arena(Vector3(16.0, 0.0, 0.0))
	await _ticks(3)
	var arena = _game.boss.arena
	if not _t.check("%dHz: the Slag Bowl stands" % hz, is_instance_valid(arena)):
		return
	var centre: Vector3 = arena.global_position
	var took_roll: Array[String] = []
	var took_want: Array[String] = []
	for ring in BOWL_RINGS:
		for k in BOWL_HEADINGS:
			var angle := TAU * float(k) / BOWL_HEADINGS
			var at: Vector3 = arena.point_at(angle, ring)
			# Round the bowl and across it, as a ball does after the last hit.
			var heading: Vector3 = Vector3(-sin(angle), 0.0, cos(angle)) if ring > BOWL_RINGS[0] else (centre - at).normalized()
			heading.y = 0.0
			for wants in [false, true]:
				var label := "Slag Bowl %dHz at %.0f m, %.0f deg, %s" % [hz, ring, rad_to_deg(angle), "wanting one" if wants else "rolling on"]
				var took: float = await _bowl_case(label, arena, at, heading.normalized(), wants)
				(took_want if wants else took_roll).append("%.2f" % took if took >= 0.0 else "-")
	_rows.append("Slag Bowl %dHz: win to take rolling on [%s] s" % [hz, ", ".join(PackedStringArray(took_roll))])
	_rows.append("Slag Bowl %dHz: win to take wanting one [%s] s" % [hz, ", ".join(PackedStringArray(took_want))])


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
	_placed_clear(label + ", rising", gates.offers, ball, velocity.normalized())
	var took := -1.0
	var placed_tick := 0
	var replaced := 0
	var soonest := INF
	var chose := [""]
	gates.chosen.connect(func(id: String) -> void: chose[0] = id)
	for i in roundi((WANT_S if wants else ROLL_S) * hz):
		if wants and gates.is_open():
			_want(gates.offers)
		await physics_frame
		var now: Vector3 = _game.player.shown_position()
		var v: Vector3 = _game.player.planar_velocity()
		var heading_now := v.normalized() if v.length() > 0.5 else heading
		if gates.is_open() and gates.step(now, heading_now):
			replaced += 1
			soonest = minf(soonest, float(i - placed_tick) / hz)
			placed_tick = i
			_placed_clear(label + ", placed again", gates.offers, now, heading_now)
		if chose[0] != "":
			took = float(i + 1) / hz
			_t.check("%s: taken only after the gate stood %.1f s" % [label, READY_S],
				float(i - placed_tick) / hz >= READY_S - 1.0 / hz)
			break
	_t.check("%s: placed again at most every %.0f s" % [label, REPLACE_S], replaced == 0 or soonest >= REPLACE_S - 1.0 / hz,
		"%d times, soonest after %.2f s" % [replaced, soonest])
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


# Steer as a player who wants a part does: at the nearest gate.
func _want(offers: Array) -> void:
	var ball: Vector3 = _game.player.shown_position()
	var best := 0
	for i in offers.size():
		if ball.distance_to(offers[i]["at"]) < ball.distance_to(offers[best]["at"]):
			best = i
	var at: Vector3 = offers[best]["at"]
	var facing: Vector3 = offers[best]["facing"]
	# Through the front when in front of it, else back round to the front first.
	var aim := at + facing * 4.0 if (ball - at).dot(facing) < 0.0 else at - facing * 16.0
	var to := aim - ball
	to.y = 0.0
	var velocity: Vector3 = _game.player.planar_velocity()
	var push: Vector3 = to.normalized() * maxf(BOWL_SPEED, velocity.length()) - velocity
	_game.camera.snap((push if push.length() > 1.0 else to).normalized())
	_source.hold = {"move": Vector2(0.0, 1.0)}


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
