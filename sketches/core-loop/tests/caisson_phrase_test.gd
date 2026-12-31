# smoke: fixed-fps=90
# guards: src/combat/caisson_phrase.gd now done calling begin hush
# guards: src/combat/caisson_fight.gd _mark _roof _in_bowl valve_turns hanging shot coming_blow targets
# guards: src/combat/caisson_rig.gd turn_valves _valve
# guards: src/combat/relief_valve.gd turn shut struck
# guards: src/combat/warden_swarm.gd coming_blow
extends SceneTree
# PLANT --plant-bowl -> [no mark outside the bowl]
# PLANT --plant-coming -> [coming_blow names the soonest blow on the ball's way, else nothing]
# PLANT --plant-deaf -> [a shot shuts it, calls off what has not landed and ends the phrase]
# PLANT --plant-earned -> [the longer quiet]
# PLANT --plant-gate -> [the calls in order, then the quiet, again and again]
# PLANT --plant-last-run -> [the last ten metres into the lit mouth stay free]
# PLANT --plant-mark-high -> [while the valve turns the way mark lies well below it, under its place]
# PLANT --plant-mark-low -> [before he calls and in the quiet the way mark is at its place]
# PLANT --plant-notice -> [every blow is marked a second or more before it lands]
# PLANT --plant-open -> [no calls, and what was marked is called off]
# PLANT --plant-order -> [the calls in order, then the quiet, again and again]
# PLANT --plant-pipe-off -> [every valve's pipe stands on its foot]
# PLANT --plant-pipe-tall -> [every valve's pipe stands on its foot]
# PLANT --plant-rate -> [the calls in order, then the quiet, again and again]
# PLANT --plant-reach -> [six metres past it does nothing]
# PLANT --plant-roof -> [a ball that holds its line is not hit by the gate]
# PLANT --plant-valve -> [a shot shuts it, calls off what has not landed and ends the phrase]
# PLANT --plant-wheel -> [and the wheel stands]

# What the Warden of the caisson calls, on a flat floor with a ball that rolls straight: the same calls for the same
# pieces, every blow warned and escapable, the relief valve, the mark at the edge, and nothing while he lies open.

const Telegraph := preload("res://src/combat/telegraph.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const ReliefValve := preload("res://src/combat/relief_valve.gd")
const Cage := preload("res://src/combat/caisson_cage.gd")
const Phrase := preload("res://src/combat/caisson_phrase.gd")
const Swarm := preload("res://src/combat/warden_swarm.gd")
const HungLoad := preload("res://src/combat/hung_load.gd")
const Weapons := preload("res://src/combat/weapons.gd")

const RATES := [60, 90, 120]
# The bowl of the park's `caisson_pit` row: radius and depth.
const BOWL := Vector2(40.0, 4.0)
# The ball that turns: it reacts after this and then steers aside at this pull.
const REACTS_S := 0.25
const STEERS := 18.0


class Body:
	var linear_velocity := Vector3.ZERO


class Ball extends Node3D:
	var at := Vector3(0.0, 1.0, 20.0)
	var travel := Vector3.ZERO
	var _body := Body.new()
	func body() -> Body:
		_body.linear_velocity = travel
		return _body
	func planar_velocity() -> Vector3:
		return travel
	func shown_position() -> Vector3:
		return at


class Ground:
	func height(_x: float, _z: float) -> float:
		return 0.0
	func drop_point(x: float, z: float, up: float) -> Vector3:
		return Vector3(x, up, z)


class Brood:
	var home: Variant
	func alive() -> Array:
		return []


# The jet asks whether it may hit.
class Run:
	func big_hit(_source: String) -> bool:
		return false


class Ctx:
	var run := Run.new()


class Fleet:
	var ctx := Ctx.new()
	var bus := GameEvents.new()
	func events() -> GameEvents:
		return bus
	func spawn_guard(_at: Vector3, _from: Vector3) -> Brood:
		return Brood.new()


class Boss extends Node3D:
	var target: Ball
	var fleet := Fleet.new()
	var terrain := Ground.new()
	var spec := {}
	var home := Vector3(0.0, 15.0, 0.0)
	var down := false
	var hits := [0]
	func staggered() -> bool:
		return down
	func is_dead() -> bool:
		return false
	func chunks_left() -> int:
		return 4
	func show_guard(_share: float) -> void:
		pass
	func deal_big_hit(_shove: Vector3) -> void:
		hits[0] += 1
	func nearest_point(_from: Vector3) -> Vector3:
		return Vector3(0.0, 500.0, 0.0)


# A tube that goes outward from the mouth and that no ball is in.
class Way:
	var mouth_m := 4.0
	var first: Basis
	var out: Vector3
	func _init(heading: float) -> void:
		out = Vector3.BACK.rotated(Vector3.UP, heading)
		first = Basis(Vector3.UP.cross(out), Vector3.UP, out)
	func frame(s: float) -> Transform3D:
		return Transform3D(first, out * (BOWL.x + s + mouth_m))
	func ring(s: float) -> Array:
		return [frame(s).origin]
	func contains(_at: Vector3, _margin := 0.0) -> bool:
		return false
	func locate(_at: Vector3) -> Vector2:
		return Vector2.ZERO
	func bed(_at: Vector3) -> float:
		return 0.0


class StillCage extends Cage:
	func pose(_delta: float, _opened: bool) -> void:
		pass


class BareRig extends Rig:
	func pose(_delta: float, _lit: int, _age: float, _alternate := -1) -> void:
		pass


# Planted faults in the rig: short notice, and marks too wide to turn out of.
class BadRig extends BareRig:
	func drop(delta: float, warden: Variant, brood: Variant) -> void:
		super(delta * (1.5 if T.plant_active("--plant-notice") else 1.0), warden, brood)
	func loosen(terrain: Variant, at: Vector3, vent := false) -> bool:
		var made := super(terrain, at, vent)
		if made and T.plant_active("--plant-roof"):
			falls.back().ring.radius = DANGER * 2.0
		return made
	func turn_valves(delta: float, open: Array) -> void:
		super(delta, [0, 1, 2] if T.plant_active("--plant-wheel") else open)
	func make_dust() -> void:
		_make_dust()
	func hang_valve(lip: Transform3D, floor_y: float, into: Vector3, pointed: bool) -> void:
		_valve(lip, floor_y, into, pointed)
		# The pipe is the valve's one mesh of its own.
		var valve: Node3D = valves.back()
		for pipe: MeshInstance3D in valve.find_children("*", "MeshInstance3D", false, false):
			if T.plant_active("--plant-pipe-off"):
				pipe.global_position += Vector3.RIGHT * 1.5
			if T.plant_active("--plant-pipe-tall"):
				pipe.global_position += Vector3.UP * 2.0
	func wheel_basis(i: int) -> Basis:
		return valves[i].wheel.global_basis
	func spun(i: int) -> float:
		return valves[i].spun


class BadPhrase extends Phrase:
	func now(left: int) -> int:
		var said := super(left)
		return Phrase.ROOF if T.plant_active("--plant-order") and said == Phrase.GATE else said
	func skip_to(i: int) -> void:
		_call = i
	func hush(left: int) -> float:
		return super(left) - (Phrase.EARNED if T.plant_active("--plant-earned") else 0.0)


class BadFight extends Fight:
	# He has been called, the first mouth is lit and the next mark is due.
	func set_up(boss: Node3D, left: int) -> void:
		_warden = boss
		_called = true
		_list_in = INF
		_left = left
		_next_mark = 0.0
		lit = 0
	func due_in(seconds: float) -> void:
		_next_mark = seconds
	# With so many pieces left, call number `i` of the phrase is next.
	func next_call(left: int, i: int) -> void:
		_left = left
		(phrase as BadPhrase).skip_to(i)
		_next_mark = 0.0
	func take_off() -> void:
		flying = 0
		_age = 0.0
	func step(warden: Variant, delta: float) -> void:
		super(warden, 1.0 / 90.0 if T.plant_active("--plant-rate") else delta)
	func _roof(at: Vector3) -> bool:
		if T.plant_active("--plant-gate") and phrase.now(_left) == Phrase.GATE:
			at.x *= 0.25
		return super(at)
	func _in_bowl(at: Vector3) -> Vector3:
		if T.plant_active("--plant-last-run"):
			return centre + ((at - centre) * Vector3(1, 0, 1)).limit_length(bowl.x - 4.0)
		return at if T.plant_active("--plant-bowl") else super(at)
	func valve_turns() -> bool:
		return lit >= 0 if T.plant_active("--plant-valve") else super()
	func shot(weapon: String, from: Vector3, to: Vector3) -> void:
		if T.plant_active("--plant-deaf"):
			return
		if T.plant_active("--plant-reach") and lit >= 0:
			var at := rig.valves[lit].at()
			if Geometry3D.get_closest_point_to_segment(at, from, to).distance_to(at) < 7.0:
				super(weapon, at + Vector3.UP, at - Vector3.UP)
				return
		super(weapon, from, to)
	func targets(warden: Variant) -> Array:
		var out := super(warden)
		if job() == "ride_tube":
			var at: Vector3 = out[0]["at"]
			if T.plant_active("--plant-mark-high") and valve_turns():
				out[0]["at"] = at + Vector3.UP * UNDER_VALVE_M
			if T.plant_active("--plant-mark-low") and not valve_turns():
				out[0]["at"] = at + Vector3.DOWN * UNDER_VALVE_M
		return out
	func coming_blow() -> Dictionary:
		var real := super()
		if T.plant_active("--plant-coming") and not rig.falls.is_empty():
			return {"at": rig.falls.back().ring.center, "share": 0.5}
		return real


# One floor, one boss, one rolling ball and his fight. `marks` holds every blow as it was marked.
class Yard:
	extends RefCounted
	var arena := Node3D.new()
	var ball := Ball.new()
	var boss := Boss.new()
	var fight := BadFight.new()
	var hz: int
	var clock := 0.0
	var marks: Array[Dictionary] = []
	var lands: Array[float] = []
	var shuts := [0]
	var _live: Array[Dictionary] = []

	func _init(left: int, rate: int) -> void:
		hz = rate
		(Engine.get_main_loop() as SceneTree).root.add_child(arena)
		arena.add_child(ball)
		arena.add_child(boss)
		boss.target = ball
		boss.global_position = boss.home
		fight.rig = BadRig.new()
		arena.add_child(fight.rig)
		(fight.rig as BadRig).make_dust()
		for i: int in 3:
			var way := Way.new(TAU * i / 3.0)
			fight.ways.append(way)
			var sill: PackedVector3Array = way.ring(0.0)
			(fight.rig as BadRig).hang_valve(way.frame(-way.mouth_m), sill[0].y, way.first.z, i == 2)
			fight.rig.kicks.append(1.0)
		fight.cage = StillCage.new()
		fight.phrase = BadPhrase.new()
		fight.bowl = BOWL
		fight.centre = Vector3.ZERO
		fight.set_up(boss, left)
		fight.clears_open = not T.plant_active("--plant-open")
		var _a := boss.fleet.bus.world_fact.connect(func(fact: String, _at: Vector3) -> void:
			shuts[0] += int(fact == Fight.VALVE_SHUTS))

	# Returns the blows this tick marked. The ball stays put unless it rolls.
	func tick(rolls := false) -> Array[Dictionary]:
		var delta := 1.0 / hz
		clock += delta
		if rolls:
			ball.at += ball.travel * delta
		fight.step(boss, delta)
		for mark: Dictionary in _live.duplicate():
			if not fight.rig.falls.any(func(fall: Dictionary) -> bool: return fall.ring == mark["ring"]):
				_live.erase(mark)
				lands.append(clock - float(mark["clock"]))
		var fresh: Array[Dictionary] = []
		for fall: Dictionary in fight.rig.falls:
			if not _live.any(func(mark: Dictionary) -> bool: return mark["ring"] == fall.ring):
				# A mark made in this step first ages in the next one.
				var mark := {"ring": fall.ring, "fall": fall, "clock": clock, "vent": fall.stone == null, "at": fall.ring.center}
				_live.append(mark)
				marks.append(mark)
				fresh.append(mark)
		return fresh

	func until_turning() -> bool:
		for i: int in 8 * hz:
			var _fresh := tick()
			if not fight.hanging(ball.at).is_empty() and not fight.rig.falls.is_empty():
				return true
		return false

	func close() -> void:
		boss.fleet.bus.free()
		if is_instance_valid(fight.cage) and fight.cage.get_parent() == null:
			fight.cage.free()
		arena.free()


var t: T


func _initialize() -> void:
	t = T.new("caisson_phrase_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	for hz: int in RATES:
		for left: int in [4, 3, 2, 1]:
			_calls(left, hz)
		_ways_out(hz)
		_last_run(hz)
		_valve(hz)
		_way_mark(hz)
		_coming(hz)
		_open(hz)
	_edges()
	_pipes()
	quit(t.verdict())


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


# The kind of call these marks are.
static func _kind(fresh: Array[Dictionary]) -> int:
	var vents := fresh.filter(func(mark: Dictionary) -> bool: return mark["vent"]).size()
	if vents == 0:
		return Phrase.GATE if fresh.size() == 2 else Phrase.ROOF
	return Phrase.VENT if fresh.size() == 1 else Phrase.BOTH


func _calls(left: int, hz: int) -> void:
	var yard := Yard.new(left, hz)
	yard.ball.travel = Vector3.FORWARD * 16.0
	var said: Array = []
	var at: Array[float] = []
	for i: int in 22 * hz:
		var fresh := yard.tick()
		if not fresh.is_empty():
			said.append(_kind(fresh))
			at.append(yard.clock)
	var calls: Array = Phrase.CALLS[left]
	var wrong: Array[String] = []
	for i: int in said.size():
		var row: Array = calls[i % calls.size()]
		if said[i] != row[1]:
			wrong.append("call %d was %d, not %d" % [i, said[i], row[1]])
		if i > 0:
			var before: int = (i - 1) % calls.size()
			var want: float = calls[before][0] if before < calls.size() - 1 else Phrase.QUIET[left]
			if absf(at[i] - at[i - 1] - want) > 2.0 / hz + 0.001:
				wrong.append("call %d came %.3f s after the last, not %.2f" % [i, at[i] - at[i - 1], want])
	var _a := t.check("%d left, %d Hz: the calls in order, then the quiet, again and again" % [left, hz],
		said.size() >= calls.size() * 2 and wrong.is_empty(), "%d calls %s" % [said.size(), wrong.slice(0, 3)])
	var shortest := INF
	for took: float in yard.lands:
		shortest = minf(shortest, took)
	var _b := t.check("%d left, %d Hz: every blow is marked a second or more before it lands" % [left, hz],
		yard.lands.size() >= calls.size() * 2 and shortest >= 1.0, "shortest %.3f s of %d" % [shortest, yard.lands.size()])
	yard.close()


# Where the ball is when the marks land, holding its line or turning to one side (-1, 1).
static func _goes(ball: Vector3, run: Vector3, side: float) -> Vector3:
	var steering := Rig.WARN - REACTS_S
	return ball + run * Rig.WARN + run.normalized().cross(Vector3.UP) * side * 0.5 * STEERS * steering * steering


static func _hit(fresh: Array[Dictionary], at: Vector3) -> bool:
	return fresh.any(func(mark: Dictionary) -> bool:
		var ring: Telegraph = mark["ring"]
		return ring.contains(at))


# One call of this kind on a ball here.
static func _loose(yard: Yard, what: int) -> Array[Dictionary]:
	for left: int in [4, 3, 2, 1]:
		var calls: Array = Phrase.CALLS[left]
		for i: int in calls.size():
			if calls[i][1] == what:
				yard.fight.next_call(left, i)
				yard.fight.rig.call_off()
				yard._live.clear()
				return yard.tick()
	return []


# Balls on their way into the lit mouth, straight or at a slant: nothing comes down or up on the last ten metres.
func _last_run(hz: int) -> void:
	var yard := Yard.new(3, hz)
	var into: Vector3 = yard.fight.ways[0].first.z
	var lip := yard.fight.mouth(0) * Vector3(1, 0, 1)
	var on_it: Array[String] = []
	var made := 0
	for off: float in [6.0, 14.0, 22.0, 30.0, 38.0]:
		for slant: float in [-0.35, 0.0, 0.35]:
			yard.ball.travel = into.rotated(Vector3.UP, slant) * 24.0
			yard.ball.at = lip - into.rotated(Vector3.UP, slant) * off + Vector3.UP
			for what: int in [Phrase.VENT, Phrase.ROOF, Phrase.GATE, Phrase.BOTH]:
				for mark: Dictionary in _loose(yard, what):
					made += 1
					var ring: Telegraph = mark["ring"]
					for left: float in [1.0, 4.0, 7.0, 9.5]:
						var at := lip - into * left
						at.y = ring.center.y
						if ring.contains(at):
							on_it.append("call %d, ball %.0f m off, %.0f m before the mouth" % [what, off, left])
	var _a := t.check("%d Hz: the last ten metres into the lit mouth stay free" % hz, made >= 45 and on_it.is_empty(),
		"%d marks, %s" % [made, on_it.slice(0, 4)])
	yard.close()


func _ways_out(hz: int) -> void:
	var yard := Yard.new(3, hz)
	for speed: float in [16.0, 28.0]:
		var gate: Array[String] = []
		var roof: Array[String] = []
		var held := 0
		for heading: int in 8:
			var run := Vector3.FORWARD.rotated(Vector3.UP, heading * PI * 0.25) * speed
			yard.ball.travel = run
			# Through the middle, so that where it lands is well inside the bowl.
			yard.ball.at = -run * Rig.WARN * 0.5 + Vector3.UP
			var fresh := _loose(yard, Phrase.GATE)
			if fresh.is_empty() or _hit(fresh, _goes(yard.ball.at, run, 0.0)):
				gate.append("heading %d: %d marks" % [heading, fresh.size()])
			fresh = _loose(yard, Phrase.ROOF)
			held += int(_hit(fresh, _goes(yard.ball.at, run, 0.0)))
			if fresh.size() != 1 or (_hit(fresh, _goes(yard.ball.at, run, 1.0)) and _hit(fresh, _goes(yard.ball.at, run, -1.0))):
				roof.append("heading %d: %d marks" % [heading, fresh.size()])
		var _a := t.eq("%d Hz, %.0f m/s: a ball that holds its line is not hit by the gate" % [hz, speed], gate, [])
		var _b := t.eq("%d Hz, %.0f m/s: a turn gets out from under the roof" % [hz, speed], roof, [])
		if speed == 16.0:
			var _c := t.eq("%d Hz: at 16 m/s the roof hits a ball that does not turn" % hz, held, 8)
		else:
			print("note: at 28 m/s the roof hits a ball holding its line on %d of 8 headings" % held)
	# Balls anywhere on the floor, rolling any way: every mark stays inside the bowl. The roof behind the ball (BOTH)
	# may be where the ball is, so it only has to be inside the rim; the rest keep 4 m from it.
	var far := 0.0
	var farthest := 0.0
	var made := 0
	for out: float in [0.0, 20.0, 34.0, 39.0]:
		for turn: int in 8:
			for heading: int in 4:
				yard.ball.at = Vector3.RIGHT.rotated(Vector3.UP, turn * PI * 0.25) * out + Vector3.UP
				yard.ball.travel = Vector3.FORWARD.rotated(Vector3.UP, heading * PI * 0.5) * 28.0
				for what: int in [Phrase.VENT, Phrase.ROOF, Phrase.GATE, Phrase.BOTH]:
					for mark: Dictionary in _loose(yard, what):
						var from_middle := _flat(mark["at"]).length()
						if what == Phrase.BOTH:
							farthest = maxf(farthest, from_middle)
						else:
							far = maxf(far, from_middle)
						made += 1
	var _d := t.check("%d Hz: no mark outside the bowl" % hz, made > 200 and far <= BOWL.x - 4.0 + 0.001 and farthest <= BOWL.x,
		"%.2f m and %.2f m of %d" % [far, farthest, made])
	# A ball on the bank, past the rim but near enough to be called on. See the report.
	yard.ball.at = Vector3(45.0, 1.0, 0.0)
	yard.ball.travel = Vector3.FORWARD * 16.0
	var outside := 0.0
	for mark: Dictionary in _loose(yard, Phrase.BOTH):
		outside = maxf(outside, _flat(mark["at"]).length())
	var _e := t.check("%d Hz: a ball on the bank brings no mark outside the bowl" % hz, outside <= BOWL.x, "%.1f m" % outside)
	yard.close()


func _valve(hz: int) -> void:
	for weapon: String in Weapons.ALL + [""]:
		var yard := Yard.new(3, hz)
		var fight := yard.fight
		var label := "%d Hz, %s" % [hz, weapon if weapon != "" else "a plain shot"]
		yard.ball.travel = Vector3.FORWARD * 16.0
		if not t.check("%s: the valve turns over the lit mouth" % label, yard.until_turning()):
			yard.close()
			continue
		var at := fight.rig.valves[0].at()
		var along := Vector3(0.0, 0.0, 20.0)
		var aside := Vector3.RIGHT * 6.0
		fight.shot(weapon, at + aside + along, at + aside - along)
		if weapon in HungLoad.GROUND_WEAPONS:
			var under := Vector3(at.x, 1.0, at.z)
			fight.shot(weapon, under + aside + along, under + aside - along)
		else:
			fight.shot(weapon, at + Vector3.DOWN * 6.0 + along, at + Vector3.DOWN * 6.0 - along)
		var _a := t.eq("%s: six metres past it does nothing" % label, [yard.shuts[0], fight.rig.falls.is_empty()], [0, false])
		var height := 1.0 if weapon in HungLoad.GROUND_WEAPONS else at.y
		var on := Vector3(at.x, height, at.z)
		fight.shot(weapon, on + along, on - along)
		var _b := t.eq("%s: a shot shuts it, calls off what has not landed and ends the phrase" % label,
			[yard.shuts[0], fight.rig.falls.size(), fight.phrase.calling(), fight.valve_turns()], [1, 0, false, false])
		var rig := fight.rig as BadRig
		var before := rig.wheel_basis(0)
		var _c := yard.tick()
		var _d := t.check("%s: its wheel whirls shut" % label, rig.spun(0) < ReliefValve.STOPS_S
			and not rig.wheel_basis(0).is_equal_approx(before) and fight.hanging(yard.ball.at).is_empty())
		var from := yard.clock - 1.0 / hz
		var next := INF
		for i: int in 9 * hz:
			if not yard.tick().is_empty():
				next = yard.clock - from
				break
		var _e := t.near("%s: the longer quiet" % label, next, Phrase.QUIET[3] + Phrase.EARNED, 2.0 / hz + 0.001)
		yard.close()
	_valve_still(hz)


# Not turning: before he calls, and in the quiet once all has landed.
func _valve_still(hz: int) -> void:
	var yard := Yard.new(3, hz)
	var fight := yard.fight
	fight.due_in(99.0)
	var _a := yard.tick()
	var at := fight.rig.valves[0].at()
	fight.shot("", at + Vector3.UP, at + Vector3.DOWN)
	var _b := t.eq("%d Hz: a shot before he calls does nothing" % hz, [yard.shuts[0], fight.hanging(yard.ball.at).is_empty()], [0, true])
	var rig := fight.rig as BadRig
	var still := rig.wheel_basis(0)
	var _c := yard.tick()
	var _d := t.check("%d Hz: and the wheel stands" % hz, rig.wheel_basis(0).is_equal_approx(still))
	fight.due_in(0.0)
	for i: int in 6 * hz:
		var _e := yard.tick()
		if yard.marks.size() >= 3 and fight.rig.falls.is_empty():
			break
	var _f := yard.tick()
	fight.shot("", at + Vector3.UP, at + Vector3.DOWN)
	var _g := t.eq("%d Hz: nor does one in the quiet" % hz, [yard.marks.size(), yard.shuts[0], fight.valve_turns()], [3, 0, false])
	yard.close()


# The mark on the way in stands under the valve while it turns, and back at its place when it does not.
func _way_mark(hz: int) -> void:
	var yard := Yard.new(3, hz)
	var fight := yard.fight
	fight.due_in(99.0)
	var _a := yard.tick()
	var place := fight.approach(0, yard.ball.at)
	var before := fight.targets(yard.boss)
	var still := not fight.valve_turns() and before.size() == 1 and _at(before[0]).is_equal_approx(place)
	fight.due_in(0.0)
	var turning := yard.until_turning() and fight.valve_turns()
	var marks := fight.targets(yard.boss)
	var at: Vector3 = marks[0]["at"] if marks.size() == 1 else Vector3.INF
	var under := fight.rig.valves[0].at().y - at.y
	var _b := t.check("%d Hz: while the valve turns the way mark lies well below it, under its place" % hz,
		turning and under >= 4.0 and place.y - at.y >= 4.0 and _flat(at).is_equal_approx(_flat(place)),
		"%.2f m under the valve, %.2f m under its place" % [under, place.y - at.y])
	for i: int in 6 * hz:
		var _c := yard.tick()
		if yard.marks.size() >= 3 and fight.rig.falls.is_empty():
			break
	var _d := yard.tick()
	var after := fight.targets(yard.boss)
	var back := not fight.valve_turns() and after.size() == 1 and _at(after[0]).is_equal_approx(place)
	var _e := t.check("%d Hz: before he calls and in the quiet the way mark is at its place" % hz, still and back,
		"%s and %s for %s" % [before, after, place])
	yard.close()


func _at(mark: Dictionary) -> Vector3:
	var at: Vector3 = mark["at"]
	return at


# Each valve's pipe stands on its foot and ends under the crown of its arch.
func _pipes() -> void:
	var yard := Yard.new(3, 90)
	var off: Array[String] = []
	var tall: Array[String] = []
	for i: int in 3:
		var valve: Node3D = yard.fight.rig.valves[i]
		var foot := (valve.get_child(0) as Node3D).global_position
		var pipes := valve.find_children("*", "MeshInstance3D", false, false)
		if pipes.size() != 1:
			off.append("valve %d: %d pipes" % [i, pipes.size()])
			continue
		var pipe := pipes[0] as MeshInstance3D
		var box := pipe.mesh.get_aabb()
		var mid := box.get_center()
		var low := pipe.global_transform * Vector3(mid.x, mid.y, box.position.z)
		var high := pipe.global_transform * Vector3(mid.x, mid.y, box.end.z)
		if high.y < low.y:
			var swap := low
			low = high
			high = swap
		if _flat(low - foot).length() > 0.6 or absf(low.y - foot.y) > 0.6:
			off.append("valve %d: %.2f m across, %.2f m in height" % [i, _flat(low - foot).length(), low.y - foot.y])
		var way: Object = yard.fight.ways[i]
		var sill: PackedVector3Array = way.call("ring", 0.0)
		var floor_y := sill[0].y
		var crown: float = floor_y + (Rig.POINTED_CROWN if i == 2 else Rig.ROUND_CROWN)[-1].y
		if high.y >= crown or high.y <= foot.y:
			tall.append("valve %d: ends at %.2f, crown %.2f, foot %.2f" % [i, high.y, crown, foot.y])
	var _a := t.eq("every valve's pipe stands on its foot", off, [])
	var _b := t.eq("and reaches up from it to end below the arch's crown", tall, [])
	yard.close()


# At every tick of a run: the soonest blow that lands on a ball that rolls on, and empty when none does.
func _coming(hz: int) -> void:
	var wrong: Array[String] = []
	var named := 0
	var empty := 0
	var swarm := Swarm.new()
	for left: int in [4, 3, 2, 1]:
		for speed: float in [8.0, 16.0, 28.0]:
			var yard := Yard.new(left, hz)
			swarm.caisson = yard.fight
			yard.ball.travel = Vector3.FORWARD * speed
			for i: int in 8 * hz:
				yard.ball.at = Vector3(0.0, 1.0, 20.0)
				var _fresh := yard.tick()
				# Every other third of a second the ball has swerved off, so that marks miss it.
				@warning_ignore("integer_division")
				var off := Vector3.RIGHT * 10.0 * float((i / (hz / 3)) % 2)
				yard.ball.at += off
				var soonest := INF
				var want := Vector3.INF
				for fall: Dictionary in yard.fight.rig.falls:
					var remains: float = Rig.WARN - fall.age
					var miss := _flat(yard.ball.at + yard.ball.travel * remains - fall.ring.center).length()
					if miss < Rig.DANGER and remains < soonest:
						soonest = remains
						want = fall.ring.center
				var got: Vector3 = swarm.coming_blow().get("at", Vector3.INF)
				if want == Vector3.INF:
					empty += int(not yard.fight.rig.falls.is_empty())
				else:
					named += 1
				if got != want and wrong.size() < 3:
					wrong.append("%d left, %.0f m/s, %.2f s: %s, not %s" % [left, speed, yard.clock, got, want])
			yard.close()
	var _a := t.check("%d Hz: coming_blow names the soonest blow on the ball's way, else nothing" % hz,
		named > 0 and empty > 0 and wrong.is_empty(), "%d named, %d with only misses, %s" % [named, empty, wrong])


# He lies open: flying at him, or staggered alone.
func _open(hz: int) -> void:
	for flies: bool in [true, false]:
		var yard := Yard.new(3, hz)
		var _a := yard.until_turning()
		var before := yard.marks.size()
		yard.boss.down = true
		if flies:
			yard.fight.take_off()
		for i: int in 4 * hz:
			var _b := yard.tick()
		var label := "%d Hz, %s" % [hz, "a ball on its way to him" if flies else "staggered"]
		var _c := t.eq("%s: no calls, and what was marked is called off" % label,
			[before > 0, yard.marks.size() - before, yard.fight.rig.falls.size()], [true, 0, 0])
		# Open in the middle of a phrase, the valve still counts as turning. See the report.
		var _d := t.check("%s: the valve stands while he lies open" % label, not yard.fight.valve_turns())
		yard.close()


# Near the wall the marks are pulled inward. Balls whose landing place is still in the bowl.
func _edges() -> void:
	var yard := Yard.new(3, 90)
	for speed: float in [16.0, 28.0]:
		var tried := 0
		var gate := 0
		var roof := 0
		var worst := ""
		for out: float in [10.0, 20.0, 28.0, 34.0]:
			for turn: int in 8:
				for heading: int in 16:
					var run := Vector3.FORWARD.rotated(Vector3.UP, heading * PI / 8.0) * speed
					var from := Vector3.RIGHT.rotated(Vector3.UP, turn * PI * 0.25) * out + Vector3.UP
					if _flat(from + run * Rig.WARN).length() > BOWL.x - 1.0:
						continue
					tried += 1
					yard.ball.at = from
					yard.ball.travel = run
					if _hit(_loose(yard, Phrase.GATE), _goes(from, run, 0.0)):
						gate += 1
						worst = "from %s run %s" % [from, run]
					var fresh := _loose(yard, Phrase.ROOF)
					roof += int(_hit(fresh, _goes(from, run, 1.0)) and _hit(fresh, _goes(from, run, -1.0)))
		var _a := t.check("%.0f m/s by the wall: the gate leaves the line free" % speed, tried > 0 and gate == 0,
			"%d of %d hit, %s" % [gate, tried, worst])
		var _b := t.check("%.0f m/s by the wall: a turn gets out from under the roof" % speed, tried > 0 and roof == 0,
			"%d of %d shut" % [roof, tried])
	yard.close()
