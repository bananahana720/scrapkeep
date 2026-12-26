# smoke: solo timeout=900s fixed-fps=90
extends "res://tests/park_cave_sides_test.gd"

# No single tick on the banks of a cave-in costs a rolling ball more than a twentieth of its speed. A real ball rolls into
# the hole, out of it, and across the lid while it sinks, on sixteen bearings at three speeds and three physics rates.
# A fast ball flies over the edge and comes down on the bank across, which gives way under it: thirty-two of those at each
# of six speeds, and none leaves the hole faster upward than it did when the banks were steep and firm.
# What the height gained in the tick explains is not a loss, and neither is the speed of a fall that ends on the ground.
# While the lid sinks, the ground the game is told is where the solid bank is.
# The rates run side by side. `-- --rate=90` asks one.
# PLANT --plant-dull -> [lands]: the banks give nothing back to a ball that comes down on them
# PLANT --plant-firm -> [lands at 55]: the banks do not give way under a ball
# PLANT --plant-spring -> [thrown higher]: the banks throw a ball back like rubber
# PLANT --plant-wedge -> [is where the solid is]: the banks stand at their full depth while the lid is still high

const ChildRuns := preload("res://tests/trees/child_runs.gd")

const TICK_RATES := [60, 90, 120]
const TICK_SPEEDS := [14.0, 20.0, 28.0]
# By speed: as fast upward as a ball left the hole at most before the banks were made long and loose, at the rate where
# that was least.
const LAND_SPEEDS := {36.0: 21.9, 40.0: 25.6, 45.0: 28.4, 50.0: 25.1, 55.0: 27.4, 60.0: 28.0}
# No bearing here runs square to a side, and each is taken through the middle and this far beside it.
const LAND_TURN := 0.37
const LAND_BESIDE_M := 7.0
const WAYS := 16
const COSTS := 0.05
# The engine lets nothing spin faster than 47 radians a second, so a ball faster than 47 m/s slides, and every touch
# takes some of what is over that. Out on level ground, with no hole near, one tick takes 6.3 % at 60 m/s.
const COSTS_AT := {60.0: 0.08}
# Of the balls that fly, one at each speed may cost more, but none this much: a ball now and then comes down hard by the
# edge, where there is no room to give way.
const RARE := 1
const COSTS_AT_MOST := 0.08
const LASTS_S := 5.0
# Slower than this, a share of the speed says little.
const ROLLS_AT := 5.0


func _run() -> void:
	t = T.new("park_cave_tick_test")
	var hz := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
	if hz == 0:
		_all()
		return
	_build_park()
	_add_ball()
	Engine.physics_ticks_per_second = hz
	await _sinks_with_the_lid()
	for kind: String in ["into", "out", "across"]:
		for speed: float in TICK_SPEEDS:
			await _dearest(kind, speed, hz)
	if T.plant_active("--plant-spring"):
		roof.sides.physics_material_override.bounce = 1.0
	if T.plant_active("--plant-dull"):
		roof.sides.physics_material_override = null
	if not T.plant_active("--plant-firm"):
		EventGround.ready_roof(roof, ball)
	for speed: float in LAND_SPEEDS:
		await _dearest("lands", speed, hz)
	ball.free()
	w.free()
	quit(t.verdict())


func _all() -> void:
	var jobs := TICK_RATES.map(func(hz: int) -> Dictionary:
		return {"script": "res://tests/park_cave_tick_test.gd", "args": ["--rate=%d" % hz] + Array(OS.get_cmdline_user_args())})
	var at := 0
	for result: Dictionary in ChildRuns.run(jobs, 800.0, TICK_RATES.size()):
		for line in String(result["log"]).split("\n"):
			if line.begins_with("TICK") or "-> " in line or "SCRIPT ERROR" in line:
				print(line)
		t.check("%d Hz: no tick on the banks costs a rolling ball its speed" % TICK_RATES[at], result["code"] == 0 and not result["timed_out"])
		at += 1
	quit(t.verdict())


func _sinks_with_the_lid() -> void:
	var space := root.get_world_3d().direct_space_state
	for share: float in [0.25, 0.5, 0.75]:
		_lower(DEPTH_M * share)
		await physics_frame
		await physics_frame
		var apart := 0.0
		for k in WAYS:
			var way := Vector2.RIGHT.rotated(k * TAU / WAYS)
			for inside: float in [1.0, 4.0, 8.0]:
				var at := CENTRE + way * (_reach(way) - inside)
				var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, _ground(at) + 5.0, at.y), Vector3(at.x, _ground(at) - 5.0, at.y))
				apart = maxf(apart, absf((space.intersect_ray(ray).get("position", Vector3.INF) as Vector3).y - _ground(at)))
		t.check("with the lid %d %% down the ground is where the solid is" % int(share * 100.0), apart < 0.1, "%.2f m" % apart)


func _dearest(kind: String, speed: float, hz: int) -> void:
	var worst := {"cost": -1.0}
	var may: float = COSTS_AT.get(speed, COSTS)
	var over := 0
	var met := 0
	var up := 0.0
	var flies := kind == "lands"
	var balls := WAYS * 2 if flies else WAYS
	for k in balls:
		var turn := (k % WAYS) + (LAND_TURN if flies else 0.0)
		var found := await _roll(kind, Vector2.RIGHT.rotated(turn * TAU / WAYS), speed, hz, LAND_BESIDE_M if k >= WAYS else 0.0)
		over += int(found.cost > may)
		met += int(found.met)
		up = maxf(up, found.up)
		if found.cost > worst.cost:
			worst = found
	var label := "%s at %d, %d Hz" % [kind, int(speed), hz]
	print("TICK %-20s dearest %.1f %%, with the climb %.1f %%, %s to %s at %s, %.1f m in from the edge" % [label, worst.cost * 100.0,
			worst.raw * 100.0, worst.before, worst.after, worst.at, worst.inside])
	t.check("%s: every ball meets a bank" % label, met == balls, "%d of %d" % [met, balls])
	t.check("%s: no tick costs more than %d %% of the speed" % [label, roundi(may * 100.0)], over <= (RARE if flies else 0) and worst.cost <= maxf(may, COSTS_AT_MOST if flies else 0.0),
			"%d of %d balls, at most %.1f %%" % [over, balls, worst.cost * 100.0])
	if flies:
		t.check("%s: no ball is thrown higher than off firm banks" % label, up < LAND_SPEEDS[speed], "%.1f m/s upward" % up)


# One ball over the hole. `cost` is the largest share of its speed one tick took beyond what the height explains.
func _roll(kind: String, way: Vector2, speed: float, hz: int, beside := 0.0) -> Dictionary:
	_lower(0.0 if kind == "across" else DEPTH_M)
	await physics_frame
	await physics_frame
	var from := CENTRE + way.orthogonal() * beside
	if kind != "out":
		from -= way * (_reach(way) + (-3.0 if kind == "across" else 8.0))
	var before := Vector3(way.x, 0.0, way.y) * speed
	ball.reset_to(Vector3(from.x, _ground(from) + tuning.RADIUS + 0.02, from.y), before)
	var gravity := absf(ball.body().get_gravity().y)
	var was: Vector3 = ball.ball_position()
	var found := {"cost": -1.0, "met": false, "up": 0.0}
	for tick in int(hz * LASTS_S):
		if kind == "across":
			_lower(DEPTH_M * clampf(float(tick) / hz / FILL_S, 0.0, 1.0))
		await physics_frame
		var here: Vector3 = ball.ball_position()
		var after: Vector3 = ball.body().linear_velocity
		var off := (Vector2(here.x, here.z) - CENTRE).abs()
		var inside := minf(HALF.x - off.x, HALF.y - off.y)
		found.met = found.met or inside > 0.0 and inside < CaveSides.BANK_M
		# The first ticks settle the ball where it was put.
		if tick > 4 and before.length() > ROLLS_AT:
			var rolled := Vector3(before.x, maxf(before.y, 0.0), before.z).length_squared()
			var fair := sqrt(maxf(0.0, rolled - 2.0 * gravity * maxf(0.0, here.y - was.y)))
			var cost := 1.0 - after.length() / maxf(fair, 0.01)
			if cost > found.cost:
				found.merge({"cost": cost, "raw": 1.0 - after.length() / before.length(), "before": before.snappedf(0.1),
						"after": after.snappedf(0.1), "at": here.snappedf(0.1), "inside": inside}, true)
		# On its way out over the edge.
		if inside < 0.0 and tick > hz * 0.25 and found.up == 0.0:
			found.up = maxf(after.y, 0.01)
		before = after
		was = here
		if tick > hz and inside < -3.0:
			break
	return found


func _lower(drop: float) -> void:
	EventGround.lower_roof(roof, drop)
	if T.plant_active("--plant-wedge"):
		CaveSides.sink_to(roof.sides, 1.0)


# From the middle of the hole to its edge.
func _reach(way: Vector2) -> float:
	return minf(HALF.x / maxf(absf(way.x), 0.001), HALF.y / maxf(absf(way.y), 0.001))
