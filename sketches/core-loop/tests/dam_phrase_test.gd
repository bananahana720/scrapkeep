# smoke: fixed-fps=90
# guards: src/combat/dam_phrase.gd calls due calling hush
# guards: src/combat/warden_dam.gd _pressure valve_turns hanging shot
# guards: src/combat/dam_count.gd hurry ask advance _steer
# guards: src/combat/relief_valve.gd turn shut struck
# guards: src/presentation/dam_winch.gd _hang_valve _pose_valve shut_valve whistle release
# guards: src/presentation/dam_ground.gd call_off
extends SceneTree
# PLANT --plant-aim -> [the aimed blow hits a ball that holds its course, not one that brakes or turns]
# PLANT --plant-cut -> [called sooner, every blow still has a second's notice]
# PLANT --plant-deaf -> [the shot takes the mark without a blow, tells it once, no more steam this turn]
# PLANT --plant-drift -> [the same beats at the same places, four turns]
# PLANT --plant-early -> [nothing blows in the first 5 s of a water]
# PLANT --plant-foot -> [the foot beat lies before the foot and spares a ball 16 m before it]
# PLANT --plant-late -> [the same beats at the same places, four turns]
# PLANT --plant-nohush -> [the shot takes the mark without a blow, tells it once, no more steam this turn]
# PLANT --plant-notice -> [every blow is marked a second or more before it lands]
# PLANT --plant-order -> [the same beats at the same places, four turns]
# PLANT --plant-phase1 -> [no steam and no turning valve]
# PLANT --plant-reach -> [six metres beside does nothing]
# PLANT --plant-recount -> [every water has its whole beat]
# PLANT --plant-rush -> [called sooner, no blow in the open water]
# PLANT --plant-slow -> [the water opens sooner and runs 5 s or longer]
# PLANT --plant-valve -> [the valve turns from the first beat to the last blow]
# PLANT --plant-valve-hides -> [the valve that turns is seen, also while the blow still carries him]
# PLANT --plant-valve-level -> [the valve hangs well below his eye, clear of the bar with his name]
# PLANT --plant-valve-stays -> [the valve hangs in the fight and is gone when he falls]
# PLANT --plant-whistles-on -> [the shot valve calls off the whistle that sounds, and only then]
# PLANT --plant-wide -> [the foot beat lies before the foot and spares a ball 16 m before it]

# The steam of the dam's winch, with its real driver on a flat floor: the same beats on the clock of the lamps, every
# blow warned and escapable, the relief valve that ends them, and a water called sooner in the middle of them.

const PlantLines := preload("res://tests/support/plant_lines.gd")
const T := preload("res://tests/support/t.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const Phrase := preload("res://src/combat/dam_phrase.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const ReliefValve := preload("res://src/combat/relief_valve.gd")
const Sound := preload("res://src/presentation/world_fx/world_fx_sound.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const HungLoad := preload("res://src/combat/hung_load.gd")
const Weapons := preload("res://src/combat/weapons.gd")

const RATES := [60, 90, 120]
const HOME := Vector3(40.0, 0.0, -30.0)
# Where a ball stands while the clock is watched: short of the water and out of its splash.
const STANDS := Vector3(40.0, 1.0, -90.0)
# The ball that reacts after this and then brakes or steers aside at this pull.
const REACTS_S := 0.25
const PULLS := 18.0


class Floor extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Body extends RefCounted:
	var linear_velocity := Vector3.ZERO


class State extends RefCounted:
	var grounded := true


class Numbers extends RefCounted:
	func f(_name: String) -> float:
		return 30.0


class Ball extends RefCounted:
	var at := STANDS
	var moving := Body.new()
	var state := State.new()
	var tuning := Numbers.new()
	func shown_position() -> Vector3:
		return at
	func body() -> Body:
		return moving
	func held_heading() -> Vector3:
		return Vector3.ZERO
	func heft() -> float:
		return 1.0
	func add_external_accel(_a: Vector3) -> void:
		pass


class Flow extends RefCounted:
	func engaged() -> bool:
		return true


class World extends RefCounted:
	func shut_launcher(_id: String, _shut: bool) -> void:
		pass

	func line_share() -> float:
		return 0.0


class Root extends RefCounted:
	var world := World.new()


class Ctx extends RefCounted:
	var player := Ball.new()
	var flow := Flow.new()
	var root := Root.new()


class Fleet extends RefCounted:
	var ctx := Ctx.new()
	var bus := GameEvents.new()
	func events() -> GameEvents:
		return bus


class Warden extends Node3D:
	var fleet := Fleet.new()
	var terrain := Floor.new()
	var home := HOME
	var hp := 100.0
	var posture := Dam.GatePosture.new()
	# The pushes of the steam that struck.
	var steamed := 0
	func chunk_count() -> int:
		return 3
	func posture_model() -> Dam.GatePosture:
		return posture
	func family_point_at() -> Vector3:
		return Vector3(40.0, 15.0, -42.0)
	func deal_big_hit(push: Vector3) -> bool:
		steamed += int(is_equal_approx(push.y, 4.0))
		return true


# The winch with nothing built but its valve and its ground marks.
class View extends Winch:
	var yard: WeakRef
	var burst_count := 0

	# What the bare winch made and never hung anywhere.
	func put_away() -> void:
		var made: Array[Node] = [_heads, _frame, _core, _hoist, _rack, _bar, _ground, _glance, _lesson, _shutter, _torn, valve]
		for part: Node in made:
			if is_instance_valid(part) and part.get_parent() == null:
				part.free()

	func set_up(w: Warden) -> void:
		position = Vector3(w.home.x, 0.0, w.home.z)
		add_child(_core)
		_core.position = w.family_point_at() - position
		_hang_valve()
		add_child(_ground)
		_ground.build(w, StandardMaterial3D.new(), StandardMaterial3D.new())

	# What a blow that counts needs besides: the drum that tears and its two lamps.
	func can_tear() -> void:
		add_child(_torn)
		_torn.build(_core, [], StandardMaterial3D.new(), StandardMaterial3D.new(), _play)
		_lamps = [[], []]

	func swings() -> bool:
		return _torn.swings()

	func follow(w: Variant, driver: Variant, _resting: bool, dt: float) -> void:
		_torn.pose(dt)
		_pose_valve(w, driver, dt)
		var dam: Dam = driver
		var base := dam.foot(w)
		_ground.pose(w, driver, to_local(base), dt)

	func whistle(at: Vector3, seconds: float, pitch := 1.0) -> void:
		super(at, seconds, pitch)
		var held: Yard = yard.get_ref()
		held.whistled(at, Phrase.FOOT if pitch < 1.0 else Phrase.AIMED)

	func _pose_valve(w: Object, driver: Object, dt: float) -> void:
		super(w, driver, dt)
		if T.plant_active("--plant-valve-hides") and _torn.swings():
			valve.visible = false
		if T.plant_active("--plant-valve-level"):
			valve.global_position.y = _core.global_position.y

	func below_eye() -> float:
		return _core.global_position.y - valve.global_position.y

	func shut_valve() -> void:
		if T.plant_active("--plant-whistles-on"):
			_whistle = {}
		super()

	# What the end of a fight needs besides: the lamps that go out and the parts it hides.
	func dress() -> void:
		for part: Node3D in [_heads, _rack, _lesson]:
			add_child(part)
		_headlamps()

	func release(root: Node3D, player: Variant, events: Variant) -> void:
		super(root, player, events)
		if T.plant_active("--plant-valve-stays"):
			valve.visible = true

	func burst(_at: Vector3) -> void:
		burst_count += 1

	func clunk(_driver: Variant, _w: Variant) -> void:
		pass

	func recoil(_ball: Vector3, _struck: bool, _gate: int) -> void:
		pass


# Hears the warnings that begin and the ones that are ended.
class Ears extends RefCounted:
	var begun: Array[Dictionary] = []
	var ended: Array[Array] = []
	func attack_warning(_sound: String, _at: Vector3, _seconds: float, _tele: Node, _pitch: float, _db: float, _peaks: bool, _by: String) -> Dictionary:
		var one := {"number": begun.size()}
		begun.append(one)
		return one
	func end_attack_warning(one: Dictionary, called_off := false) -> void:
		ended.append([one["number"], called_off])


class BadPhrase extends Phrase:
	var turn_seen := 0
	func due(phase: int, turn: int, time: float) -> int:
		if T.plant_active("--plant-drift"):
			time -= 0.2 * turn
		if T.plant_active("--plant-late"):
			time -= 1.5
		var said := super(phase, turn, time)
		if T.plant_active("--plant-early") and turn != turn_seen and time > Count.COUNT + 1.0:
			turn_seen = turn
			return Phrase.AIMED
		return Phrase.AIMED if T.plant_active("--plant-order") and said == Phrase.FOOT else said
	func hush() -> void:
		if not T.plant_active("--plant-nohush"):
			super()


class BadVent extends Vent:
	func predict(ball: Vector3, motion: Vector3) -> Vector3:
		return ball if T.plant_active("--plant-aim") else super(ball, motion)
	func arm(at: Vector3) -> void:
		super(at + (Vector3.FORWARD * 6.0 if T.plant_active("--plant-foot") else Vector3.ZERO))
	func step(delta: float, ball: Vector3) -> bool:
		if T.plant_active("--plant-notice"):
			delta *= 2.0
		if T.plant_active("--plant-wide"):
			ball = centre + (ball - centre) * 0.4
		return super(delta, ball)


class BadCount extends Count:
	var vent: Vent
	func ask(across: float) -> bool:
		var opens := super(across)
		if opens and T.plant_active("--plant-rush"):
			time = Count.COUNT
		if opens and T.plant_active("--plant-cut"):
			vent.remaining = minf(vent.remaining, 0.1)
		return opens
	func _steer(next: int) -> void:
		if T.plant_active("--plant-recount") and stuck():
			_begin(next, 1.0)
		else:
			super(next)
	func hurry() -> void:
		if not T.plant_active("--plant-slow"):
			super()


class BadDam extends Dam:
	func _pressure(w: Variant, delta: float, ball: Vector3, velocity: Vector3) -> void:
		var phase := count.phase
		if T.plant_active("--plant-phase1") and phase == 1:
			count.phase = 2
		super(w, delta, ball, velocity)
		count.phase = phase
	func valve_turns() -> bool:
		return count.phase > 1 if T.plant_active("--plant-valve") else super()
	func shot(weapon: String, from: Vector3, to: Vector3, w: Variant) -> void:
		if T.plant_active("--plant-deaf"):
			return
		if T.plant_active("--plant-reach") and valve_turns():
			var at: Vector3 = hanging().get("at", Vector3.INF)
			if at != Vector3.INF and Geometry3D.get_closest_point_to_segment(at, from, to).distance_to(at) < 7.0:
				super(weapon, at + Vector3.BACK, at + Vector3.FORWARD, w)
				return
		super(weapon, from, to, w)


# One floor, one warden, one ball. `blows` holds every blow as it was whistled.
class Yard extends RefCounted:
	var warden := Warden.new()
	var view := View.new()
	var dam := BadDam.new()
	var hz: int
	var clock := 0.0
	var shuts := [0]
	var blows: Array[Dictionary] = []
	var unmarked := 0
	var _open: Array[Dictionary] = []
	var _bursts := 0
	# The dam's help for a long wait without a piece restarts a water. Off but where it is looked at.
	var helps := false

	func _init(phase: int, rate: int) -> void:
		hz = rate
		var tree := Engine.get_main_loop() as SceneTree
		tree.root.add_child(warden)
		tree.root.add_child(view)
		view.yard = weakref(self)
		view.set_up(warden)
		var count := BadCount.new()
		dam.count = count
		dam.vent = BadVent.new()
		# The wait a new vent begins with is long over when a fight has come this far.
		dam.vent.cooldown = 0.0
		dam.phrase = BadPhrase.new()
		count.vent = dam.vent
		dam.bind_winch(view)
		for i: int in phase - 1:
			dam.count.lose_chunk()
		var _a := warden.fleet.bus.world_fact.connect(func(fact: String, _at: Vector3) -> void:
			shuts[0] += int(fact == Dam.VALVE_SHUTS))

	func ball() -> Ball:
		return warden.fleet.ctx.player

	func whistled(at: Vector3, kind: int) -> void:
		var blow := {"clock": clock, "time": dam.count.time, "turn": dam.count.turns, "at": at, "kind": kind,
			"burst": -1.0, "open": false, "burst_time": 0.0, "burst_turn": -1, "into_water": 0.0}
		blows.append(blow)
		_open.append(blow)

	# The steam marks that lie on the ground now.
	func marks() -> int:
		var found := 0
		for node: Node in (Engine.get_main_loop() as SceneTree).get_nodes_in_group(Threat.GROUP):
			var mark := node as Telegraph
			if mark != null and not mark.is_queued_for_deletion() and is_equal_approx(mark.radius, Vent.RADIUS) \
					and view.is_ancestor_of(mark):
				found += 1
		return found

	func tick() -> void:
		clock += 1.0 / hz
		# What the blow is measured against is the clock before this step moves it on.
		var time := dam.count.time
		var live := dam.count.live()
		var turn := dam.count.turns
		if not helps:
			dam.count.idle = 0.0
		dam.step(warden, 1.0 / hz)
		if view.burst_count > _bursts:
			_bursts = view.burst_count
			var blow: Dictionary = _open.pop_front()
			blow["burst"] = clock
			blow["burst_time"] = time
			blow["burst_turn"] = turn
			blow["open"] = live
			blow["into_water"] = time - Count.COUNT
		if dam.vent.remaining > 0.0 and marks() != 1:
			unmarked += 1

	func run(seconds: float) -> void:
		for i: int in roundi(seconds * hz):
			tick()

	# Until the ground whistles.
	func until_whistle() -> bool:
		var before := blows.size()
		for i: int in 30 * hz:
			tick()
			if blows.size() > before:
				return true
		return false

	func close() -> void:
		warden.fleet.bus.free()
		view.put_away()
		view.free()
		warden.free()


var t: T


func _initialize() -> void:
	t = T.new("dam_phrase_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	Threat.reset_for_tests()
	for hz: int in PlantLines.rates(RATES):
		for phase: int in [2, 3]:
			_clock_of(phase, hz)
		_one_chunk_down(hz)
		_foot_beat(hz)
		_aimed(hz)
		for phase: int in [2, 3]:
			_valve(phase, hz)
		_valve_seen(hz)
		_valve_still(hz)
		for phase: int in [2, 3]:
			_sooner(phase, hz)
			_left_open(phase, hz)
		_long_dry(hz)
		_whistle_ends(hz)
		_falls(hz)
	Threat.reset_for_tests()
	quit(t.verdict())


func _clock_of(phase: int, hz: int) -> void:
	var yard := Yard.new(phase, hz)
	var label := "%d left, %d Hz" % [4 - phase, hz]
	var first := yard.dam.count.turns
	for i: int in 100 * hz:
		yard.tick()
		if yard.dam.count.turns >= first + 4:
			break
	var want: Array = Phrase.CALLS[phase]
	var wrong: Array[String] = []
	for turn: int in range(first, first + 4):
		var beats := yard.blows.filter(func(b: Dictionary) -> bool: return b["turn"] == turn and float(b["time"]) < Count.COUNT)
		var said: Array = []
		for i: int in beats.size():
			var time: float = beats[i]["time"]
			said.append([snappedf(time, 0.05), beats[i]["kind"]])
			if i >= want.size() or absf(time - float(want[i][0])) > 1.0 / hz + 0.001 or beats[i]["kind"] != want[i][1]:
				wrong.append("turn %d beat %d" % [turn - first, i])
		if beats.size() != want.size():
			wrong.append("turn %d: %s" % [turn - first, said])
	var _a := t.check("%s: the same beats at the same places, four turns" % label, wrong.is_empty(), str(wrong.slice(0, 4)))
	var shortest := INF
	var late := 0
	var early := 0
	var landed := 0
	for blow: Dictionary in yard.blows:
		var burst: float = blow["burst"]
		if burst < 0.0:
			continue
		landed += 1
		shortest = minf(shortest, burst - float(blow["clock"]))
		if float(blow["time"]) < Count.COUNT:
			late += int(blow["burst_turn"] != blow["turn"] or float(blow["burst_time"]) >= Count.COUNT)
		early += int(blow["open"] and float(blow["into_water"]) < 5.0)
	var _b := t.check("%s: every blow is marked a second or more before it lands" % label,
		landed >= want.size() * 4 and shortest >= 1.0 and yard.unmarked == 0,
		"shortest %.3f s of %d, %d ticks without a mark" % [shortest, landed, yard.unmarked])
	var _c := t.check("%s: the last beat is over before the water opens" % label, landed > 0 and late == 0, "%d late" % late)
	var _d := t.check("%s: nothing blows in the first 5 s of a water" % label, landed > 0 and early == 0, "%d blew" % early)
	yard.close()


func _one_chunk_down(hz: int) -> void:
	var yard := Yard.new(1, hz)
	var turned := 0
	for i: int in 25 * hz:
		yard.tick()
		turned += int(yard.dam.valve_turns() or not yard.dam.hanging().is_empty() or yard.view.valve.visible)
	var _a := t.eq("3 left, %d Hz: no steam and no turning valve" % hz, [yard.blows.size(), turned, yard.dam.count.turns > 0], [0, 0, true])
	yard.close()


func _foot_beat(hz: int) -> void:
	var yard := Yard.new(3, hz)
	var foot := yard.dam.foot(yard.warden)
	yard.ball().at = foot + Vector3(0.0, 1.0, -16.0)
	var found := false
	for i: int in 4:
		if yard.until_whistle() and yard.blows.back()["kind"] == Phrase.FOOT:
			found = true
			break
	var at: Vector3 = yard.blows.back()["at"] if found else Vector3.ZERO
	var flat := Vector2(at.x - yard.ball().at.x, at.z - yard.ball().at.z).length()
	var before := yard.warden.steamed
	yard.run(Vent.WARNING + 0.1)
	var _a := t.check("%d Hz: the foot beat lies before the foot and spares a ball 16 m before it" % hz,
		found and at.z < foot.z and flat > Vent.RADIUS and yard.warden.steamed == before,
		"%.1f m before the foot, %.1f m from the ball" % [foot.z - at.z, flat])
	yard.close()


func _aimed(hz: int) -> void:
	for heading: float in [-0.4, 0.0, 0.4]:
		var yard := Yard.new(2, hz)
		var run := Vector3.BACK.rotated(Vector3.UP, heading) * 24.0
		var side := run.normalized().cross(Vector3.UP)
		var from := Vector3(HOME.x + 20.0, 1.0, -105.0)
		var hits := {}
		for way: String in ["holds", "brakes", "left", "right"]:
			yard.ball().at = from
			yard.ball().moving.linear_velocity = run
			var armed := yard.until_whistle()
			var before := yard.warden.steamed
			var at := from
			var v := run
			for i: int in ceili(Vent.WARNING * hz) + 2:
				var age := float(i + 1) / hz
				if age > REACTS_S:
					if way == "brakes":
						v -= run.normalized() * PULLS / hz
					elif way != "holds":
						v += side * (PULLS if way == "left" else -PULLS) / hz
				at += v / hz
				yard.ball().at = at
				yard.tick()
			hits[way] = yard.warden.steamed - before if armed else -1
		var _a := t.eq("%d Hz, heading %.1f: the aimed blow hits a ball that holds its course, not one that brakes or turns" % [hz, heading],
			hits, {"holds": 1, "brakes": 0, "left": 0, "right": 0})
		yard.close()


# A yard whose second turn has just begun to whistle.
func _turning(phase: int, hz: int) -> Yard:
	var yard := Yard.new(phase, hz)
	var _found := yard.until_whistle()
	return yard


func _until_open(yard: Yard) -> float:
	var from := yard.clock
	for i: int in 30 * yard.hz:
		if yard.dam.count.live():
			break
		yard.tick()
	return yard.clock - from


func _open_for(yard: Yard) -> float:
	var from := yard.clock
	for i: int in 30 * yard.hz:
		if not yard.dam.count.live():
			break
		yard.tick()
	return yard.clock - from


func _valve(phase: int, hz: int) -> void:
	var label := "%d left, %d Hz" % [4 - phase, hz]
	# From the first beat of a turn to its last blow, and at no other time.
	var yard := Yard.new(phase, hz)
	var own: Array = Phrase.CALLS[phase]
	var beats := own.size()
	var wrong := 0
	var turning := 0
	var spun_wrong := 0
	var first := yard.dam.count.turns
	for i: int in 60 * hz:
		var was := yard.view.valve.wheel.basis
		yard.tick()
		if yard.dam.count.turns >= first + 2:
			break
		var here := yard.blows.filter(func(b: Dictionary) -> bool: return b["turn"] == yard.dam.count.turns and float(b["time"]) < Count.COUNT)
		var want: bool = not here.is_empty() and (here.size() < beats or float(here[beats - 1]["burst"]) < 0.0)
		wrong += int(yard.dam.valve_turns() != want)
		turning += int(want)
		spun_wrong += int(yard.view.valve.target.visible != want or was.is_equal_approx(yard.view.valve.wheel.basis) == want)
	# The wheel is posed after the clock moves on, so it may lag one tick at each end.
	var _a := t.check("%s: the valve turns from the first beat to the last blow" % label,
		turning > 0 and wrong <= 4 and spun_wrong <= 8, "%d ticks wrong, wheel %d, of %d" % [wrong, spun_wrong, turning])
	yard.close()

	var plain := _turning(phase, hz)
	var sooner := _until_open(plain)
	plain.close()
	var weapons: Array = Weapons.ALL + [""] if hz == 90 else [Weapons.CLAW_SWEEP, Weapons.CANNON_LANE, ""]
	for weapon: String in weapons:
		var y := _turning(phase, hz)
		var name := "%s, %s" % [label, weapon if weapon != "" else "a plain shot"]
		var at: Vector3 = y.dam.hanging().get("at", Vector3.INF)
		if not t.check("%s: the valve hangs with its whistle" % name, at != Vector3.INF and y.marks() == 1):
			y.close()
			continue
		var on := Vector3(at.x, 1.0 if weapon in HungLoad.GROUND_WEAPONS else at.y, at.z)
		var along := Vector3(0.0, 0.0, 20.0)
		var aside := Vector3.RIGHT * 6.0
		y.dam.shot(weapon, on + aside + along, on + aside - along, y.warden)
		var _b := t.eq("%s: six metres beside does nothing" % name, [y.shuts[0], y.marks()], [0, 1])
		# Through the game's own event, as a weapon fires it.
		y.warden.fleet.bus.shot_fired.emit(weapon, on + along, on - along)
		var landed := y.view.burst_count
		var turn := y.dam.count.turns
		var said := y.blows.size()
		y.dam.shot(weapon, on + along, on - along, y.warden)
		var took := _until_open(y)
		var lasted := _open_for(y)
		var _c := t.eq("%s: the shot takes the mark without a blow, tells it once, no more steam this turn" % name,
			[y.shuts[0], y.marks(), y.view.burst_count - landed, y.blows.size() - said, y.dam.count.turns], [1, 0, 0, 0, turn + 1])
		var _d := t.check("%s: the water opens sooner and runs 5 s or longer" % name,
			took < sooner - 0.1 and lasted >= 5.0 - 2.0 / hz, "open after %.2f not %.2f s, for %.2f s" % [took, sooner, lasted])
		var next := y.dam.count.turns
		y.run(25.0 if phase == 3 else 12.0)
		var full := y.blows.filter(func(b: Dictionary) -> bool: return b["turn"] == next and float(b["time"]) < Count.COUNT)
		var _e := t.eq("%s: the next turn has its full beat" % name, full.size(), beats)
		y.close()


# The second blow that counts carries him off while his next beats already begin.
func _valve_seen(hz: int) -> void:
	var yard := Yard.new(2, hz)
	yard.view.can_tear()
	yard.dam.on_chunk_lost(yard.warden, 1)
	var both := 0
	var unseen := 0
	for i: int in 3 * hz:
		yard.tick()
		if yard.view.swings() and yard.dam.valve_turns():
			both += 1
			unseen += int(not yard.view.valve.is_visible_in_tree())
	var _a := t.check("%d Hz: the valve that turns is seen, also while the blow still carries him" % hz,
		both > 0 and unseen == 0, "%d of %d ticks unseen" % [unseen, both])
	yard.close()


func _valve_still(hz: int) -> void:
	var yard := _turning(2, hz)
	var at: Vector3 = yard.dam.hanging().get("at", Vector3.ZERO)
	var ahead := Vector3(0.0, 0.0, 20.0)
	for i: int in 10 * hz:
		yard.tick()
		if yard.dam.hanging().is_empty() and yard.dam.vent.remaining <= 0.0:
			break
	yard.tick()
	yard.dam.shot("", at + ahead, at - ahead, yard.warden)
	var _a := t.eq("%d Hz: a shot in the quiet does nothing" % hz, [yard.shuts[0], yard.dam.valve_turns()], [0, false])
	yard.close()
	var hid := Yard.new(1, hz)
	hid.run(2.0)
	var there := hid.view.valve.at()
	hid.dam.shot("", there + ahead, there - ahead, hid.warden)
	var _b := t.eq("%d Hz: a shot at the hidden valve does nothing" % hz, [hid.shuts[0], hid.view.valve.visible], [0, false])
	hid.close()
	for freed: bool in [false, true]:
		var done := _turning(2, hz)
		var valve: Vector3 = done.dam.hanging().get("at", Vector3.ZERO)
		if freed:
			var gone := Warden.new()
			gone.fleet.bus.free()
			gone.free()
			done.dam.shot("", valve + ahead, valve - ahead, gone)
		done.warden.hp = 0.0
		done.warden.fleet.bus.shot_fired.emit("", valve + ahead, valve - ahead)
		var _c := t.eq("%d Hz: a shot after he is %s does nothing" % [hz, "gone" if freed else "beaten"], done.shuts[0], 0)
		done.close()


# A blow on the drum calls the water sooner, at every quarter second from the first beat to the last blow.
func _sooner(phase: int, hz: int) -> void:
	var label := "%d left, %d Hz" % [4 - phase, hz]
	var from: float = Phrase.CALLS[phase][0][0]
	var shortest := INF
	var wet := 0
	var asked := 0
	var landed := 0
	var at := from
	while at <= 2.0:
		for across: float in [0.0, 22.0]:
			var yard := Yard.new(phase, hz)
			var _found := yard.until_whistle()
			while yard.dam.count.time < at:
				yard.tick()
			var turns := yard.dam.count.turns
			var time := yard.dam.count.time
			yard.ball().at.x = HOME.x + across
			yard.warden.posture.bounced = true
			yard.tick()
			yard.ball().at = STANDS
			asked += int(yard.dam.count.turns != turns or yard.dam.count.time - time > 1.4 / hz)
			var _took := _until_open(yard)
			yard.run(5.0)
			for blow: Dictionary in yard.blows:
				var burst: float = blow["burst"]
				if burst < 0.0:
					continue
				landed += 1
				shortest = minf(shortest, burst - float(blow["clock"]))
				wet += int(blow["open"] and float(blow["into_water"]) < 5.0)
			yard.close()
		at += 0.25
	var _a := t.check("%s: called sooner, every blow still has a second's notice" % label,
		asked > 0 and landed > 0 and shortest >= 1.0, "shortest %.3f s of %d, %d asked" % [shortest, landed, asked])
	var _b := t.check("%s: called sooner, no blow in the open water" % label, asked > 0 and wet == 0, "%d blew" % wet)


# The help after 20 s and a blow on the drum both change the water in its quiet: the beats stay what they are.
func _left_open(phase: int, hz: int) -> void:
	var label := "%d left, %d Hz" % [4 - phase, hz]
	var helped := Yard.new(phase, hz)
	helped.helps = true
	var first := helped.dam.count.turns
	for i: int in 100 * hz:
		helped.tick()
		if helped.dam.count.turns >= first + 4:
			break
	var sizes: Array[int] = []
	for turn: int in range(first, first + 4):
		var beats := helped.blows.filter(func(b: Dictionary) -> bool: return b["turn"] == turn and float(b["time"]) < Count.COUNT)
		sizes.append(beats.size())
	var own: Array = Phrase.CALLS[phase]
	var full := own.size()
	var _a := t.check("%s: the beats stay whole when the dam helps after 20 s" % label,
		sizes.all(func(n: int) -> bool: return n == full), str(sizes))
	helped.close()
	var yard := _turning(phase, hz)
	var at: Vector3 = yard.dam.hanging().get("at", Vector3.ZERO)
	var ahead := Vector3(0.0, 0.0, 20.0)
	yard.dam.shot("", at + ahead, at - ahead, yard.warden)
	# A second later, so that the new whistle is not held back by the last one.
	yard.run(1.2)
	var said := yard.blows.size()
	# The other gate than the one that is lit, so that the drum starts a new water.
	yard.ball().at.x = HOME.x + (-22.0 if yard.dam.count.lane > 0 else 22.0)
	yard.warden.posture.bounced = true
	yard.tick()
	yard.ball().at = STANDS
	var _took := _until_open(yard)
	var _b := t.check("%s: after the valve, a blow on the drum brings no steam back before the water" % label,
		yard.shuts[0] == 1 and yard.blows.size() == said, "%d whistled" % (yard.blows.size() - said))
	yard.close()


# Forty seconds after the last piece the water comes to the ball, and the ball changes its gate in every dark.
func _long_dry(hz: int) -> void:
	var label := "2 left, %d Hz, long without a piece" % hz
	var yard := Yard.new(2, hz)
	var count := yard.dam.count
	count.dry = Count.STUCK
	var first := count.turns
	var waters := 0
	var beside := 0
	var was_live := false
	for i: int in 100 * hz:
		_change_gate(yard)
		yard.tick()
		if count.live() and not was_live:
			waters += 1
			beside += int(count.lane != Count.nearest(yard.ball().at.x - HOME.x))
		was_live = count.live()
		if count.turns >= first + 4:
			break
	var sizes: Array[int] = []
	for turn: int in range(first, first + 4):
		var beats := yard.blows.filter(func(b: Dictionary) -> bool: return b["turn"] == turn and float(b["time"]) < Count.COUNT)
		sizes.append(beats.size())
	var own: Array = Phrase.CALLS[2]
	var full := own.size()
	var _a := t.check("%s: every water has its whole beat" % label, sizes.all(func(n: int) -> bool: return n == full), str(sizes))
	var _b := t.eq("%s: four waters, each at the ball's gate" % label, [waters, beside], [4, 0])
	yard.close()
	var took: Array[float] = []
	var lasted := 0.0
	for shoots: bool in [false, true]:
		var y := Yard.new(2, hz)
		y.dam.count.dry = Count.STUCK
		_change_gate(y)
		var _found := y.until_whistle()
		if shoots:
			var at: Vector3 = y.dam.hanging().get("at", Vector3.ZERO)
			var ahead := Vector3(0.0, 0.0, 20.0)
			y.dam.shot("", at + ahead, at - ahead, y.warden)
			var _c := t.eq("%s: the shot shuts the valve" % label, y.shuts[0], 1)
		took.append(_until_open(y))
		lasted = _open_for(y)
		y.close()
	var _d := t.check("%s: the shot valve brings the water sooner, for 5 s or longer" % label,
		took[1] < took[0] - 0.5 and lasted >= 5.0 - 2.0 / hz, "open after %.2f not %.2f s, for %.2f s" % [took[1], took[0], lasted])


# In the dark the ball goes to another gate than the one that is next.
func _change_gate(yard: Yard) -> void:
	var count := yard.dam.count
	if count.time < -1.0:
		yard.ball().at.x = HOME.x + Count.PITCH * (-1 if count.lane > 0 else 1)


# The whistle is for the steam to come: with the valve shut there is none.
func _whistle_ends(hz: int) -> void:
	var before: Variant = Sound.audio
	var ears := Ears.new()
	Sound.audio = ears
	var yard := _turning(2, hz)
	var at: Vector3 = yard.dam.hanging().get("at", Vector3.ZERO)
	var ahead := Vector3(0.0, 0.0, 20.0)
	var early := ears.ended.size()
	yard.dam.shot("", at + ahead, at - ahead, yard.warden)
	var _a := t.eq("%d Hz: the shot valve calls off the whistle that sounds, and only then" % hz,
		[early, ears.begun.size(), ears.ended], [0, 1, [[0, true]]])
	yard.close()
	Sound.audio = before


func _falls(hz: int) -> void:
	var yard := _turning(2, hz)
	var hung := yard.view.valve.is_visible_in_tree()
	var low := yard.view.below_eye()
	var _b := t.check("%d Hz: the valve hangs well below his eye, clear of the bar with his name" % hz, low > 4.5, "%.1f m" % low)
	yard.view.dress()
	var world := Node3D.new()
	root.add_child(world)
	yard.view.release(world, yard.ball(), yard.warden.fleet.bus)
	var _a := t.eq("%d Hz: the valve hangs in the fight and is gone when he falls" % hz, [hung, yard.view.valve.is_visible_in_tree()], [true, false])
	yard.close()
	world.free()
