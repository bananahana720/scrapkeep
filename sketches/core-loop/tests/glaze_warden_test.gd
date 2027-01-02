# smoke: timeout=300s
extends SceneTree

# PLANT --plant-any-heat -> [a ball of its own heat takes no plate]
# PLANT --plant-short-mark -> [every blow is marked at least a second ahead]
# PLANT --plant-slow-ball -> [no place in the yard is without a way out of all its dangers together]
# PLANT --plant-skates -> [a foot that stands does not slide]
# PLANT --plant-snaps -> [no joint jumps]
# PLANT --plant-no-out -> [every mark can be left in time]
# PLANT --plant-wheel-hurts-outside -> [past the ends of its lane the wheel throws and does not hurt]
# PLANT --plant-brakes -> [roll: it takes no speed from a ball, from any side], [cross: it takes no speed from a ball, from any side], [thrown: it takes no speed from a ball, from any side]
# PLANT --plant-untold -> [fan: it is told while it stands, under one id, to whoever is in it], [fan: the recorder of the runs calls its blow announced]

# The glazed Warden of the open yard (combat/warden_glaze.gd, glaze_phrase.gd): the same phrase for the same plates left, a
# second's warning and a way out for every blow, and only the other heat takes a plate. Then two robots fight it on the same
# seeds. Both roll as a ball does, see a mark a quarter of a second late and steer with 17 m/s2. One knows about the heat.

const T := preload("res://tests/support/t.gd")
const Warden := preload("res://src/combat/warden.gd")
const Glaze := preload("res://src/combat/warden_glaze.gd")
const Phrase := preload("res://src/combat/glaze_phrase.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const View := preload("res://src/presentation/glaze_view.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Works := preload("res://src/world/heat_works.gd")
const BotFairness := preload("res://tools/bot_fairness.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const RATES := [60, 90, 120]
const MIDDLE := Vector3(0, 0, 440)
const POOL := Vector3(-54, 0, 424)
const FIRE := Vector3(56, 0, 446)
const START := Vector3(0, 0, 486)
const YARD_M := 80.0
const SEES_S := 0.25
const STEERS := 17.0
const RUNS := 26.0
const LEAVES_MPS := 14.0
const SEEDS := [3, 11, 29, 47]
# A bone may turn so far in one picture of 1/90 s, and a foot that stands may move so far in it.
const TURNS_RAD := 0.30
# The steam shoots it up off bent legs: they are straight at once.
const SHOT_UP_RAD := 0.60
const SLIDES_M := 0.012
# The step of the overlap test, and how many ways a ball tries there.
const STEP_S := 1.0 / 30.0
const WAYS := 16
const LONGEST_S := 300.0
# How fast a ball comes that it throws, from how many sides, and how fast it falls.
const COMES_MPS := [10.0, 30.0, 45.0]
const SIDES := 8
const FALLS_MPS := [0.0, 12.0]
# So many marked blows break a ball with a full hull.
const HOLDS := roundi(1.0 / DamageRule.BIG_HIT_SHARE)


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func surface_moved() -> void:
		pass

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		var _size := out.resize(points.size())
		return out


class Holds:
	func hold(_body: Node3D) -> void:
		pass


class Ball extends Node3D:
	var at := Vector3(0, 1, 380)
	var state := {"velocity": Vector3.ZERO, "grounded": true}
	var exceptions := Holds.new()
	var kit: Object = null

	func ball_position() -> Vector3:
		return at

	func shown_position() -> Vector3:
		return at

	func add_external_accel(_by: Vector3) -> void:
		pass

	func set_velocity_now(velocity: Vector3, _cause := "") -> void:
		state.velocity = velocity

	func roll(delta: float) -> void:
		var v: Vector3 = state.velocity
		v.y -= 26.0 * delta
		at += v * delta
		if at.y <= 1.0:
			at.y = 1.0
			v.y = maxf(0.0, v.y)
		state.grounded = at.y <= 1.01
		var off := at - MIDDLE
		off.y = 0.0
		if off.length() > YARD_M:
			at -= off.normalized() * (off.length() - YARD_M)
			v -= off.normalized() * maxf(0.0, v.dot(off.normalized()))
		state.velocity = v


# A wheel that does not ask its mark.
class Loose extends Glaze:
	func _blow(w: Warden, id: String, once: int) -> void:
		if id != "roll" and id != "cross":
			super(w, id, once)
			return
		if _hurt == once:
			return
		_hurt = once
		struck[id] += 1
		var _landed: bool = w.deal_big_hit(Vector3.ZERO)


# One that sends the ball off at its own speed, however fast it came.
class Brakes extends Glaze:
	func _send(w: Warden, velocity: Vector3, cause: String) -> void:
		var ball: Ball = w.target
		ball.set_velocity_now(velocity, cause)


class Untold extends Glaze:
	func telegraphs(_warden: Warden, _ball: Vector3) -> Array[Dictionary]:
		return []


# What the recorder of the runs asks of a game. The marks hang elsewhere, so it has them from the Warden alone.
class Flow:
	func in_stage() -> bool:
		return true

	func state_name() -> String:
		return "stage"


class Run:
	var stage := 7

	func alive() -> bool:
		return true


class Hand:
	var ball: Ball
	var tuning := Tuning.new()

	func ball_position() -> Vector3:
		return ball.at

	func planar_velocity() -> Vector3:
		var v: Vector3 = ball.state.velocity
		return v.slide(Vector3.UP)


class Recorded extends Node:
	var flow := Flow.new()
	var run := Run.new()
	var player := Hand.new()


# One yard with everything in it.
class Yard:
	var world := Node3D.new()
	var ball := Ball.new()
	var works := Works.new()
	var warden := Warden.new()
	var fight := _new_fight()
	var hurts := 0
	var states: Array[StringName] = []

	func _init(root: Node) -> void:
		root.add_child(world)
		world.add_child(ball)
		world.add_child(works)
		works.set_physics_process(false)
		works.setup(ball, [{"kind": "fire", "at": [FIRE.x, 1, FIRE.z], "size": [20, 4, 56]}, {"kind": "pool", "at": [POOL.x, 0, POOL.z], "size": [18, 1, 44]}])
		var _a := works.thrown.connect(func(_at: Vector3, _heat: float, velocity: Vector3) -> void: ball.state.velocity = velocity)
		world.add_child(warden)
		warden.setup(ball, Flat.new(), world, func() -> bool: return true, 1.0, {"family": "glaze", "mounting": "yard", "harpoon_anchor": true,
			"mount_driver": fight, "heat_works": works, "stage": 6, "anchor": [START.x, 0, START.z], "park_landmark": true, "hp": 1400.0,
			"plating": 190.0, "yard": {"middle": [MIDDLE.x, MIDDLE.z], "gate": [14, 6, 540]}})
		warden.set_physics_process(false)
		var _b := warden.hit_player.connect(func(_amount: float, _shove: Vector3) -> void: hurts += 1)
		var _c := fight.phrase.began.connect(func(state: StringName) -> void: states.append(state))

	static func _new_fight() -> Glaze:
		if T.plant_active("--plant-wheel-hurts-outside"):
			return Loose.new()
		if T.plant_active("--plant-brakes"):
			return Brakes.new()
		return Untold.new() if T.plant_active("--plant-untold") else Glaze.new()

	func step(delta: float) -> void:
		ball.roll(delta)
		works.step(delta)
		if won():
			return
		warden._physics_process(delta)

	func won() -> bool:
		return fight.phrase.plates == 0

	func until(state: StringName, delta: float, after := 0.0) -> void:
		for i in ceili(120.0 / delta):
			if fight.phrase.state == state and fight.phrase.t >= after:
				return
			step(delta)

	func free_all() -> void:
		world.free()
		# They hold each other.
		fight.phrase = null
		fight = null


var _t := T.new("glaze_warden_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_phrases()
	for rate: int in RATES:
		_heat(rate)
	_choke()
	_quiet()
	_signs()
	_wheel()
	_keeps_speed()
	_steam_lifts()
	_told()
	_overlap()
	_body()
	_robots()
	quit(_t.verdict())


func _new_phrase(plates: int, ball: Vector3) -> Phrase:
	var phrase := Phrase.new()
	phrase.setup({"middle": MIDDLE, "pool": POOL, "at": START, "gate": Vector3(14, 0, 540), "gate_up": 6.0})
	phrase.plates = plates
	phrase.wake()
	phrase.step(0.0, ball)
	return phrase


func _phrases() -> void:
	for plates: int in [4, 3, 2, 1]:
		var told: Array[String] = []
		var shortest := INF
		var no_out: Array[String] = []
		for rate: int in RATES:
			var phrase := _new_phrase(plates, MIDDLE)
			var said: Array[String] = []
			var marks: Array[Dictionary] = []
			var _a := phrase.began.connect(func(state: StringName) -> void: said.append(String(state)))
			var _b := phrase.marked.connect(func(mark: Dictionary) -> void: marks.append(mark))
			for i in 70 * rate:
				phrase.step(1.0 / rate, Vector3(12, 1, 430))
			for mark in marks:
				var wait: float = mark.wait * (0.3 if T.plant_active("--plant-short-mark") else 1.0)
				shortest = minf(shortest, wait)
				var worst := _to_leave(mark) / LEAVES_MPS + SEES_S
				if worst > mark.wait * (0.5 if T.plant_active("--plant-no-out") else 1.0):
					no_out.append("%s %.2f of %.2f" % [mark.id, worst, mark.wait])
			told.append(" ".join(said.slice(0, 24)))
		var _ok1 := _t.check("%d plates left: the same phrase at 60, 90 and 120 Hz" % plates, told[0] == told[1] and told[1] == told[2], told[0])
		var _ok2 := _t.check("%d plates left: every blow is marked at least a second ahead" % plates, shortest >= 0.999, "%.2f s" % shortest)
		var _ok3 := _t.check("%d plates left: every mark can be left in time from any place in it" % plates, no_out.is_empty(), ", ".join(no_out))


# The most metres any ball inside a mark has to go to be out of it, body and all.
func _to_leave(mark: Dictionary) -> float:
	match mark.shape:
		"lane":
			return float(mark.half) + 1.0
		"ring":
			return float(mark.reach) + 1.0
	var worst := 0.0
	for i in range(1, 60):
		for k in range(-20, 21):
			var out: float = mark.reach * i / 60.0
			var turn: float = mark.half * k / 20.0
			var to_edge: float = out * sin(minf(PI * 0.5, float(mark.half) - absf(turn)))
			worst = maxf(worst, minf(to_edge, mark.reach - out))
	return worst + 1.0


# Rams it from the side in a state, glowing or not, and says how many plates that took and how fast the ball left.
func _ram(rate: int, state: StringName, glowing: bool, after := 0.3) -> Dictionary:
	var yard := Yard.new(root)
	var delta := 1.0 / rate
	yard.ball.at = Vector3(-60, 1, 480)
	yard.step(delta)
	yard.fight.phrase.wake()
	yard.until(state, delta, after)
	var place := yard.fight.phrase.place()
	var side := Vector3(cos(place.yaw), 0, -sin(place.yaw))
	yard.ball.at = place.at + side * 9.0 + Vector3.UP
	yard.ball.state.velocity = -side * 20.0
	yard.works.glow.value = 1.0 if glowing or T.plant_active("--plant-any-heat") and state == &"look" else 0.0
	for i in roundi(0.6 * rate):
		yard.step(delta)
	var flat: Vector3 = yard.ball.state.velocity * Vector3(1, 0, 1)
	var out := {"plates": yard.fight.phrase.plates, "speed": flat.length(), "wrong": yard.fight.wrong_hits, "hp": yard.warden.hp, "left": yard.warden.chunks_left()}
	yard.free_all()
	return out


func _heat(rate: int) -> void:
	var cold_on_hot := _ram(rate, &"open", false)
	var _ok4 := _t.check("%d Hz: hot, a cold ball takes a plate" % rate, cold_on_hot.plates == 3 and cold_on_hot.left == 3 and absf(cold_on_hot.hp - 1050.0) < 1.0, str(cold_on_hot))
	var hot_on_hot := _ram(rate, &"open", true)
	var _ok5 := _t.check("%d Hz: hot, a ball of its own heat takes no plate" % rate, hot_on_hot.plates == 4 and hot_on_hot.wrong == 1, str(hot_on_hot))
	var _ok6 := _t.check("%d Hz: and slides on with its speed" % rate, hot_on_hot.speed > 19.0, "%.1f m/s" % hot_on_hot.speed)
	var hot_on_cold := _ram(rate, &"look", true)
	var _ok7 := _t.check("%d Hz: cold, a glowing ball takes a plate" % rate, hot_on_cold.plates == 3, str(hot_on_cold))
	var cold_on_cold := _ram(rate, &"look", false)
	var _ok8 := _t.check("%d Hz: cold, a ball of its own heat takes no plate" % rate, cold_on_cold.plates == 4 and cold_on_cold.wrong == 1, str(cold_on_cold))


func _choke() -> void:
	var yard := Yard.new(root)
	yard.fight.phrase.wake()
	yard.until(&"open", 1.0 / Engine.physics_ticks_per_second)
	var _shut := _t.check("the flue is shut to shots while it does not breathe", yard.warden.weak_points().is_empty())
	yard.free_all()
	var slowest := 0.0
	var told: Array[String] = []
	for weapon: String in Weapons.ALL:
		yard = Yard.new(root)
		yard.fight.phrase.wake()
		yard.until(&"breath", 1.0 / Engine.physics_ticks_per_second, 0.2)
		var parts: Array = yard.warden.weak_points()
		var at := yard.fight.flue_at()
		var from := at + Vector3(4.0, -4.0, -30.0)
		# A shot at the flue. What ends on the ground ends short of it, two metres to its side and under it.
		var to := at + Vector3(2.0, -at.y, 1.0) if weapon in Glaze.GROUND_WEAPONS else at
		yard.fight.on_shot(weapon, from, at + Vector3(9.0, 0.0, 0.0))
		var shots := 0
		while yard.fight.choked == 0 and shots < 20:
			shots += 1
			yard.fight.on_shot(weapon, from, to)
		var held: Dictionary = Weapons.HOLD_AUTO.get(weapon, {})
		var rate: float = held.get("rate", Weapons.BASE[weapon].rate)
		slowest = maxf(slowest, (shots - 1) / rate)
		told.append("%s %d" % [weapon, shots])
		if parts.size() != 1 or yard.fight.phrase.state != &"backfire" or yard.fight.threats() != 0:
			slowest = INF
		yard.free_all()
	var _all := _t.check("every weapon sends the breath back within a second of its own fire, and the fan's mark goes", slowest < 1.0, "%.2f s, shots: %s" % [slowest, ", ".join(told)])


# The quiet that a shot has earned is as long when it is hit in it. The second hit after a roll is paid for by the tail.
func _quiet() -> void:
	var delta := 1.0 / Engine.physics_ticks_per_second
	var lasts: Array[float] = []
	for hits: bool in [false, true]:
		var phrase := _new_phrase(4, MIDDLE)
		while phrase.state != &"breath":
			phrase.step(delta, MIDDLE)
		var _shut := phrase.choke()
		var s := 0.0
		while phrase.marks.is_empty():
			if hits and phrase.state == &"open" and phrase.paid == 0:
				phrase.lose_plate()
				phrase.hit_again()
			phrase.step(delta, MIDDLE)
			s += delta
		lasts.append(s)
	var _quiet_kept := _t.check("a hit does not cut short the quiet that a shot has earned", absf(lasts[0] - lasts[1]) < 0.02 and lasts[0] > 7.0, "%.2f and %.2f s without a mark" % lasts)
	var stays := _greedy(true)
	var leaves := _greedy(false)
	var _paid := _t.check("after a hit the tail comes round on whoever stays, and misses who leaves", stays.tail == 1 and leaves.tail == 0 and stays.warned > 0.99 and leaves.plates == 3, "%s, %s" % [stays, leaves])


func _greedy(stays: bool) -> Dictionary:
	var yard := Yard.new(root)
	var delta := 1.0 / Engine.physics_ticks_per_second
	yard.step(delta)
	yard.fight.phrase.wake()
	yard.until(&"look", delta, 0.3)
	var place := yard.fight.phrase.place()
	var side := Vector3(cos(place.yaw), 0, -sin(place.yaw))
	yard.ball.at = place.at + side * 9.0 + Vector3.UP
	yard.ball.state.velocity = -side * 20.0
	yard.works.glow.value = 1.0
	var warned := 0.0
	for i in roundi(3.4 / delta):
		if stays and yard.fight.phrase.plates == 3:
			yard.ball.at = place.at + side * 6.0 + Vector3.UP
			yard.ball.state.velocity = Vector3.ZERO
		for mark in yard.fight.phrase.marks:
			if mark.id == "tail":
				warned = mark.wait
		yard.step(delta)
	var out := {"tail": yard.fight.struck.tail, "warned": snappedf(warned, 0.01), "plates": yard.fight.phrase.plates}
	yard.free_all()
	return out


func _signs() -> void:
	var delta := 1.0 / Engine.physics_ticks_per_second
	var moved: Array[String] = []
	for plates: int in [4, 2, 1]:
		var phrase := _new_phrase(plates, MIDDLE)
		var ways := {}
		for i in roundi(40.0 / delta):
			phrase.step(delta, MIDDLE + Vector3(40.0 * sin(i * delta * 3.0), 1.0, 0.0))
			if phrase.state in [&"turn", &"breath", &"fan"]:
				var way := phrase.fan_way()
				if ways.has("way") and way.distance_to(ways.way) > 0.001:
					moved.append("%d plates, %s" % [plates, phrase.state])
				ways["way"] = way
			else:
				ways.clear()
	var _locked := _t.check("the side of the fan stays what it was before the breath began", moved.is_empty(), ", ".join(moved))
	var yard := Yard.new(root)
	var said := []
	var _c := yard.fight.rang.connect(func(glows: bool, why: bool) -> void: said.append([glows, why]))
	yard.fight.phrase.wake()
	yard.until(&"open", delta, 0.3)
	yard.works.glow.value = 1.0
	yard.ball.at = yard.fight.phrase.place().at + Vector3(9, 1, 0)
	yard.ball.state.velocity = Vector3(-20, 0, 0)
	for i in roundi(0.5 / delta):
		yard.step(delta)
	var _words := _t.check("the first hit of its own heat shows the sign and the goal line says why", said == [[true, true]] and "slides off" in yard.warden.guard_words and yard.warden.goal.call(yard.ball.at) != null, "%s, %s" % [said, yard.warden.guard_words])
	yard.until(&"breath", delta, 0.3)
	var next: Dictionary = yard.fight.coming_blow()
	var _next := _t.check("its next blow says where it comes from and how near it is", next.has("at") and next.share > 0.3 and next.share < 0.95, str(next))
	yard.free_all()


# The wheel reaches past both ends of a lane. A ball rests along each roll: in the lane, just past its ends, and in the lane
# while its mark is not on.
func _wheel() -> void:
	var outside: Array[String] = []
	var inside: Array[String] = []
	var early: Array[String] = []
	for id: String in ["roll", "cross"]:
		var plates := 4 if id == "roll" else 2
		for past: float in [-2.5, 2.5]:
			var end := _run_at(id, plates, past, true)
			if end != Vector2i(1, 0):
				outside.append("%s %+.1f: %s" % [id, past, end])
		var in_it := _run_at(id, plates, 0.0, true)
		if in_it != Vector2i(1, 1):
			inside.append("%s: %s" % [id, in_it])
		var unlit := _run_at(id, plates, 0.0, false)
		if unlit != Vector2i(1, 0):
			early.append("%s: %s" % [id, unlit])
	var _past := _t.check("past the ends of its lane the wheel throws and does not hurt", outside.is_empty(), "(thrown, hurts) %s" % ", ".join(outside))
	var _in := _t.check("in its lane it throws and hurts once", inside.is_empty(), "(thrown, hurts) %s" % ", ".join(inside))
	var _early := _t.check("while its mark is not on it only throws", early.is_empty(), "(thrown, hurts) %s" % ", ".join(early))


# Whether the wheel threw a ball that rested there (1 or 0), and how often it hurt. `past` is in metres behind the start when
# under 0, beyond the end when over, and half way along when 0.
func _run_at(id: String, plates: int, past: float, lit: bool) -> Vector2i:
	var yard := Yard.new(root)
	var delta := 1.0 / Engine.physics_ticks_per_second
	yard.ball.at = MIDDLE + Vector3(40, 1, 0)
	yard.step(delta)
	yard.fight.phrase.wake()
	yard.fight.phrase.plates = plates
	yard.until(StringName(id), delta)
	var thrown := 0
	var before := yard.hurts
	for mark: Dictionary in yard.fight.phrase.marks:
		if mark.id != id:
			continue
		var from: Vector3 = mark.from
		var way: Vector3 = mark.dir
		var reach: float = mark.reach
		var along := reach * 0.5 if past == 0.0 else (past if past < 0.0 else reach + past)
		yard.ball.at = from + way * along + Vector3.UP
		yard.ball.state.velocity = Vector3.ZERO
		if not lit:
			mark.on = false
			mark.left = 1000.0
			mark.wait = 1000.0
		while yard.fight.phrase.state == StringName(id):
			yard.step(delta)
			var v: Vector3 = yard.ball.state.velocity
			if Vector2(v.x, v.z).length() > Phrase.ROLL_MPS * 0.8:
				thrown = 1
		break
	var out := Vector2i(thrown, yard.hurts - before)
	yard.free_all()
	return out


# It turns a ball and may add to its speed, and takes none: the wheel in both its rolls, its flank and the steam.
func _keeps_speed() -> void:
	var delta := 1.0 / Engine.physics_ticks_per_second
	for state: StringName in [&"roll", &"cross", &"open", &"thrown"]:
		var yard := Yard.new(root)
		yard.ball.at = MIDDLE + Vector3(40, 1, 0)
		yard.step(delta)
		var phrase := yard.fight.phrase
		phrase.wake()
		phrase.plates = {&"roll": 4, &"cross": 2, &"open": 4, &"thrown": 1}[state]
		yard.until(&"soak" if state == &"thrown" else state, delta, 0.5)
		# Its own heat, so that the flank takes no plate.
		yard.works.glow.value = 1.0
		var slower: Array[String] = []
		var turned := 0
		for comes: float in COMES_MPS:
			for falls: float in FALLS_MPS:
				for side in SIDES:
					var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * side / SIDES)
					var before := dir * comes + Vector3.DOWN * falls
					yard.ball.state.velocity = before
					if state == &"thrown":
						# Once more the last moment before the steam, with the ball in the pool, off the body.
						phrase.state = &"soak"
						phrase.from = POOL
						phrase.long = Phrase.LONG[&"soak"]
						phrase.t = phrase.long - delta * 0.5
						yard.ball.at = POOL - dir * 11.0 + Vector3.UP
					else:
						yard.ball.at = _against(yard.fight, dir)
					yard.warden._physics_process(delta)
					var after: Vector3 = yard.ball.state.velocity
					turned += int(not after.is_equal_approx(before))
					if after.slide(Vector3.UP).length() < comes - 0.01 or absf(after.y) < falls - 0.01:
						slower.append("%s to %s" % [before.round(), after.round()])
		yard.free_all()
		var _meets := _t.check("%s: it does throw the ball" % state, turned * 2 >= COMES_MPS.size() * FALLS_MPS.size() * SIDES, "%d of %d" % [turned, COMES_MPS.size() * FALLS_MPS.size() * SIDES])
		var _kept := _t.check("%s: it takes no speed from a ball, from any side" % state, slower.is_empty(), "%d slower: %s" % [slower.size(), ", ".join(slower.slice(0, 4))])


# The steam throws a ball up that rolls into the body at that very moment too, whether it was falling or not.
func _steam_lifts() -> void:
	var delta := 1.0 / Engine.physics_ticks_per_second
	var left: Array[String] = []
	var up := 0
	for rises: float in [0.0, -0.2, -3.0]:
		var yard := Yard.new(root)
		yard.ball.at = MIDDLE + Vector3(40, 1, 0)
		yard.step(delta)
		var phrase := yard.fight.phrase
		phrase.wake()
		phrase.plates = 1
		yard.until(&"soak", delta, 0.5)
		phrase.t = phrase.long - delta * 0.5
		yard.ball.at = _against(yard.fight, Vector3.LEFT)
		yard.ball.state.velocity = Vector3(-10.0, rises, 0.0)
		yard.warden._physics_process(delta)
		var after: Vector3 = yard.ball.state.velocity
		up += int(phrase.state == &"thrown" and after.y > Glaze.STEAM_UP - 0.01)
		left.append("%.1f to %.2f" % [rises, after.y])
		yard.free_all()
	var _lifts := _t.check("thrown: a ball that touches the body goes up with the steam, in the same step", up == 3, "m/s up: %s" % ", ".join(left))


# Where a ball that comes along `dir` is when it touches the body.
func _against(fight: Glaze, dir: Vector3) -> Vector3:
	var at: Vector3 = fight.phrase.place().at - dir * 14.0 + Vector3.UP
	while fight.nearest(at).distance_to(at) > 0.7:
		at += dir * 0.1
	return at


# Every mark is told to the recorder of the runs for as long as it stands, and its blow counts as announced.
func _told() -> void:
	for id: String in ["fan", "roll", "cross", "tail", "land"]:
		var yard := Yard.new(root)
		var delta := 1.0 / Engine.physics_ticks_per_second
		var game := Recorded.new()
		root.add_child(game)
		game.player.ball = yard.ball
		var fair := BotFairness.new()
		fair.setup(game, Callable())
		var _hears := yard.warden.hit_player.connect(func(_amount: float, _shove: Vector3) -> void: fair.hit(yard.warden.kind, 10.0))
		var phrase := yard.fight.phrase
		yard.ball.at = MIDDLE + Vector3(-20, 1, 60)
		yard.step(delta)
		phrase.wake()
		phrase.plates = {"fan": 4, "roll": 4, "cross": 2, "tail": 4, "land": 1}[id]
		var mark := {}
		for i in roundi(60.0 / delta):
			if not mark.is_empty():
				break
			if id == "tail" and phrase.state == &"look" and phrase.paid == 0:
				phrase.hit_again()
			fair.tick(delta)
			yard.step(delta)
			for row in phrase.marks:
				if row.id == id:
					mark = row
		var _none := fair.take_told()
		yard.hurts = 0
		var in_it := _inside(mark)
		var ids := {}
		var wrong := 0
		var looks := 0
		while phrase.marks.has(mark):
			var at := phrase.marks.find(mark)
			var near: Array = yard.fight.call(&"telegraphs", yard.warden, in_it)
			var far: Array = yard.fight.call(&"telegraphs", yard.warden, in_it + Vector3(300, 0, 0))
			looks += 1
			if near.size() != phrase.marks.size() or far.size() != near.size() or not near[at].covers or far[at].covers:
				wrong += 1
			else:
				ids[near[at].id] = true
			yard.ball.at = in_it
			yard.ball.state.velocity = Vector3.ZERO
			fair.tick(delta)
			yard.warden._physics_process(delta)
		var told := fair.take_told()
		var gone: Array = yard.fight.call(&"telegraphs", yard.warden, in_it)
		var _stands := _t.check("%s: it is told while it stands, under one id, to whoever is in it" % id, looks > 60 and wrong == 0 and ids.size() == 1, "%d of %d looks wrong, %d ids" % [wrong, looks, ids.size()])
		var _spent := _t.check("%s: once spent it is told no more" % id, gone.size() == phrase.marks.size() and not gone.any(func(row: Dictionary) -> bool: return ids.has(row.id)))
		var _counts := _t.check("%s: the recorder of the runs calls its blow announced" % id, yard.hurts == 1 and told == ["telegraphed"], "%d blows, %s" % [yard.hurts, told])
		game.free()
		yard.free_all()


# A place well inside a mark, beside the body and not in it.
func _inside(mark: Dictionary) -> Vector3:
	var from: Vector3 = mark.from
	var way: Vector3 = mark.dir
	var reach: float = mark.reach
	return from + (way * reach * 0.5 if mark.shape != "ring" else Vector3(reach * 0.7, 0, 0)) + Vector3.UP


# --- all dangers at once --------------------------------------------------------------------------

# From every place of the yard, standing or rolling, at every moment a mark is laid down: a ball that begins to steer after
# SEES_S has a way that nothing touches until the mark is spent, whatever else comes in that time.
func _overlap() -> void:
	var stuck: Array[String] = []
	var asked := 0
	for plates: int in [4, 3, 2, 1]:
		for start: Vector3 in _places():
			for speed: Vector3 in [Vector3.ZERO, Vector3(LEAVES_MPS, 0, 0), Vector3(-LEAVES_MPS, 0, 0), Vector3(0, 0, LEAVES_MPS), Vector3(0, 0, -LEAVES_MPS)]:
				if speed != Vector3.ZERO and int(absf(start.x) + absf(start.z)) % 2 == 1:
					continue
				var phrase := _new_phrase(plates, start)
				var laid := [0]
				var _heard := phrase.marked.connect(func(_mark: Dictionary) -> void: laid[0] += 1)
				var seen := 0
				while seen < 5:
					var before: int = laid[0]
					phrase.step(STEP_S, start)
					if phrase.state == &"look" and phrase.t < 0.2 and phrase.paid == 0:
						phrase.hit_again()
					if laid[0] == before:
						continue
					seen += 1
					# Nobody stands where something runs already: its own mark was asked about before.
					if phrase.marks.any(func(mark: Dictionary) -> bool: return mark.on and Phrase.within(mark, start, 1.0)):
						continue
					asked += 1
					if not _gets_away(phrase, start, speed):
						stuck.append("%d plates, %s from %s at %s" % [plates, phrase.marks[-1].id, start.round(), speed])
	var _free := _t.check("no place in the yard is without a way out of all its dangers together", stuck.is_empty(), "%d of %d: %s" % [stuck.size(), asked, ", ".join(stuck.slice(0, 5))])


func _places() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for x in range(-72, 73, 18):
		for z in range(-72, 73, 18):
			if Vector2(x, z).length() < YARD_M - 2.0:
				out.append(MIDDLE + Vector3(x, 0, z))
	# And near to where it stands.
	for k in 6:
		out.append(START + Vector3(7.0, 0, 0).rotated(Vector3.UP, TAU * k / 6.0))
		out.append(2.0 * MIDDLE - START + Vector3(7.0, 0, 0).rotated(Vector3.UP, TAU * k / 6.0))
	return out


func _gets_away(from: Phrase, start: Vector3, speed: Vector3) -> bool:
	var length := 0.0
	for mark in from.marks:
		length = maxf(length, float(mark.left) + float(mark.live))
	for way in range(-1, WAYS):
		var phrase := _copy_of(from)
		var at := start
		var v := speed
		var s := 0.0
		var hit := false
		var sees := 1.6 if T.plant_active("--plant-slow-ball") else SEES_S
		while s < length and not hit:
			if s >= sees:
				var wish := Vector3.ZERO if way < 0 else Vector3(RUNS, 0, 0).rotated(Vector3.UP, TAU * way / WAYS)
				v += (wish - v).limit_length(STEERS * STEP_S)
			at += v * STEP_S
			var off := at - MIDDLE
			if off.length() > YARD_M:
				at -= off.normalized() * (off.length() - YARD_M)
			var before := phrase.marks.duplicate()
			phrase.step(STEP_S, at)
			s += STEP_S
			hit = _is_hit(before, phrase, at)
		if not hit:
			return true
	return false


# Fire and rings where they are, the wheel where it is by now.
func _is_hit(marks: Array[Dictionary], phrase: Phrase, at: Vector3) -> bool:
	for mark in marks:
		if not mark.on:
			continue
		if mark.shape != "lane":
			if Phrase.within(mark, at, 1.0):
				return true
		elif phrase.curled():
			var off: Vector3 = at - phrase.place().at
			var way: Vector3 = mark.dir
			if absf(off.dot(way)) < Glaze.WHEEL_M + 1.0 and absf(off.dot(way.cross(Vector3.UP))) < Glaze.WHEEL_HALF_M + 1.0:
				return true
	return false


static func _copy_of(phrase: Phrase) -> Phrase:
	var out := Phrase.new()
	for row in phrase.get_property_list():
		if row.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and row.name != "marks":
			out.set(row.name, phrase.get(row.name))
	for mark in phrase.marks:
		out.marks.append(mark.duplicate())
	return out


# --- its body -------------------------------------------------------------------------------------

# Every part of the phrase with every number of plates, as drawn: where it stands its feet hold, and no joint jumps.
func _body() -> void:
	var delta := 1.0 / Engine.physics_ticks_per_second
	var slid := {}
	var turned := {}
	var yard := Node3D.new()
	root.add_child(yard)
	for plates: int in [4, 2, 1, 0]:
		var phrase := _new_phrase(maxi(1, plates), MIDDLE)
		var view := View.new()
		yard.add_child(view)
		view.set_process(false)
		view.setup(phrase, func(_x: float, _z: float) -> float: return 0.0)
		if plates == 0:
			phrase.lose_plate()
		var last: Dictionary[StringName, Transform3D] = {}
		var was := Transform3D.IDENTITY
		var before := phrase.state
		for i in roundi(45.0 / delta):
			phrase.step(delta, MIDDLE + Vector3(30.0 * sin(i * delta), 1.0, -30.0))
			view.ball = MIDDLE + Vector3(30.0 * sin(i * delta), 1.0, -30.0)
			view.show_now(delta, 0.0)
			if i % 40 == 7 and T.plant_active("--plant-snaps"):
				view.body.pose.shown[&"Head"] *= Transform3D(Basis(Vector3.UP, 0.6), Vector3.ZERO)
			var rolls := phrase.state in [&"roll", &"swerve", &"cross", &"run", &"home"] or before in [&"roll", &"swerve", &"cross", &"run", &"home"]
			for bone: StringName in view.body.pose.shown:
				var up := view.body.skeleton.get_bone_parent(view.body.skeleton.find_bone(bone))
				if up < 0 or last.is_empty():
					continue
				var parent := StringName(view.body.skeleton.get_bone_name(up))
				var here := (view.body.pose.shown[parent].affine_inverse() * view.body.pose.shown[bone]).basis.get_rotation_quaternion()
				var there := (last[parent].affine_inverse() * last[bone]).basis.get_rotation_quaternion()
				_worst(turned, "%s %.1f, %s" % [phrase.state, phrase.t, bone], here.angle_to(there), SHOT_UP_RAD if phrase.state == &"thrown" and phrase.t < 0.06 else TURNS_RAD)
			if not last.is_empty() and not rolls and view.stands():
				for foot: StringName in View.GlazePose.FEET:
					var moved := (view.global_transform * view.body.pose.shown[foot].origin - was * last[foot].origin).slide(Vector3.UP).length()
					if T.plant_active("--plant-skates"):
						moved += 0.02
					_worst(slid, "%s, %s" % [phrase.state, foot], moved, SLIDES_M)
			last = view.body.pose.shown.duplicate()
			was = view.global_transform
			before = phrase.state
		view.free()
	yard.free()
	var _still := _t.check("a foot that stands does not slide", slid.is_empty(), "metres in one picture %s" % slid)
	var _smooth := _t.check("no joint jumps", turned.is_empty(), "radians in one picture %s" % turned)


# Keeps the most of what is over its limit.
static func _worst(of: Dictionary, what: String, much: float, most: float) -> void:
	if much > most:
		of[what] = maxf(snappedf(much, 0.001), of.get(what, 0.0))


# --- the robots -----------------------------------------------------------------------------------

func _robots() -> void:
	var knows := {"hurts": 0, "wins": 0, "s": 0.0, "breaks": 0}
	var rams := {"hurts": 0, "wins": 0, "s": 0.0, "breaks": 0}
	for chance: int in SEEDS:
		for who: Dictionary in [knows, rams]:
			var got := _fight(chance, is_same(who, knows))
			who.hurts += got.hurts
			who.wins += 1 if got.won else 0
			who.s += got.s
			who.breaks += 1 if got.hurts >= HOLDS else 0
			print("[robot] seed %d %s: %s in %.0f s, hit %d times %s" % [chance, "knows" if is_same(who, knows) else "rams", "won" if got.won else "not won", got.s, got.hurts, got.by])
	var _ok13 := _t.check("who plays with the heat wins every time", knows.wins == SEEDS.size(), str(knows))
	var _ok14 := _t.check("and needs between 40 and 130 s", knows.s / SEEDS.size() > 40.0 and knows.s / SEEDS.size() < 130.0, "%.0f s" % (knows.s / SEEDS.size()))
	var _apart := _t.check("who knows nothing of it is hit at least three times as often", rams.hurts >= 3 * maxi(1, knows.hurts), "%d against %d" % [rams.hurts, knows.hurts])
	var _breaks := _t.check("and has more than a full hull taken off in most fights, who knows in none", rams.breaks * 2 > SEEDS.size() and knows.breaks == 0, "%d and %d of %d" % [rams.breaks, knows.breaks, SEEDS.size()])


func _fight(chance: int, knows: bool) -> Dictionary:
	var yard := Yard.new(root)
	var luck := RandomNumberGenerator.new()
	luck.seed = chance
	yard.ball.at = MIDDLE + Vector3(luck.randf_range(-40, 40), 1, luck.randf_range(-60, -30))
	var delta := 1.0 / Engine.physics_ticks_per_second
	var s := 0.0
	var seen: Array[Dictionary] = []
	while s < LONGEST_S and not yard.won():
		s += delta
		seen = yard.fight.phrase.marks.filter(func(mark: Dictionary) -> bool: return mark.wait - mark.left >= SEES_S)
		var goal: Vector3 = _wants(yard, seen) if knows else yard.fight.phrase.place().at
		var v: Vector3 = yard.ball.state.velocity
		if yard.ball.state.grounded:
			var want := (goal - yard.ball.at) * Vector3(1, 0, 1)
			var wish := want.normalized() * minf(RUNS, want.length() * 2.5 + 4.0)
			var change := ((wish - v) * Vector3(1, 0, 1)).limit_length(STEERS * delta)
			yard.ball.state.velocity = v + change
		yard.step(delta)
	var out := {"won": yard.won(), "s": s, "hurts": yard.hurts, "by": yard.fight.struck.duplicate()}
	yard.free_all()
	return out


# Out of what is marked first, then to the heat it needs, then at the body.
func _wants(yard: Yard, seen: Array[Dictionary]) -> Vector3:
	var at := yard.ball.at
	for mark in seen:
		var out := _way_out(mark, at)
		if out != Vector3.INF:
			return out
	var phrase := yard.fight.phrase
	var place: Vector3 = phrase.place().at
	var takes := yard.fight.shot_takes()
	if takes == &"right":
		if phrase.paid > 0:
			return POOL if phrase.is_hot() else MIDDLE + (at - place).normalized() * 40.0
		return _round(seen, at, place)
	var next_hot := phrase.is_hot() and not phrase.state in [&"open", &"cool"]
	if phrase.state in [&"warm", &"look", &"snap"] and not yard.fight.glows():
		next_hot = true
	if next_hot:
		return POOL + Vector3(12, 0, 0) if not yard.fight.glows() else POOL
	return FIRE if yard.works.glow.value < 0.8 else MIDDLE + (FIRE - MIDDLE) * 0.6


# Straight at it unless the way leads through a mark.
func _round(seen: Array[Dictionary], at: Vector3, place: Vector3) -> Vector3:
	for mark in seen:
		if mark.id == "tail" or _way_out(mark, at.lerp(place, 0.35)) != Vector3.INF:
			return at + (at - place).normalized() * 6.0
	return place


func _way_out(mark: Dictionary, at: Vector3) -> Vector3:
	var ahead: Vector3 = mark.dir
	var off: Vector3 = (at - mark.from) * Vector3(1, 0, 1)
	match mark.shape:
		"ring":
			if off.length() > mark.reach + 2.5:
				return Vector3.INF
			return mark.from + (off.normalized() if off.length() > 0.5 else Vector3.RIGHT) * (mark.reach + 8.0)
		"lane":
			var side: Vector3 = ahead.cross(Vector3.UP)
			var along := off.dot(ahead)
			if along < -4.0 or along > mark.reach + 5.0 or absf(off.dot(side)) > mark.half + 2.5:
				return Vector3.INF
			return at + side * (12.0 if off.dot(side) >= 0.0 else -12.0)
	var turn := ahead.signed_angle_to(off, Vector3.UP)
	if off.length() > mark.reach + 2.5 or (absf(turn) > mark.half and off.length() * sin(minf(PI * 0.5, absf(turn) - mark.half)) > 3.0):
		return Vector3.INF
	var edge: Vector3 = ahead.rotated(Vector3.UP, mark.half * (1.0 if turn >= 0.0 else -1.0))
	var over: Vector3 = edge.cross(Vector3.UP) * (-1.0 if turn >= 0.0 else 1.0)
	return mark.from + edge * maxf(6.0, off.dot(edge)) + over * 9.0
