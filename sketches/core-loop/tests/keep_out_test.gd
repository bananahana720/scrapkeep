extends SceneTree

# slow: in the real game a place opens after the ball has stayed 12 s, then twenty seconds of the packs in it and thirty of machines outside
# PLANT --plant-open -> [90 Hz: whoever walks in stops at the edge]
# PLANT --plant-through-walls -> [90 Hz: nobody is moved through a wall]
# PLANT --plant-all -> [90 Hz: a Warden and a boss's pieces go where they like]
# PLANT --plant-follows -> [the packs of the Kilns stay out of the foot of a bottle, with the ball in it]
# PLANT --plant-safe -> [machines outside reach whoever stays in there]
# PLANT --plant-no-door -> [90 Hz: from behind they find the door once it is open]
# PLANT --plant-crowd -> [90 Hz: two are in and the others wait beside the door]
# PLANT --plant-lunges-in -> [90 Hz: a lunge through the door is stopped at the wall]
# PLANT --plant-digs-in -> [never more than two are in]
# PLANT --plant-shut-in -> [nobody who stands or ambles shuts the ball in, not for one tick]
# PLANT --plant-files-past -> [the ball has a way out one and a half times as wide as it is, but for a moment]
# PLANT --plant-stays -> [90 Hz: what ambles is soon out of the lane before the door, and stays out]
# PLANT --plant-shoves -> [90 Hz: and steps aside at a walk]
# PLANT --plant-wedges -> [90 Hz: what stands in the door gets out past its frame and clear of the lane, all of it]
# PLANT --plant-sends-off -> [90 Hz: a drill with its long arm leaves the lane and stays where it reaches the ball]
# PLANT --plant-spares-none -> [90 Hz: whoever is not in the way, or must not be moved, is left alone there]
# PLANT --plant-stops -> [90 Hz: a guest that stops in the door is led on inside], [90 Hz: and the next one goes in after it, not before]
# PLANT --plant-sent-off -> [90 Hz: a guest at a ball in the door is left there]
# PLANT --plant-lost -> [behind the wall they come round and in at the door, and strike]

# Round places packs stay out of (world/keep_out.gd), first with stand-ins, then with real machines after a ball in a kiln.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const KeepOut := preload("res://src/world/keep_out.gd")
const PitJaw := preload("res://src/combat/pit_jaw.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Terrain := preload("res://src/world/terrain.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const Combat := preload("res://src/combat/combat.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")
const PLACE := {"id": "a", "at": Vector2(10, 0), "radius_m": 13.0, "y": [-2.0, 12.0]}
const MIDDLE := Vector3(10, 0, 0)
const STAGE := 7
const FOOT := Vector3(58, 0, 40)
const SECONDS := 6
const ALONE_S := 30.0
# Nobody begins an attack before the player has had them in view (enemy.gd _step_arrival), so the one who hides looks round.
const LOOK_ROUND_S := 10.0
const IN_AND_AT_THEM_S := 20.0
const WALL_M := 11.0
const DOOR_HALF := PI / 10.0
# What ambles about its post, how wide each is, and how fast they go. By then they are out of the lane, which goes so far out.
const AMBLERS := {"pit_jaw": 1.4, "plated_brute": 2.2, "hooker": 1.6, "lobber": 1.0, "drill_crew": 0.8}
const AMBLE_MPS := 1.9
const ASIDE_MPS := 3.0
const ASIDE_S := 5.0
const LANE_M := 9.0
# Half the width of the box around what stands wide, its "radius" and how much larger than made it is. The slab of a leading
# brute goes through the door with a hand's breadth to spare.
const WIDE := {"plated_brute": [3.29, 1.68, 2.1], "pit_jaw": [2.4, 1.4, 1.4], "hooker": [1.2, 1.0, 1.6]}
const DEEP_M := 1.0
const WALKS_MPS := 3.2
# A drill crew: half as wide as its hull, and how far its arm reaches, to one side only. It walks up to KEEPS_M from the ball
# and bores no farther than 20 m.
const DRILL_M := 2.16
const ARM_M := 5.6
const BACK_M := 1.7
const DRILL_SIZE := 1.6
const KEEPS_M := 18.0
const REACHES_M := 19.0
# A way out is looked for in steps of this.
const GRID_M := 0.5
# Whoever waits runs past the door from one side to the other at 10 m/s, and is in the way for 0.12 s. Who is slower than
# this is not running past.
const RUNS_PAST_MPS := 5.0
const PASSES_S := 0.15
var t := T.new("keep_out_test")
# While the ball is held: the most machines inside the wall at once, and on how many ticks it had no way out.
var _most_in := 0
var _looked := 0
var _straight := 0
var _ways := false
var _held := 0
var _shut := 0
var _longest := 0
var _stuck_by := ""


class Unit:
	extends CharacterBody3D
	var kind := "chaser"


# In the middle of a lunge at the ball: it hears nothing and stops for nobody.
class Lunger:
	extends CharacterBody3D
	var kind := "chaser"

	func rally_to(_spot: Vector3, _seconds: float) -> bool:
		return false


# Runs at the ball as a chaser does, stopped by a round wall with a door in it, unless it is told where to go.
class Runner:
	extends Node3D
	var kind := "chaser"
	var told := Vector3.INF

	func rally_to(spot: Vector3, _seconds: float) -> bool:
		told = spot
		return true

	func move_and_collide(step: Vector3) -> KinematicCollision3D:
		global_position += step
		return null

	func run(step: float, way: Vector2) -> void:
		var middle := Vector2(MIDDLE.x, MIDDLE.z)
		var from := Vector2(global_position.x, global_position.z) - middle
		var to := Vector2(told.x, told.z) - middle if told.is_finite() else Vector2.ZERO
		told = Vector3.INF
		var next := from.move_toward(to, step)
		if from.length() > WALL_M and next.length() < WALL_M + 1.0 and absf(next.angle_to(way)) > DOOR_HALF:
			next = next.normalized() * (WALL_M + 1.0)
		global_position = Vector3(middle.x + next.x, global_position.y, middle.y + next.y)


# Ambles to a place, or on and on one way, and stands in a fight of its own when it winds up.
class Ambler:
	extends CharacterBody3D
	var kind := "pit_jaw"
	var radius := 1.0
	var winds_up := false
	var to := Vector2.INF
	var on := Vector2.ZERO

	func can_rally() -> bool:
		return not winds_up

	func off() -> Vector2:
		return Vector2(global_position.x - MIDDLE.x, global_position.z - MIDDLE.z)

	func amble(delta: float) -> void:
		var way := (to - off()).limit_length(1.0) if to.is_finite() else on
		velocity = Vector3(way.x, 0.0, way.y) * AMBLE_MPS
		global_position += velocity * delta


# Walks at the ball and is stopped by what stands there.
class Walker:
	extends Ambler
	var wide := 0.0

	func walk(delta: float) -> void:
		var way := -off().normalized()
		velocity = Vector3(way.x, 0.0, way.y) * WALKS_MPS
		var hit := move_and_collide(velocity * delta)
		if hit != null:
			var _stopped := move_and_collide(hit.get_remainder().slide(hit.get_normal()))


# Steps out and aside at once, by what a machine gives as its radius.
class Wedges:
	extends KeepOut

	func _clear_lane(unit: Node3D, off: Vector2, to: Dictionary, delta: float) -> void:
		if not _ambles(unit):
			return
		var way: Vector2 = to.way
		var wide: float = unit.get("radius")
		var across := way.rotated(side_of(off, to) * PI * 0.5)
		var in_it: float = to.half_m + PAST_M + wide - off.dot(across)
		var sill: float = to.wall_m + wide - off.dot(way)
		if sill < wide + IN_M and sill > -LANE_OUT_M and in_it > 0.0:
			_step_out(unit, (way + across).normalized() if sill > 0.0 else across, maxf(sill, in_it), ASIDE_MPS, delta)


# Sends off whatever it clears as far as its longest arm asks for.
class SendsOff:
	extends KeepOut

	func _clear_lane(unit: Node3D, off: Vector2, to: Dictionary, delta: float) -> void:
		var wider := to.duplicate()
		wider.half_m += ARM_M
		wider.wall_m += ARM_M
		super(unit, off, wider, delta)


# Walks only when it is told to.
class Stopper:
	extends Runner

	func run(step: float, way: Vector2) -> void:
		if told.is_finite():
			super(step, way)


class Hand:
	var at := Vector3(0, 0, 200)

	func ball_position() -> Vector3:
		return at


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for rate: int in [60, 90, 120]:
		await _edge(rate)
		_opens(rate)
		_door(rate)
		_lane(rate)
		await _frame(rate)
		_drill(rate)
		_spares(rate)
		_guest_stops(rate)
	await _kilns()
	quit(t.verdict())


func _unit(at: Vector3, kind := "chaser") -> Unit:
	var unit := Unit.new()
	unit.kind = kind
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	unit.add_child(shape)
	unit.collision_layer = 0
	root.add_child(unit)
	unit.global_position = at
	unit.add_to_group("enemy")
	return unit


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = at
	return wall


func _keeper(hand: Hand, places: Array) -> KeepOut:
	var keeper: KeepOut = Wedges.new() if T.plant_active("--plant-wedges") else SendsOff.new() if T.plant_active("--plant-sends-off") else KeepOut.new()
	root.add_child(keeper)
	keeper.set_physics_process(false)
	keeper.setup(places, hand)
	return keeper


func _edge(rate: int) -> void:
	var keeper := _keeper(Hand.new(), [] if T.plant_active("--plant-open") else [PLACE])
	var walker := _unit(Vector3(-10, 3, 0))
	var outside := _unit(Vector3(10, 0, 14))
	var above := _unit(Vector3(12, 20, 2))
	var thrown := _unit(Vector3(12, 0, 0))
	var walled := _unit(Vector3(10, 5, -4))
	var wall := _wall(Vector3(10, 5, -7), Vector3(40, 6, 1))
	var big: Array[Unit] = []
	for kind: String in ["warden", "vault", "brindle_hand"]:
		big.append(_unit(Vector3(11, 0, 3), "chaser" if T.plant_active("--plant-all") else kind))
	await physics_frame
	var nearest := INF
	var fastest := 0.0
	for i in 3 * rate:
		walker.global_position.x += 12.0 / rate
		var before := thrown.global_position
		keeper._physics_process(1.0 / rate)
		if T.plant_active("--plant-through-walls"):
			walled.global_position.z = maxf(-13.0, walled.global_position.z - 20.0 / rate)
		nearest = minf(nearest, 10.0 - walker.global_position.x)
		fastest = maxf(fastest, before.distance_to(thrown.global_position) * rate)
	t.check("%d Hz: whoever walks in stops at the edge" % rate, nearest > 12.9, "%.1f m from the middle" % nearest)
	t.check("%d Hz: whoever was thrown in is brought out, not faster than a pack runs" % rate,
		thrown.global_position.distance_to(MIDDLE) > 12.9 and fastest < 21.0, "%.1f m/s" % fastest)
	t.check("%d Hz: whoever stands outside is left alone" % rate, outside.global_position == Vector3(10, 0, 14))
	t.check("%d Hz: whoever stands on another floor over it is left alone" % rate, above.global_position == Vector3(12, 20, 2))
	t.check("%d Hz: nobody is moved through a wall" % rate, walled.global_position.z > -6.1, str(walled.global_position))
	t.check("%d Hz: a Warden and a boss's pieces go where they like" % rate, big.all(func(unit: Unit) -> bool: return unit.global_position == Vector3(11, 0, 3)), str(big.map(func(unit: Unit) -> Vector3: return unit.global_position)))
	for node: Node in [walker, outside, above, thrown, walled, wall, keeper] + big:
		node.free()


func _opens(rate: int) -> void:
	var hand := Hand.new()
	var keeper := _keeper(hand, [PLACE])
	var run := func(seconds: float) -> bool:
		for i in roundi(seconds * rate):
			keeper._physics_process(1.0 / rate)
		return keeper.open("a")
	hand.at = MIDDLE
	var early: bool = run.call(KeepOut.OPENS_S - 0.5)
	var late: bool = run.call(1.0)
	hand.at = Vector3(10, 0, 60)
	var stepped_out: bool = run.call(KeepOut.OPENS_S - 0.5)
	var long_gone: bool = run.call(1.0)
	var _r1 := t.check("%d Hz: it opens to the packs once the ball has stayed, and closes when it has been away as long" % rate,
		not early and late and stepped_out and not long_gone, str([early, late, stepped_out, long_gone]))
	keeper.free()


func _door(rate: int) -> void:
	var way := Vector2(0.0, -1.0)
	var hand := Hand.new()
	hand.at = MIDDLE
	var keeper := KeepOut.new()
	root.add_child(keeper)
	keeper.set_physics_process(false)
	keeper.setup([PLACE], hand, Callable() if T.plant_active("--plant-no-door") else func(_at: Vector2) -> Dictionary: return {"way": way, "wall_m": WALL_M, "half_m": WALL_M * sin(DOOR_HALF)})
	if T.plant_active("--plant-crowd"):
		keeper.most_in = 12
	var runners: Array[Runner] = []
	for i in 12:
		var runner := Runner.new()
		root.add_child(runner)
		runner.global_position = MIDDLE + Vector3(0, 0, 24).rotated(Vector3.UP, PI * (i - 5.5) / 10.0)
		runner.add_to_group("enemy")
		runners.append(runner)
	var post := Runner.new()
	post.kind = "lobber"
	root.add_child(post)
	post.global_position = MIDDLE + Vector3(0, 0, 14)
	post.add_to_group("enemy")
	var off := func(runner: Runner) -> float: return runner.global_position.distance_to(MIDDLE)
	var step := func(seconds: float) -> void:
		for i in roundi(seconds * rate):
			keeper._physics_process(1.0 / rate)
			for runner in runners:
				runner.run(10.0 / rate, way)
	step.call(KeepOut.OPENS_S - 0.5)
	var shut: bool = runners.all(func(runner: Runner) -> bool: return off.call(runner) > WALL_M)
	var told: bool = post.told.is_finite()
	step.call(8.0)
	var led := runners.filter(func(runner: Runner) -> bool: return off.call(runner) < WALL_M - 2.0).size()
	var beside := runners.filter(func(runner: Runner) -> bool:
		var from := Vector2(runner.global_position.x - MIDDLE.x, runner.global_position.z - MIDDLE.z)
		return from.length() > WALL_M and from.length() < WALL_M + 3.0 and absf(from.angle_to(way)) > DOOR_HALF * 1.8).size()
	var _r2 := t.check("%d Hz: nobody is led in while it is closed" % rate, shut and not told)
	var _r3 := t.check("%d Hz: from behind they find the door once it is open" % rate, led >= 2, "%d in" % led)
	var _r4 := t.check("%d Hz: two are in and the others wait beside the door" % rate, led == 2 and beside == runners.size() - 2, "%d in, %d beside" % [led, beside])
	var _r5 := t.check("%d Hz: what stands on its post stays there" % rate, not post.told.is_finite())
	var lunger := Lunger.new()
	root.add_child(lunger)
	lunger.add_to_group("enemy")
	lunger.global_position = MIDDLE + Vector3(0, 0, -WALL_M - KeepOut.AT_WALL_M)
	var speed := Vector3(0, 0, 32.0)
	lunger.velocity = Vector3.ZERO if T.plant_active("--plant-lunges-in") else speed
	var deepest := INF
	for i in roundi(0.5 * rate):
		keeper._physics_process(1.0 / rate)
		lunger.global_position += speed / rate
		deepest = minf(deepest, MIDDLE.distance_to(lunger.global_position))
	var _r7 := t.check("%d Hz: a lunge through the door is stopped at the wall" % rate, deepest >= WALL_M, "%.2f m from the middle" % deepest)
	lunger.free()
	# Out of the door again, nobody is sent into an empty place.
	hand.at = Vector3(10, 0, 60)
	runners[0].global_position = MIDDLE + Vector3(0, 0, 14)
	keeper._physics_process(1.0 / rate)
	var _r6 := t.check("%d Hz: nobody is led in to a ball that has left" % rate, keeper.open("a") and not runners[0].told.is_finite())
	for node: Node in [post, keeper] + runners:
		node.free()


func _door_to(way: Vector2) -> Callable:
	return func(_at: Vector2) -> Dictionary: return {"way": way, "wall_m": WALL_M, "half_m": WALL_M * sin(DOOR_HALF)}


func _ambler(off: Vector2, kind := "pit_jaw", wide := 1.0) -> Ambler:
	var unit := Ambler.new()
	unit.kind = kind
	unit.radius = wide
	unit.collision_layer = 0
	unit.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	unit.add_child(shape)
	root.add_child(unit)
	unit.global_position = MIDDLE + Vector3(off.x, 0.0, off.y)
	unit.add_to_group("enemy")
	return unit


func _opened(way: Vector2, rate: int) -> KeepOut:
	var hand := Hand.new()
	hand.at = MIDDLE
	var keeper := _keeper(hand, [PLACE])
	keeper.door = _door_to(way)
	for i in ceili((KeepOut.OPENS_S + 0.1) * rate):
		keeper._physics_process(1.0 / rate)
	return keeper


# Each kind from each side of the lane, from its far end and out of it: some always want back in, some go across.
func _lane(rate: int) -> void:
	var half := WALL_M * sin(DOOR_HALF)
	var late: Array[String] = []
	var fastest := 0.0
	for way: Vector2 in [Vector2(0.0, -1.0), Vector2(1.0, 0.0), Vector2(-0.6, 0.8)]:
		var across := way.orthogonal()
		# Before it opens as after: what is different is the edge of the place, and one door shows that.
		for opens: bool in ([false, true] if way.x == 0.0 else [true]):
			var keeper := _opened(way, rate) if opens else _keeper(Hand.new(), [PLACE])
			if not opens:
				var hand: Hand = keeper.ball
				hand.at = MIDDLE
				keeper.door = _door_to(way)
			var units: Array[Ambler] = []
			for kind: String in AMBLERS:
				for from: Vector2 in [Vector2(14.0, 0.0), Vector2(16.0, 2.5), Vector2(19.0, -2.5), Vector2(15.0, 14.0), Vector2(15.0, -14.0), Vector2(25.0, 0.5)]:
					for goes: Vector2 in [Vector2.ZERO, Vector2(-1.0, 0.0), Vector2(0.0, -signf(from.y))]:
						var unit := _ambler(way * from.x + across * from.y, kind, AMBLERS[kind])
						unit.on = way * goes.x + across * goes.y
						if goes == Vector2.ZERO:
							unit.to = way * (WALL_M + 4.0)
						units.append(unit)
				# One that stands in the door itself, in an open place: a closed one is left at a run.
				if opens:
					units.append(_ambler(way * (WALL_M - 1.0), kind, AMBLERS[kind]))
			for i in roundi((ASIDE_S + 2.0) * rate):
				var before := units.map(func(unit: Ambler) -> Vector3: return unit.global_position)
				for unit in units:
					unit.amble(1.0 / rate)
				if not T.plant_active("--plant-stays"):
					keeper._physics_process(1.0 / rate)
				for k in units.size():
					var unit := units[k]
					if T.plant_active("--plant-shoves"):
						unit.global_position += (unit.global_position - before[k]) * 3.0
					fastest = maxf(fastest, unit.global_position.distance_to(before[k]) * rate)
					var out := unit.off().dot(way)
					if i >= ASIDE_S * rate and absf(unit.off().dot(across)) < half + unit.radius and out > WALL_M - 2.0 and out < WALL_M + LANE_M:
						var told := "%s %s at %s" % ["open" if opens else "closed", unit.kind, Vector2(out, unit.off().dot(across)).snappedf(0.1)]
						if not told in late:
							late.append(told)
			for node: Node in [keeper] + units:
				node.free()
	var _r20 := t.check("%d Hz: what ambles is soon out of the lane before the door, and stays out" % rate, late.is_empty(), "%d: %s" % [late.size(), ", ".join(late.slice(0, 6))])
	var _r21 := t.check("%d Hz: and steps aside at a walk" % rate, fastest < AMBLE_MPS + ASIDE_MPS + 0.05, "%.2f m/s" % fastest)


# The wall on both sides of a door, from its two jambs on, and in the door machines with a box far wider than their radius.
func _frame(rate: int) -> void:
	var half := WALL_M * sin(DOOR_HALF)
	var caught: Array[String] = []
	for way: Vector2 in [Vector2(0.0, -1.0), Vector2(-0.6, 0.8)]:
		var across := way.orthogonal()
		var keeper := _opened(way, rate)
		var walls: Array[Node3D] = []
		for side: float in [-1.0, 1.0]:
			for k in 8:
				var from := way.rotated(side * (DOOR_HALF + k * PI / 20.0)) * WALL_M
				var to := way.rotated(side * (DOOR_HALF + (k + 1) * PI / 20.0)) * WALL_M
				var wall := _wall(MIDDLE + Vector3((from.x + to.x) * 0.5, 0.0, (from.y + to.y) * 0.5), Vector3(from.distance_to(to), 8.0, 0.1))
				wall.rotation.y = -(to - from).angle()
				walls.append(wall)
		var units: Array[Walker] = []
		for kind: String in WIDE:
			for out: float in [WALL_M - 2.5, WALL_M - 1.0, WALL_M + 0.5, WALL_M + 2.0]:
				for side: float in [-1.0, 1.0]:
					var unit := Walker.new()
					unit.kind = kind
					unit.wide = WIDE[kind][0]
					unit.radius = WIDE[kind][1]
					unit.collision_layer = 0
					var size: float = WIDE[kind][2]
					var box := BoxShape3D.new()
					box.size = Vector3(unit.wide, 1.0, DEEP_M) * 2.0 / size
					var shape := CollisionShape3D.new()
					shape.shape = box
					unit.add_child(shape)
					root.add_child(unit)
					unit.scale = Vector3.ONE * size
					unit.rotation.y = -across.angle()
					var at := way * out + across * side * (half - unit.wide - 0.06)
					unit.global_position = MIDDLE + Vector3(at.x, 0.0, at.y)
					unit.add_to_group("enemy")
					unit.set_meta("from", "%s from %.1f, %+.2f" % [kind, out, side * (half - unit.wide - 0.06)])
					units.append(unit)
		await physics_frame
		for i in roundi((ASIDE_S + 1.0) * rate):
			for unit in units:
				unit.walk(1.0 / rate)
			keeper._physics_process(1.0 / rate)
			if i >= ASIDE_S * rate:
				for unit in units:
					var off := unit.off()
					if (absf(off.dot(across)) < half + unit.wide or off.length() < WALL_M) and off.dot(way) < WALL_M + LANE_M + DEEP_M and not unit.has_meta("told"):
						unit.set_meta("told", true)
						caught.append("%s at %s" % [unit.get_meta("from"), Vector2(off.dot(way), off.dot(across)).snappedf(0.1)])
		for node: Node in [keeper] + walls + units:
			node.free()
	var _r26 := t.check("%d Hz: what stands in the door gets out past its frame and clear of the lane, all of it" % rate, caught.is_empty(), "%d of %d: %s" % [caught.size(), WIDE.size() * 16, ", ".join(caught.slice(0, 6))])


# Its arm points at the ball, as it turns to it, and is no reason to send it out of its own reach.
func _drill(rate: int) -> void:
	var clear := WALL_M * sin(DOOR_HALF) + DRILL_M * DRILL_SIZE
	var wrong: Array[String] = []
	var farthest := 0.0
	for way: Vector2 in [Vector2(0.0, -1.0), Vector2(-0.6, 0.8)]:
		var across := way.orthogonal()
		var keeper := _opened(way, rate)
		var units: Array[Ambler] = []
		for out: float in [WALL_M + 1.0, WALL_M + 4.0, WALL_M + 8.0]:
			for beside: float in [-2.0, 0.0, 2.0]:
				var unit := _ambler(way * out + across * beside, "drill_crew", 1.1 * DRILL_SIZE)
				var box := BoxShape3D.new()
				box.size = Vector3(DRILL_M * 2.0, 1.8, ARM_M + BACK_M)
				var holder: CollisionShape3D = unit.get_child(0)
				holder.shape = box
				holder.position.z = (ARM_M - BACK_M) * 0.5
				unit.scale = Vector3.ONE * DRILL_SIZE
				unit.set_meta("from", "%.1f, %+.1f" % [out, beside])
				units.append(unit)
		for i in roundi((ASIDE_S + 1.0) * rate):
			for unit in units:
				var off := unit.off()
				unit.rotation.y = atan2(-off.x, -off.y)
				unit.on = -off.normalized() if off.length() > KEEPS_M else Vector2.ZERO
				unit.amble(1.0 / rate)
			keeper._physics_process(1.0 / rate)
			if i < ASIDE_S * rate:
				continue
			for unit in units:
				var off := unit.off()
				farthest = maxf(farthest, off.length())
				if (absf(off.dot(across)) < clear or off.length() > REACHES_M) and not unit.has_meta("told"):
					unit.set_meta("told", true)
					wrong.append("from %s at %s, %.1f m" % [unit.get_meta("from"), Vector2(off.dot(way), off.dot(across)).snappedf(0.1), off.length()])
		for node: Node in [keeper] + units:
			node.free()
	var _r27 := t.check("%d Hz: a drill with its long arm leaves the lane and stays where it reaches the ball" % rate, wrong.is_empty(), "%.1f m off at most, %d of 18: %s" % [farthest, wrong.size(), "; ".join(wrong.slice(0, 6))])


func _spares(rate: int) -> void:
	var way := Vector2(0.0, -1.0)
	var moved: Array[String] = []
	for what: String in ["the ball is outside", "the gate is shut", "it winds up", "warden", "vault", "brindle_hand", "winch_drone", "another floor", "behind the back", "beside the lane", "far before the door"]:
		var keeper := _opened(way, rate)
		var unit := _ambler(way * (WALL_M + 4.0) + Vector2(1.0, 0.0))
		# The plant takes away what each is spared for.
		if not T.plant_active("--plant-spares-none"):
			match what:
				"the ball is outside":
					var hand: Hand = keeper.ball
					hand.at = Vector3(10, 0, 60)
				"the gate is shut":
					keeper.door = func(_at: Vector2) -> Dictionary: return {}
				"it winds up":
					unit.winds_up = true
				"another floor":
					unit.global_position.y = 20.0
				"behind the back":
					unit.global_position = MIDDLE + Vector3(1.0, 0.0, WALL_M + 4.0)
				"beside the lane":
					unit.global_position = MIDDLE + Vector3(11.0, 0.0, -WALL_M - 4.0)
				"far before the door":
					unit.global_position = MIDDLE + Vector3(1.0, 0.0, -WALL_M - 14.0)
				_:
					unit.kind = what
		var stood := unit.global_position
		for i in rate:
			keeper._physics_process(1.0 / rate)
		if unit.global_position != stood:
			moved.append(what)
		unit.free()
		keeper.free()
	var _r22 := t.check("%d Hz: whoever is not in the way, or must not be moved, is left alone there" % rate, moved.is_empty(), "moved: %s" % ", ".join(moved))


# The first guest has come to a stand in the door, just behind the wall, and the second is on its way in.
func _guest_stops(rate: int) -> void:
	var stuck: Array[String] = []
	var early: Array[String] = []
	var sent_off: Array[String] = []
	for way: Vector2 in [Vector2(0.0, -1.0), Vector2(1.0, 0.0), Vector2(-0.6, 0.8)]:
		for beside: float in [-1.5, 0.0, 1.5]:
			for ball_in_door: bool in [false, true]:
				var keeper := _opened(way, rate)
				var first := Stopper.new()
				var second := Runner.new()
				for unit: Runner in [first, second]:
					root.add_child(unit)
					unit.add_to_group("enemy")
				var stands := way * (WALL_M - 4.0) + way.orthogonal() * beside
				first.global_position = MIDDLE + Vector3(stands.x, 0.0, stands.y)
				second.global_position = MIDDLE + Vector3(way.x, 0.0, way.y) * (WALL_M + 3.0)
				if ball_in_door and not T.plant_active("--plant-sent-off"):
					var hand: Hand = keeper.ball
					hand.at = MIDDLE + Vector3(way.x, 0.0, way.y) * (WALL_M - 3.5)
				var told := false
				var went_in := false
				var too_soon := false
				for i in 3 * rate:
					keeper._physics_process(1.0 / rate)
					if T.plant_active("--plant-stops"):
						first.told = Vector3.INF
						second.told = Vector3.INF
					told = told or first.told.is_finite()
					first.run(10.0 / rate, way)
					second.run(10.0 / rate, way)
					var on := Vector2(first.global_position.x - MIDDLE.x, first.global_position.z - MIDDLE.z).dot(way) <= WALL_M - KeepOut.BY_DOOR_M
					went_in = second.global_position.distance_to(MIDDLE) < WALL_M
					too_soon = too_soon or (went_in and not on)
				var where := "%s %.1f" % [way, beside]
				if ball_in_door:
					if told:
						sent_off.append(where)
				elif Vector2(first.global_position.x - MIDDLE.x, first.global_position.z - MIDDLE.z).dot(way) > WALL_M - KeepOut.BY_DOOR_M:
					stuck.append(where)
				if not ball_in_door and (too_soon or not went_in):
					early.append(where + (" too soon" if too_soon else " never"))
				for node: Node in [first, second, keeper]:
					node.free()
	var _r23 := t.check("%d Hz: a guest that stops in the door is led on inside" % rate, stuck.is_empty(), ", ".join(stuck))
	var _r24 := t.check("%d Hz: and the next one goes in after it, not before" % rate, early.is_empty(), ", ".join(early))
	var _r25 := t.check("%d Hz: a guest at a ball in the door is left there" % rate, sent_off.is_empty(), ", ".join(sent_off))


func _kilns() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "beyond"
	root.add_child(game)
	await process_frame
	Harness.boot(game)
	await physics_frame
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await physics_frame
	var terrain: Terrain = game.world.terrain
	var heat: HeatWorks = game.world.heat_works
	var foot := Vector3(FOOT.x, terrain.height(FOOT.x, FOOT.z) + 1.5, FOOT.z)
	var keepers: Array = game.world.heat_works.get_children().filter(func(n: Node) -> bool: return n is KeepOut)
	var _r7 := t.check("the Kilns have three such places", keepers.size() == 1 and keepers[0].rows.size() == 3)
	var floors: Array[String] = []
	for r: Dictionary in game.world.heat_works.rows:
		if r.kind != "bottle":
			continue
		var low: Vector3 = r.frame * Vector3(0.0, r.size.y * -0.5, 0.0)
		for row: Dictionary in keepers[0].rows:
			if Vector2(row.at).distance_to(Vector2(low.x, low.z)) < 1.0 and row.y[0] < low.y - 1.0 and row.y[0] > low.y - 6.0 and row.y[1] > low.y + 8.0:
				floors.append(row.id)
		print("bottle %s stands at %.1f, the ground there %.1f" % [r.id, low.y, terrain.height(low.x, low.z)])
	var _r8 := t.check("each on the floor its bottle stands on", floors.size() == 3, str(floors))
	var places: Array = keepers[0].rows
	var doors: Array = places.map(func(row: Dictionary) -> bool: return not Dictionary(heat.door(row.at)).is_empty())
	var _r9 := t.check("the first bottle's gate is shut, the others' doors stand open", doors == [false, true, true], str(doors))
	if T.plant_active("--plant-follows"):
		keepers[0].setup([], game.player)
	game.player.set_frozen(false)
	var pack: Array[Node3D] = []
	var combat: Combat = game.combat
	for i in 4:
		pack.append(combat.spawn_enemy("chaser", foot + Vector3(-6.0 + 4.0 * i, 0.5, -24.0)))
	var near := await _stand(game, foot, pack, SECONDS)
	var _r10 := t.check("they do come for the ball", near < 22.0, "%.1f m" % near)
	var _r11 := t.check("the packs of the Kilns stay out of the foot of a bottle, with the ball in it", near > 12.5, "%.1f m" % near)
	if T.plant_active("--plant-follows"):
		game.free()
		return
	for unit in pack:
		if is_instance_valid(unit):
			unit.queue_free()
	await _in_at_the_door(game, foot, keepers[0])
	# The machines of the place itself, with nobody sent for the test. Slingers within 28 m scatter low and hit the wall.
	var hits: Array[String] = []
	var events: GameEvents = game.events
	var _r12 := events.player_blow.connect(func(blow: Dictionary) -> void: hits.append(blow.source))
	await _stand(game, foot + Vector3.UP * (70.0 if T.plant_active("--plant-safe") else 0.0), [], ALONE_S, TAU / LOOK_ROUND_S)
	var _r13 := t.check("machines outside reach whoever stays in there", not hits.is_empty(), str(hits))
	game.free()


# Four behind the wall, on the side away from the door.
func _in_at_the_door(game: Game, foot: Vector3, keeper: KeepOut) -> void:
	if T.plant_active("--plant-lost"):
		# Without any door they slide along the wall and some find it by luck. This leads them to where there is none.
		var real := keeper.door
		keeper.door = func(at: Vector2) -> Dictionary:
			var to: Dictionary = real.call(at)
			var way: Vector2 = to.get("way", Vector2.ZERO)
			return to if to.is_empty() else to.merged({"way": -way}, true)
	var pack: Array[Node3D] = []
	var combat: Combat = game.combat
	for i in 4:
		pack.append(combat.spawn_enemy("chaser", foot + Vector3(-6.0 + 4.0 * i, 0.5, 20.0)))
	# It digs its way under whoever stands still.
	var jaw: Node3D = combat.spawn_enemy("pit_jaw", foot + Vector3(-15.0, 0.5, 0.0))
	if T.plant_active("--plant-digs-in"):
		keeper.remove_from_group(PitJaw.KEEPS_OFF)
	var struck := [0]
	var count := func(_a: Variant = null, _b: Variant = null) -> void: struck[0] += 1
	var events: GameEvents = game.events
	var _r14 := events.player_blow.connect(count)
	var _r15 := events.near_miss.connect(count)
	var before := INF
	while not keeper.open("second bottle"):
		before = minf(before, await _stand(game, foot, pack, 0.5, TAU / LOOK_ROUND_S))
	struck[0] = 0
	_most_in = 0
	_looked = 0
	_straight = 0
	_ways = true
	var after := INF
	var waited := 0.0
	while waited < IN_AND_AT_THEM_S and struck[0] == 0:
		after = minf(after, await _stand(game, foot, pack, 0.5, TAU / LOOK_ROUND_S))
		waited += 0.5
	var _r16 := t.check("they wait outside until it opens", before > WALL_M + 0.5, "%.1f m" % before)
	var _r17 := t.check("behind the wall they come round and in at the door, and strike", after < WALL_M and struck[0] > 0, "%.1f m, %.1f s" % [after, waited])
	await _stand(game, foot, pack, 5.0)
	var _r18 := t.check("never more than two are in", _most_in <= 2, "%d" % _most_in)
	_ways = false
	var hz := Engine.physics_ticks_per_second
	var _r19 := t.check("nobody who stands or ambles shuts the ball in, not for one tick", _looked >= 5 * hz and _held == 0, "%d of %d ticks %s" % [_held, _looked, _stuck_by])
	var _r20 := t.check("the ball has a way out one and a half times as wide as it is, but for a moment", _longest <= PASSES_S * hz,
		"%.0f ms without one at most, %d with a straight one" % [1000.0 * _longest / hz, _straight])
	events.player_blow.disconnect(count)
	events.near_miss.disconnect(count)
	for unit: Node3D in pack + [jaw]:
		if is_instance_valid(unit):
			unit.queue_free()


# Holds the ball there, unhurt, and gives how near one of them came to it.
func _stand(game: Game, foot: Vector3, pack: Array[Node3D], seconds: float, turn := 0.0) -> float:
	var nearest := INF
	var player: PlayerBall = game.player
	var run: RunState = game.run
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if player.ball_position().distance_to(foot) > 1.5:
			player.reset_to(foot, Vector3.ZERO)
		game.run.hp = game.run.max_hp
		game.camera.yaw += turn / Engine.physics_ticks_per_second
		if i % Engine.physics_ticks_per_second == 0:
			run.advance(1.0)
		await physics_frame
		_look(foot)
		for unit in pack:
			if is_instance_valid(unit):
				nearest = minf(nearest, Vector2(unit.global_position.x - foot.x, unit.global_position.z - foot.z).length())
	return nearest


# The door of this bottle looks along -z.
func _look(foot: Vector3) -> void:
	var spots: Array[Vector3] = []
	var slow: Array[Vector3] = []
	for unit: Node3D in get_nodes_in_group("enemy"):
		var off := Vector3(unit.global_position.x - foot.x, 0.0, unit.global_position.z - foot.z)
		if off.length() < WALL_M + 8.0 and absf(unit.global_position.y - foot.y) < 8.0:
			spots.append(Vector3(off.x, float(unit.get("radius")), off.z))
			var runs: Vector3 = unit.get("velocity")
			if runs.length() < RUNS_PAST_MPS:
				slow.append(spots[-1])
	_most_in = maxi(_most_in, spots.filter(func(spot: Vector3) -> bool: return Vector2(spot.x, spot.z).length() < WALL_M).size())
	if not _ways:
		return
	if T.plant_active("--plant-shut-in") or T.plant_active("--plant-files-past"):
		for x: float in [-1.7, 1.7]:
			spots.append(Vector3(x, 1.0, -WALL_M))
			if T.plant_active("--plant-shut-in"):
				slow.append(spots[-1])
	_looked += 1
	_straight += int(_free(spots, Vector2.ZERO, Vector2(0.0, -WALL_M - 5.0), Tuning.RADIUS * 1.5))
	if _way_out(spots):
		_shut = 0
		return
	_shut += 1
	_longest = maxi(_longest, _shut)
	if not _way_out(slow):
		_held += 1
		_stuck_by = str(slow.map(func(spot: Vector3) -> Vector2: return Vector2(spot.x, spot.z).snappedf(0.1)))


# Whether something of that half width gets from `a` to `b` past all of them.
func _free(spots: Array[Vector3], a: Vector2, b: Vector2, half: float) -> bool:
	return spots.all(func(spot: Vector3) -> bool:
		var at := Vector2(spot.x, spot.z)
		return at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) > half + spot.y)


# Rolls something one and a half times as wide as the ball from the middle out at the door, round whoever stands about, on a grid.
# Only its first metres, off whoever is right at the ball, are as narrow as the ball itself.
func _way_out(spots: Array[Vector3]) -> bool:
	var half := Tuning.RADIUS * 1.5
	var open: Array[Vector2i] = []
	var seen := {}
	for x in range(-8, 9):
		for z in range(-8, 9):
			var to := Vector2(x, z) * GRID_M
			if to.length() < 4.0 and _stands(spots, to, half) and _free(_away_from(spots, to), Vector2.ZERO, to, Tuning.RADIUS):
				open.append(Vector2i(x, z))
				seen[Vector2i(x, z)] = true
	while not open.is_empty():
		var here: Vector2i = open.pop_back()
		if here.y * GRID_M < -WALL_M - 5.0:
			return true
		for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := here + step
			if not seen.has(next) and _stands(spots, Vector2(next) * GRID_M, half):
				seen[next] = true
				open.append(next)
	return false


# Whoever touches the ball stops it only where it rolls at them.
func _away_from(spots: Array[Vector3], to: Vector2) -> Array[Vector3]:
	return spots.filter(func(spot: Vector3) -> bool:
		var at := Vector2(spot.x, spot.z)
		return at.length() > Tuning.RADIUS + spot.y + 0.3 or at.dot(to) > 0.0)


# Inside the wall, in its door or outside on the door's side, and clear of everybody.
func _stands(spots: Array[Vector3], at: Vector2, half: float) -> bool:
	var room := at.length() < WALL_M - half
	var gate := absf(at.x) < WALL_M * sin(DOOR_HALF) - half and at.y < 0.0
	var outside := at.length() > WALL_M + 3.0 and at.y < 0.0
	return (room or gate or outside) and at.length() < WALL_M + 9.0 and _free(spots, at, at, half)
