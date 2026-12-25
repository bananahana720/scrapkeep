extends SceneTree
# smoke: solo timeout=360s

# While something carries the ball the shell's fuse stands still (src/combat/redline.gd, src/core/ball_carry.gd).
# (a) The rule alone at 60, 90 and 120 Hz: a ride of 6 s entered with 0.5 s and with 3.5 s left costs nothing, shows no
#     warning, and leaves 1.5 s or more at the way out. Without a ride the shell goes off after 4 s as before.
#     A slam still pays after it, also once the shell has cooled below full.
# (b) The screen's own rule for rides answers as it did when it kept the list itself: a copy of the old rule is led
#     through the same rides beside it. A tube still does not hush the screen.
# (c) The running game: a ball at full heat goes round in the Sinkhole's real tube for 6 s and keeps its hull.
# Planted: a ball nobody tells about its ride loses a tenth of its hull in the tube; a screen that counts the tube as a
# ride is caught. `-- only=game` plays (c) alone, also on a tree without the rule.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Events := preload("res://src/core/game_events.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Redline := preload("res://src/combat/redline.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const WonRun := preload("res://tests/support/won_run.gd")

const RATES := [60, 90, 120]
const RIDE_S := 6.0
const LEAVES_S := 1.5
const FAST_MPS := 38.0

var _t := preload("res://tests/support/t.gd").new("fuse_waits_in_rides_test")
var _game
var _burnt := []


class Flow extends Node:
	var wet := false
	var sealed := false

	func ride_carrying() -> bool:
		return wet


class Ctx extends RefCounted:
	var events
	var flow
	var player = null
	var carry


# The shell whose time to be spent does not wait for the ride.
class RunsOn extends Redline:
	var _runs := INF

	func tick(delta: float, tier: int, at := Vector3.ZERO, force := 0.0) -> void:
		_runs = (spend_left if _runs == INF else _runs) - delta
		super(delta, tier, at, force)
		spend_left = clampf(_runs, 0.0, spend_left)


# What screen_busy.gd did before ball_carry.gd took the list.
class OldScreen extends RefCounted:
	var flow
	var rides := {}
	var tail := 0.0
	var holder := ""

	func ride(key: String, on: bool) -> void:
		if on:
			rides[key] = true
			holder = ""
		elif rides.erase(key):
			tail = 1.0

	func carried() -> bool:
		return not rides.is_empty() or flow.wet

	func step(delta: float) -> void:
		tail = 1.0 if carried() else maxf(0.0, tail - delta)
		if riding():
			holder = ""

	func riding() -> bool:
		return carried() or tail > 0.0

	func claim(key: String) -> bool:
		if riding() or holder != "" and holder != key:
			return false
		holder = key
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not "only=game" in OS.get_cmdline_user_args():
		for hz: int in RATES:
			_rule(hz)
			_edges(hz)
			_slams(hz)
		_screen()
	await _tube()
	quit(_t.verdict())


func _full(left: float) -> Redline:
	return _fill(Redline.new(), left)


func _fill(r: Redline, left: float) -> Redline:
	r.set_mode(Redline.ON)
	r.add_heat(Redline.MAX)
	r.waited = Redline.COOK_OFF_S - left
	r.spend_left = left
	return r


func _rule(hz: int) -> void:
	var step := 1.0 / hz
	for left: float in [0.5, 3.5]:
		var r := _full(left)
		var warned := 0
		var lit := []
		r.fuse_lit.connect(func(burning: bool): lit.append(burning))
		for i in roundi(RIDE_S * hz):
			r.hold_fuse()
			r.tick(step, SpeedTier.BLAZING)
			warned += int(r.kettle_live() or r.kettle_pulse() > 0.0 or r.fuse_left() >= 0.0)
		var name := "%d Hz, in with %.1f s" % [hz, left]
		_t.check(name + ": the ride costs nothing and keeps the heat", r.cook_offs == 0 and r.value == Redline.MAX, "%d, heat %.0f" % [r.cook_offs, r.value])
		_t.eq(name + ": no warning on the way", warned, 0)
		_t.near(name + ": the time to spend it stands still too", r.spend_left, left, 0.001)
		var out := 0.0
		while r.fuse_left() < 0.0 and out < 1.0:
			r.tick(step, SpeedTier.BLAZING)
			out += step
		_t.near(name + ": left at the way out", r.fuse_left(), maxf(left, LEAVES_S), 2.0 * step)
		_t.eq(name + ": the fuse is told out and lit again", lit, [false, true])
		var burns := 0
		while r.cook_offs == 0 and burns < 9 * hz:
			r.tick(step, SpeedTier.BLAZING)
			burns += 1
		_t.near(name + ": then it burns to its end", burns * step, maxf(left, LEAVES_S), 3.0 * step)
	var free := _full(Redline.COOK_OFF_S)
	var ticks := 0
	while free.cook_offs == 0 and ticks < 9 * hz:
		free.tick(step, SpeedTier.FAST)
		ticks += 1
	_t.near("%d Hz: without a ride the shell goes off after 4 s" % hz, ticks * step, Redline.COOK_OFF_S, 2.0 * step)


# A ball that is let go and taken again at the edge of a ride never makes the warning flicker.
func _edges(hz: int) -> void:
	var r := _full(0.5)
	var on := false
	var turns := 0
	for i in 6 * hz:
		if i % 7 < 2:
			r.hold_fuse()
		r.tick(1.0 / hz, SpeedTier.FAST)
		turns += int(r.kettle_live() != on)
		on = r.kettle_live()
	_t.eq("%d Hz: no flicker at the edge of a ride" % hz, turns, 0)
	r = _full(0.5)
	r.hold_fuse()
	r.clear()
	r.add_heat(Redline.MAX)
	_t.near("%d Hz: a cleared shell has forgotten its ride" % hz, r.fuse_left(), Redline.COOK_OFF_S, 0.001)
	r = _full(0.5)
	r.hold_fuse()
	_t.check("%d Hz: a ram in a ride still goes off" % hz, r.spend("ram", Vector3.ZERO, 10.0) > 0.0)


# What a slam pays after 6 s in a tube, once the ball is out and its shell has cooled below full.
func _slams(hz: int) -> void:
	for left: float in [0.5, 3.5]:
		_t.check("%d Hz, in with %.1f s: a slam still pays once the shell cools" % [hz, left], _slam_after(Redline.new(), hz, left) > 0.0)
		_t.check("PLANTED: %d Hz, in with %.1f s: time that runs on in the tube takes the slam away" % [hz, left],
			_slam_after(RunsOn.new(), hz, left) == 0.0)


func _slam_after(r: Redline, hz: int, left: float) -> float:
	_fill(r, left)
	for i in roundi(RIDE_S * hz):
		r.hold_fuse()
		r.tick(1.0 / hz, SpeedTier.BLAZING)
	while r.fuse_left() < 0.0:
		r.tick(1.0 / hz, SpeedTier.BLAZING)
	for i in hz:
		r.tick(1.0 / hz, SpeedTier.CRUISE)
	_t.check("%d Hz: it has cooled" % hz, r.value < Redline.MAX and r.value > 0.0, "%.0f" % r.value)
	return r.spend("slam", Vector3.ZERO, 20.0)


func _screen() -> void:
	_t.eq("the screen answers as before", _led(true), 0)
	_t.check("PLANTED: a tube counted as a ride is caught", _led(false) > 0)


# How often the screen and the old rule disagree over the same thousand steps.
func _led(tube_apart: bool) -> int:
	var ctx := Ctx.new()
	ctx.events = Events.new()
	ctx.flow = Flow.new()
	ctx.carry = load("res://src/core/ball_carry.gd").new()
	ctx.carry.follow(ctx.events)
	ctx.carry.watch_dam(ctx.flow)
	var busy := ScreenBusy.new()
	busy.setup(ctx)
	var old := OldScreen.new()
	old.flow = ctx.flow
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var off := 0
	var rode := 0
	for i in 4000:
		var roll := rng.randi_range(0, 199)
		var key: String = ["world", "trough 1"][rng.randi_range(0, 1)]
		if roll < 8:
			var on := roll < 3
			ctx.carry.ride(key, on)
			old.ride(key, on)
		elif roll < 12:
			ctx.flow.wet = roll == 8
		elif roll == 12:
			ctx.events.stage_content_cleared.emit("arena")
			old.rides.clear()
		elif roll == 13:
			ctx.events.stage_entered.emit(1, false)
			old.rides.clear()
		elif roll == 14:
			ctx.events.run_ended.emit(false)
			old.rides.clear()
			old.tail = 0.0
			old.holder = ""
		elif roll < 40:
			var card := "card %d" % rng.randi_range(0, 2)
			off += int(busy.claim_note(card) != old.claim(card))
		if i % 40 == 0:
			ctx.carry.ride("tube", i % 80 == 0, not tube_apart)
		busy.step(0.05)
		old.step(0.05)
		rode += int(old.riding())
		off += int(busy.riding() != old.riding()) + int(busy.held_back() != old.riding()) + int(busy.showing() != old.holder)
	_t.check("the rides were many and the pauses too", rode > 400 and rode < 3600, str(rode))
	busy.free()
	ctx.flow.free()
	ctx.events.free()
	return off


func _tube() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	if not _t.check("the game loads", await WonRun.until(_game, func(): return _game.flow != null and _game.gameplay_ready())):
		return
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var stage: int = Parks.DEFS.filter(func(d): return d["map"] == "park_sinkhole")[0]["stage"]
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var built := func() -> bool: return _game.world.contraptions.has(stage) and _game.world.contraptions[stage].tubes.size() > 0
	if not _t.check("the Sinkhole has its tubes", await WonRun.until(_game, built)):
		return
	_game.events.player_hit.connect(func(amount: float, source: String): _burnt.append([source, amount]))
	var rate := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for left: float in [0.5, 3.5]:
			await _round(stage, hz, left)
	Engine.physics_ticks_per_second = RATES[1]
	var told = _game.player.get("carried_by")
	if told != null:
		_game.player.carried_by = Callable()
		var lost := await _ride(stage, RATES[1], 3.5)
		_t.check("PLANTED: untold, the ball loses a tenth of its hull in the tube", lost > 0.0, "%.1f of %.1f" % [lost, _game.run.max_hp])
		_game.player.carried_by = told
		_game.world.launch.fire(_game.player.ball_position(), Vector3(0.0, 8.0, FAST_MPS))
		await physics_frame
		await physics_frame
		_t.check("the flight out of a park carries the ball", _game.ctx.carry.carried() and _game.ctx.screen_busy.riding())
	Engine.physics_ticks_per_second = rate
	_game.free()


func _round(stage: int, hz: int, left: float) -> void:
	var name := "%d Hz, into the tube with %.1f s" % [hz, left]
	var lost := await _ride(stage, hz, left)
	_t.check(name + ": the hull is whole", lost == 0.0, "lost %.1f of %.1f, %s" % [lost, _game.run.max_hp, _burnt])
	var red = _game.player.redline
	if not _game.player.get("carried_by"):
		return
	_t.check(name + ": the screen speaks in the tube as before", not _game.ctx.carry.quiet())
	_game.player.reset_to(_game.ctx.terrain.spawn_point(stage) + Vector3.UP * 50.0, Vector3(0.0, 0.0, FAST_MPS))
	for i in hz:
		if red.fuse_left() >= 0.0:
			break
		await physics_frame
	_t.near(name + ": left at the way out", red.fuse_left(), maxf(left, LEAVES_S), 0.05)


# Round and round in the real tube for RIDE_S. Says how much hull the shell cost.
func _ride(stage: int, hz: int, left: float) -> float:
	var course = _game.world.contraptions[stage].tubes[0]["tube"].course
	var red = _game.player.redline
	_game.run.set_max_hp(1000.0)
	_game.run.hp = 1000.0
	red.set_mode(Redline.ON)
	_enter(course)
	red.add_heat(Redline.MAX)
	red.waited = Redline.COOK_OFF_S - left
	_burnt.clear()
	var inside := 0
	for i in roundi(RIDE_S * hz):
		await physics_frame
		inside += int(course.contains(_game.player.ball_position()))
		if course.locate(_game.player.ball_position()).x > course.total - 20.0:
			_enter(course)
	_t.check("%d Hz: the ball was in the tube all the way" % hz, inside >= roundi(RIDE_S * hz) - 2, "%d ticks, heat %.0f" % [inside, red.value])
	var lost := 0.0
	for hit in _burnt:
		if hit[0] == Redline.COOK_OFF_SOURCE:
			lost += hit[1]
	return lost


func _enter(course) -> void:
	var f: Transform3D = course.frame(4.0)
	_game.player.reset_to(f.origin - f.basis.y * (course.half(4.0).y - 1.2), f.basis.z * FAST_MPS)
