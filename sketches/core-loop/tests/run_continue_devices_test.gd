extends SceneTree
# guards: src/core/run_state.gd take_up_now
# smoke: timeout=300s (builds one park of each world three times)

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# Every machine and chest that stands in a park stands there after Continue, and a chest that was emptied stays empty.

var _t := T.new("run_continue_devices_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_devices_test")
	_run.call_deferred()


# The stake post of a relay is named after its node, which the engine numbers anew each time.
func _named(device) -> String:
	var name: String = "relay_stake" if String(device.id).begins_with("relay_stake_") else device.id
	return "%s %s" % [name, device.global_position.round()]


func _standing() -> Array:
	var out: Array = _c.game.world.interact.devices.map(_named)
	out.sort()
	return out


func _high_chests() -> Array:
	return _c.game.world.interact.devices.filter(func(device): return String(device.id).begins_with("vertical_line_perch_"))


func _run() -> void:
	await _c.start(1)
	for stage in [1, 2, 3, 5]:
		if stage != 1:
			_c.game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
			await _c.built()
		await _c.ticks(30)
		var chests := _high_chests()
		_t.check("%d: chests hang from the high hooks" % stage, not chests.is_empty(), "%d" % chests.size())
		if chests.is_empty():
			continue
		var emptied: String = chests[0].id
		_c.game.world.interact.fire(chests[0])
		chests[0].take(0)
		var parts: Array = Array(_c.game.run.parts.duplicate())
		var standing := _standing()
		_c.game.flow.keep_now()
		for time in ["once", "twice"]:
			_t.check("%d, %s: Continue goes on" % [stage, time], await _c.again())
			await _c.built()
			await _c.ticks(30)
			_t.eq("%d, %s: the same things stand there" % [stage, time], _standing(), standing)
			var spent := _high_chests().filter(func(chest): return chest.spent).map(func(chest): return chest.id)
			_t.eq("%d, %s: only the emptied chest is empty" % [stage, time], spent, [emptied])
			_t.eq("%d, %s: the run holds the same parts" % [stage, time], Array(_c.game.run.parts), parts)
			_c.game.flow.keep_now()
	_c.close()
	quit(_t.verdict())
