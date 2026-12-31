extends SceneTree

# PLANT --plant-clock-drift -> [60, 90 and 120 Hz end at the same place]
# PLANT --plant-stiff-hook -> [hooked at the back, the line goes up with the skin and lets go near the top]
# PLANT --plant-dead-stop -> [90 Hz: whoever is thrown goes on at least as fast as they came, along their own way]
# PLANT --plant-no-wake -> [the wake takes a slower ball along, beside it and behind it]
# PLANT --plant-pulls-after -> [after the one push nothing of it touches the ball again, 5 m beside]
# PLANT --plant-caught-up -> [and it never catches up with whom it pushed, 0 m beside]
# PLANT --plant-into-the-bend -> [from the middle of a bend it throws to the outside]
# PLANT --plant-stops-the-roll -> [a roll that does not go into it is kept whole]

const T := preload("res://tests/support/t.gd")
const GreatPath := preload("res://src/world/great_path.gd")
const GreatBall := preload("res://src/world/great_ball.gd")

# The heavy ball on its round (world/great_path.gd, world/great_ball.gd): the clock alone says where it is, at every tick
# rate, a lap closes, its speed is the table's, its flat side dips it by a metre, and its wake takes a ball along.

const ROUND := [[0, 40, 0, 5], [200, 10, 0, 40], [200, 0, 200, 40], [0, 20, 200, 20], [0, 40, 0, 5]]


class Hand:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO}
	var pull := Vector3.ZERO
	var kit := {"hooked": false, "anchor_body": null}
	var let_go := 0

	func release_grapple() -> void:
		kit.hooked = false
		let_go += 1

	func ball_position() -> Vector3:
		return at

	func add_external_accel(more: Vector3) -> void:
		pull += more


func _initialize() -> void:
	var t := T.new("great_ball_test")
	await process_frame
	var path := GreatPath.new()
	path.setup(ROUND)
	var ends: Array[Vector3] = []
	for rate: int in [60, 90, 120]:
		var clock := 0.0
		for i in 7 * rate:
			clock += 1.0 / rate
		if T.plant_active("--plant-clock-drift"):
			clock += 0.01 * rate / 60.0
		ends.append(path.where(clock).at)
	t.check("60, 90 and 120 Hz end at the same place", ends[0].distance_to(ends[1]) < 0.01 and ends[1].distance_to(ends[2]) < 0.01, str(ends))
	var lap := path.lap_s()
	t.check("a lap closes", path.where(lap + 1.0).at.distance_to(path.where(1.0).at) < 0.01)
	t.check("metres count on over the laps", absf(path.where(lap + 1.0).gone - path.where(1.0).gone - path.lap_m()) < 0.01)
	t.check("it passes each point at the table's speed", absf(path.where(path.times[1]).speed - 40.0) < 0.01 and absf(path.where(0.0).speed - 5.0) < 0.01)
	var worst := 0.0
	for i in range(1, 900):
		var a := path.where(lap * (i - 1) / 900.0)
		var b := path.where(lap * i / 900.0)
		worst = maxf(worst, absf((b.gone - a.gone) / (lap / 900.0) - (a.speed + b.speed) * 0.5))
	t.check("it goes as fast as it says", worst < 0.5, str(worst))
	t.check("wait_for says when it is there", path.where(3.0 + path.wait_for(Vector3(200, 0, 200), 3.0)).at.distance_to(Vector3(200, 0, 200)) < 0.05)
	var edge := acos(1.0 - GreatBall.FLAT_M / GreatBall.RADIUS)
	t.check("the flat side's width fits its depth", absf(edge - GreatBall.FLAT_HALF) < 0.0001)
	t.check("the flat side dips it by a metre", absf(GreatBall.height(0.0) - (GreatBall.RADIUS - GreatBall.FLAT_M)) < 0.001 and GreatBall.height(1.0) == GreatBall.RADIUS)
	_check_wake(t)
	for rate: int in [60, 90, 120]:
		_check_hook(t, rate)
	_check_push(t)
	_check_after(t)
	quit(t.verdict())


# A straight at 40 m/s, the small ball at 38: how hard the air pulls it, so far along the way and so far beside it.
func _check_wake(t: T) -> void:
	var hand := Hand.new()
	hand.state.velocity = Vector3(0, 0, 38)
	var stone := GreatBall.new()
	root.add_child(stone)
	stone.set_physics_process(false)
	stone.setup(hand, [[0, 0, 0, 40], [0, 0, 400, 40], [300, 0, 400, 40], [0, 0, 0, 40]], 5.0)
	var pull := func(along: float, beside: float) -> Vector3:
		hand.pull = Vector3.ZERO
		hand.at = Vector3(beside, 1.0, stone.now.at.z + along)
		if not T.plant_active("--plant-no-wake"):
			stone.step(0.0)
		return hand.pull
	t.check("the wake takes a slower ball along, beside it and behind it", pull.call(0.0, 9.0).z > 1.0 and pull.call(-30.0, 0.0).z > 1.0)
	t.check("well behind it the air closes in from both sides", pull.call(-30.0, 8.0).x < -1.0 and pull.call(-30.0, -8.0).x > 1.0)
	t.check("beside it nothing draws the ball under it", pull.call(0.0, 9.0).x == 0.0)
	t.check("in front of it and far off there is no pull", pull.call(20.0, 0.0) == Vector3.ZERO and pull.call(-30.0, 20.0) == Vector3.ZERO and pull.call(-70.0, 0.0) == Vector3.ZERO)
	stone.free()


# Somebody stands in its way, and somebody beside it, on a straight at 28 m/s: one push for the first, and then not a breath.
func _check_after(t: T) -> void:
	for beside: float in [0.0, 5.0, 12.0]:
		var hand := Hand.new()
		var stone := GreatBall.new()
		root.add_child(stone)
		stone.set_physics_process(false)
		stone.setup(hand, [[0, 0, 0, 28], [0, 0, 400, 28], [300, 0, 400, 28], [0, 0, 0, 28]], 0.0)
		hand.at = Vector3(beside, 1.0, 60.0)
		var pushes: Array[Vector3] = []
		stone.pushed.connect(func(push: Vector3) -> void:
			pushes.append(push)
			hand.state.velocity += push if not T.plant_active("--plant-caught-up") else GreatBall.throw_off(Vector3.BACK, 28.0, hand.at - stone.centre()))
		var near := INF
		var again := T.plant_active("--plant-pulls-after")
		for i in 5 * 90:
			stone.step(1.0 / 90)
			# The plant sets it up anew behind the push, and it no longer knows whom it threw.
			if again and pushes.size() == 1:
				again = false
				stone.setup(hand, [[0, 0, 0, 28], [0, 0, 400, 28], [300, 0, 400, 28], [0, 0, 0, 28]], stone.clock)
			# It flies and rolls on as it was pushed, only gravity acts.
			hand.state.velocity.y -= 26.0 / 90
			hand.at += hand.state.velocity / 90.0
			if hand.at.y < 1.0:
				hand.at.y = 1.0
				hand.state.velocity.y = 0.0
			if not pushes.is_empty():
				near = minf(near, hand.at.distance_to(stone.centre()) - GreatBall.RADIUS - 1.0)
		if beside < GreatBall.RADIUS:
			t.check("after the one push nothing of it touches the ball again, %.0f m beside" % beside, pushes.size() == 1 and hand.pull == Vector3.ZERO, "%d pushes, pull %s" % [pushes.size(), hand.pull])
			t.check("and it never catches up with whom it pushed, %.0f m beside" % beside, near > 0.0, "%.2f m" % near)
		else:
			t.check("whoever stands beside its way feels nothing", pushes.is_empty() and hand.pull == Vector3.ZERO, str(hand.pull))
		stone.free()


# Over its way at right angles, from both sides and with it, at every speed: whoever it throws flies clear of it.
func _check_push(t: T) -> void:
	var lost := INF
	var clear := INF
	for fast: float in [0.0, 8.0, 14.0, 30.0, 45.0]:
		for off: Vector3 in [Vector3(-3, -7, 8), Vector3(0, -7, 9), Vector3(5, -7, 7), Vector3(9, -7, 1)]:
			for roll: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
				var velocity := roll * fast
				var after := velocity + GreatBall.throw_push(Vector3.BACK, 28.0, off, velocity)
				if T.plant_active("--plant-stops-the-roll"):
					after = GreatBall.throw_off(Vector3.BACK, 28.0, off)
				if roll.dot(Vector3(off.x, 0, off.z).normalized()) > -0.3:
					lost = minf(lost, after.dot(roll) - fast)
				clear = minf(clear, after.y)
	t.check("a roll that does not go into it is kept whole", lost > -0.01, "%.1f m/s" % lost)
	var outside := INF
	var kept := true
	for bend: float in [-0.07, 0.07]:
		var later := Vector3(bend, 0, 1).normalized()
		for beside: float in [-1.5, 0.0, 1.5]:
			var off := Vector3(beside, -7, 9)
			var went := GreatBall.outward(off, Vector3.BACK, later) if not T.plant_active("--plant-into-the-bend") else off
			outside = minf(outside, -signf(bend) * GreatBall.throw_push(Vector3.BACK, 28.0, went, Vector3.ZERO).x)
		kept = kept and GreatBall.outward(Vector3(5, -7, 7), Vector3.BACK, later) == Vector3(5, -7, 7)
	t.check("from the middle of a bend it throws to the outside", outside > 10.0, "%.1f m/s" % outside)
	t.check("and from beside the middle to the nearer side", kept)
	t.check("and everybody goes up", clear > 10.0, "%.1f m/s" % clear)


# On a straight at 20 m/s: a line on the back of the tread, and one on the side.
func _check_hook(t: T, rate: int) -> void:
	var hand := Hand.new()
	var stone := GreatBall.new()
	root.add_child(stone)
	stone.set_physics_process(false)
	stone.setup(hand, [[0, 0, 0, 20], [0, 0, 400, 20], [300, 0, 400, 20], [0, 0, 0, 20]], 5.0)
	hand.at = stone.centre() + Vector3(0, -7, -25)
	var hook := func(off: Vector3) -> Vector3:
		hand.let_go = 0
		hand.kit = {"hooked": true, "anchor_body": stone.body()}
		return stone.body().anchor_point(stone.centre() + off.normalized() * GreatBall.RADIUS, hand.at)
	var first: Vector3 = hook.call(Vector3(0.1, 0, -1))
	var expect: Vector3 = first
	var spent := 0.0
	var off_skin := 0.0
	var flown: Array[Vector3] = []
	stone.body().let_go.connect(func(v: Vector3) -> void: flown.append(v))
	hand.state.velocity = Vector3(0, 3, 60)
	var top := first.y
	while hand.let_go == 0 and spent < 3.0:
		if not T.plant_active("--plant-stiff-hook"):
			stone.step(1.0 / rate)
		spent += 1.0 / rate
		expect += stone.body().anchor_velocity() / rate
		var now: Vector3 = stone.body().anchor_point(first)
		top = maxf(top, now.y)
		off_skin = maxf(off_skin, absf(now.distance_to(stone.centre()) - GreatBall.RADIUS))
	t.check("%d Hz: hooked at the back, the line goes up with the skin and lets go near the top" % rate, hand.let_go == 1 and spent < 1.0 and top > first.y + 6.0, "%.2f s, %.1f m up" % [spent, top - first.y])
	var _r1 := t.check("%d Hz: the spot stays on the skin, and moves as fast as it says" % rate, off_skin < 0.01 and expect.distance_to(stone.body().anchor_point(first)) < 1.5, "%.2f m apart" % expect.distance_to(stone.body().anchor_point(first)))
	var _r2 := t.check("%d Hz: it lets you fly up, no faster on than you came" % rate, flown.size() == 1 and flown[0].y > 20.0 and absf(flown[0].z - 60.0) < 0.01, str(flown))
	hand.state.velocity = Vector3(0, 0, 14)
	var side: Vector3 = hook.call(Vector3(1, 0.3, 0.2))
	var _r3 := t.check("%d Hz: hooked at the side, it holds the chain hole there" % rate, side.distance_to(stone.centre() + Vector3(GreatBall.RADIUS, 0, 0)) < 0.01, str(side - stone.centre()))
	for i in 3 * rate:
		stone.step(1.0 / rate)
	var towed: Vector3 = stone.body().anchor_point(side) - stone.centre()
	var _r4 := t.check("%d Hz: and is towed at the ball's own speed, for as long as you like" % rate, hand.let_go == 0 and towed.distance_to(Vector3(GreatBall.RADIUS, 0, 0)) < 0.01 and stone.body().anchor_velocity().distance_to(Vector3(0, 0, 20)) < 0.01)
	hook.call(Vector3(0.1, 0, 1))
	var _r5 := t.check("%d Hz: hooked in front it never pulls you under it" % rate, absf((stone.body().anchor_point(first) - stone.centre()).x) > 7.9)
	var thrown: Array[Vector3] = []
	var _r6 := stone.pushed.connect(func(push: Vector3) -> void: thrown.append(hand.state.velocity + push))
	for run: float in [14.0, 0.0]:
		hook.call(Vector3(1, 0.3, 0.2))
		hand.state.velocity = Vector3(0, 0, run)
		hand.at = stone.centre() + Vector3(3, -7, 4)
		stone.step(1.0 / rate)
		var _r7 := t.check("%d Hz: in front of it, rolling %.0f, the line lets go" % [rate, run], hand.let_go == 1)
	var _r8 := t.check("%d Hz: and only the one it runs down is thrown clear" % rate, thrown.size() == 1)
	hand.kit = {"hooked": false, "anchor_body": null}
	# Everything it is asked of whoever rolls in front of it, a moment before they touch.
	var meet := func(came: Vector3) -> Vector3:
		hand.at = Vector3(0, 500, 0)
		stone.step(1.0)
		thrown.clear()
		hand.state.velocity = came
		hand.at = stone.centre() + Vector3(1, -6, 6.5)
		stone.step(0.0)
		return Vector3.INF if thrown.is_empty() else Vector3(17, 15, 12) if T.plant_active("--plant-dead-stop") else thrown[0]
	for came: Vector3 in [Vector3(30, 0, 0), Vector3(-40, 0, 0), Vector3(-5, 0, 10), Vector3(0, 0, -30), Vector3(20, 0, -20)]:
		var goes: Vector3 = meet.call(came)
		var flat := Vector3(goes.x, 0, goes.z)
		# What did not go into the stone keeps its line as well.
		var line := came if came.z >= 0.0 else Vector3(came.x, 0, 0)
		var _r9 := t.check("%d Hz: whoever is thrown goes on at least as fast as they came, along their own way" % rate, goes.is_finite() and goes.y > 10.0
			and flat.length() > came.length() - 0.01 and flat.dot(line.normalized()) > line.length() * 0.9 - 0.01, "%s to %s" % [came, goes])
	stone.lands = func() -> bool: return false
	var slow: Vector3 = meet.call(Vector3(30, 0, 0))
	var _r10 := t.check("%d Hz: a blow that does not count throws nobody" % rate, not slow.is_finite(), str(thrown))
	stone.free()
