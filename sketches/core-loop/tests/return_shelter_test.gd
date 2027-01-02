extends SceneTree
# smoke: timeout=300s fixed-fps=15 (every wait is counted in physics frames)
# slow: about 60 s, two thirds of it the start of the whole game and of the second boss, which the ways back need
# guards: src/core/run_state.gd shelter_return leave_shelter sheltered shielded advance
# guards: src/core/flow.gd _shelter_returns _rescue_if_fallen _rescue_lost_ball _rescue_in_arena
# guards: src/core/wedge_rescue.gd _go
# guards: src/boss/boss.gd _rescue
# guards: src/boss/colossal_boss.gd hold_ball_in
# guards: src/boss/waking.gd may_set_down
# guards: src/world/safe_ground.gd settle _keep
# guards: src/world/terrain.gd way_back
# guards: src/world/world.gd harms_at _warden_harms

# A ball the game takes back cannot be hit before the player can see and steer. In the running game, by every way back:
#   free     a blow on the tick it is back, 0.3 s and 0.9 s later costs nothing, and 1.1 s later it costs;
#   strikes  the player's own attack ends that, but not while the picture is dark;
#   tricks   back again within 2 s gives nothing more, within 5 s the dark time only, and a ball that is only placed nothing;
#   places   a ball that fell goes to the last ground it stood on that no mark covers, and on the third floor of the
#            Waking no ball is set down right before the broom.
# A blow here is all three ways one comes in: the pack's hit, a marked hit and plain damage, each of which has to cost.
# Evidence limit: the blows are dealt by the test, not by a machine that stands there.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Flow := preload("res://src/core/flow.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Rig := preload("res://tests/support/wedge_rig.gd")
const SafeReturn := preload("res://src/boss/safe_return.gd")
const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WardenDam := preload("res://src/combat/warden_dam.gd")
const Weapons := preload("res://src/combat/weapons.gd")

const NONE := [0.0, 0.0, 0.0]
# On the basin floor of the Dam.
const FLOOR_AT := Vector2(0.0, 545.0)
const DECK_UP := 90.0
const PUT_M := 2.0
const MARK_R := 5.0
# Longer than any return is remembered.
const LONG_S := 6.0


# The ball on a tick on which its place is no number, as after a fault in the physics. All else is the real ball's.
class Placeless:
	extends "res://src/movement/player_ball.gd"
	var real: PlayerBall

	func ball_position() -> Vector3:
		return Vector3(NAN, 0.0, 0.0)

	func speed_tier() -> int:
		return 0

	func reset_to(point: Vector3, velocity := Vector3.ZERO) -> void:
		real.reset_to(point, velocity)

	func bring_back(point: Vector3, velocity := Vector3.ZERO) -> void:
		real.bring_back(point, velocity)


var t := T.new("return_shelter_test")
var rig: Rig
var game
var run
var flow


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	rig = Rig.new(self)
	await rig.boot()
	game = rig.game
	run = game.run
	flow = game.flow
	await _wedge()
	await _placed()
	await _strikes()
	await _tricks()
	await _net()
	_timber()
	await _falls()
	await _arenas()
	rig.free_all()
	quit(t.verdict())


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


func _wait(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame


# What the pack's hit, a marked hit and plain damage cost now.
func _blow() -> Array:
	var out := []
	AttackBudget.end_peace()
	# The pack's hits keep a gap between two that land, which would hide what is asked here.
	var fair := LandingBook.open()
	var rolling: Vector3 = game.player.state.velocity
	# At speed an ordinary hit glances off.
	game.player.state.velocity = Vector3.ZERO
	for deal: Callable in [
			func() -> void: game.ctx.spawner.boils.deal.call(10.0, Vector3.ZERO),
			func() -> void: run.big_hit("test"),
			func() -> void: run.damage(10.0, "test")]:
		run.hp = run.max_hp
		deal.call()
		out.append(run.max_hp - run.hp)
	run.hp = run.max_hp
	game.player.state.velocity = rolling
	return out if fair else ["a hit of the pack landed just before"]


func _costs(blow: Array) -> bool:
	return blow.size() == NONE.size() and blow.all(func(lost: float) -> bool: return lost > 0.0)


# As if nothing had happened for a while.
func _long_after() -> void:
	for i in _ticks(LONG_S):
		if LandingBook.open():
			break
		await physics_frame
	run.advance(LONG_S)


# The ball is back since this tick.
func _free_then_not(what: String) -> void:
	var seen := [_blow()]
	await _wait(0.3)
	seen.append(_blow())
	await _wait(0.6)
	seen.append(_blow())
	t.check(what + ": a blow at once, 0.3 s and 0.9 s later costs nothing", seen == [NONE, NONE, NONE], str(seen))
	await _wait(0.2)
	var late := _blow()
	t.check(what + ": 1.1 s later each costs", _costs(late), str(late))


# Puts the ball where the game fetches it back from, and waits for the tick on which it is somewhere else.
func _fetched(from: Vector3, velocity := Vector3.ZERO, seconds := 1.0) -> Vector3:
	await physics_frame
	await _long_after()
	game.player.reset_to(from, velocity)
	var was := from
	for i in _ticks(seconds):
		await physics_frame
		var now: Vector3 = game.player.ball_position()
		if now.distance_to(was) > PUT_M:
			return now
		was = now
	return Vector3.INF


func _wedge() -> void:
	rig.low_deck()
	await rig.roll_in()
	await _long_after()
	var to: Vector3 = await rig.struggle()
	t.check("wedged: the ball is set free", to.is_finite(), str(to))
	await _free_then_not("wedged")
	rig.clear()


# The quickest way back there is, for what does not depend on the way.
func _lost() -> void:
	var own: PlayerBall = game.player
	var placeless := Placeless.new()
	placeless.real = own
	var was: int = flow.state
	flow.state = Flow.BOSS
	game.ctx.player = placeless
	flow.physics_step(1.0 / Engine.physics_ticks_per_second)
	game.ctx.player = own
	flow.state = was
	placeless.free()


func _placed() -> void:
	await _long_after()
	rig.put(Rig.REST)
	var placed := _blow()
	t.check("a ball that is only placed is not free", _costs(placed), str(placed))


func _strikes() -> void:
	await _long_after()
	_lost()
	await _free_then_not("no place at all")
	var foe := Node3D.new()
	game.add_child(foe)
	var at: Vector3 = game.player.ball_position()
	var events = game.ctx.events
	for strike: Array in [
			["a shot", func() -> void: events.shot_fired.emit(Weapons.STICKY_CHARGE, at, at + Vector3.FORWARD)],
			["a throw", func() -> void: events.machine_thrown.emit(foe, at, Vector3.FORWARD, false)],
			["a special", func() -> void: events.slot_cast.emit("special", "test", at)],
			["an ultimate", func() -> void: events.ultimate_started.emit("test", "", at, at, 0.0)],
			["a ram", func() -> void: events.enemy_struck.emit(foe, "ram", 20.0)]]:
		await _long_after()
		_lost()
		strike[1].call()
		var at_once := _blow()
		await _wait(0.2)
		var dark := _blow()
		t.check(strike[0] + " in the dark leaves it dark and free", at_once == NONE and dark == NONE, "%s, %s" % [at_once, dark])
		await _long_after()
		_lost()
		await _wait(0.33)
		var before := _blow()
		strike[1].call()
		var after := _blow()
		t.check(strike[0] + " in the light ends it at once", before == NONE and _costs(after), "%s, then %s" % [before, after])
	foe.free()


func _tricks() -> void:
	await _long_after()
	_lost()
	await _wait(1.2)
	_lost()
	var again := _blow()
	t.check("back again after 1.2 s, nothing more", _costs(again), str(again))
	await _wait(1.3)
	_lost()
	var dark := _blow()
	await _wait(0.2)
	var still := _blow()
	await _wait(0.2)
	var light := _blow()
	t.check("back again after 2.5 s, the dark time only", dark == NONE and still == NONE and _costs(light), "%s, %s, %s" % [dark, still, light])


# The Dam, with a net under it that the ball is always below of.
func _net() -> void:
	var maps: Array = game.ctx.terrain.maps
	var own = maps[run.stage - 1]
	var deck: float = rig.pad.y + DECK_UP
	var netted := GDScript.new()
	netted.source_code = "extends \"%s\"\n\n\nfunc net_deck_height() -> float:\n\treturn %f\n" % [own.get_script().resource_path, deck]
	netted.reload()
	maps[run.stage - 1] = netted.new(own.path)
	var to := await _fetched(Vector3(rig.pad.x, deck - 20.0, rig.pad.z), Vector3(8.0, -20.0, 0.0))
	maps[run.stage - 1] = own
	t.near("the net: the ball is on it", to.y, deck + Tuning.RADIUS, 0.5)
	await _free_then_not("the net")


# The Warden of the Dam has signs of his own: a timber that comes down his yard.
func _timber() -> void:
	var driver: WardenDam = flow.warden.mount_driver
	var was := [driver.count.phase, driver.count.time, driver.timber]
	var in_its_way: Vector3 = driver.foot(flow.warden) + Vector3.UP * 2.0
	var before: bool = game.world.harms_at(in_its_way)
	driver.count.phase = 2
	driver.count.time = 0.1
	driver.timber = true
	t.check("a timber on its way harms the yard, and none does not", not before and game.world.harms_at(in_its_way), "before %s" % before)
	driver.count.phase = was[0]
	driver.count.time = was[1]
	driver.timber = was[2]


func _falls() -> void:
	var terrain = game.ctx.terrain
	var ground: float = terrain.height(FLOOR_AT.x, FLOOR_AT.y)
	var under := Vector3(FLOOR_AT.x, ground - Flow.RESCUE_DEPTH - 3.0, FLOOR_AT.y)
	game.player.reset_to(Vector3(FLOOR_AT.x, ground + 1.1, FLOOR_AT.y), Vector3(0.0, 0.0, 20.0))
	var trail: Array[Vector3] = []
	for i in _ticks(4.0):
		await physics_frame
		if i % 9 == 0:
			game.player.set_velocity_now(Vector3(0.0, game.player.state.velocity.y, 20.0))
			trail.append(game.player.ball_position())
	var last: Vector3 = terrain.way_back(under, Vector3.ZERO)["at"]
	t.check("a fall: no mark lies anywhere yet", not game.world.harms_at(last), str(last))
	var back := await _fetched(under, Vector3(3.0, -30.0, 0.0))
	t.check("a fall: with no mark the ball goes to the last ground it stood on", _flat(back, last) < 1.0, "%s, last %s" % [back, last])
	await _free_then_not("a fall")
	# It has rolled on since.
	await _long_after()
	last = terrain.way_back(under, Vector3.ZERO)["at"]
	var mark: Node3D = Telegraph.ring(game, terrain, Threat.Type.INSTANT, last, MARK_R)
	t.check("a fall: the mark harms that ground", game.world.harms_at(last))
	back = await _fetched(under, Vector3(3.0, -30.0, 0.0))
	var near := trail.any(func(one: Vector3) -> bool: return _flat(one, back) < 3.0)
	t.check("a fall: a mark there sends the ball to ground it stood on before", back.is_finite() and not game.world.harms_at(back) and _flat(back, last) > MARK_R and near,
		"%s, last %s, on its trail %s" % [back, last, near])
	mark.free()


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _arenas() -> void:
	flow.enter_boss(Vector3.ZERO)
	await _wait(0.5)
	var bowl: Node3D = Harness.module(game, 1).arena
	var outside := bowl.global_position + Vector3(0.0, 4.0, 150.0)
	t.check("the bowl: outside is outside", not bowl.contains(outside))
	t.check("the bowl: the ball is fetched back", bowl.contains(await _fetched(outside)))
	await _free_then_not("the bowl")

	Harness.enter_world(game, 2)
	var boss = Harness.module(game, 2)
	await _wait(0.5)
	# The Waking leads a ball back itself. Its base's own hold is the Mind's.
	await physics_frame
	await _long_after()
	game.player.reset_to(boss.arena_center() + Vector3.RIGHT * (boss.bound_r() + 8.0), Vector3.ZERO)
	boss.hold_ball_in()
	t.check("the rim: the ball is fetched back", _flat(game.player.ball_position(), boss.arena_center()) < boss.bound_r(), str(game.player.ball_position()))
	await _free_then_not("the rim")
	var below: Vector3 = boss.arena_center() + Vector3.RIGHT * 20.0
	below.y = boss.floor_y() - 3.0
	t.check("below the arena: the ball is fetched back", (await _fetched(below)).y > boss.floor_y())
	await _free_then_not("below the arena")
	await _broom(boss)


func _broom(boss) -> void:
	boss.jump_to_phase(3)
	var floors: Floors = boss.floors
	await _wait(Floors.BROOM_START + 0.5)
	var let_in := []
	var on_strips := [0, 0]
	var free := 0
	for i in 12:
		await _wait(0.1)
		var deck: Vector3 = boss.arena_center() + Vector3.UP * floors.floor_height(3)
		for strip in boss.active_hazards().filter(func(mark) -> bool: return mark.attack_id == "waking_broom"):
			var middle := deck + Vector3(cos((strip.a_from + strip.a_to) * 0.5), 0.0, sin((strip.a_from + strip.a_to) * 0.5)) * Floors.RING
			on_strips[0] += 1
			on_strips[1] += int(SafeReturn.clear_of([strip], middle + Vector3.UP * 0.02) or SafeReturn.clear_of([strip], middle + Vector3.UP * Tuning.RADIUS))
		if floors.reversing > 0.0:
			continue
		for due: float in [0.0, 0.4, 0.8, 1.2, 1.4, 3.0]:
			var way := Vector3.BACK.rotated(Vector3.UP, floors.broom + floors.broom_rate() * due)
			var may: bool = boss.may_set_down(deck + way * Floors.RING + Vector3.UP * 0.02)
			if due < 2.0 and may:
				let_in.append(due)
			free += int(due > 2.0 and may)
	t.check("the broom: no live strip is clear ground", on_strips[0] > 0 and on_strips[1] == 0, "%d of %d were" % [on_strips[1], on_strips[0]])
	t.check("the broom: no ball is set down less than 1.5 s before it", let_in.is_empty(), "let in %s s before it" % [let_in])
	t.check("the broom: but well before it one is", free > 0, str(free))
