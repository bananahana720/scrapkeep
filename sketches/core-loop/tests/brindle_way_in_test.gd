extends SceneTree
# What he asks for can be done: the mark never leads into the red, two dangers do not come at once, and who tries
# the wrong thing is told so and shown the right one.
# PLANT --plant-burning-crate -> [90 Hz no crate comes down while a ring burns]
# PLANT --plant-idle-hold -> [90 Hz he still throws between the rings]
# PLANT --plant-short-outer -> [90 Hz the ring over the wheels always warns in full]
# PLANT --plant-outer-again -> [90 Hz the ring over the wheels never comes twice in a row]
# PLANT --plant-red-wheel -> [90 Hz a marked wheel and the straight way to it are dry]
# PLANT --plant-no-wheel -> [90 Hz a wheel is marked for half of the phase]
# PLANT --plant-shut-in -> [90 Hz who waits in the middle soon has a way out that lasts]
# PLANT --plant-sign-to-hull -> [90 Hz the sign leads to a wheel that stands, also while all lie in the red]
# PLANT --plant-late-words -> [90 Hz the words for the wall come before his first run, and end with his first crash]
# PLANT --plant-run-in-fire -> [90 Hz he never starts a run while the wall burns or is about to]
# PLANT --plant-short-run-mark -> [90 Hz his run warns long enough to roll clear of it]
# PLANT --plant-mute-admiral -> [90 Hz a shot at the admiral is answered with a dull mark, and he points once]
# PLANT --plant-deaf-aim -> [90 Hz a shot that falls short of him leaves no mark, and he points]
# PLANT --plant-at-machine -> [90 Hz nor does a shot at the machine]
# PLANT --plant-wide-admiral -> [90 Hz a shot away from him says nothing]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Toss := preload("res://src/boss/crate_toss.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const RIDE_S := 40.0
# Where he pours goes by turns, and the turns meet the place of the ball only after a while.
const LONG_RIDE_S := 80.0
const RIDES := [18.5, 26.0, 36.0]
const WAY_OUT_S := 4.0
const SHUT_IN_MOST_S := 20.0
# He looks for a wheel twenty times a second, so a mark may outlive the first red by that.
const LOOK_S := 0.12
const RUN_WARN_S := 2.3

var _t := T.new("brindle_way_in_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	for hz in [60, 90, 120]:
		_ride(hz)
		_middle(hz)
		_wall_words(hz)
		_wall_runs(hz)
		_admiral(hz)
	_game.free()
	quit(_t.verdict())


func _planted(hz: int, flag: String) -> bool:
	return hz == Engine.physics_ticks_per_second and T.plant_active(flag)


func _enter(phase: int) -> void:
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	if phase > 1:
		_boss.jump_to_phase(phase)


# Red on the floor at this spot, by the marks themselves. A crate over the ball does not count: each way leads out of it.
func _red(at: Vector3, ball: Vector3) -> bool:
	var spot := Vector3(at.x, _boss.arena.ground(at) + Tuning.RADIUS, at.z)
	return _boss.active_hazards().any(func(h): return h.contains(spot) and not (h.attack_id == Toss.ATTACK and h.contains(ball)))


func _way_red(from: Vector3, to: Vector3) -> bool:
	return range(21).any(func(i): return _red(from.lerp(to, i / 20.0), from))


func _rings() -> Array:
	return _boss.active_hazards().filter(func(h): return h.attack_id.begins_with("slag_ring"))


func _ride(hz: int) -> void:
	var dt := 1.0 / hz
	var burned := 0
	var crates := 0
	var short := 0
	var outer := 0
	var again := 0
	var led_in := 0
	var marked := 0
	var ticks := 0
	for radius in RIDES:
		_enter(2)
		var angle := 0.4
		var landed := {}
		var seen := {}
		var last := ""
		var red_for := 0.0
		for i in roundi(LONG_RIDE_S * hz):
			angle += 14.0 / radius * dt
			var ball: Vector3 = _boss.arena.point_at(angle, radius, Tuning.RADIUS)
			Harness.put_ball(_game, ball)
			_game.player.state.velocity = _boss.arena.tangent(angle) * 14.0
			_game.run.heal(1000.0)
			_boss.advance(dt)
			if _boss.phase != 2:
				break
			for h in _boss.active_hazards():
				if h.attack_id == Toss.ATTACK and h.is_live() and not landed.has(h.get_instance_id()):
					landed[h.get_instance_id()] = true
					crates += 1
					burned += 1 if _rings().any(func(ring): return ring.is_live()) or _planted(hz, "--plant-burning-crate") else 0
				if not h in _rings() or seen.has(h.get_instance_id()):
					continue
				seen[h.get_instance_id()] = true
				again += 1 if h.attack_id == "slag_ring_b" and (last == h.attack_id or _planted(hz, "--plant-outer-again")) else 0
				last = h.attack_id
				if h.attack_id == "slag_ring_b":
					outer += 1
					short += 1 if (0.9 if _planted(hz, "--plant-short-outer") else h.warn_seconds) < Rules.SLAG_WARN - 0.01 else 0
			if _boss.trace_snapshot().in_transition:
				continue
			ticks += 1
			var asked: Array = _boss.plate_targets()
			if asked.is_empty():
				red_for = 0.0
				continue
			marked += 1
			red_for = red_for + dt if _way_red(ball, asked[0].at) or _planted(hz, "--plant-red-wheel") else 0.0
			led_in += 1 if red_for > LOOK_S else 0
	if _planted(hz, "--plant-idle-hold"):
		crates = 0
	if _planted(hz, "--plant-no-wheel"):
		marked = 0
	_t.check("%d Hz no crate comes down while a ring burns" % hz, burned == 0, "%d of %d" % [burned, crates])
	_t.check("%d Hz he still throws between the rings" % hz, crates >= 18, "%d crates in %.0f s" % [crates, ticks * dt])
	_t.check("%d Hz the ring over the wheels always warns in full" % hz, short == 0 and outer >= 6, "%d of %d" % [short, outer])
	_t.check("%d Hz the ring over the wheels never comes twice in a row" % hz, again == 0, "%d of %d" % [again, outer])
	_t.check("%d Hz a marked wheel and the straight way to it are dry" % hz, led_in == 0, "%d of %d steps" % [led_in, marked])
	_t.check("%d Hz a wheel is marked for half of the phase" % hz, marked >= ticks * 0.5, "%.2f" % (float(marked) / ticks))


# In the middle of the bowl every way crosses every ring. A way out has to last as long as the roll to a wheel takes.
func _middle(hz: int) -> void:
	var dt := 1.0 / hz
	_enter(2)
	var angle := 0.4
	var held := 0.0
	var waited := 0.0
	var longest := 0.0
	var astray := 0
	var unmarked := 0
	for i in roundi(RIDE_S * 2.0 * hz):
		angle += 9.0 / 9.0 * dt
		Harness.put_ball(_game, _boss.arena.point_at(angle, 9.0, Tuning.RADIUS))
		_game.player.state.velocity = _boss.arena.tangent(angle) * 9.0
		_game.run.heal(1000.0)
		_boss.advance(dt)
		if _boss.trace_snapshot().in_transition:
			continue
		var open: bool = not _boss.plate_targets().is_empty() and not _planted(hz, "--plant-shut-in")
		held = held + dt if open else 0.0
		waited = 0.0 if held >= WAY_OUT_S else waited + dt
		longest = maxf(longest, waited)
		if not open:
			unmarked += 1
			var mark: Vector3 = _boss.ship.hull.global_position if _planted(hz, "--plant-sign-to-hull") else _boss.whereabouts()
			astray += 0 if _boss.works.vents.any(func(vent): return vent.visible and vent.global_position.distance_to(mark) < 3.0) else 1
	_t.check("%d Hz who waits in the middle soon has a way out that lasts" % hz, longest <= SHUT_IN_MOST_S, "%.1f s" % longest)
	_t.check("%d Hz the sign leads to a wheel that stands, also while all lie in the red" % hz, astray == 0 and unmarked > hz, "%d of %d" % [astray, unmarked])


func _wall_words(hz: int) -> void:
	_enter(3)
	Harness.put_ball(_game, _boss.arena.point_at(0.4, 40.0, Tuning.RADIUS))
	var first := INF
	var run := INF
	for i in roundi(10.0 * hz):
		_boss.advance(1.0 / hz)
		var at: float = _boss.phase_clock
		if _boss.plate_reading().stuck and first == INF:
			first = at + (20.0 if _planted(hz, "--plant-late-words") else 0.0)
		if _boss.charge_coming():
			run = at
			break
	_boss.works.score(3, _boss.ship.global_position)
	_t.check("%d Hz the words for the wall come before his first run, and end with his first crash" % hz,
		first < 1.0 and first < run and not _boss.plate_reading().stuck, "%.2f s, his run at %.2f s" % [first, run])


# Round the foot of the wall, as the words ask: his run and the burning iron take turns.
func _wall_runs(hz: int) -> void:
	_enter(3)
	var dt := 1.0 / hz
	var angle := 0.4
	var seen := {}
	var in_fire := 0
	var least := INF
	var fires := {}
	for i in roundi(RIDE_S * hz):
		angle += 14.0 / 44.0 * dt
		Harness.put_ball(_game, _boss.arena.point_at(angle, 44.0, Tuning.RADIUS))
		_game.player.state.velocity = _boss.arena.tangent(angle) * 14.0
		_game.run.heal(1000.0)
		_boss.advance(dt)
		if _boss.phase != 3:
			break
		var iron: Array = _boss.active_hazards().filter(func(h): return h.attack_id == "slag_ring_bank" and not h.is_done())
		for h in iron:
			fires[h.get_instance_id()] = true
		for h in _boss.active_hazards():
			if h.attack_id != "charge" or h.cued or seen.has(h.get_instance_id()):
				continue
			seen[h.get_instance_id()] = true
			in_fire += 1 if not iron.is_empty() or _planted(hz, "--plant-run-in-fire") else 0
			least = minf(least, 1.6 if _planted(hz, "--plant-short-run-mark") else h.warn_seconds)
	_t.check("%d Hz he never starts a run while the wall burns or is about to" % hz, in_fire == 0 and seen.size() >= 3 and fires.size() >= 2,
		"%d of %d runs, %d fires" % [in_fire, seen.size(), fires.size()])
	_t.check("%d Hz his run warns long enough to roll clear of it" % hz, least >= RUN_WARN_S and least < INF, "%.2f s" % least)


func _admiral(hz: int) -> void:
	_enter(1)
	var dt := 1.0 / hz
	for i in hz:
		_boss.advance(dt)
	# The words of the round's beginning have been read.
	var works: Works = _boss.works
	works.wait_anew()
	var begun := works.telling(1)
	var chair = _boss.arena.get_node("RiverIntake").chair
	var at: Vector3 = chair.middle()
	var from: Vector3 = _game.player.shown_position()
	var away := at if _planted(hz, "--plant-wide-admiral") else from + (from - at)
	_game.events.shot_fired.emit("rapid_laser", from, away)
	_t.check("%d Hz a shot away from him says nothing" % hz, _boss.works.dull_hits == 0 and not _boss.plate_reading().stuck,
		"%d" % _boss.works.dull_hits)
	# Nor does one at the machine itself, which is what counts here.
	var hull: Vector3 = at if _planted(hz, "--plant-at-machine") else _boss.ship.hull.global_position
	_game.events.shot_fired.emit("arc_caster", from, from.move_toward(hull, 4.0))
	_t.check("%d Hz nor does a shot at the machine" % hz, not chair.pointing() and not _boss.plate_reading().stuck)
	# A short tool aimed at him: nothing reached him, but the player has asked.
	if not _planted(hz, "--plant-deaf-aim"):
		_game.events.shot_fired.emit("arc_caster", from, from.move_toward(Vector3(at.x, from.y, at.z), 4.0))
	_t.check("%d Hz a shot that falls short of him leaves no mark, and he points" % hz,
		_boss.works.dull_hits == 0 and chair.pointing() and _boss.plate_reading().stuck, "%d" % _boss.works.dull_hits)
	var _asked := _t.check("%d Hz and the words come once more" % hz, works.telling(1) != begun)
	if not _planted(hz, "--plant-mute-admiral"):
		for i in 2:
			_game.events.shot_fired.emit("rapid_laser", from, at.lerp(from, -0.5))
	var points: bool = chair.pointing()
	var words: bool = _boss.plate_reading().stuck
	for i in roundi(4.0 * hz):
		_boss.advance(dt)
	from = _game.player.shown_position()
	_game.events.shot_fired.emit("rapid_laser", from, chair.middle())
	_t.check("%d Hz a shot at the admiral is answered with a dull mark, and he points once" % hz,
		points and words and _boss.works.dull_hits == 2 and not chair.pointing(),
		"points %s, words %s, %d marks" % [points, words, _boss.works.dull_hits])
