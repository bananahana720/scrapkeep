extends SceneTree
# smoke: fixed-fps=60 timeout=240s

# While a Warden fights every rack in the park is wound up: the use key buys nothing, a ball that rolls through gets
# nothing and keeps its speed. A piece bought in the step before the fight is paid once and stays the player's. Once the
# Warden is broken the hooks come down again, but never on the ball or in front of it. After Continue in the middle of a
# fight they hang until the Warden stirs again. On the first park, at 60, 90 and 120 Hz.

const Continued := preload("res://tests/support/continued_run.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEED := 20.0
const APPROACH := 8.0
const PAST := 6.0
const COGS := 5000
const SETTLE_S := 1.0
const GIFT_ASIDE := 12.0
# How much two rolls over the same ground may differ.
const SAME := 0.01

var _t := T.new("rack_shut_in_warden_fight_test")
var _c
var _game
var _racks
var _start := Vector3.ZERO


func _initialize() -> void:
	_c = Continued.new(self, "rack_shut_in_warden_fight_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	for hz in RATES:
		await _at(hz)
	Engine.physics_ticks_per_second = RATES[0]
	await _after_continue()
	# A park that is still being built leaves things behind when the game goes.
	await _c.built()
	_c.close()
	quit(_t.verdict())


func _enter() -> void:
	_game = _c.game
	_racks = _game.build.racks
	_game.flow.force_warden = true
	_game.flow.retry_stage()
	await _steps(5)
	_start = _game.player.ball_position()
	if _game.run.start_pick_pending():
		_game.run.take_start_pick(0)


# Where the run begins, away from the Warden's reach.
func _foot(aside := 0.0) -> Vector3:
	return _game.ctx.terrain.drop_point(_start.x + aside, _start.z, 0.0)


func _at(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	await _enter()
	var warden = _game.flow.warden
	if not _t.check("%d Hz: a Warden stands in the park" % hz, is_instance_valid(warden) and _game.flow.sealed):
		return
	var foot := _foot()
	var rack = _racks.hang_shop(foot, Vector3.BACK, 1)
	var gift = _racks.hang_gift(_foot(GIFT_ASIDE), Vector3.BACK, 1)
	_game.player.reset_to(_under(rack, 0))
	await _seconds(SETTLE_S)
	_game.player.reset_to(_under(rack, 0))
	_game.run.cogs = COGS
	await _steps(2)
	var price: int = rack.price(_racks.on_the_key()) if not _racks.on_the_key().is_empty() else -1
	var had: int = _game.run.parts.size()
	_t.check("%d Hz: before the fight the use key buys" % hz, _racks.buy(), str(price))
	_game.flow.begin_fight()
	var over := -INF
	for i in ceili(SETTLE_S * hz):
		await physics_frame
		for hook: HookRacks.Hook in rack.hooks:
			over = maxf(over, hook.position.y - maxf(hook.level, 0.0))
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: the goods wind into the beam and never rise over it" % hz, over <= 0.01, "%.2f m over it" % over)
	_t.check("%d Hz: the Warden fights" % hz, _game.flow.engaged() and not warden.is_dead())
	_t.eq("%d Hz: the piece bought as the fight began is paid once" % hz, _game.run.cogs, COGS - price)
	_t.eq("%d Hz: and it is on the ball" % hz, _game.run.parts.size(), had + 1)
	_t.check("%d Hz: in the fight every hook is wound up" % hz, _up(rack) and _up(gift))
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: and no goods or boards stand before the fight" % hz, _out_of_sight(rack) and _out_of_sight(gift))
	_game.player.reset_to(_under(rack))
	await _steps(2)
	_t.check("%d Hz: in the fight the use key buys nothing" % hz, not _racks.in_reach() and not _racks.buy() and _game.run.cogs == COGS - price)
	var through := await _roll(rack)
	_racks.racks.erase(rack)
	var bare := await _roll(rack)
	_racks.racks.append(rack)
	_t.check("%d Hz: in the fight a roll through it keeps its speed" % hz, absf(through - bare) <= SAME, "%.3f, without a rack %.3f" % [through, bare])

	var under := _under(rack)
	_game.player.reset_to(under)
	await _steps(2)
	_game.flow.unseal()
	for i in hz * 2:
		await physics_frame
		_game.player.reset_to(under)
	_t.check("%d Hz: the Warden is broken" % hz, not _game.ctx.screen_busy.gate_fight())
	_t.check("%d Hz: no hook comes down on the ball under it" % hz, rack.hooks[1].hoist >= 1.0 and not rack.hooks[1].open)
	_roll_from(under - _way(rack) * 20.0, _way(rack))
	await _steps(3)
	_t.check("%d Hz: nor in front of a ball that rolls there" % hz, rack.hooks[1].hoist >= 1.0)
	_game.player.reset_to(under - _way(rack) * 20.0)
	await _seconds(SETTLE_S)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	_t.check("%d Hz: with the way free they hang again" % hz, rack.hooks[1].open and rack.hooks[1].hoist <= 0.0
		and rack.hooks[1].visible and rack.hooks[1].scale.is_equal_approx(Vector3.ONE))


func _after_continue() -> void:
	await _enter()
	_game.flow.begin_fight()
	await _seconds(SETTLE_S)
	_game.flow.keep_now()
	_t.check("Continue in the middle of the fight goes on", await _c.again())
	await _c.built()
	_game = _c.game
	_racks = _game.build.racks
	var rack = _racks.hang_shop(_foot(), Vector3.BACK, 1)
	_game.player.reset_to(_under(rack) - _way(rack) * 20.0)
	await _seconds(SETTLE_S)
	_t.eq("after Continue the hooks hang while no Warden fights", _up(rack), _game.ctx.screen_busy.gate_fight())
	if _t.check("after Continue the Warden stands there again", is_instance_valid(_game.flow.warden) and _game.flow.sealed):
		_game.flow.begin_fight()
		await _seconds(SETTLE_S)
		_t.check("and they are wound up once it stirs", _game.ctx.screen_busy.gate_fight() and _up(rack))


func _up(rack) -> bool:
	return rack.hooks.all(func(hook) -> bool: return hook.hoist >= 1.0 and not hook.open)


func _out_of_sight(rack: Variant) -> bool:
	@warning_ignore("unsafe_method_access")
	return rack.hooks.all(func(hook: Variant) -> bool: return not hook.is_visible_in_tree())


func _way(rack) -> Vector3:
	var way: Vector3 = -rack.global_basis.z
	return Vector3(way.x, 0.0, way.z).normalized()


# Under its second hook. The piece on the first is bought before the fight.
func _under(rack, hook := 1) -> Vector3:
	var at: Vector3 = rack.hooks[hook].global_position
	return Vector3(at.x, _game.ctx.terrain.drop_point(at.x, at.z, 0.0).y + Tuning.RADIUS, at.z)


func _roll_from(at: Vector3, way: Vector3) -> void:
	_game.player.reset_to(at)
	_game.player.shove(way * SPEED)


# Rolls the ball through the second hook, square to the rack. The share of its speed it still has behind it.
func _roll(rack) -> float:
	var way := _way(rack)
	var under := _under(rack)
	_game.player.reset_to(under - way * APPROACH)
	await _seconds(0.4)
	_roll_from(under - way * APPROACH, way)
	await _steps(2)
	var came: float = _game.player.planar_velocity().dot(way)
	for i in Engine.physics_ticks_per_second * 2:
		await physics_frame
		if (_game.player.ball_position() - under).dot(way) > PAST:
			break
	return _game.player.planar_velocity().dot(way) / maxf(came, 0.1)


func _seconds(seconds: float) -> void:
	await _steps(roundi(seconds * Engine.physics_ticks_per_second))


func _steps(count: int) -> void:
	for i in count:
		await physics_frame
