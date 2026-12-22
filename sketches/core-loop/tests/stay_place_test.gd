extends SceneTree

# Stay or go (src/world/stay_place.gd) in the two parks that have a row. A fast ball through the thing raises one
# step and a slow one none; staying on it is one hit; the Warden fight shuts it; each step sends the row's machines
# from the side of their place, with no more health; a job done after a step leaves a find; the pot is paid once, when
# the Warden falls; a stage entered again starts clean; and the waits are the same at 60, 90 and 120 Hz.
# Evidence limit: the rules and the wiring. Whether staying tempts a player is for a played run.

const EventDirector := preload("res://src/world/event_director.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const StayPlace := preload("res://src/world/stay_place.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("stay_place_test")
var g
var gained: Array = []


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	seed(5)
	_rows()
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	g.events.part_gained.connect(func(id: String, source: String): gained.append([id, source]))
	await physics_frame
	await _enter(2, false)
	t.check("a park without a row has no place and keeps its yard bell", _place() == null and g.world.locks.offers_bell())
	await _enter(5, false)
	await _hits()
	await _company()
	await _pot()
	await _enter(6, false)
	await _storm()
	await _event()
	g.free()
	quit(t.verdict())


func _enter(stage: int, retry: bool) -> void:
	# The Warden only stands in a park entered live; calm then keeps the ordinary waves away.
	g.ctx.calm = false
	g.flow.enter_stage(stage, Vector3.ZERO, retry)
	g.ctx.calm = true
	for i in 3:
		await physics_frame


func _place() -> Node3D:
	for child in g.world.get_children():
		if child is StayPlace and not child.is_queued_for_deletion():
			return child
	return null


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


# A place that owns an event, as the Pit will: the row the blast gets, with a slump of the Pit in the blast's stead.
const BLAST := {"id": "siren_crank", "hit": {"at": [-246, 70], "yaw_deg": 90, "reach_m": 3.5, "model": "world_one/overtime_sluice_wheel", "scale": 1.4},
	"event": {"id": "tailings_slump", "still_s": 3.0}, "steps": [{"find": "none"}, {"find": "rare"}, {"find": "relic"}],
	"company": [{"from_step": 2, "kind": "burrower", "count": 2, "from": [-296, 66], "every_s": 12.0},
		{"from_step": 3, "kind": "drill_crew", "count": 1, "from": [-268, 30], "every_s": 15.0}], "calls": []}


func _event() -> void:
	var park: Dictionary = g.ctx.terrain.map_for(3).park
	park["stay_rows"] = [BLAST.duplicate(true)]
	t.eq("a place that owns an event loads clean", ParkSchema.describe(ParkSchema.validate(park)), "")
	for plant in [
		["an event that is not there", "reference", func(r): r.event.id = "nothing"],
		["a later step for nothing", "find", func(r): r.steps[2].find = "none"],
		["a first step for nothing and no event", "find", func(r): r.erase("event")],
		["a paid step nobody comes with", "company", func(r): r.company.pop_back()],
		["an event that is off", "off", func(r): r.event.id = "bench3_drill_barge"],
		["a call for an event that is off", "off", func(r): r.calls = [{"from_step": 2, "event": "hoist_boiler", "every_s": 0}]],
	]:
		var bad: Dictionary = park.duplicate(true)
		plant[2].call(bad.stay_rows[0])
		t.check("%s fails as %s" % [plant[0], plant[1]], ParkSchema.validate(bad).any(func(e): return e.id == "siren_crank" and e.rule == plant[1]))
	var hz := Engine.physics_ticks_per_second
	var waits := []
	for rate in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		waits.append(await _siren(rate, 1))
	Engine.physics_ticks_per_second = hz
	t.check("one hit and the way opens after its warning, at every rate", waits.all(func(w): return w.took >= 6.0 and w.on_the_bar), str(waits))
	gained.clear()
	var stayed: Dictionary = await _siren(hz, 3)
	t.check("each hit while it waits gives it the whole warning again", stayed.took >= 8.0 + 6.0 and stayed.on_the_bar, str(stayed))
	var place := _place()
	t.check("it has begun, so no hit counts any more", not place.can_raise() and not place.raise())
	t.eq("nothing is paid while the rock moves", gained.size(), 0)
	for i in int(3.2 * hz):
		await physics_frame
	t.check("the finds come when it lies still", gained.any(func(row): return row[1] == "overtime"), str(gained))
	var paid := gained.size()
	g.flow.unseal()
	t.eq("and the Warden pays them no second time", gained.filter(func(row): return row[1] == "overtime").size(), paid)
	for rate in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		await _taken(rate)
		await _fought(rate)
		await _left(rate)
	Engine.physics_ticks_per_second = hz
	await _enter(3, true)
	g.events.enemy_struck.emit(g.flow.warden, "ram", 1.0)
	t.check("the way opens even in the Warden fight, and nobody can stay then", _place().raise() and not _place().raise())
	park.erase("stay_rows")


func _finds() -> int:
	return gained.filter(func(row): return row[1] == "overtime").size()


# Keep the ball at a spot until a thing is so, and say how long that took. -1 when it never was.
func _hold(at: Vector3, rate: int, most_s: float, until: Callable) -> float:
	for i in int(most_s * rate):
		if until.call():
			return float(i) / rate
		g.run.hp = 1000.0
		g.player.reset_to(at, Vector3.ZERO)
		await physics_frame
	return -1.0


func _slump() -> Dictionary:
	return g.world.events.park_states().filter(func(s): return s.row.id == BLAST.event.id)[0]


# A ball that stays where the rock will fall. A hit during the wait gives the whole warning and the whole wait again;
# when the event gives up, the steps, their finds and the call are still there, and all come once the ball has gone.
func _taken(rate: int) -> void:
	await _enter(3, true)
	var place := _place()
	var slump := _slump()
	var under := _on_ground([132, 136]) + Vector3.UP * 1.5
	gained.clear()
	place.raise()
	var held := await _hold(under, rate, 16.0, func(): return slump.waited_s >= 4.0)
	t.check("the event waits while the ball is in its place at %d Hz" % rate, held > 0.0 and slump.holding and not place.is_over())
	t.check("and a hit still counts then at %d Hz" % rate, place.raise() and place.raise() and place.step == 3)
	var risk: int = g.world.director.risk_beacons
	var gave_up := await _hold(under, rate, 20.0, func(): return slump.phase != EventDirector.ANNOUNCED)
	t.check("the hit gave it the whole warning and the whole wait again at %d Hz" % rate, gave_up >= 11.9 and not place.is_over(),
		"%.2f s" % gave_up)
	t.eq("it gives up and keeps the steps, the finds, the risk and the call at %d Hz" % rate,
		[place.step, place.pot.size(), g.world.director.risk_beacons, slump.phase, slump.pending], [3, 2, risk, EventDirector.WAITING, 1])
	# Its half minute until the next try is the director's own and is timed in park_events_test.
	slump.ready_s = g.world.events.stage_time
	var clear: Vector3 = place.hit_at() + Vector3(-12, 1.5, 0)
	var began := await _hold(clear, rate, 12.0, func(): return place.is_over())
	t.check("it comes with a whole new warning once the ball has gone at %d Hz" % rate, began >= 6.0 and _finds() == 0, "%.2f s" % began)
	await _hold(clear, rate, 6.0, func(): return _finds() > 0)
	t.check("and pays what was raised at %d Hz" % rate, _finds() > 0 and place.step == 0)


# A fight close to the Warden before the warning ends holds the event back. The Warden's fall then pays the stay, once,
# and the way still opens after it.
func _fought(rate: int) -> void:
	await _enter(3, true)
	var place := _place()
	var slump := _slump()
	var near := _on_ground([0, 215]) + Vector3.UP * 1.5
	for i in 3:
		place.raise()
	var told := await _hold(near, rate, 3.0, func(): return slump.phase == EventDirector.ANNOUNCED)
	t.check("three hits and the event is announced at %d Hz" % rate, told >= 0.0 and place.step == 3)
	g.events.enemy_struck.emit(g.flow.warden, "ram", 1.0)
	await _hold(near, rate, 8.0, func(): return place.is_over())
	t.eq("the fight holds it back, and the steps, the finds and the call stay at %d Hz" % rate,
		[place.is_over(), place.step, place.pot.size(), slump.phase, slump.pending], [false, 3, 2, EventDirector.WAITING, 1])
	gained.clear()
	g.flow.unseal()
	var paid := _finds()
	t.check("the Warden's fall pays it at %d Hz" % rate, paid > 0, str(gained))
	t.eq("then the stay is over at %d Hz" % rate, [place.step, place.pot.size(), g.world.director.risk_beacons, place.raise()], [0, 0, 0, false])
	var clear: Vector3 = place.hit_at() + Vector3(-12, 1.5, 0)
	var after := await _hold(clear, rate, 32.0, func(): return slump.phase == EventDirector.LIVE)
	t.check("the way still opens, after the quiet, at %d Hz" % rate, after >= EventDirector.PARK_QUIET_S, "%.2f s" % after)
	await _hold(clear, rate, 4.0, func(): return false)
	t.eq("and pays nothing more at %d Hz" % rate, _finds(), paid)


# The event has begun, the Warden falls and the way out is taken, all before the rock lies still. The pot is paid on
# leaving, once, with the panel in hand, and not to anyone who has to do the stage again.
func _left(rate: int) -> void:
	await _siren(rate, 3)
	gained.clear()
	g.flow.unseal()
	t.eq("the Warden's fall does not pay a stay whose rock still moves at %d Hz" % rate, _finds(), 0)
	var panels: int = g.run.panels.size()
	g.events.reward_chosen.emit("")
	var paid := _finds()
	t.check("whoever leaves then is paid on leaving at %d Hz" % rate, paid > 0 and g.run.panels.size() == panels + 1, "%s, %d panels" % [gained, g.run.panels.size() - panels])
	for i in 4 * rate:
		await physics_frame
	t.check("and only once at %d Hz" % rate, _finds() == paid and g.run.stage == 4, "%d, stage %d" % [_finds(), g.run.stage])
	await _siren(rate, 3)
	gained.clear()
	await _enter(3, true)
	for i in 4 * rate:
		await physics_frame
	t.eq("a retry is no leaving at %d Hz" % rate, _finds(), 0)


# Start the event, hit again every 4 s until that many hits are in, and time it to its start.
# It starts on the first bar of the music after the whole warning since the last hit. Where the bars lie when the test
# begins to count is chance, so the wait itself may differ by up to a bar. That it is this bar may not.
func _siren(rate: int, hits: int) -> Dictionary:
	await _enter(3, true)
	var place := _place()
	var slump := _slump()
	var began: float = g.world.events.stage_time
	var due := -1.0
	var at: Vector3 = place.hit_at() + Vector3(-12, 1.5, 0)
	g.player.reset_to(at, Vector3.ZERO)
	place.raise()
	var ticks := 0
	while not place.is_over() and ticks < rate * 40:
		await physics_frame
		ticks += 1
		if due < 0.0 and slump.phase == EventDirector.ANNOUNCED:
			due = _bar_after_warning(slump) - began
		if ticks % (4 * rate) == 0 and place.step < hits:
			place.raise()
			due = _bar_after_warning(slump) - began
	var took := float(ticks) / rate
	return {"took": took, "due": due, "on_the_bar": due > 0.0 and took > due - 0.001 and took < due + 1.5 / rate}


func _bar_after_warning(slump: Dictionary) -> float:
	var bar: float = slump.context.bar_s
	var first: float = slump.context.bar_origin_s
	return first + ceilf((g.world.events.stage_time + 6.0 - first) / bar - 0.000001) * bar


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


func _on_ground(at: Array) -> Vector3:
	return Vector3(at[0], g.ctx.terrain.height(at[0], at[1]), at[1])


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
