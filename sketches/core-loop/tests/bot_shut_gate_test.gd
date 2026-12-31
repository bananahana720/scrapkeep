# smoke: fixed-fps=60 timeout=240s (the Pit at three clocks; waits are counted in physics ticks)
extends SceneTree
# guards: src/build/reward_gates.gd in_mouth inside_arch step

# The bot takes a part from a gate it stood in when the gates rose. In the Pit the Warden breaks with the ball
# rolling at gate 0, the gate the skipper picks, so the ball is in that gate's mouth before it has stood READY_S.
# The gate stays shut until the ball rolls out of its mouth; the bot's own steering (BotDriver.tick) must roll it out
# and come in again from the front.

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 3
const RATES := [60, 90, 120]
# Metres in front of gate 0 and speed when the Warden breaks: both reach its mouth inside the first second.
const BREAKS := [[3.0, 10.0], [20.0, 25.0]]
const TAKE_S := 12.0
const LIFT := 1.05

var _t := T.new("bot_shut_gate_test")
var _game
var _driver
var _taken := ""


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
	_driver = BotDriver.new(_game, "skipper", 1)
	_driver.start()
	_game.ctx.events.reward_chosen.connect(func(part: String) -> void: _taken = part)
	await _ticks(3)
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		for c in BREAKS:
			await _break_in_mouth(rate, c[0], c[1])
	Engine.physics_ticks_per_second = RATES[0]
	quit(_t.verdict())


func _break_in_mouth(hz: int, before_m: float, speed: float) -> void:
	_game.flow.enter_stage(STAGE, Vector3(0.0, 0.0, 14.0), false)
	for i in 600:
		if _game.run.stage == STAGE and _game.ctx.terrain.is_ready(STAGE):
			break
		await physics_frame
	await _ticks(3)
	var label := "%s %dHz %.0f m before gate 0 at %.0f m/s" % [_game.ctx.terrain.map().title, hz, before_m, speed]
	var slot: Dictionary = _game.ctx.terrain.map().gate_slots[0]
	var facing: Vector3 = slot["facing"]
	var start := Vector3(slot["at"].x, 0.0, slot["at"].y) - facing * before_m
	var foot: Vector3 = _game.ctx.terrain.drop_point(start.x, start.z, LIFT)
	_game.player.reset_to(foot, facing * speed)
	_game.player.body().global_position = foot
	await _ticks(1)
	_taken = ""
	_game.flow.unseal()
	var gates = _game.ctx.build.gates
	var in_mouth_shut := false
	var took_tick := -1
	var ready_s: float = gates.READY_S
	var ready_tick := ceili(ready_s * hz)
	for i in roundi(TAKE_S * hz):
		_driver.tick(1.0 / hz)
		await physics_frame
		if not is_instance_valid(gates) or not gates.is_open():
			took_tick = i if _taken != "" else -1
			break
		if i == ready_tick:
			var rel: Vector3 = _game.player.shown_position() - gates.offers[0]["at"]
			in_mouth_shut = gates.in_mouth(rel, gates.offers[0]["facing"]) and not gates.armed(0)
	_t.check("%s: the ball stands in gate 0's mouth and it is shut when it has stood %.1f s" % [label, ready_s],
		in_mouth_shut)
	_t.check("%s: the bot rolls out and takes a part" % label, took_tick >= 0,
		"bot outcome '%s', ball %.1f m from gate 0" % [_driver.outcome,
			_game.player.shown_position().distance_to(gates.offers[0]["at"]) if is_instance_valid(gates) and gates.is_open() else -1.0])
	print("%s: win to take %s" % [label, "%.2f s" % (float(took_tick + 1) / hz) if took_tick >= 0 else "none in %.0f s" % TAKE_S])


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
