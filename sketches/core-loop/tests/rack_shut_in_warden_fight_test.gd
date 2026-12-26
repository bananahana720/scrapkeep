extends SceneTree
# smoke: fixed-fps=60 timeout=300s
# PLANT --plant-open-in-brawl -> [while a machine fights close by every hook is wound up]
# PLANT --plant-tries-for-ever -> [a machine that never reaches the player]

# While a Warden fights every rack in the park is wound up: the use key buys nothing, a ball that rolls through gets
# nothing and keeps its speed. A piece bought in the step before the fight is paid once and stays the player's. Once the
# Warden is broken the hooks come down again, but never on the ball or in front of it. After Continue in the middle of a
# fight they hang until the Warden stirs again. Ordinary machines shut them too, but only while they and the player go for
# each other: not one that passes by, nor the player's blow at one far away, nor one that tries for long and never reaches
# them. A hit on the player shuts them from wherever it came. The free gift stays.
# On the first park, at 60, 90 and 120 Hz, and the Warden once on the third.

const Continued := preload("res://tests/support/continued_run.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
# A park with another Warden, played once.
const LATER := 3
const SPEED := 20.0
const APPROACH := 8.0
const PAST := 6.0
const COGS := 5000
const SETTLE_S := 1.0
const GIFT_ASIDE := 12.0
const FAR := 60.0
# A machine this near attacks sooner than this.
const ATTACK_S := 8.0
# A thrower this far off still hits, at this pace.
const THROWN_FROM := 41.0
const THROW_S := 4.5
# How much two rolls over the same ground may differ.
const SAME := 0.01

const TRIES_S := 18.0


# One behind a wall: it winds up again and again.
class Tries extends Node3D:
	var kind := "chaser"
	var clock := 0

	func winding_up() -> bool:
		clock += 1
		return fmod(float(clock) / Engine.physics_ticks_per_second, 2.5) < 0.6

	func is_dead() -> bool:
		return false

	func is_at_work() -> bool:
		return false


var _t := T.new("rack_shut_in_warden_fight_test")
var _c
var _game
var _racks
var _start := Vector3.ZERO
var _in := ""


func _initialize() -> void:
	_c = Continued.new(self, "rack_shut_in_warden_fight_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	for hz in RATES:
		await _at(hz)
	Engine.physics_ticks_per_second = RATES[0]
	await _after_continue()
	for hz in RATES:
		await _brawl(hz)
	Engine.physics_ticks_per_second = RATES[1]
	_game.flow.enter_stage(LATER, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	_in = "park %d, " % LATER
	await _at(RATES[1])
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
	if not _t.check(_in + "%d Hz: a Warden stands in the park" % hz, is_instance_valid(warden) and _game.flow.sealed):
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
	_t.check(_in + "%d Hz: before the fight the use key buys" % hz, _racks.buy(), str(price))
	_game.flow.begin_fight()
	await _seconds(SETTLE_S)
	_t.check(_in + "%d Hz: the Warden fights" % hz, _game.flow.engaged() and not warden.is_dead())
	_t.eq(_in + "%d Hz: the piece bought as the fight began is paid once" % hz, _game.run.cogs, COGS - price)
	_t.eq(_in + "%d Hz: and it is on the ball" % hz, _game.run.parts.size(), had + 1)
	_t.check(_in + "%d Hz: in the fight every hook is wound up" % hz, _up(rack) and _up(gift))
	_game.player.reset_to(_under(rack))
	await _steps(2)
	_t.check(_in + "%d Hz: in the fight the use key buys nothing" % hz, not _racks.in_reach() and not _racks.buy() and _game.run.cogs == COGS - price)
	var through := await _roll(rack)
	_racks.racks.erase(rack)
	var bare := await _roll(rack)
	_racks.racks.append(rack)
	_t.check(_in + "%d Hz: in the fight a roll through it keeps its speed" % hz, absf(through - bare) <= SAME, "%.3f, without a rack %.3f" % [through, bare])

	var under := _under(rack)
	_game.player.reset_to(under)
	await _steps(2)
	_game.flow.unseal()
	for i in hz * 2:
		await physics_frame
		_game.player.reset_to(under)
	_t.check(_in + "%d Hz: the Warden is broken" % hz, not _game.ctx.screen_busy.gate_fight())
	_t.check(_in + "%d Hz: no hook comes down on the ball under it" % hz, rack.hooks[1].hoist >= 1.0 and not rack.hooks[1].open)
	_roll_from(under - _way(rack) * 20.0, _way(rack))
	await _steps(3)
	_t.check(_in + "%d Hz: nor in front of a ball that rolls there" % hz, rack.hooks[1].hoist >= 1.0)
	_game.player.reset_to(under - _way(rack) * 20.0)
	await _seconds(SETTLE_S)
	_t.check(_in + "%d Hz: with the way free they hang again" % hz, rack.hooks[1].open and rack.hooks[1].hoist <= 0.0)


func _brawl(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	await _enter()
	_game.ctx.calm = true
	for node in get_nodes_in_group("enemy"):
		if node != _game.flow.warden:
			node.queue_free()
	var rack = _racks.hang_shop(_foot(), Vector3.BACK, 1)
	var gift = _racks.hang_gift(_foot(GIFT_ASIDE), Vector3.BACK, 1)
	var under := _under(rack, 0)
	_game.run.cogs = COGS
	var beside := under - _way(rack) * 9.0
	await _stay(under, SETTLE_S)
	var machine = _game.combat.spawn_enemy("chaser", _ground(beside))
	machine.set_physics_process(false)
	await _stay(under, SETTLE_S)
	_t.check("%d Hz: a machine that only stands by shuts nothing" % hz, not _up(rack) and _racks.on_the_key().size() > 0)
	var far = _game.combat.spawn_enemy("chaser", _ground(under - _way(rack) * FAR))
	far.set_physics_process(false)
	_game.ctx.events.enemy_struck.emit(far, "shot", 10.0)
	await _stay(under, SETTLE_S)
	_t.check("%d Hz: nor does a blow far away" % hz, not _up(rack))
	if hz == RATES[0]:
		_game.ctx.events.enemy_struck.emit(machine, "ram", 10.0)
	else:
		machine.set_physics_process(true)
		for i in roundi(ATTACK_S / 0.1):
			if machine.winding_up():
				break
			await _stay(under, 0.1)
		_t.check("%d Hz: the machine attacks of itself" % hz, machine.winding_up())
	await _stay(under, SETTLE_S)
	_t.check("%d Hz: while a machine fights close by every hook is wound up" % hz, _up(rack))
	_t.check("%d Hz: and the use key buys nothing" % hz, not _racks.buy() and _game.run.cogs == COGS)
	_t.check("%d Hz: the key is free for what it does otherwise" % hz, not _racks.in_reach() and not _racks.can_buy())
	_t.check("%d Hz: the free gift does not wait for that" % hz, not _game.ctx.screen_busy.gate_fight() and gift.hooks.all(func(hook) -> bool: return not hook.stowed))
	machine.queue_free()
	# The other machine still stands in the park, so the last hit on the ball counts to its end.
	await _stay(under - _way(rack) * 20.0, SETTLE_S * 7.0)
	_t.check("%d Hz: soon after it is gone they hang again" % hz, rack.hooks[0].open and rack.hooks[0].hoist <= 0.0)

	far.global_position = _ground(under - _way(rack) * THROWN_FROM)
	var open := 0
	for blow in 3:
		_game.ctx.events.player_hit.emit(1.0, "lobber")
		await _stay(under, 0.1 if blow == 0 else 0.0)
		for i in roundi(THROW_S * hz):
			await _stay(under, 0.0)
			open += int(not _game.ctx.screen_busy.trade_shut())
	_t.check("%d Hz: hits thrown from far keep them wound up without a gap" % hz, open == 0 and _up(rack), "%d ticks open" % open)
	far.queue_free()
	await _stay(under - _way(rack) * 20.0, SETTLE_S * 2.0)
	_t.check("%d Hz: with the thrower gone they hang again" % hz, rack.hooks[0].open)
	await _stay(under, SETTLE_S * 2.0)

	var tries := Tries.new()
	tries.add_to_group("enemy")
	root.add_child(tries)
	tries.global_position = beside
	await _stay(under, SETTLE_S)
	_t.check("%d Hz: a machine that goes for the player shuts them before any hit" % hz, _up(rack))
	var flips := 0
	var shut := true
	for i in roundi(TRIES_S * hz):
		if T.plant_active("--plant-tries-for-ever") and i % hz == 0:
			_game.ctx.events.enemy_struck.emit(tries, "ram", 1.0)
		await _stay(under - _way(rack) * 20.0, 0.0)
		flips += int(_game.ctx.screen_busy.trade_shut() != shut)
		shut = _game.ctx.screen_busy.trade_shut()
	_t.check("%d Hz: a machine that never reaches the player opens them again, once" % hz, not shut and flips == 1, "%d changes" % flips)
	_game.ctx.events.player_hit.emit(1.0, "chaser")
	await _stay(under, SETTLE_S)
	_t.check("%d Hz: when it does hit they are wound up again" % hz, _up(rack))
	tries.queue_free()


func _ground(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 1.0)


func _stay(at: Vector3, seconds: float) -> void:
	for i in maxi(1, roundi(seconds * Engine.physics_ticks_per_second)):
		_game.player.reset_to(at)
		if T.plant_active("--plant-open-in-brawl"):
			_game.ctx.screen_busy.fight_over()
		await physics_frame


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
