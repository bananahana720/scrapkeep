# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_rig.gd"

# Stay or go (src/world/stay_place.gd) in the two parks that have a row. A fast ball through the thing raises one
# step and a slow one none; staying on it is one hit; the Warden fight shuts it; each step sends the row's machines
# from the side of their place, with no more health; a job done after a step leaves a find; the pot is paid once, when
# the Warden falls; a stage entered again starts clean; and the waits are the same at 60, 90 and 120 Hz.
# Evidence limit: the rules and the wiring. Whether staying tempts a player is for a played run.

const ParkSchema := preload("res://src/world/park/park_schema.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("stay_place_test")
	_rows()
	await _enter(2, false)
	t.check("a park without a row has no place and keeps its yard bell", _place() == null and g.world.locks.offers_bell())
	await _enter(5, false)
	await _hits()
	await _company()
	await _pot()
	await _enter(6, false)
	await _storm()
	g.free()
	quit(t.verdict())


func _rows() -> void:
	for name in ["park_islands", "park_crown"]:
		var park: Dictionary = ParkSchema.read_file("res://src/world/park/%s.json" % name).data
		t.eq(name + " loads clean", ParkSchema.describe(ParkSchema.validate(park)), "")
		for plant in [
			["no steps", "range", func(r): r.steps = []],
			["four steps", "range", func(r): r.steps.append(r.steps[0])],
			["a step nobody comes with", "company", func(r): r.company.pop_back()],
			["an unknown machine", "reference", func(r): r.company[0].kind = "nobody"],
			["waves without a breath", "range", func(r): r.company[0].every_s = 1],
			["a wave of nobody", "range", func(r): r.company[0].count = 0],
			["a step that is not there", "range", func(r): r.company.append(r.company[0].merged({"from_step": 9}, true))],
			["a call for no event", "reference", func(r): r.calls = [{"from_step": 1, "event": "nothing", "every_s": 0}]],
			["a find of no rarity", "enum", func(r): r.steps[0].find = "shiny"],
			["a thing without a model", "reference", func(r): r.hit.model = "nothing"],
		]:
			var bad: Dictionary = park.duplicate(true)
			var row: Dictionary = bad.stay_rows[0]
			plant[2].call(row)
			t.check("%s: %s fails as %s" % [name, plant[0], plant[1]],
				ParkSchema.validate(bad).any(func(e): return e.id == row.id and e.rule == plant[1]))
		var two: Dictionary = park.duplicate(true)
		two.stay_rows.append(two.stay_rows[0].merged({"id": "another"}, true))
		t.check(name + ": two places fail", ParkSchema.validate(two).any(func(e): return e.id == "stay_rows"))


# Send the ball through the thing at a speed, then well away from it.
func _pass(place: Node3D, speed: float) -> void:
	var at: Vector3 = place.hit_at() + Vector3.UP * 1.5
	g.player.reset_to(at + Vector3.RIGHT * 9.0, Vector3.ZERO)
	await physics_frame
	await physics_frame
	g.player.reset_to(at + Vector3.RIGHT * 2.0, Vector3.LEFT * speed)
	for i in 3:
		await physics_frame


func _hits() -> void:
	var place := _place()
	if not t.check("the park has its place", place != null):
		return
	var cruise: float = g.player.tuning.tier_cruise()
	t.check("nothing of it is solid", place.find_children("*", "CollisionObject3D", true, false).is_empty())
	await _pass(place, cruise * 0.3)
	t.eq("a slow touch raises nothing", place.step, 0)
	await _pass(place, cruise * 1.2)
	t.eq("a fast ball raises one step", place.step, 1)
	var speed: float = Vector2(g.player.state.velocity.x, g.player.state.velocity.z).length()
	t.check("and keeps its speed", speed >= cruise * 1.1, "%.1f of %.1f" % [speed, cruise * 1.2])
	for i in 30:
		g.player.reset_to(place.hit_at() + Vector3.UP * 1.5, Vector3.LEFT * cruise * 1.2)
		await physics_frame
	t.eq("rolling on the spot is still one hit", place.step, 1)
	await _pass(place, cruise * 1.2)
	await _pass(place, cruise * 1.2)
	t.eq("hit again and it goes up again", place.step, 3)
	await _pass(place, cruise * 1.2)
	t.eq("three steps and no more", place.step, 3)
	await _enter(5, true)
	t.eq("a retry starts clean", [_place().step, _place().pot.size(), g.world.director.risk_beacons], [0, 0, 0])
	g.events.enemy_struck.emit(g.flow.warden, "ram", 1.0)
	t.check("the fight shuts it", g.flow.engaged() and not _place().raise() and _place().step == 0)
	await _enter(5, true)


func _company() -> void:
	var hz := Engine.physics_ticks_per_second
	var waits := []
	for rate in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		await _enter(5, true)
		var place := _place()
		var director = g.world.director
		var health: float = director.hp_scale()
		g.player.reset_to(place.hit_at() + Vector3(-20, 1.5, 20), Vector3.ZERO)
		await physics_frame
		place.raise()
		t.check("more machines and no more health at %d Hz" % rate,
			director.risk_beacons == 1 and is_equal_approx(director.hp_scale(), health))
		var ticks := 0
		while director.arrivals.is_empty() and ticks < rate * 4:
			await physics_frame
			ticks += 1
		waits.append(float(ticks) / rate)
		var group: Dictionary = g.ctx.terrain.map().park.stay_rows[0].company[0]
		var kinds: Array = director.arrivals.map(func(a): return director.KIND_NAMES[a.kind])
		t.eq("the first step sends its machines at %d Hz" % rate, kinds, range(int(group.count)).map(func(_i): return group.kind))
		var ball: Vector3 = g.player.shown_position()
		var way: Vector2 = place.way(group, Vector2(ball.x, ball.z))
		t.check("from the side of their place at %d Hz" % rate, director.arrivals.all(func(a):
			return (a.at - Vector2(ball.x, ball.z)).normalized().dot(way) > 0.5), str(director.arrivals.map(func(a): return a.at)))
	t.check("the wait is the same at every rate", waits.max() - waits.min() <= 1.5 / 60.0, str(waits))
	Engine.physics_ticks_per_second = hz


func _pot() -> void:
	await _enter(5, true)
	var place := _place()
	g.events.activity_done.emit("cracked_cache", Vector3.ZERO)
	t.eq("a job before any step pays only itself", place.pot, [] as Array[String])
	place.raise()
	g.events.activity_done.emit("cracked_cache", Vector3.ZERO)
	place.raise()
	place.raise()
	g.events.activity_done.emit("hauler_bounty", Vector3.ZERO)
	var steps: Array = g.ctx.terrain.map().park.stay_rows[0].steps
	t.eq("each job after a step leaves that step's find", place.pot, [steps[0].find, steps[2].find] as Array[String])
	gained.clear()
	g.flow.unseal()
	var paid := gained.filter(func(row): return row[1] == "overtime").size()
	t.eq("the Warden falls and the pot is paid at once: two for the steps, two for the jobs", paid, 4)
	t.eq("then it is over", [place.step, place.pot.size(), g.world.director.risk_beacons], [0, 0, 0])
	t.check("and stays shut", not place.raise())
	await _enter(5, true)
	gained.clear()
	g.flow.unseal()
	t.eq("no step, no pot", gained.filter(func(row): return row[1] == "overtime").size(), 0)
	await _enter(5, true)
	t.check("the yard keeps no second pot", not g.world.locks.offers_bell())


func _storm() -> void:
	var park: Dictionary = g.ctx.terrain.map().park
	park.stay_rows[0].calls = [{"from_step": 1, "event": "needle_strikes", "every_s": 30}]
	await _enter(6, true)
	var place := _place()
	if not t.check("the Crown has its place", place != null):
		return
	var storm := func() -> Dictionary:
		return g.world.events.park_states().filter(func(s): return s.row.id == "needle_strikes")[0]
	t.eq("the event waits", int(storm.call().phase), 0)
	place.raise()
	var ticks := 0
	while int(storm.call().phase) == 0 and ticks < 5 * Engine.physics_ticks_per_second:
		await physics_frame
		ticks += 1
	t.check("a step can call an event row", int(storm.call().phase) > 0 and ticks < 3 * Engine.physics_ticks_per_second,
		"phase %s after %d ticks" % [storm.call().phase, ticks])
	park.stay_rows[0].calls = []
	await _strikes(park)


# The raised rod draws the storm's lightning, and the storm rests while a ball flies from the thrower its row names.
func _strikes(park: Dictionary) -> void:
	var bad: Dictionary = park.duplicate(true)
	bad.event_rows.filter(func(row): return row.id == "needle_strikes")[0].effect.rests_on = ["nothing"]
	t.check("a storm that rests on no thrower fails", ParkSchema.validate(bad).any(func(e): return e.id == "needle_strikes" and e.rule == "rests_on"))
	await _enter(6, true)
	var rod: Vector3 = _on_ground(park.stay_rows[0].strikes[0].at)
	t.check("the rod draws no lightning before a step", not await _drawn(rod))
	_place().raise()
	t.check("and does once a section is up", await _drawn(rod))
	for rests in [true, false]:
		var row: Dictionary = park.event_rows.filter(func(r): return r.id == "needle_strikes")[0]
		row.effect.rests_on = ["thrower_yard"] if rests else []
		await _enter(6, true)
		_place().raise()
		var fresh: int = await _throw()
		if rests:
			t.eq("no new strike in the flight from the second thrower", fresh, 0)
			var lay := await _lay_before_it_ended()
			t.check("the storm rests until the ball has lain where it landed, and no longer",
				absf(lay - 0.1) < 2.5 / Engine.physics_ticks_per_second, "%.2f s on the ground" % lay)
			t.check("and after the landing they go on", await _drawn(rod))
		else:
			t.check("without the field the same flight gets one, so the test can see it", fresh > 0)
	var carry = preload("res://src/world/events/carried_strike.gd").new([Vector3(0, 0, 20)] as Array[Vector3])
	carry.step(0.1, Vector3.ZERO, Vector3(0, 0, 14))
	var seconds := 0.0
	while carry.needle().is_finite() and seconds < 10.0:
		carry.step(0.1, Vector3.ZERO, Vector3(0, 0, 14), true)
		seconds += 0.1
	t.check("a strike that has begun its warning ends as ever", absf(seconds - 4.0) < 0.25, "%.1f s" % seconds)


# How long the ball has lain on the ground without a break when the storm's rest ends. It comes down at 46 m/s and may
# bounce, which takes as long as it takes. INF when the rest does not end.
func _lay_before_it_ended() -> float:
	var hz := Engine.physics_ticks_per_second
	var ground := 1
	for i in 5 * hz:
		if not g.world.strike_field().resting():
			return float(ground) / hz
		await physics_frame
		ground = ground + 1 if g.world.ride == null and g.player.state.grounded else 0
	return INF


# Roll towards the rod from 40 m and say whether the storm picks it. A strike it has begun elsewhere takes 4 s, longer
# than the ball needs, so that one is taken back first.
func _drawn(rod: Vector3) -> bool:
	g.world.strike_field().carry.reset()
	var from := rod + Vector3(0, 0, 40)
	from.y = g.ctx.terrain.height(from.x, from.z) + 1.5
	g.player.reset_to(from, Vector3(0, 0, -14))
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		if g.world.strike_field().carry.needle().is_equal_approx(rod):
			return true
	return false


# Ride the second thrower with a strike in the shell. How many ticks of the flight began a new strike?
func _throw() -> int:
	var field = g.world.strike_field()
	var mouth := Vector3(0, 0, -77)
	mouth.y = g.ctx.terrain.height(mouth.x, mouth.z) + 1.3
	g.player.reset_to(mouth + Vector3(0, 0, -20), Vector3.ZERO)
	await physics_frame
	field.carry.reset()
	field.carry.take()
	g.player.reset_to(mouth, Vector3(0, 0, 10))
	var ticks := 0
	while g.world.ride == null and ticks < 120:
		await physics_frame
		ticks += 1
	t.check("the thrower throws", g.world.ride != null)
	var fresh := 0
	var had: bool = field.carry.needle().is_finite()
	while (g.world.ride != null or not g.player.state.grounded) and ticks < 2400:
		await physics_frame
		ticks += 1
		var has: bool = field.carry.needle().is_finite()
		fresh += int(has and not had)
		had = has
	return fresh
