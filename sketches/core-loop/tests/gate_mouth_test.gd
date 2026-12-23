# smoke: fixed-fps=60 timeout=300s (the Pit's middle gate at three clocks; waits are counted in physics ticks)
extends SceneTree

# A ball that stops in a gate's mouth is not shut out of it. The Pit's Warden breaks with the ball standing in the
# middle gate's mouth, in front of its middle or past it: the bar lifts about a second after the gates stand
# (RewardGates.SLOW_S of standing slow, once READY_S is up), nothing is taken while the ball stands there, and rolling
# on through the gate's middle, forward or back, takes that gate's part once. A ball that rolls through the middle at
# 10 m/s as the gates rise takes nothing, and neither does one that rolls slower and is still in front of the middle
# when READY_S is up.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 3
const RATES := [60, 90, 120]
# Where the ball stands when the Warden breaks, in metres along the middle gate's facing.
const STANDS := [-3.0, 3.0]
# The bar is up by this long after the gates stand.
const LIFT_BY_S := 1.5
# Held still with the bar up: nothing is taken.
const STAND_S := 1.0
const ROLL_S := 4.0
# Metres in front of the middle, speed, and whether the player pushes on: through before READY_S is up, and after it.
const THROUGHS := [[6.0, 10.0, true], [7.5, 5.5, false]]
const THROUGH_WATCH_S := 3.0
const LIFT := 1.05

var _t := T.new("gate_mouth_test")
var _game
var _build
var _source := Intent.Scripted.new()
var _taken: Array[String] = []


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	await _ticks(2)
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_build = _game.ctx.build
	_game.ctx.events.reward_chosen.connect(func(part: String) -> void: _taken.append(part))
	await _ticks(3)
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		for stand in STANDS:
			await _stand_in_mouth(rate, stand)
		for through in THROUGHS:
			await _roll_through(rate, through[0], through[1], through[2])
	Engine.physics_ticks_per_second = RATES[0]
	quit(_t.verdict())


func _stand_in_mouth(hz: int, stand: float) -> void:
	var slot := await _enter()
	var facing: Vector3 = slot["facing"]
	var label := "%dHz standing %.0f m %s the middle gate's middle" % [hz, absf(stand), "before" if stand < 0.0 else "past"]
	_place_ball(slot["line"] + facing * stand, facing, 0.0)
	_source.hold = {}
	await _ticks(1)
	_taken.clear()
	_game.flow.unseal()
	var gates = _build.gates
	var mid := -1
	var shown_tick := -1
	var lift_tick := -1
	for i in roundi((LIFT_BY_S + 2.0) * hz):
		await physics_frame
		if shown_tick < 0 and gates.is_open() and gates.visible:
			shown_tick = i
			mid = gates.offers.size() >> 1
		if mid >= 0 and gates.armed(mid):
			lift_tick = i
			break
	var lifted_s := float(lift_tick - shown_tick) / hz if lift_tick >= 0 else -1.0
	_t.check("%s: the bar lifts about a second after the gates stand" % label,
		lift_tick >= 0 and lifted_s <= LIFT_BY_S and gates.gate_state(mid) == "ready", "lifted after %.2f s" % lifted_s)
	if lift_tick < 0:
		return
	var rel: Vector3 = _game.player.shown_position() - gates.offers[mid]["at"]
	_t.check("%s: the ball stood in its mouth" % label, gates.in_mouth(rel, facing), "%.1f m along" % rel.dot(facing))
	var part: String = gates.offers[mid]["part_id"]
	await _ticks(roundi(STAND_S * hz))
	_t.check("%s: nothing is taken while it stands with the bar up" % label, _taken.is_empty(), "took %s" % [_taken])
	var way := facing if stand < 0.0 else -facing
	_game.camera.snap(way)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	var took_tick := -1
	for i in roundi(ROLL_S * hz):
		await physics_frame
		if took_tick < 0 and not _taken.is_empty():
			took_tick = i
	_source.hold = {}
	_t.check("%s: rolling on %s through its middle takes its part once" % [label, "forward" if stand < 0.0 else "back"],
		_taken == [part], "took %s, wanted [%s]" % [_taken, part])
	print("%s: bar up %.2f s after the gates stood, taken %.2f s after rolling on" % [label, lifted_s,
		float(took_tick + 1) / hz if took_tick >= 0 else -1.0])


func _roll_through(hz: int, before_m: float, speed: float, pushed: bool) -> void:
	var slot := await _enter()
	var facing: Vector3 = slot["facing"]
	var label := "%dHz rolling through the middle gate at %.0f m/s as it rises" % [hz, speed]
	_place_ball(slot["line"] - facing * before_m, facing, speed)
	if not pushed:
		_source.hold = {}
	await _ticks(1)
	_taken.clear()
	_game.flow.unseal()
	var gates = _build.gates
	var stood := 0.0
	var crossed_s := -1.0
	for i in roundi(THROUGH_WATCH_S * hz):
		await physics_frame
		stood += 1.0 / hz if gates.is_open() and gates.visible else 0.0
		if crossed_s < 0.0 and (_game.player.shown_position() - slot["line"]).dot(facing) >= 0.0:
			crossed_s = stood
	_source.hold = {}
	_t.check("%s: it crosses and takes nothing" % label, crossed_s >= 0.0 and _taken.is_empty(), "crossed when they had stood %.2f s, took %s" % [crossed_s, _taken])
	_t.check("%s: the gates had stood %s than %.0f s" % [label, "less" if pushed else "longer", RewardGates.READY_S],
		crossed_s >= 0.0 and (crossed_s < RewardGates.READY_S) == pushed, "%.2f s" % crossed_s)


func _enter() -> Dictionary:
	_game.flow.enter_stage(STAGE, Vector3(0.0, 0.0, 14.0), false)
	for i in 600:
		if _game.run.stage == STAGE and _game.ctx.terrain.is_ready(STAGE):
			break
		await physics_frame
	await _ticks(3)
	var slots: Array = _game.ctx.terrain.map().gate_slots
	var slot: Dictionary = slots[slots.size() >> 1]
	return {"facing": slot["facing"], "line": Vector3(slot["at"].x, 0.0, slot["at"].y)}


func _place_ball(at: Vector3, dir: Vector3, speed: float) -> void:
	var foot: Vector3 = _game.ctx.terrain.drop_point(at.x, at.z, LIFT)
	_game.player.reset_to(foot, dir * speed)
	_game.player.body().global_position = foot
	_game.camera.snap(dir)
	_source.hold = {"move": Vector2(0.0, 1.0)} if speed > 0.0 else {}


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
