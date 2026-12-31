# smoke: timeout=300s
extends SceneTree

# PLANT --plant-any-heat -> [a ball of its own heat takes no plate]
# PLANT --plant-short-mark -> [every blow is marked at least a second ahead]
# PLANT --plant-skates -> [a foot that stands does not slide]
# PLANT --plant-snaps -> [no joint jumps]
# PLANT --plant-no-out -> [every mark can be left in time]

# The glazed Warden of the open yard (combat/warden_glaze.gd, glaze_phrase.gd): the same phrase for the same plates left, a
# second's warning and a way out for every blow, and only the other heat takes a plate. Then two robots fight it on the same
# seeds. Both roll as a ball does, see a mark a quarter of a second late and steer with 17 m/s2. One knows about the heat.

const T := preload("res://tests/support/t.gd")
const Warden := preload("res://src/combat/warden.gd")
const Glaze := preload("res://src/combat/warden_glaze.gd")
const Phrase := preload("res://src/combat/glaze_phrase.gd")
const View := preload("res://src/presentation/glaze_view.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Works := preload("res://src/world/heat_works.gd")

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
const LONGEST_S := 300.0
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


# One yard with everything in it.
class Yard:
	var world := Node3D.new()
	var ball := Ball.new()
	var works := Works.new()
	var warden := Warden.new()
	var fight := Glaze.new()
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
	var _ok9 := _t.check("the flue is shut to shots while it does not breathe", yard.warden.weak_points().is_empty())
	yard.until(&"breath", 1.0 / Engine.physics_ticks_per_second, 0.2)
	var parts: Array = yard.warden.weak_points()
	var _ok10 := _t.check("while it draws breath the flue can be shot", parts.size() == 1 and parts[0].id == Glaze.FLUE, str(parts))
	for i in 3:
		yard.warden.on_struck("bolt", Glaze.FLUE, {"punch": 190.0, "gain": 0.0})
	var _ok11 := _t.check("three full shots send the breath back", yard.fight.phrase.state == &"backfire" and yard.fight.choked == 1, yard.fight.phrase.state)
	var _ok12 := _t.check("and the fan's mark is gone", yard.fight.threats() == 0)
	yard.free_all()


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
	var knows := {"hurts": 0, "wins": 0, "s": 0.0}
	var rams := {"hurts": 0, "wins": 0, "s": 0.0}
	for chance: int in SEEDS:
		for who: Dictionary in [knows, rams]:
			var got := _fight(chance, is_same(who, knows))
			who.hurts += got.hurts
			who.wins += 1 if got.won else 0
			who.s += got.s
			print("[robot] seed %d %s: %s in %.0f s, hit %d times %s" % [chance, "knows" if is_same(who, knows) else "rams", "won" if got.won else "broken", got.s, got.hurts, got.by])
	var _ok13 := _t.check("who plays with the heat wins every time", knows.wins == SEEDS.size(), str(knows))
	var _ok14 := _t.check("and needs between 40 and 130 s", knows.s / SEEDS.size() > 40.0 and knows.s / SEEDS.size() < 130.0, "%.0f s" % (knows.s / SEEDS.size()))
	var _ok15 := _t.check("who only rams it breaks in most fights", rams.wins * 2 < SEEDS.size(), "won %d of %d, hit %d times" % [rams.wins, SEEDS.size(), rams.hurts])


func _fight(chance: int, knows: bool) -> Dictionary:
	var yard := Yard.new(root)
	var luck := RandomNumberGenerator.new()
	luck.seed = chance
	yard.ball.at = MIDDLE + Vector3(luck.randf_range(-40, 40), 1, luck.randf_range(-60, -30))
	var delta := 1.0 / Engine.physics_ticks_per_second
	var s := 0.0
	var seen: Array[Dictionary] = []
	while s < LONGEST_S and not yard.won() and yard.hurts < HOLDS:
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
