# smoke: timeout=120s fixed-fps=90
# slow: three rounds of threes at three clocks, then the whole fight in the real park with every way a call can end
# guards: src/combat/flume_pressure.gd step_strike calls call_off open_up change _before_cap
# guards: src/combat/flume_swing.gd _slip step
# guards: src/combat/warden_flume.gd valve_turns hanging _shot _water
# guards: src/presentation/flume_pump.gd _hang_valve _pose_valve shut_valve break_span cue
extends SceneTree
# PLANT --plant-beaten-slips -> [the line that bites holds what was beaten for good]
# PLANT --plant-calls -> [the call lasts from the first mark to the last burst]
# PLANT --plant-deaf -> [the shot ends the three, once]
# PLANT --plant-torn-draws -> [a torn cap draws no mark]
# PLANT --plant-died-on -> [the call of the flood ends with the player]
# PLANT --plant-everywhere -> [no threes in this round]
# PLANT --plant-hush-deaf -> [the whistle ends when he lies open]
# PLANT --plant-hold -> [a ball that circles on the line is spared]
# PLANT --plant-late-off -> [the mark that is called off never bursts]
# PLANT --plant-line-cap -> [on the line the third lies at the usual place]
# PLANT --plant-no-hold -> [what a ram lifted stays for its time]
# PLANT --plant-no-restart -> [the next ram begins the hold anew]
# PLANT --plant-notice -> [every mark lies its full time]
# PLANT --plant-open-late -> [the mark is dropped when he lies open]
# PLANT --plant-open-long -> [no mark is laid however long he lies open]
# PLANT --plant-open-on -> [the three stops when he lies open]
# PLANT --plant-open-short -> [the next mark waits a whole quiet once he lay open]
# PLANT --plant-pause -> [three in a row, each when the last has burst]
# PLANT --plant-quiet-shot -> [a shot in the quiet does nothing]
# PLANT --plant-ram-dull -> [five quick rams open the cap]
# PLANT --plant-ram-on -> [the third lies before the nearest cap ahead]
# PLANT --plant-rise-mute -> [the flood's rise is called like a blow]
# PLANT --plant-rise-on -> [the call of the flood ends when the pump falls]
# PLANT --plant-rounds -> [and it does not call]
# PLANT --plant-row-kept -> [a lost piece begins a fresh three]
# PLANT --plant-short-quiet -> [the quiet after the three]
# PLANT --plant-short-shut -> [the quiet after a call-off is longer]
# PLANT --plant-slip-deep -> [never below what the line had lifted]
# PLANT --plant-slip-fast -> [then it slips back at its own pace]
# PLANT --plant-still-wheel -> [the wheel turns while the three come and only then]
# PLANT --plant-twice -> [the shot ends the three, once]
# PLANT --plant-valve-shown -> [the valve is hidden in this round]
# PLANT --plant-valve-stays -> [the valve is gone once the pump has ended]
# PLANT --plant-whistles-on -> [the shot calls off the whistle that sounds]
# PLANT --plant-wide -> [six metres beside does nothing]
# PLANT --plant-wrong-cap -> [with no cap ahead the third lies at the usual place]

# In the second round the pump lays its marks three in a row and then keeps quiet, and a shot at the relief valve ends the
# three. So does an opened cap. What rams have lifted slips back unless the next one follows. First the water and the swing
# alone at three tick rates, then the pump of the real game with its picture.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Warden := preload("res://src/combat/warden.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
const Driver := preload("res://src/combat/warden_flume.gd")
const Pump := preload("res://src/presentation/flume_pump.gd")
const Sound := preload("res://src/presentation/world_fx/world_fx_sound.gd")

const RATES := [60, 90, 120]
const STANDS := Vector3(-20.0, 1.0, 5.0)
const ROLLS := Vector3(0.0, 0.0, -12.0)
# Ahead of that ball: the nearer one and one behind it. Then one behind the ball, one beside its way and one too far off.
const NEARER := Vector3(-18.0, 0.0, -9.0)
const FARTHER := Vector3(-20.0, 0.0, -18.0)
const ELSEWHERE: Array[Vector3] = [Vector3(-20.0, 0.0, 15.0), Vector3(-5.0, 0.0, 0.0), Vector3(-20.0, 0.0, -26.0)]


class BadPressure extends Pressure:
	func step_strike(dt: float, phase: int, ball: Vector3, v: Vector3, swinging: bool, seen := true, circling := false, open := false) -> bool:
		var before := warning
		var hit := super(dt, 2 if T.plant_active("--plant-everywhere") else phase, ball, v, swinging, seen, circling, open)
		if before == 0.0 and warning > 0.0 and phase == 2:
			if T.plant_active("--plant-notice"):
				warning = 1.0
			if T.plant_active("--plant-pause") and _row > 0:
				_cool = 0.5
			if T.plant_active("--plant-short-quiet") and _row == 0:
				_cool = 1.0
			if T.plant_active("--plant-line-cap") and _row == 0 and swinging:
				strike = _before_cap(ball, v, strike)
		return hit

	func calls(phase: int) -> bool:
		if T.plant_active("--plant-calls"):
			return super(phase) and _row > 0
		return super(2 if T.plant_active("--plant-rounds") else phase)

	func call_off() -> void:
		var before := warning
		super()
		if T.plant_active("--plant-late-off"):
			warning = before
		if T.plant_active("--plant-short-shut"):
			_cool = QUIET

	func open_up() -> void:
		if T.plant_active("--plant-open-on"):
			return
		if T.plant_active("--plant-open-long") and warning == 0.0 and _row == 0:
			return
		var before := warning
		super()
		if T.plant_active("--plant-open-late"):
			warning = before
		if T.plant_active("--plant-open-short"):
			_cool = 1.0

	func change(next_surge: Variant) -> void:
		var before := _row
		super(next_surge)
		if T.plant_active("--plant-row-kept"):
			_row = before

	func _before_cap(ball: Vector3, v: Vector3, otherwise: Vector3) -> Vector3:
		if T.plant_active("--plant-ram-on"):
			return otherwise
		if T.plant_active("--plant-wrong-cap") and not caps.is_empty():
			return caps[0]
		return super(ball, v, otherwise)

	func _holds_back(dt: float, ball: Vector3, circling: bool, open: bool) -> bool:
		var held := super(dt, ball, circling, open)
		return held and not T.plant_active("--plant-hold")


class BadSwing extends Swing:
	func _slip(dt: float) -> void:
		if T.plant_active("--plant-no-hold"):
			_since_ram = INF
		if T.plant_active("--plant-slip-deep") and _since_ram > RAM_HOLDS:
			_beaten = 1.0
		super(dt)
		if T.plant_active("--plant-slip-fast") and _since_ram > RAM_HOLDS:
			super(dt)

	func step(dt: float, offset: Vector2, motion: Vector2, attached: bool, gap: float, released: bool, placed := true,
			rammed := false) -> Beat:
		var beaten := _beaten
		var since := _since_ram
		var beat := super(dt, offset, motion, attached, gap, released, placed, rammed)
		if attached and T.plant_active("--plant-beaten-slips"):
			_beaten = beaten
		if rammed and beaten > 0.0 and T.plant_active("--plant-no-restart"):
			_since_ram = since
		if beat == Beat.RAM and T.plant_active("--plant-ram-dull"):
			lift -= 0.1
		return beat


class BadDriver extends Driver:
	func _draws(i: int) -> bool:
		return true if T.plant_active("--plant-torn-draws") else super(i)

	func valve_turns() -> bool:
		return swing.phase == 2 if T.plant_active("--plant-quiet-shot") else super()

	func _shot(weapon: String, from: Vector3, to: Vector3, w: Variant) -> void:
		if T.plant_active("--plant-deaf"):
			return
		var before := valve_shuts
		var at: Vector3 = hanging().get("at", Vector3.INF)
		if T.plant_active("--plant-wide") and at.is_finite() \
				and Geometry3D.get_closest_point_to_segment(at, from, to).distance_to(at) < 7.0:
			from = at + Vector3.BACK
			to = at + Vector3.FORWARD
		super(weapon, from, to, w)
		if T.plant_active("--plant-twice") and valve_shuts > before:
			var boss: Warden = w
			var crew: Object = boss.fleet
			var events: GameEvents = crew.call("events")
			events.world_fact.emit(VALVE_SHUTS, at)


# Hears the warnings that begin and the ones that are ended.
class Ears extends RefCounted:
	var begun := 0
	var ended: Array[Array] = []
	var lasts: Array[float] = []
	func attack_warning(_sound: String, _at: Vector3, seconds: float, _tele: Node, _pitch: float, _db: float, _peaks: bool, _by: String) -> Dictionary:
		begun += 1
		lasts.append(seconds)
		return {"number": begun}
	func play_at(_kind: String, _at: Vector3, _db: float, _pitch: float, _bus: String, _sound: String) -> bool:
		return true
	func end_attack_warning(one: Dictionary, called_off := false) -> void:
		ended.append([one.get("number", 0), called_off])


class BadPump extends Pump:
	var ears := Ears.new()

	func pose(w: Variant, driver: Variant) -> void:
		super(w, driver)
		if T.plant_active("--plant-valve-shown"):
			valve.visible = true

	func _pose_valve(driver: Driver, ball: Vector3, dt: float) -> void:
		var before := valve.wheel.basis
		super(driver, ball, dt)
		if T.plant_active("--plant-still-wheel"):
			valve.wheel.basis = before

	# Only these calls reach the ears: the rest of the game keeps its own sound.
	func cue(event: String, driver: Variant) -> void:
		var before: Variant = Sound.audio
		if T.plant_active("--plant-died-on") and event == "silence" or T.plant_active("--plant-hush-deaf") and event == "hush":
			return
		if event in ["warn", "hush", "silence"] or (event == "rise" and not T.plant_active("--plant-rise-mute")):
			Sound.audio = ears
		super(event, driver)
		Sound.audio = before

	func shut_valve() -> void:
		var before: Variant = Sound.audio
		Sound.audio = ears
		if T.plant_active("--plant-whistles-on"):
			_whistle = {}
		super()
		Sound.audio = before

	func break_span(phase: int, to: Node3D, live := 0, wreck: Wreck = null) -> void:
		var before: Variant = Sound.audio
		Sound.audio = ears
		if T.plant_active("--plant-rise-on"):
			_flood_call = {}
		super(phase, to, live, wreck)
		Sound.audio = before
		if phase == 3 and T.plant_active("--plant-valve-stays"):
			valve.visible = true


# Writes down when each mark is laid and bursts, and where it lies.
class Watch extends RefCounted:
	var pressure: Pressure
	var hz: int
	var clock := 0.0
	var laid: Array[float] = []
	var burst: Array[float] = []
	var places: Array[Vector3] = []
	var _warned := 0.0
	var _sprayed := 0.0

	func _init(water: Pressure, rate: int) -> void:
		pressure = water
		hz = rate

	# After each step of the water.
	func look() -> void:
		clock += 1.0 / hz
		if _warned == 0.0 and pressure.warning > 0.0:
			laid.append(clock)
			places.append(pressure.strike.slide(Vector3.UP))
		if pressure.spray > _sprayed:
			burst.append(clock)
		_warned = pressure.warning
		_sprayed = pressure.spray

	# In the middle of a three, as the marks themselves tell it.
	func in_three() -> bool:
		return not laid.is_empty() and (laid.size() % 3 != 0 or burst.size() < laid.size())


# The water alone, and a ball that keeps its place and its speed.
class Drum extends RefCounted:
	var water := BadPressure.new()
	var watch: Watch
	var phase: int
	var swinging := false
	var circling := false
	var open := false
	var called_wrong := 0
	var called := 0

	func _init(round_of: int, hz: int) -> void:
		phase = round_of
		watch = Watch.new(water, hz)

	func tick() -> void:
		var _hit := water.step_strike(1.0 / watch.hz, phase, STANDS, ROLLS, swinging, true, circling, open)
		watch.look()
		called += int(water.calls(phase))
		called_wrong += int(water.calls(phase) != watch.in_three())

	func run(seconds: float) -> void:
		for i: int in roundi(seconds * watch.hz):
			tick()

	func until_laid(count: int) -> bool:
		for i: int in 60 * watch.hz:
			if watch.laid.size() >= count:
				return true
			tick()
		return false


var t: T
var game: Game
var warden: Warden
var driver: BadDriver
var pump: BadPump
var watch: Watch
var facts: Array[Vector3] = []
# Where the ball is held, and how it moves there.
var at := Vector3.ZERO
var motion := Vector3.ZERO


func _initialize() -> void:
	t = T.new("flume_threes_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	for hz: int in RATES:
		_threes(hz)
		_third(hz)
		for phase: int in [1, 3]:
			_no_threes(phase, hz)
		_called_off(hz)
		_changes(hz)
		_spares(hz)
		_opened(hz)
		_rams(hz)
	await _real()
	quit(t.verdict())


func _threes(hz: int) -> void:
	var drum := Drum.new(2, hz)
	var _found := drum.until_laid(9)
	drum.run(Pressure.WARN + 0.1)
	var laid := drum.watch.laid
	var burst := drum.watch.burst
	if not t.eq("%d Hz: nine marks and nine bursts" % hz, [laid.size(), burst.size()], [9, 9]):
		return
	var shortest := INF
	var longest := 0.0
	var follows := 0.0
	var quiets: Array[float] = []
	for i: int in 9:
		shortest = minf(shortest, burst[i] - laid[i])
		longest = maxf(longest, burst[i] - laid[i])
		if i % 3 != 0:
			follows = maxf(follows, laid[i] - burst[i - 1])
		elif i > 0:
			quiets.append(laid[i] - burst[i - 1])
	var tick := 1.0 / hz
	var _a := t.check("%d Hz: three in a row, each when the last has burst" % hz, follows < 2.5 * tick, "%.3f s later" % follows)
	var _b := t.check("%d Hz: every mark lies its full time" % hz, shortest > 1.5 - 0.5 * tick and longest < 1.5 + 1.5 * tick,
		"%.3f to %.3f s" % [shortest, longest])
	var _c := t.check("%d Hz: the quiet after the three" % hz,
		quiets.all(func(quiet: float) -> bool: return absf(quiet - 2.4) < 2.5 * tick), str(quiets))
	var _d := t.check("%d Hz: the call lasts from the first mark to the last burst" % hz, drum.called > 0 and drum.called_wrong == 0,
		"%d ticks wrong of %d" % [drum.called_wrong, drum.called])


# The first three marks of a round with these caps.
func _places(hz: int, caps: Array[Vector3], swinging := false) -> Array[Vector3]:
	var drum := Drum.new(2, hz)
	drum.water.caps.assign(caps)
	drum.swinging = swinging
	var _found := drum.until_laid(3)
	return drum.watch.places


func _apart(some: Array[Vector3], others: Array[Vector3]) -> float:
	if some.size() != others.size():
		return INF
	var most := 0.0
	for i: int in some.size():
		most = maxf(most, some[i].distance_to(others[i]))
	return most


func _third(hz: int) -> void:
	var usual := (STANDS + ROLLS * Pressure.WARN).slide(Vector3.UP)
	var wanted: Array[Vector3] = [usual, usual, NEARER]
	var got := _places(hz, [FARTHER, ELSEWHERE[0], NEARER])
	var _a := t.check("%d Hz: the third lies before the nearest cap ahead" % hz, _apart(got, wanted) < 0.01, str(got))
	var plain: Array[Vector3] = [usual, usual, usual]
	got = _places(hz, ELSEWHERE)
	var _b := t.check("%d Hz: with no cap ahead the third lies at the usual place" % hz, _apart(got, plain) < 0.01, str(got))
	got = _places(hz, [])
	var _c := t.check("%d Hz: with no cap left the third lies at the usual place" % hz, _apart(got, plain) < 0.01, str(got))
	got = _places(hz, [NEARER], true)
	var on_line := _places(hz, [], true)
	var _d := t.check("%d Hz: on the line the third lies at the usual place" % hz, _apart(got, on_line) < 0.01, str(got))


func _no_threes(phase: int, hz: int) -> void:
	var label := "round %d, %d Hz" % [phase, hz]
	var drum := Drum.new(phase, hz)
	drum.water.caps.assign([NEARER])
	var _found := drum.until_laid(4)
	var every := Pressure.ROLLS_EVERY if phase == 1 else Pressure.EVERY
	var wrong := 0
	for i: int in range(1, drum.watch.laid.size()):
		wrong += int(absf(drum.watch.laid[i] - drum.watch.laid[i - 1] - every) > 2.5 / hz)
	var at_cap := drum.watch.places.count(NEARER)
	var _a := t.eq("%s: no threes in this round" % label, [drum.watch.laid.size(), wrong, at_cap], [4, 0, 0])
	var _b := t.eq("%s: and it does not call" % label, drum.called, 0)


func _called_off(hz: int) -> void:
	for mark: int in [1, 2, 3]:
		var label := "%d Hz, at mark %d" % [hz, mark]
		var drum := Drum.new(2, hz)
		var _found := drum.until_laid(mark)
		drum.run(0.7)
		var burst := drum.watch.burst.size()
		drum.water.call_off()
		var from := drum.watch.clock
		var still := drum.water.calls(2)
		drum.run(3.0)
		var _a := t.eq("%s: the mark that is called off never bursts" % label, [drum.watch.burst.size(), still], [burst, false])
		var _next := drum.until_laid(mark + 4)
		var laid := drum.watch.laid
		if not t.eq("%s: marks come again" % label, laid.size(), mark + 4):
			continue
		var quiet := laid[mark] - from
		var _b := t.check("%s: the quiet after a call-off is longer" % label, absf(quiet - 5.4) < 2.5 / hz, "%.3f s" % quiet)
		var _c := t.check("%s: then a whole three" % label,
			laid[mark + 2] - laid[mark] < 3.1 and laid[mark + 3] - laid[mark + 2] > 3.8, str(laid))


func _changes(hz: int) -> void:
	for mark: int in [1, 2]:
		var drum := Drum.new(2, hz)
		var _found := drum.until_laid(mark)
		drum.run(0.3)
		drum.water.change(null)
		var quiet := not drum.water.calls(2)
		var _next := drum.until_laid(mark + 4)
		var laid := drum.watch.laid
		var _a := t.check("%d Hz, at mark %d: a lost piece begins a fresh three" % [hz, mark], quiet and laid.size() == mark + 4
			and laid[mark + 2] - laid[mark] < 3.1 and laid[mark + 3] - laid[mark + 2] > 3.8, str(laid))


func _spares(hz: int) -> void:
	for open: bool in [false, true]:
		var label := "%d Hz, lid %s" % [hz, "up" if open else "down"]
		var drum := Drum.new(2, hz)
		var _found := drum.until_laid(1)
		drum.swinging = true
		drum.circling = true
		drum.open = open
		# The mark that lies already still bursts. The next one waits.
		drum.run(Pressure.WARN + 4.0)
		var _a := t.eq("%s: a ball that circles on the line is spared" % label, [drum.watch.laid.size(), drum.watch.burst.size()], [1, 1])
		drum.run(4.0)
		var _b := t.eq("%s: for six seconds, or until it lets go once the lid is up" % label, drum.watch.laid.size() > 1, not open)
		if open:
			drum.circling = false
			drum.swinging = false
			var from := drum.watch.clock
			var _next := drum.until_laid(2)
			var _c := t.near("%s: the next mark waits for the throw" % label, drum.watch.laid.back() - from, Pressure.OFF_LINE, 2.5 / hz)


func _opened(hz: int) -> void:
	for mark: int in [1, 2, 3]:
		var label := "%d Hz, at mark %d" % [hz, mark]
		var drum := Drum.new(2, hz)
		var _found := drum.until_laid(mark)
		drum.run(0.7)
		var burst := drum.watch.burst.size()
		drum.water.open_up()
		var from := drum.watch.clock
		var still := drum.water.calls(2)
		drum.run(2.0)
		var _a := t.eq("%s: the mark is dropped when he lies open" % label, [drum.watch.burst.size(), still], [burst, false])
		var _next := drum.until_laid(mark + 1)
		var quiet: float = drum.watch.laid.back() - from
		var _b := t.check("%s: the next mark waits a whole quiet once he lay open" % label, drum.watch.laid.size() == mark + 1
			and absf(quiet - Pressure.QUIET) < 2.5 / hz, "%.3f s" % quiet)


# A ball off the line, for so long. It rams with the first tick or not at all.
func _off_line(swing: Swing, hz: int, seconds: float, rams := false) -> Swing.Beat:
	var first := Swing.Beat.NONE
	for i: int in roundi(seconds * hz):
		var beat := swing.step(1.0 / hz, Vector2.RIGHT * 24.0, Vector2.LEFT * 14.0, false, 0.0, false, true, rams and i == 0)
		if i == 0:
			first = beat
	return first


# Round the pump on a tight line, then off it too early.
func _pull(swing: Swing, hz: int, seconds: float) -> void:
	for i: int in roundi(seconds * hz) + 1:
		var radial := Vector2.RIGHT.rotated(i * 20.0 / (24.0 * hz))
		var _beat := swing.step(1.0 / hz, radial * 24.0, -radial.orthogonal() * 20.0, true, 0.0, false)
	var _early := swing.step(1.0 / hz, Vector2.RIGHT * 24.0, Vector2.ZERO, false, 0.0, true)


func _rams(hz: int) -> void:
	var one := Swing.RAM
	var near := one / Swing.RAM_SLIPS * 2.5 / hz
	var swing := BadSwing.new()
	var _first := _off_line(swing, hz, Swing.RAM_HOLDS - 0.1, true)
	var _a := t.near("%d Hz: what a ram lifted stays for its time" % hz, swing.lift, one)
	var _rest := _off_line(swing, hz, 0.1 + Swing.RAM_SLIPS / 2.0)
	var _b := t.near("%d Hz: then it slips back at its own pace" % hz, swing.lift, one / 2.0, near)
	_rest = _off_line(swing, hz, Swing.RAM_SLIPS)
	var _c := t.near("%d Hz: until nothing is left" % hz, swing.lift, 0.0)

	swing = BadSwing.new()
	for i: int in 2:
		_first = _off_line(swing, hz, Swing.RAM_HOLDS - 0.5, true)
	var _d := t.near("%d Hz: the next ram begins the hold anew" % hz, swing.lift, one * 2.0)

	swing = BadSwing.new()
	_pull(swing, hz, 1.0)
	var wound := swing.lift
	_first = _off_line(swing, hz, 1.0, true)
	var beaten := swing.lift
	_rest = _off_line(swing, hz, Swing.RAM_HOLDS + Swing.RAM_SLIPS * 2.0)
	var _e := t.check("%d Hz: never below what the line had lifted" % hz, wound > 0.05 and is_equal_approx(beaten, wound + one)
		and absf(swing.lift - wound) < 0.0001, "%.3f, rammed to %.3f, then %.3f" % [wound, beaten, swing.lift])

	swing = BadSwing.new()
	_first = _off_line(swing, hz, 1.0, true)
	_pull(swing, hz, 0.5)
	var held := swing.lift
	_rest = _off_line(swing, hz, Swing.RAM_HOLDS + Swing.RAM_SLIPS)
	var _f := t.check("%d Hz: the line that bites holds what was beaten for good" % hz, held > one and is_equal_approx(swing.lift, held),
		"%.3f, then %.3f" % [held, swing.lift])

	swing = BadSwing.new()
	var beats: Array[Swing.Beat] = []
	for i: int in 5:
		beats.append(_off_line(swing, hz, 1.0, true))
	var _g := t.eq("%d Hz: five quick rams open the cap" % hz, beats,
		[Swing.Beat.RAM, Swing.Beat.RAM, Swing.Beat.RAM, Swing.Beat.RAM, Swing.Beat.OPEN])


func _frames(n: int) -> void:
	for i: int in n:
		await physics_frame
		game.run.hp = game.run.max_hp
		if watch != null:
			watch.look()
			var ball: PlayerBall = game.player
			ball.reset_to(at, motion)


func _fact(kind: String, place: Vector3) -> void:
	if kind == Driver.VALVE_SHUTS:
		facts.append(place)


func _fresh(phase: int) -> void:
	var water := BadPressure.new()
	water.origin = driver.pressure.origin
	driver.pressure = water
	driver.swing.phase = phase
	driver.swing.return_left = 0.0
	watch = Watch.new(water, Engine.physics_ticks_per_second)


func _until_laid(count: int) -> bool:
	for i: int in 20 * watch.hz:
		if watch.laid.size() >= count:
			return true
		await _frames(1)
	return false


# Past the wheel at this distance, through the game's own event, as a weapon fires it.
func _shoot(beside: float) -> void:
	var out := (pump.valve.at() - driver.pressure.origin).slide(Vector3.UP).normalized()
	var place := pump.valve.at() + Vector3.UP * beside
	var events: GameEvents = game.ctx.events
	events.shot_fired.emit("", place + out * 20.0, place - out * 20.0)


func _real() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	var flow: Flow = game.flow
	flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	flow.press_start()
	flow.choose_class(1)
	await _frames(3)
	flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(1)
	warden = flow.warden
	driver = BadDriver.new()
	warden.set_mount_driver(driver)
	driver.install(warden)
	pump = BadPump.new()
	warden.add_child(pump)
	pump.build(warden)
	driver.bind_pump(pump)
	var events: GameEvents = game.ctx.events
	var _heard := events.world_fact.connect(_fact)
	var terrain: Terrain = game.ctx.terrain
	var middle := driver.pressure.origin
	var ball: PlayerBall = game.player
	ball.reset_to(terrain.drop_point(middle.x - 22.0, middle.z, 1.05))
	# The booms take their place in the first step of the fight.
	for i: int in 120:
		await _frames(1)
		if driver.clock > 0.0:
			break
	# A ball that rolls at a cap from the side, with the cap in the picture.
	var cap := driver.booms.horn_point(0).slide(Vector3.UP)
	var start := middle + cap.rotated(Vector3.UP, 0.7) * 0.9
	at = terrain.drop_point(start.x, start.z, 1.05)
	motion = (middle + cap - at).slide(Vector3.UP).normalized() * 20.0
	ball.reset_to(at, motion)
	var camera: ChaseCamera = game.camera
	camera.snap(motion.normalized())
	await _hidden(1)
	await _valve(cap)
	await _shots()
	await _lies_open()
	await _torn()
	await _hidden(3)
	await _flood()
	await _ends()
	game.free()
	await physics_frame


func _torn() -> void:
	var was: bool = driver.booms.standing[0]
	driver.booms.standing[0] = false
	await _frames(2)
	var _a := t.eq("the pump: a torn cap draws no mark", driver.pressure.caps.has(driver.foot(0)), false)
	driver.booms.standing[0] = was


func _hidden(phase: int) -> void:
	_fresh(phase)
	var before := facts.size()
	var _found := await _until_laid(1)
	var seen := 0
	for i: int in 15:
		await _frames(1)
		seen += int(pump.valve.visible or driver.valve_turns() or not driver.hanging().is_empty())
	_shoot(0.0)
	var _a := t.eq("the pump, round %d: the valve is hidden in this round" % phase, [watch.laid.size(), seen, facts.size() - before], [1, 0, 0])


func _valve(cap: Vector3) -> void:
	_fresh(2)
	await _frames(2)
	var hidden := 0
	var wrong := 0
	var spun_wrong := 0
	var turned := 0
	var before := false
	var shot := false
	facts.clear()
	for i: int in 20 * watch.hz:
		if watch.laid.size() >= 4:
			break
		if watch.burst.size() == 3 and watch.clock - watch.burst[2] > 1.0 and not shot:
			shot = true
			_shoot(0.0)
		var was := pump.valve.wheel.basis
		await _frames(1)
		var want := watch.in_three()
		hidden += int(not pump.valve.visible)
		wrong += int(driver.valve_turns() != want or driver.hanging().is_empty() == want)
		# The wheel is posed before the water moves on, so it runs one tick behind.
		spun_wrong += int(pump.valve.target.visible != before or was.is_equal_approx(pump.valve.wheel.basis) == before)
		turned += int(before)
		before = want
	var laid := watch.laid
	var _a := t.check("the pump: three marks and then the quiet", laid.size() == 4 and laid[2] - laid[0] < 3.1
		and absf(laid[3] - laid[2] - 3.9) < 0.05, str(laid))
	var place := watch.places[2] - driver.pressure.origin.slide(Vector3.UP) if laid.size() > 2 else Vector3.INF
	var _b := t.check("the pump: the third lies before the nearest cap ahead", place.distance_to(cap) < 0.1, "%s, the cap %s" % [place, cap])
	var _c := t.eq("the pump: the valve hangs there and is live from the first mark to the last burst", [hidden, wrong], [0, 0])
	var _d := t.check("the pump: the wheel turns while the three come and only then", turned > 0 and spun_wrong == 0, "%d ticks wrong of %d" % [spun_wrong, turned])
	var _e := t.eq("the pump: a shot in the quiet does nothing", [shot, facts.size(), driver.valve_shuts], [true, 0, 0])


# Goes on in the second three of the same round.
func _shots() -> void:
	await _frames(floori(watch.hz / 2.0))
	_shoot(6.0)
	var _b := t.eq("the pump: six metres beside does nothing", [facts.size(), driver.valve_shuts, driver.valve_turns()], [0, 0, true])
	var said := pump.ears.begun
	var ended := pump.ears.ended.size()
	var burst := watch.burst.size()
	var hub := pump.valve.at()
	_shoot(0.0)
	_shoot(0.0)
	await _frames(2)
	_shoot(0.0)
	var _c := t.eq("the pump: the shot ends the three, once", [facts, driver.valve_shuts, driver.valve_turns(), pump.valve.target.visible],
		[[hub], 1, false, false])
	var _d := t.eq("the pump: the shot calls off the whistle that sounds", [ended, pump.ears.ended], [0, [[said, true]]])
	await _frames(watch.hz * 2)
	var _e := t.eq("the pump: what was marked does not come, nor the next", [watch.burst.size(), watch.laid.size()], [burst, 4])


# Opened in the middle of a three, for longer than the quiet: a long pull opens the cap for up to eight seconds.
func _lies_open() -> void:
	_fresh(2)
	var _found := await _until_laid(1)
	await _frames(floori(watch.hz / 2.0))
	warden.posture_model().stagger_seconds = 5.0
	var hushed := pump.ears.ended.size()
	warden.apply_posture_hit({"gain": 100.0, "lift": true})
	var ticks := 0
	var soon := 0
	while warden.staggered() and ticks < 8 * watch.hz:
		await _frames(1)
		ticks += 1
		if ticks == 3 * watch.hz:
			soon = watch.laid.size()
	var _a := t.eq("the pump: the three stops when he lies open", soon, 1)
	var _c := t.eq("the pump: the whistle ends when he lies open", pump.ears.ended.size() - hushed, 1)
	var _b := t.check("the pump: no mark is laid however long he lies open", ticks > 4 * watch.hz and watch.laid.size() == 1 and watch.burst.is_empty(),
		"open for %d ticks, laid %s, burst %s" % [ticks, watch.laid, watch.burst])


# The water of the last round comes up at once.
func _flood() -> void:
	var before := pump.ears.lasts.size()
	var sites: Object = game.world.activities
	driver.pressure.change(sites.call("pump_loop", driver.pressure.origin))
	await _frames(2)
	var _a := t.eq("the pump: the flood's rise is called like a blow", pump.ears.lasts.slice(before), [Pressure.RISE])
	var called := pump.ears.begun
	var events: GameEvents = game.ctx.events
	# Only the pump hears of it here: the whole game would end the fight.
	for heard: Dictionary in events.player_died.get_connections():
		var hears: Callable = heard["callable"]
		if hears.get_object() == driver:
			hears.call()
	var _b := t.check("the pump: the call of the flood ends with the player", pump.ears.ended.has([called, true]))
	driver.pressure.change(sites.call("pump_loop", driver.pressure.origin))
	await _frames(2)


func _ends() -> void:
	watch = null
	var rise := pump.ears.begun
	var ended := pump.ears.ended.size()
	var posture: BossPosture = warden.posture_model()
	for i: int in 3:
		posture.chunks -= 1
		await _frames(2)
	var there := is_instance_valid(pump)
	var _b := t.check("the pump: the call of the flood ends when the pump falls", there and pump.ears.ended.slice(ended).has([rise, true]),
		str(pump.ears.ended.slice(ended)) if there else "no pump")
	var _a := t.eq("the pump: the valve is gone once the pump has ended", [posture.chunks, there, there and pump.valve.visible], [0, true, false])
