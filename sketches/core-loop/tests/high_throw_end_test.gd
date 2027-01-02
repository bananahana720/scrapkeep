# smoke: solo fixed-fps=60 timeout=180s
extends "res://tests/support/high_throw_rig.gd"

# What ends the high throw out of a park before its five seconds are over, and what is left of it then: flow.gd _throw_over and
# _way_in, launch.gd fire, player_ball.gd slam_waits and reset_to. The throw that nothing ends: high_throw_test.gd.
#
# guards: src/core/flow.gd _throw_over
# guards: src/core/flow.gd _way_in
# guards: src/movement/player_ball.gd slam_waits
# guards: src/movement/player_ball.gd reset_to
# guards: src/ui/moss_bubble.gd _on_stage_entered

# Over open sky beside park 5: metres on from the arches' line, to the side, and up.
const OVER_SKY := Vector2(-30.0, 175.0)
const ABOVE_M := 40.0
# A ball may end this far under the height it began at.
const UNDER_M := 2.0
const LOW_M := 14.5
const TOLD := "One two three four five six seven eight nine ten eleven."
const FIRST_TICKS := 4


func _suite() -> String:
	return "high_throw_end_test"


func _parts() -> Dictionary:
	return {
		"low": _slams_low,
		"tap": _hurries.bind("a tap in the first moment", 0.2, 0.13),
		"early": _hurries.bind("a slam in the first moment, held", 0.2, 0.5),
		"slam": _hurries.bind("a slam on the way up", 1.0, 0.1),
		"steer": _steers,
		"land": _lands,
		"fall": _falls_below,
		"retry": _retries,
		"key": _keeps_the_key,
		"words": _words_end,
		"die": _dies,
	}


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "return_value_discarded")
# The slam lands while the picture closes, and stops the ball there.
func _slams_low() -> void:
	if not await _throw(3):
		return
	var over := INF
	for i in 5 * _hz:
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		over = ball.y - _game.ctx.terrain.height(ball.x, ball.z)
		if over < LOW_M and _game.player.state.velocity.y < 0.0:
			break
	_game.player.source.hold = {"brake_held": true}
	var out := await _until_out(3)
	_game.player.source.hold = {}
	_t.check("a slam near the ground lands before the park is left", out.landed and over < LOW_M, "from %.1f m" % over)
	_enters_well("a slam near the ground", 3)


# The slam's key stays down from one park into the next.
func _keeps_the_key() -> void:
	if not await _throw(5):
		return
	await _ticks(_hz)
	_game.player.source.hold = {"brake_held": true}
	await _until_out(5)
	var slams := false
	var up: float = _game.player.state.velocity.y
	for i in _hz >> 1:
		slams = slams or _game.player.kit.slamming
		await physics_frame
	_game.player.source.hold = {}
	_t.check("a key still down does not slam in the next park", _game.run.stage == 6 and not slams and absf(up - UP) < 1.0, "%.1f m/s up, slams %s" % [up, slams])
	_enters_well("a key still down", 5)


# What is told on the throw is no voice of the next park: that one's own greeting still has its turn.
func _words_end() -> void:
	if not await _throw(5):
		return
	var bubble: Object = _game.get_node("Workshop").bubble
	var busy: Object = _game.ctx.screen_busy
	await _ticks(2 * _hz)
	bubble.stand_down()
	busy.drop_all()
	bubble.tell_on_the_way("moss", TOLD)
	var up := false
	while not _gone(5):
		up = bubble.visible and TOLD in bubble.text and busy.showing() == "moss"
		await physics_frame
	_t.check("words told on the throw are up until it ends", up and _game.run.stage == 6, "park %d" % _game.run.stage)
	await _ticks(FIRST_TICKS)
	var first: Object = _game.hud.first_words
	_t.check("the next park has a first voice of its own to give, and nobody has taken it", first.ruled() and first.still() and first.voice_free(),
		"ruled %s, still %s, free %s" % [first.ruled(), first.still(), first.voice_free()])
	_t.check("and the card is free for it", busy.showing() == "" and not bubble.visible, "holder '%s', bubble '%s'" % [busy.showing(), bubble.text])


# The key goes down `at` seconds into the throw and up again `keeps` seconds later. In the first moment the launch still has the ball.
func _hurries(label: String, at: float, keeps: float) -> void:
	if not await _throw(4):
		return
	await _ticks(roundi(at * _hz))
	_game.player.source.hold = {"brake_held": true}
	var out := await _until_out(4, keeps)
	_t.check(label + ": the next place comes %.1f s after the press" % _game.flow.LAUNCH_FLIGHT, absf(out.s - _game.flow.LAUNCH_FLIGHT) <= SLACK_S, "%.2f s" % out.s)
	_enters_well(label, 4)


func _steers() -> void:
	if not await _throw(4):
		return
	await _ticks(roundi(0.3 * _hz))
	var mine := Vector3(3.0, 20.0, 4.0)
	_game.player.set_velocity_now(mine)
	await _ticks(3)
	_t.check("in the first moment the launch has the ball", _game.player.state.velocity.distance_to(mine) > 10.0, "%.1v" % _game.player.state.velocity)
	await _ticks(roundi(0.4 * _hz))
	_game.player.set_velocity_now(mine)
	await _ticks(3)
	_t.check("after it the ball is the player's", _game.player.state.velocity.distance_to(mine) < 3.0 and not _game.world.launch.flying(),
		"%.1v" % _game.player.state.velocity)
	_game.player.source.hold = {"move": Vector2(1.0, 0.0)}
	var before: Vector3 = _game.player.state.velocity
	await _ticks(_hz)
	var turned: Vector3 = (_game.player.state.velocity - before).slide(Vector3.UP)
	_game.player.source.hold = {}
	_t.check("and the stick turns it", turned.length() > 1.0, "%.1v" % turned)


# The ball is put down in the same park, higher than where the throw began.
func _lands() -> void:
	if not await _throw(4):
		return
	var from: float = _game.player.ball_position().y
	await _ticks(_hz)
	var high: Vector3 = _game.ctx.terrain.spawn_point(4)
	_game.player.reset_to(_game.ctx.terrain.drop_point(high.x, high.z, 4.0), Vector3(0.0, -10.0, 6.0))
	var falls := 0
	while not _game.player.state.grounded and falls < 2 * _hz:
		await physics_frame
		falls += 1
	_t.check("the ball comes down above the start", _game.player.state.grounded and _game.player.ball_position().y > from + 5.0,
		"%.1f m, start %.1f m" % [_game.player.ball_position().y, from])
	var out := await _until_out(4)
	_t.check("ground ends the throw", absf(out.s - _game.flow.LAUNCH_FLIGHT) <= SLACK_S, "%.2f s" % out.s)


func _falls_below() -> void:
	# With a hand on the controls the picture closes over the last moment.
	var take: Object = _game.launch_take
	take.force_live = true
	if not await _throw(5):
		return
	var from: Vector3 = _game.player.ball_position()
	var way: Vector3 = _game.player.planar_velocity().normalized()
	await _ticks(_hz)
	var open: bool = not take.busy()
	_game.player.reset_to(from + way * OVER_SKY.x + way.cross(Vector3.UP) * OVER_SKY.y + Vector3.UP * ABOVE_M, Vector3.DOWN * 20.0)
	var falls := 0
	while not take.busy() and falls < 3 * _hz:
		await physics_frame
		falls += 1
	_t.check("the picture closes as the ball comes near the height it began at, and not before", open and take.busy() and falls > 3, "open %s, after %d ticks" % [open, falls])
	var out := await _until_out(5)
	take.force_live = false
	_t.check("the height it began at ends the throw", absf(out.s - _game.flow.LAUNCH_FLIGHT) <= SLACK_S, "%.2f s" % out.s)
	_t.check("and the ball is not far under it, nor on anything", out.low > from.y - UNDER_M and not out.landed, "%.1f m under it" % (from.y - out.low))


func _retries() -> void:
	if not await _throw(4):
		return
	await _ticks(_hz)
	_game.flow.retry_stage()
	_nothing_left("a retry in the air")
	await _ticks(_hz)
	_t.check("and the park goes on from its entrance", _game.run.stage == 4 and _game.flow.state == _game.flow.STAGE, _game.flow.state_name())


func _dies() -> void:
	if not await _throw(4):
		return
	await _ticks(_hz)
	_game.events.player_died.emit()
	_nothing_left("a run that ends in the air")
@warning_ignore_restore("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "return_value_discarded")
