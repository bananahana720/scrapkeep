# smoke: fixed-fps=90 timeout=600s (six parks, one won fight each)
extends SceneTree

# The game carries a fallen ball back to good ground. If a gate stands on the straight line between, the ball has not gone
# through it: no card, and the park goes on. A ball that rolls through takes its card as ever.
#
# And it is set rolling so that its first seconds lead past every gate: a card is taken by a player who steers for it.
#
# PLANT --plant-rolls-there -> [park_flume: a ball carried 24 m past a gate takes no card]
# PLANT --plant-as-given -> [park_dam: a ball set rolling near the gates leads past them, as fast as before]

const Continued := preload("res://tests/support/continued_run.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := 6
const CARRIED_M := [6.0, 24.0, 60.0]
# Farther out the water of a way out gives a ball that lies there the card, as it should (flow, exit ride).
const BEYOND_M := 12.0
# So fast the game sets a fallen ball rolling.
const SET_MPS := 14.0

var _t := T.new("gate_put_down_test")
var _c


func _initialize() -> void:
	if _t.refused:
		return
	_c = Continued.new(self, "gate_put_down_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	for stage in range(1, PARKS + 1):
		await _park(stage)
	_c.close()
	quit(_t.verdict())


func _park(stage: int) -> void:
	var game = _c.game
	if game.run.stage != stage:
		game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	var tag := "%s: " % game.ctx.terrain.map().park.map
	game.flow.unseal()
	var gates = game.build.gates
	for i in 10 * Engine.physics_ticks_per_second:
		await physics_frame
		if gates.is_open() and gates.visible:
			break
	if not _t.check(tag + "(premise) the gates stand", gates.is_open() and gates.visible, game.flow.state_name()):
		return
	var at: Vector3 = gates.offers[0]["at"]
	var facing: Vector3 = gates.offers[0]["facing"]
	var lift := Vector3.UP * 1.3
	for i in 3 * Engine.physics_ticks_per_second:
		await _c.roll_to(at - facing * 14.0 + lift, 1)
		if gates.armed(0):
			break
	_t.check(tag + "(premise) the gate is up", gates.armed(0))
	if T.plant_active("--plant-rolls-there"):
		game.player.put_elsewhere.disconnect(gates.ball_put_down)
	for metres: float in CARRIED_M:
		var beyond := minf(metres * 0.5, BEYOND_M)
		var before := beyond - metres
		for from_to: Array in [[before, beyond], [beyond, before]]:
			for along: float in from_to:
				await _c.roll_to(at + facing * along + lift, 3)
		if not _t.check(tag + "a ball carried %.0f m past a gate takes no card" % metres, game.flow.state_name() == "gates" and gates.is_open(), game.flow.state_name()):
			return
	_set_rolling(tag, gates)
	game.player.reset_to(at - facing * 5.0 + lift, facing * 15.0)
	await _c.ticks(Engine.physics_ticks_per_second)
	_t.check(tag + "a ball that rolls through takes its card", not gates.is_open(), game.flow.state_name())


# From round about the gates and at every heading, as the game sets a fallen ball rolling.
func _set_rolling(tag: String, gates) -> void:
	var through: Array[String] = []
	var turned := 0
	var kept := 0
	var facing: Vector3 = gates.offers[0]["facing"]
	for offer: Dictionary in gates.offers:
		for metres: float in [-30.0, -15.0, -6.0, 6.0, 15.0, 30.0]:
			var from: Vector3 = offer["at"] + facing * metres
			for k in 12:
				var given := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 12) * SET_MPS
				var got: Vector3 = given if T.plant_active("--plant-as-given") else gates.past_gates(from, given)
				turned += int(not got.is_equal_approx(given))
				kept += int(got.is_equal_approx(given))
				if not is_equal_approx(got.length(), SET_MPS):
					through.append("%.0f m, %d: set down at %.1f m/s" % [metres, k * 30, got.length()])
				for other: Dictionary in gates.offers:
					var before: float = (from - other["at"]).dot(facing)
					var speed := got.dot(facing)
					var after_s := -before / speed if absf(speed) > 0.01 else INF
					if after_s >= 0.0 and after_s <= 2.0 and RewardGates.inside_arch(from + got * after_s - other["at"], facing):
						through.append("%.0f m before, %d deg" % [-metres, k * 30])
	_t.check(tag + "a ball set rolling near the gates leads past them, as fast as before", through.is_empty(), "%d: %s" % [through.size(), through.slice(0, 3)])
	_t.check(tag + "and only one that would go through is turned", turned > 0 and kept > turned, "%d turned, %d kept" % [turned, kept])
