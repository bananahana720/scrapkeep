# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_event_rig.gd"
# guards: src/world/stay_place.gd _physics_process

# A place to stay that owns an event (src/world/stay_place.gd), played at 60, 90 and 120 Hz. The first hit starts the
# event and each later one gives it its whole warning again; it starts on the first bar of the music after that, and what
# was raised is paid once, when the rock lies still. What holds the event up is in stay_event_60, _90 and _120.
# Evidence limit: the rules and the wiring, in the Pit with a row and an event of its own that the game does not ship.

const ParkSchema := preload("res://src/world/park/park_schema.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("stay_event_test")
	await _event()
	g.free()
	quit(t.verdict())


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
	await _enter(3, true)
	g.events.enemy_struck.emit(g.flow.warden, "ram", 1.0)
	t.check("the way opens even in the Warden fight, and nobody can stay then", _place().raise() and not _place().raise())
	await _enter(3, true)
	place = _place()
	var beside: Vector3 = place.hit_at() + Vector3(-12, 1.5, 0)
	g.flow.unseal()
	await _hold(beside, hz, 1.5, func(): return false)
	t.eq("the Warden has fallen first: no plate closes the wheel, for a hit still opens the way", [place.closed(), place.can_raise()], [0.0, true])
	t.check("and it does", place.raise() and place.step == 1)
	await _hold(beside, hz, 1.5, func(): return false)
	t.eq("then no hit counts any more, and the plate closes it", [place.can_raise(), place.closed()], [false, 1.0])
	await _siren(hz, 3)
	gained.clear()
	g.events.player_died.emit()
	for i in 4 * hz:
		await physics_frame
	t.eq("whoever dies while the rock still moves is not paid", [g.flow.in_stage(), _finds()], [false, 0])
	park.erase("stay_rows")
