extends SceneTree

const Rules := preload("res://src/boss/boss_rules.gd")
const Load := preload("res://src/boss/crane_load.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Kit := preload("res://src/movement/augment_kit.gd")
const Augments := preload("res://src/movement/augments.gd")
const Events := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")
const MAGNET := Vector3(0, 5, 0)
const THROAT := Vector3(14, 7, 0)
const AWAY := Vector3(0, 1, -10)
# PLANT --plant-patient -> [90 Hz a stalled phase changes after forty-five seconds]
# PLANT --plant-rigid-hook -> [90 Hz a minute pinned behind a ramp cannot wind up the grapple spring]
# PLANT --plant-endless-rope -> [90 Hz only a taut rope tears a load off, after the same time]
# PLANT --plant-short-ram -> [90 Hz a ram at first surface contact releases the handle]
var _t := T.new("brindle_load_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_impatient(hz)
		_snag(hz)
		_strain(hz)
		_fling(hz, true)
		_fling(hz, false)
	var works := Works.new()
	root.add_child(works)
	for i in 4:
		var valve := Node3D.new()
		works.add_child(valve)
		valve.position = Vector3.RIGHT.rotated(Vector3.UP, -(i + 0.5) * PI / 2.0) * 43.0
		valve.basis = Basis.looking_at(-valve.position.normalized()) * Basis(Vector3.RIGHT, PI / 2)
		works.vents.append(valve)
	# Plant a stopped ball and duplicate contact. Neither may open another sector.
	works.enter(2)
	for i in 4:
		var at := works.vents[i].global_position
		_t.check("resting on vent %d does nothing" % i, not works.open_vent(at, Vector3.ZERO))
		var pass_by: Vector3 = [Vector3.FORWARD, Vector3.BACK, at.normalized(), -at.normalized()][i]
		_t.check("a firm pass opens vent %d once from any direction" % i,
			works.open_vent(at, pass_by * 4.1) and not works.open_vent(at, at.normalized() * 14.0))
		for j in 4:
			_t.check("after %d vents, quarter %d matches its valve" % [i + 1, j], works.cooled(works.vents[j].global_position * 0.5) == (j <= i))
	works.enter(2)
	var last := works.vents.back() as Node3D
	var glance := Vector3.RIGHT * 8.0
	var side := last.global_position + Vector3.UP * (Works.WHEEL_REACH + 0.5)
	works.nudge(19.9, last)
	_t.check("a pass beyond the wheel misses", not works.open_vent(side, glance))
	works.nudge(0.11, last)
	_t.check("the whistle frees the pawls for a moving ball only",
		not works.open_vent(side, Vector3.ZERO) and works.open_vent(side, glance) and works.reminders == 1)
	works.free()
	quit(_t.verdict())


func _fling(hz: int, hooked: bool) -> void:
	var events := Events.new()
	root.add_child(events)
	var bundle := Load.new()
	root.add_child(bundle)
	bundle.build(events)
	var kit := Kit.new()
	var dt := 1.0 / hz
	bundle.lift(AWAY, 37)
	for i in hz:
		bundle.step(dt, MAGNET, THROAT, AWAY, Vector3.ZERO, kit)
	_t.check("%d Hz moving handle" % hz, bundle.collision_layer == Augments.GRAPPLE_HANDLE_MASK and not bundle.is_dead())
	var drive := Vector3.RIGHT * 15.0
	if hooked:
		Augments.attach(kit, AWAY, bundle.global_position, Vector3.ZERO, bundle)
		for i in hz / 2:
			bundle.step(dt, MAGNET, THROAT, AWAY, drive, kit)
		kit.drop_line("out_of_reach")
		events.line_state_changed.emit("broke", bundle, AWAY, "out_of_reach")
		bundle.step(dt, MAGNET, THROAT, AWAY, drive, kit)
		_t.check("%d Hz snapped line does not throw the load" % hz, not bundle.is_dead())
		Augments.attach(kit, AWAY, bundle.global_position, Vector3.ZERO, bundle)
		bundle.step(dt, MAGNET, THROAT, AWAY, drive, kit)
		kit.drop_line()
		events.line_state_changed.emit("let_go", bundle, AWAY, "")
		bundle.step(dt, MAGNET, THROAT, AWAY, drive, kit)
	else:
		bundle.step(dt, MAGNET, THROAT, bundle.global_position, Vector3.ZERO, kit)
		_t.check("%d Hz resting overlap cannot launch cargo" % hz, not bundle.is_dead())
		var edge := bundle.global_position - Vector3.RIGHT * 3.0
		bundle.step(dt, MAGNET, THROAT, edge - Vector3.RIGHT, drive, kit)
		_t.check("%d Hz a moving ball still short of the handle misses" % hz, not bundle.is_dead())
		if hz == 90 and T.plant_active("--plant-short-ram"):
			edge -= Vector3.RIGHT
		bundle.step(dt, MAGNET, THROAT, edge, drive, kit)
		_t.check("%d Hz a ram at first surface contact releases the handle" % hz, bundle.airborne())
	var contacts := 0
	var arrival := 0.0
	for i in hz * 4:
		if bundle.step(dt, MAGNET, THROAT, AWAY, drive, kit):
			contacts += 1
			arrival = (i + 1) * dt
	var expected := 1.05 if hooked else 2.65
	_t.check("%d Hz %s reaches the mouth exactly once" % [hz, "release" if hooked else "ram"],
		contacts == 1 and absf(arrival - expected) < dt * 1.1 and bundle.global_position.is_equal_approx(THROAT)
		and bundle.stolen == 37 and bundle.collision_layer == 0, str([arrival, contacts]))
	bundle.free()
	events.free()


# Keep the ball against the ramp face while the magnet crosses it, one load after another for a minute. The real
# grapple stays attached and its winch stays put until the load tears off.
func _snag(hz: int) -> void:
	var events := Events.new()
	root.add_child(events)
	var cargo := Load.new()
	root.add_child(cargo)
	cargo.build(events)
	var dt := 1.0 / hz
	var peak := 0.0
	var steady := true
	var pinned := 0
	var turns := 0
	while pinned < hz * 60 and turns < 120:
		var kit := Kit.new()
		var sway := func(tick: int) -> Vector3:
			return MAGNET + Vector3.FORWARD * (0.5 - 0.5 * cos(TAU * (tick / (hz * 10.0) + turns * 0.13))) * 12.0
		cargo.retire()
		cargo.lift(AWAY, 37)
		for i in hz:
			cargo.step(dt, sway.call(0), THROAT, AWAY, Vector3.ZERO, kit)
		var stuck := cargo.global_position + Vector3.BACK * 6.0
		Augments.attach(kit, stuck, cargo.global_position, Vector3.ZERO, cargo)
		var rope: float = kit.rope
		for i in hz * 2:
			var head: Vector3 = sway.call(i)
			cargo.step(dt, head, THROAT, stuck, Vector3.ZERO, kit)
			if cargo.airborne():
				break
			if hz == 90 and T.plant_active("--plant-rigid-hook"):
				cargo.global_position = head
			pinned += 1
			steady = steady and kit.hooked and cargo.hooked and kit.rope == rope
			peak = maxf(peak, stuck.distance_to(cargo.global_position) - rope)
		turns += 1
	_t.check("%d Hz a minute pinned behind a ramp cannot wind up the grapple spring" % hz,
		steady and pinned >= hz * 60 and peak < 0.31, "peak extension %.3f m over %d loads" % [peak, turns])
	cargo.free()
	events.free()


# Ten seconds on a rope that hangs through strain nothing, and a taut one tears the load off after the same time
# at every rate.
func _strain(hz: int) -> void:
	var events := Events.new()
	root.add_child(events)
	var cargo := Load.new()
	root.add_child(cargo)
	cargo.build(events)
	var kit := Kit.new()
	var dt := 1.0 / hz
	cargo.lift(AWAY, 37)
	for i in hz:
		cargo.step(dt, MAGNET, THROAT, AWAY, Vector3.ZERO, kit)
	Augments.attach(kit, AWAY, cargo.global_position, Vector3.ZERO, cargo)
	var near := AWAY + Vector3.BACK * 2.0
	for i in hz * 10:
		cargo.step(dt, MAGNET, THROAT, near, Vector3.ZERO, kit)
	var slack: bool = not cargo.airborne() and kit.hooked
	var torn := 0.0
	for i in hz * 3:
		cargo.step(dt, MAGNET, THROAT, AWAY + Vector3.FORWARD * 0.5, Vector3.ZERO, kit)
		torn += dt
		if cargo.airborne():
			break
	if hz == 90 and T.plant_active("--plant-endless-rope"):
		torn += 1.0
	_t.check("%d Hz only a taut rope tears a load off, after the same time" % hz, slack and absf(torn - Load.STRAIN) < 2.1 * dt and not kit.hooked,
		"on a slack one it stays %s, on a taut one %.3f s" % [slack, torn])
	cargo.free()
	events.free()


func _impatient(hz: int) -> void:
	var works := Works.new()
	root.add_child(works)
	var vent := Node3D.new()
	works.add_child(vent)
	works.vents.append(vent)
	works.enter(2)
	var dt := 1.0 / hz
	var elapsed := 45.0 if not (hz == 90 and T.plant_active("--plant-patient")) else 44.0
	works.nudge(dt, vent, elapsed - dt)
	var change := works.reminders == 0 and Works.impatience(45.0) == 0.0
	works.nudge(dt, vent, elapsed)
	works.nudge(dt, vent, elapsed + dt)
	change = change and works.reminders == 1 and works.open_vent(Vector3.UP * (Works.WHEEL_REACH + 0.5), Vector3.RIGHT * 8.0)
	change = change and Works.run_on(45.0) == Rules.CHARGE_OVERSHOOT and Works.run_on(48.0) > Works.run_on(45.0)
	# The scooter does not wait that long. He tires between twenty and thirty seconds and stays at his slowest.
	change = change and Works.pace({}, 60.0, 30.0, 20.0) < Works.pace({}, 60.0, 20.0, 20.0)
	change = change and Works.pace({}, 60.0, 30.0, 20.0) == Rules.SCOOTER_MIN_SPEED and Works.pace({}, 60.0, 48.0, 20.0) == Rules.SCOOTER_MIN_SPEED
	_t.check("%d Hz a stalled phase changes after forty-five seconds" % hz, change)
	works.free()
