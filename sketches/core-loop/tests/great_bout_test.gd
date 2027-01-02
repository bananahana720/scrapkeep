extends SceneTree

# PLANT --plant-tick-steps -> [the same way at 60, 90 and 120 ticks a second]
# PLANT --plant-late-shadow -> [its shadow lies where it comes]
# PLANT --plant-blind-turn -> [a shut mouth: where it is turned back, the way back lies in its shadow long enough before it comes]
# PLANT --plant-soft-ring -> [left alone it stays on its ring]
# PLANT --plant-no-posts -> [the posts keep it in, whichever way it runs]
# PLANT --plant-short-lead -> [one good push takes it across the whole bowl to the mouth it was led to]
# PLANT --plant-any-time -> [an ordinary roll takes it to its mouth on the beat, and not off it]
# PLANT --plant-no-lead -> [a push a little beside a mouth is led into it, one well beside it goes where it was sent]

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")

const T := preload("res://tests/support/t.gd")
const GreatBout := preload("res://src/world/great_bout.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const BallGlow := preload("res://src/movement/ball_glow.gd")

# The heavy ball loose in a bowl (world/great_bout.gd): it rolls the same at every tick rate, stays on its ring until it
# is pushed off, never stops, needs a push to reach a mouth, takes fire and is thrown by water, and whoever pushes it
# goes on as fast as they came.

const PLAN := {"ring": 88.0, "mouths": [[-120.0, -84.0], [120.0, -84.0], [120.0, 84.0]], "fire": [-70.0, 0.0, 20.0],
	"water": [66.0, 0.0, 19.0], "gates": [[0.0, -126.0], [0.0, 126.0]], "foot": [0.0, 96.0]}


class Hand:
	var at := Vector3(0, 500, 0)
	var state := {"velocity": Vector3.ZERO}
	var kit := {"hooked": false, "anchor_body": null}
	var pull := Vector3.ZERO

	func release_grapple() -> void:
		kit.hooked = false

	func add_external_accel(more: Vector3) -> void:
		pull += more

	func ball_position() -> Vector3:
		return at


static func _bowl(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	# Lower on the way to each mouth, so that what rolls that way rolls into it.
	var gully := 0.0
	for mouth: Array in PLAN.mouths:
		var off := absf(Vector2(x, z).angle_to(Vector2(mouth[0], mouth[1])))
		gully = maxf(gully, exp(-off * off * 25.0))
	return 6.0 + 2.0 * exp(-r * r / 900.0) + maxf(0.0, r - 60.0) * maxf(0.0, r - 60.0) * 0.0045 * (1.0 - 0.35 * gully)


# The same bowl with a gentle way through the wall at both ends.
static func _open_bowl(x: float, z: float) -> float:
	return lerpf(6.0 + absf(z) * 0.02, _bowl(x, z), smoothstep(20.0, 34.0, absf(x)))


func _make(phase: int, hand: Hand, plan := PLAN, ground := _bowl) -> GreatBout:
	var bout := GreatBout.new()
	root.add_child(bout)
	bout.set_physics_process(false)
	bout.setup(hand, plan, ground)
	bout.begin(phase)
	return bout


# Runs into its side, from inside the ring or from the far side of a mouth, at this speed.
static func _run_at(hand: Hand, bout: GreatBout, to: Vector3, fast: float) -> void:
	var on := Vector3(to.x, 0, to.z).normalized()
	hand.at = bout.centre() - on * (GreatBout.RADIUS + 1.2)
	hand.state.velocity = on * fast


# It rolls into a shut mouth and into the posts of a way, and both send it back. Every place it rolls over in the second
# after that, in the middle of its way and well to both sides, has to have been in its shadow for a while by then, or
# under the stone itself. Counted back tick by tick from the moment it is there.
func _turns_back(t: T) -> void:
	for what: String in ["a shut mouth", "the posts"]:
		var least := INF
		var turns := 0
		for which: int in 2:
			# Up the wall to a mouth it takes a run.
			for fast: float in [42.0, 44.0, 46.0] if what == "a shut mouth" else [26.0, 34.0, 44.0]:
				var bout := _make(GreatBout.FREE, Hand.new(), PLAN, _bowl if what == "a shut mouth" else _open_bowl)
				var goal: Array = PLAN.mouths[which + 1] if what == "a shut mouth" else PLAN.gates[which]
				var out := Vector3(goal[0], 0.0, goal[1]).normalized()
				bout.at = out * 70.0
				bout.at.y = 6.0
				bout.speed = out * fast
				var turned := [false]
				var _a := bout.opened.connect(func(_mouth: int, _at: Vector3) -> void: turned[0] = true)
				var _b := bout.barred.connect(func(_at: Vector3) -> void: turned[0] = true)
				var spots: Array[Vector3] = []
				var shadows: Array[Array] = []
				var from := -1
				for i in 12 * 90:
					spots.append(bout.at)
					shadows.append(bout.soon(GreatBall.SHADOW_S, GreatBall.SHADOW_PATCHES))
					bout.step(1.0 / 90)
					if from < 0 and turned[0]:
						from = i + 1
						turns += 1
					if from >= 0 and i >= from + 90:
						break
				bout.queue_free()
				for i in range(from, from + 90, 5) if from >= 0 else []:
					var aside := (spots[i + 1] - spots[i]).cross(Vector3.UP).normalized() * GreatBout.RADIUS * 0.5
					for place: Vector3 in [spots[i], spots[i] + aside, spots[i] - aside]:
						var since: int = i
						while since > 0 and (GreatBall.in_shadow(place, shadows[since - 1]) or place.distance_to(spots[since - 1]) < GreatBout.RADIUS):
							since -= 1
						least = minf(least, (i - since) / 90.0 * (0.1 if T.plant_active("--plant-blind-turn") else 1.0))
		var _told := t.check("%s: where it is turned back, the way back lies in its shadow long enough before it comes" % what, turns == 6 and least >= 0.8,
			"%d turns, %.2f s at the least" % [turns, least])


func _initialize() -> void:
	var t := T.new("great_bout_test")
	await process_frame
	for phase: int in [GreatBout.GROOVE, GreatBout.FREE, GreatBout.HOT]:
		var ends := []
		for rate: int in [60, 90, 120]:
			var bout := _make(phase, Hand.new())
			for i in 20 * rate:
				bout.step(1.0 / rate * (1.01 if rate == 60 and T.plant_active("--plant-tick-steps") else 1.0))
			ends.append(bout.at)
			bout.queue_free()
		t.check("phase %d: the same way at 60, 90 and 120 ticks a second" % (phase + 1),
			ends[0].distance_to(ends[1]) < 0.3 and ends[2].distance_to(ends[1]) < 0.3, str(ends))

	# Its shadow runs on before it, so it may not lie: the stone comes where the shadow lay, give or take its own half.
	for phase: int in [GreatBout.GROOVE, GreatBout.FREE, GreatBout.HOT]:
		var lone := _make(phase, Hand.new())
		var off_by := 0.0
		for look in 6:
			var said: Vector3 = lone.soon(GreatBall.SHADOW_S, GreatBall.SHADOW_PATCHES)[-1].at
			for i in roundi(GreatBall.SHADOW_S * 90.0):
				lone.step(1.0 / 90)
			off_by = maxf(off_by, said.distance_to(lone.at) * (2.0 if T.plant_active("--plant-late-shadow") else 1.0) + (GreatBout.RADIUS if T.plant_active("--plant-late-shadow") else 0.0))
		var _lies := t.check("phase %d: its shadow lies where it comes" % (phase + 1), off_by < GreatBout.RADIUS, "%.1f m" % off_by)
		lone.state = GreatBout.THROWN
		var _none := t.check("phase %d: in the air it has no shadow before it" % (phase + 1), lone.soon(1.0, 4).is_empty())
		lone.queue_free()

	_turns_back(t)

	var hand := Hand.new()
	var bout := _make(GreatBout.GROOVE, hand)
	var beats: Array[String] = []
	bout.knocked.connect(func(kind: String, _at: Vector3) -> void: beats.append(kind))
	var worst := 0.0
	for i in 60 * 90:
		if i == 90 and T.plant_active("--plant-soft-ring"):
			bout.off = 6.0
		bout.step(1.0 / 90)
		worst = maxf(worst, absf(Vector2(bout.at.x, bout.at.z).length() - 88.0))
	t.check("left alone it stays on its ring", bout.state == GreatBout.GROOVE and worst < 0.1, "%.2f m" % worst)
	t.check("it knocks twice a turn, long and short in turn", beats.size() >= 40 and range(beats.size()).all(func(i: int) -> bool: return beats[i] == ["long", "short"][i % 2]), str(beats.size()))

	var pushes: Array[Dictionary] = []
	var bursts: Array[int] = []
	bout.pushed.connect(func(strength: float, on_beat: bool, steamed: bool, v: Vector3) -> void:
		pushes.append({"strength": strength, "beat": on_beat, "steam": steamed, "v": v}))
	bout.band_burst.connect(func(phase: int, _at: Vector3) -> void: bursts.append(phase))
	_run_at(hand, bout, bout.at, 2.0)
	bout.step(1.0 / 90)
	t.check("a tap does nothing", pushes.is_empty())
	hand.at.y = 500
	for i in 90:
		bout.step(1.0 / 90)
	while bout.state == GreatBout.GROOVE and pushes.size() < 12:
		_run_at(hand, bout, bout.at, 26.0)
		bout.step(1.0 / 90)
		hand.at.y = 500
		for i in 100:
			bout.step(1.0 / 90)
	t.check("two to four good runs push it off its ring", pushes.size() >= 2 and pushes.size() <= 4 and bout.state == GreatBout.FREE, str(pushes))
	t.check("whoever pushes goes on as fast as they came, and away from it", pushes.all(func(p: Dictionary) -> bool: return absf(p.v.length() - 26.0) < 0.1))
	t.check("its first band bursts there, once", bursts == [1])

	var slowest := INF
	var middle := 0
	var inside := false
	bout.begin(GreatBout.FREE)
	for i in 120 * 90:
		bout.step(1.0 / 90)
		slowest = minf(slowest, bout.speed.length())
		var now := Vector2(bout.at.x, bout.at.z).length() < 70.0
		middle += int(now and not inside)
		inside = now
	t.check("loose and left alone it never stops for good and never leaves the bowl", bout.speed.length() > 2.0 and Vector2(bout.at.x, bout.at.z).length() < 135.0,
		"slowest %.1f, middle %d times" % [slowest, middle])
	t.check("by itself it opens no mouth", bout.shut == [true, true, true])
	var tries := 0
	while bout.state == GreatBout.FREE and tries < 60:
		tries += 1
		var best := Vector3.ZERO
		for i in 3:
			var to := Vector3(PLAN.mouths[i][0], 0, PLAN.mouths[i][1]) - Vector3(bout.at.x, 0, bout.at.z)
			if bout.shut[i] and (best == Vector3.ZERO or to.length() < best.length()):
				best = to
		if best.normalized().dot(bout.way()) > 0.3:
			_run_at(hand, bout, best, 30.0)
			bout.step(1.0 / 90)
		hand.at.y = 500
		for i in 90:
			bout.step(1.0 / 90)
	t.check("pushed at them it opens all three, and its second band bursts", bout.shut == [false, false, false] and bursts == [1, 2], "%d tries, %s" % [tries, bout.shut])

	var led: Array[float] = []
	for turned_by: float in [0.0, 15.0, 30.0, 80.0]:
		bout.begin(GreatBout.FREE)
		var mouth := Vector3(PLAN.mouths[2][0], 0, PLAN.mouths[2][1]).normalized()
		var aim := mouth.rotated(Vector3.UP, deg_to_rad(-turned_by))
		bout.at = Vector3(0, _bowl(0, 0), 0)
		bout.speed = aim * 10.0
		bout.step(1.0 / 90)
		if T.plant_active("--plant-no-lead"):
			bout.shut.fill(false)
		_run_at(hand, bout, aim, 34.0)
		bout.step(1.0 / 90)
		led.append(rad_to_deg(Vector3(bout.speed.x, 0, bout.speed.z).angle_to(mouth)))
		hand.at.y = 500
	t.check("a push a little beside a mouth is led into it, one well beside it goes where it was sent",
		led[0] < 2.0 and led[1] < 2.0 and led[2] < 25.0 and absf(led[3] - 80.0) < 3.0, str(led))

	# From the far side of the bowl, a little beside the mouth, and left alone from then on.
	bout.begin(GreatBout.FREE)
	bout.at = Vector3(-60, _bowl(-60, -40), -40)
	var far_mouth := Vector3(PLAN.mouths[2][0], 0, PLAN.mouths[2][1])
	bout.speed = (far_mouth - bout.at).normalized() * 10.0
	hand.state.velocity = Vector3.ZERO
	bout.step(1.0 / 90)
	_run_at(hand, bout, (far_mouth - bout.at).rotated(Vector3.UP, deg_to_rad(20.0)), 4.0 if T.plant_active("--plant-short-lead") else 18.0)
	bout.step(1.0 / 90)
	hand.at.y = 500
	for i in 12 * 90:
		bout.step(1.0 / 90)
	t.check("one good push takes it across the whole bowl to the mouth it was led to", bout.shut == [true, true, false], str(bout.shut))

	# The same ordinary roll at it, just after one of its long knocks and well after it.
	var went: Array[bool] = []
	var strong: Array[float] = []
	var timed := _make(GreatBout.FREE, hand)
	var _told := timed.pushed.connect(func(strength: float, _beat: bool, _steam: bool, _v: Vector3) -> void: strong.append(strength))
	for how: String in ["on the beat", "off it", "not at all"]:
		var knocks := [0]
		var count := func(kind: String, _at: Vector3) -> void: knocks[0] += int(kind == "long")
		var _linked := timed.knocked.connect(count)
		timed.begin(GreatBout.FREE)
		hand.at.y = 500
		while knocks[0] == 0:
			timed.step(1.0 / 90)
		for i in 0 if how == "on the beat" or T.plant_active("--plant-any-time") else 63:
			timed.step(1.0 / 90)
		timed.at = Vector3(-60, _bowl(-60, -40), -40)
		timed.speed = (far_mouth - timed.at).normalized() * 10.0
		hand.state.velocity = Vector3.ZERO
		timed.step(1.0 / 90)
		if how != "not at all":
			_run_at(hand, timed, far_mouth - timed.at, 13.5)
		timed.step(1.0 / 90)
		hand.at.y = 500
		for i in 12 * 90:
			timed.step(1.0 / 90)
		went.append(not timed.shut[2])
		timed.knocked.disconnect(count)
	timed.queue_free()
	var _timed := t.check("an ordinary roll takes it to its mouth on the beat, and not off it", went == [true, false, false] and strong.size() == 2, "%s, pushes %s" % [went, strong])

	var furthest := 0.0
	var lay := 0.0
	var longest := 0.0
	var bars: Array[Vector3] = []
	var open := _make(GreatBout.FREE, Hand.new(), PLAN.merged({"gates": []}, true) if T.plant_active("--plant-no-posts") else PLAN, _open_bowl)
	open.barred.connect(func(at: Vector3) -> void: bars.append(at))
	for aim: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT]:
		open.begin(GreatBout.FREE)
		open.at = Vector3(0, _open_bowl(0, 0), 0)
		open.speed = aim * 40.0
		for i in 20 * 90:
			open.step(1.0 / 90)
			furthest = maxf(furthest, absf(open.at.z))
			lay = lay + 1.0 / 90 if open.speed.length() < 1.0 else 0.0
			longest = maxf(longest, lay)
	open.queue_free()
	t.check("the posts keep it in, whichever way it runs", furthest < 126.0 and bars.size() >= 2, "%.0f m, %d times" % [furthest, bars.size()])
	t.check("pushed up a wall it never lies down there", longest < 1.0, "%.2f s" % longest)

	var downs: Array[Vector3] = []
	bout.landed.connect(func(at: Vector3) -> void: downs.append(at))
	bout.begin(GreatBout.HOT)
	bout.at = Vector3(66, _bowl(66, 0), 0)
	bout.step(1.0 / 90)
	t.check("cold, water does nothing to it", bout.state == GreatBout.HOT and not bout.hot)
	bout.at = Vector3(-70, _bowl(-70, 0), 0)
	bout.step(1.0 / 90)
	t.check("fire takes hold of it", bout.hot)
	bout.at = Vector3(66, _bowl(66, 0), 0)
	bout.step(1.0 / 90)
	var top := 0.0
	for i in 6 * 90:
		bout.step(1.0 / 90)
		top = maxf(top, bout.at.y)
	t.check("hot, water throws it high, and it comes down at the foot of the way out",
		bout.state == GreatBout.DONE and top > 30.0 and downs.size() == 1 and Vector2(bout.at.x, bout.at.z).distance_to(Vector2(0, 96)) < 0.1, "%.0f m, %s" % [top, bout.at])
	t.check("its third band bursts there", bursts == [1, 2, 3])

	bout.begin(GreatBout.FREE)
	bout.glow = BallGlow.new()
	bout.glow.value = 1.0
	pushes.clear()
	_run_at(hand, bout, bout.speed.cross(Vector3.UP), 20.0)
	bout.step(1.0 / 90)
	t.check("a glowing push pays with steam and spends the glow", pushes.size() == 1 and pushes[0].steam and bout.glow.value == 0.0 and pushes[0].strength > 0.9, str(pushes))
	hand.at.y = 500
	for i in 120:
		bout.step(1.0 / 90)
	var jump := 0.0
	var turned: Basis = bout.body().skin.global_basis
	for i in 20 * 90:
		if i % 300 == 0:
			_run_at(hand, bout, bout.speed.cross(Vector3.UP), 28.0)
		else:
			hand.at.y = 500
		bout.step(1.0 / 90)
		jump = maxf(jump, turned.get_rotation_quaternion().angle_to(bout.body().skin.global_basis.get_rotation_quaternion()) * 90.0)
		turned = bout.body().skin.global_basis
	# How fast its solid may turn with it is great_skin_test's.
	t.check("the stone that is seen turns as it rolls", not turned.is_equal_approx(bout.global_basis))
	var _seen: bool = t.check("its skin never jerks, however it is pushed", jump < 10.0, "%.1f rad/s" % jump)
	hand.at.y = 500
	for i in 120:
		bout.step(1.0 / 90)
	while bout.speed.length() < 14.0:
		bout.step(1.0 / 90)
	var hits := []
	bout.struck.connect(func(v: Vector3) -> void: hits.append(v))
	pushes.clear()
	hand.at = bout.centre() + bout.way() * (GreatBout.RADIUS + 1.0) + Vector3.DOWN * 5.0
	hand.state.velocity = Vector3.ZERO
	bout.step(1.0 / 90)
	var _clear := t.check("standing in its way throws you clear", hits.size() == 1 and pushes.is_empty() and hits[0].y > 10.0, str(hits))
	quit(t.verdict())
