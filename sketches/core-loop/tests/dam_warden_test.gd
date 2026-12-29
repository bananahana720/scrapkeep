# smoke: solo timeout=300s
extends SceneTree

# PLANT --plant-no-call -> [the sign swells once and stays]: the sign does not swell when the water starts
# PLANT --plant-always-swollen -> [before the water runs its sign stands calm at the edge]: it is large all the time
# PLANT --plant-sign-gone -> [the sign swells once and stays]: it goes out 0.6 s after the water starts
# PLANT --plant-two-at-first -> [attackers for a ball that rolls and for one that stands, in each phase of the fight]: the crowd's row lets two strike at once in the first phase
# PLANT --plant-still-extra -> [attackers for a ball that rolls and for one that stands, in each phase of the fight]: one more machine comes to a ball that stands still in every phase
# PLANT --plant-no-knock -> [it knocks the drum up the yard: for a second it is drawn before the ball, farther and farther, and never on it]: a counting blow leaves the drum hanging where it was
# PLANT --plant-river-goes -> [at the lens the river is drawn, and the drum only while it flies from a blow]: the river is hidden with the drum at the lens

const Game := preload("res://src/game.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Flume := preload("res://src/combat/warden_flume.gd")
const Intent := preload("res://src/movement/intent.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const T := preload("res://tests/support/t.gd")
const Count := preload("res://src/combat/dam_count.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const FightRoom := preload("res://src/combat/fight_room.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
# How long the last wave is watched after the win.
const SINK_LOOK := 1.0
var t := T.new("dam_warden_test")
var game
var writes := 0
var phases := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	await physics_frame
	_sight_lines()
	var bulb := game.beacon.get_node("FresnelCore") as MeshInstance3D
	# The centre ride passes within a metre of this bulb at full charge.
	var clear_to := bulb.visibility_range_begin - bulb.visibility_range_begin_margin
	t.check("lit beacon clears the eight metre chase boom in both directions",
		clear_to >= 8.0 and bulb.visibility_range_begin_margin > 0.0 and bulb.visibility_range_begin <= 12.0)
	var w = game.flow.warden
	var d = w.mount_driver
	t.check("Dam row selects its own driver", d is Dam and w.chunks_left() == 3)
	var rig = game.ctx.terrain.park_rows(1).landmark.get_node("DamRig")
	rig.jam_gates(7.0)
	var p = game.player
	p.reset_to(game.ctx.terrain.drop_point(0, 570, 1.1))
	game.ctx.spawner.strike(w, "ram", 400.0)
	for i in 65:
		await physics_frame
	t.eq("dry impact leaves all three", w.chunks_left(), 3)
	t.check("external boiler reaches the parked winch", d.count.jammed and d.count.duration == 7.0)
	for tick in 4 * Engine.physics_ticks_per_second:
		if d.sheet_live():
			break
		await physics_frame
	t.check("door is open", d.sheet_live())
	await _roll_out(w, d)
	game.run.damage(1000000.0, "warden")
	await physics_frame
	game.flow.retry_stage()
	await physics_frame
	await physics_frame
	w = game.flow.warden
	var next = w.mount_driver
	t.check("death clears held water", next != d and not next.count.broken and not next.sheet_live() and w.chunks_left() == 3)
	# Recorded diagonal entry from the yard. The ball crosses the seam
	# between the left and middle lanes before it reaches the eye.
	# The fight has begun in the run-up before that.
	for i in 12:
		p.reset_to(game.ctx.terrain.drop_point(-24.0, 520.0, 1.05))
		game.camera.snap(Vector3.BACK)
		await physics_frame
	t.check("the fight begins in the run-up", game.flow.engaged())
	p.reset_to(game.ctx.terrain.drop_point(-15.24, 549.19, 1.05), Vector3(6.31, 3.22, 20.89))
	for i in Engine.physics_ticks_per_second * 2:
		await physics_frame
		if w.chunks_left() == 2:
			break
	t.check("diagonal first ride follows the arrival", w.chunks_left() == 2, str(p.shown_position()))
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var other = game.flow.warden
	t.check("Flume starts a fresh three chunks", other.mount_driver is Flume and other.chunks_left() == 3 and other.variant == "meltdown")
	var bar := _aim_from(other, other.global_position + Vector3(0, 0, -24))
	t.check("a Warden with a guard keeps its cross and the hook's grip", bar.get("body") == other and Harpoon.warden_guarded(bar), str(bar))
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	t.check("new stage resets the count", d != next and d.count.lane == 0 and not d.count.broken and d.count.phase == 1)
	await _wakes(w)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _passes(hz)
	Engine.physics_ticks_per_second = rate
	w = await _again()
	await _late(w)
	w = await _again()
	await _no_hook(w)
	w = await _again()
	await _shrugs(w)
	await _dial(w)
	w = await _again()
	await _glances(w)
	await _way(await _again())
	w = await _again()
	d = w.mount_driver
	p.body().velocity_setting.connect(func(): writes += 1)
	game.events.fight_phase_changed.connect(func(_fight, phase, total): phases.append([phase, total]))
	if T.plant_active("--plant-two-at-first"):
		w.spec = w.spec.merged({"crowd": w.spec.crowd.merged({"by_phase": [{"attackers": 2}, {}, {}]}, true)}, true)
	if T.plant_active("--plant-still-extra"):
		w.spec = w.spec.merged({"crowd": w.spec.crowd.merged({"still_extra": 1}, true)}, true)
	game.ctx.spawner.strike(w, "ram", 400.0)
	var limits := [await _limits(w)]
	for i in 2:
		await _roll(w, d, i)
		limits.append(await _limits(w))
	t.eq("attackers for a ball that rolls and for one that stands, in each phase of the fight", limits, [[1, 1], [1, 1], [1, 1]])
	var helper = game.ctx.spawner.spawn_enemy("plated_brute", game.ctx.terrain.drop_point(9, 556, 1.2))
	var view = _winch(w)
	await _roll(w, d, 2)
	var watched: int = await _sinks(view)
	t.check("the last blow throws the helpers down", is_instance_valid(helper) and helper.knockdown_left() > DamRide.STILL)
	t.eq("boiler after second chunk", phases, [[1, 3], [2, 3], [3, 3]])
	t.check("no draft on the last impact", not game.build.gates.visible and not game.flow.presenting_gates())
	var dry := true
	var asked := ""
	for i in int((DamRide.STILL - 0.1) * Engine.physics_ticks_per_second) - watched:
		await physics_frame
		dry = dry and not game.flow.ride_carrying()
		asked += game.flow.objective_text()
	t.check("the Warden falls and the opening stays empty", not game.build.gates.visible and game.build.gates.keep_clear_rects().is_empty())
	t.check("no water takes the ball while the wreck lies there", dry)
	t.eq("and nothing is asked of the player", asked, "")
	for i in int(0.2 * Engine.physics_ticks_per_second):
		await physics_frame
	t.check("choice returns after the quiet", game.flow.presenting_gates() and game.build.gates.visible)
	await _floor_lamps(await _again())
	await _wreck(game.ctx.terrain.drop_point(4, 604, 1.05), Vector3.ZERO, "ball at the wall")
	await _wreck(game.ctx.terrain.drop_point(0, 572, 1.05), Vector3.BACK * 25.0, "ball at 25 m/s")
	await _wreck(game.ctx.terrain.drop_point(0, 580, 1.05), Vector3(18, 0, -18), "ball turning away at 25 m/s")
	game.free()
	quit(t.verdict())


# The bar and the fight begin with a ball that has rolled into the yard and has the Warden before it,
# or with any blow that lands on it.
func _wakes(w) -> void:
	var p = game.player
	var hz := Engine.physics_ticks_per_second
	t.check("the beacon does not stand before the Warden's face", not game.beacon.visible)
	_place(24.0, Vector3.BACK)
	for i in 6:
		await physics_frame
	t.check("a ball in the air above the yard does not start the fight", not game.flow.engaged())
	_place(1.05, Vector3.FORWARD)
	var d = w.mount_driver
	var health: float = game.run.hp
	var quiet := true
	for i in 60 * hz:
		if i % (5 * hz) == 0:
			_place(1.05, Vector3.FORWARD, Vector3.BACK * 9.0)
		await physics_frame
		quiet = quiet and not game.flow.engaged() and d.count.time == 0.0 and not d.sheet_live() and d.vent.remaining <= 0.0
	t.check("a minute in the yard without a look at it leaves it asleep, dark and dry", quiet, str([game.flow.engaged(), d.count.time]))
	t.check("and it takes no health", game.run.hp >= health)
	# From the run-up: behind the foot of the water a shot does not start it (dam_front_start_test.gd).
	_place(1.05, Vector3.FORWARD)
	await physics_frame
	game.ctx.spawner.strike(w, "bolt", 5.0)
	await physics_frame
	t.check("a shot from behind the camera starts the fight", game.flow.engaged())
	w = await _again()
	_place(1.05, Vector3.FORWARD)
	p.reset_to(_hung(w) + Vector3.FORWARD * 4.0, Vector3.BACK * 12.0)
	for i in hz / 10:
		await physics_frame
	t.check("a ball that touches it unseen starts the fight", game.flow.engaged())
	w = await _again()
	game.world.locks.lock_state = "armed"
	_place(1.05, Vector3.BACK)
	for i in 6:
		await physics_frame
	t.check("a ball in the yard that sees it starts the fight, crew job or not", game.flow.engaged(), str(w.family_point_at()))


# A ball that crosses the beacon's ring without waking the Warden, in the air or with its look elsewhere, leaves the
# beacon as it was. From beyond the run-up the Warden then stays asleep, seen or not.
func _passes(hz: int) -> void:
	var p = game.player
	var ring = game.flow.beacon
	for way in ["thrown over it 8 m up", "rolling through it with the look away"]:
		var w = await _again()
		var thrown: bool = way.begins_with("thrown")
		var look := Vector3.BACK if thrown else Vector3.FORWARD
		var from: Vector3 = game.ctx.terrain.drop_point(0, ring.global_position.z - ring.radius + 4.0, 8.0 if thrown else 1.05)
		p.reset_to(from, Vector3(0, 7, -60) if thrown else Vector3.FORWARD * 30.0)
		var crossed := 0
		var lowest := INF
		for i in 3 * hz:
			game.camera.snap(look)
			await physics_frame
			var ball: Vector3 = p.shown_position()
			crossed += int(ring.in_ring(ball))
			if (ball - w.home).slide(Vector3.UP).length() > float(w.get_meta("engage_radius")):
				break
			lowest = minf(lowest, ball.y - game.ctx.terrain.height(ball.x, ball.z))
		t.check("%d Hz, a ball %s crosses the ring" % [hz, way], crossed > 1 and (lowest > Dam.YARD_LOW) == thrown, "%d ticks, %.1f m at its lowest" % [crossed, lowest])
		p.reset_to(game.ctx.terrain.drop_point(0, w.global_position.z - 110.0, 1.05))
		for i in hz / 2:
			game.camera.snap(Vector3.BACK)
			await physics_frame
		t.check("%d Hz, and nothing starts from outside" % hz, Dam.in_picture(w) and not game.flow.engaged() and ring.phase == ring.IDLE, str([game.flow.engaged(), ring.phase]))
		# As far in as the run-up goes: behind the foot of the water the Warden waits (dam_front_start_test.gd).
		var inside: Vector3 = game.ctx.terrain.drop_point(0, minf(ring.global_position.z - ring.radius + 4.0, w.mount_driver.foot(w).z - 1.0), 1.05)
		print("RING centre %.1f radius %.1f, ball at %.1f, in the ring %s" % [ring.global_position.z, ring.radius, inside.z, ring.in_ring(inside)])
		p.reset_to(inside)
		for i in 6:
			game.camera.snap(Vector3.BACK)
			await physics_frame
		t.check("%d Hz, while a ball on the ground inside still starts it" % hz, game.flow.engaged())


# Waits for the next picture, until everything that moves with it has moved. Returns the physics steps before it:
# several on a slow computer, so whoever waits for game time counts these and not the pictures.
func _picture() -> int:
	var before := Engine.get_physics_frames()
	await process_frame
	var last := create_tween()
	last.tween_interval(0.0)
	await last.finished
	return Engine.get_physics_frames() - before


func _place(above: float, look: Vector3, speed := Vector3.ZERO) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(0, 530, above), speed)
	game.camera.snap(look)


# How many machines may strike at once: at a ball that rolls and at one that has stood still, before the first lamp.
func _limits(w) -> Array:
	var out := []
	for stands in [false, true]:
		for i in int((FightRoom.STILL_S + 0.5) * Engine.physics_ticks_per_second):
			w.mount_driver.count.time = -2.0
			_place(1.05, Vector3.BACK, Vector3.ZERO if stands else Vector3.LEFT * 9.0)
			await physics_frame
		out.append(FightRoom.cap(99))
	return out


func _again():
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	return game.flow.warden


func _aim_from(w, at: Vector3) -> Dictionary:
	var p = game.player
	p.reset_to(at)
	game.camera.snap((w.global_position - at) * Vector3(1, 0, 1))
	var eye: Vector3 = at + (at - w.global_position).normalized() * 6.0 + Vector3.UP
	return game.aim_along(eye, eye.direction_to(w.global_position)).duplicate()


# While the Warden stands, the vent at the edge of the yard throws nobody out of it, and from anywhere in the yard
# the foot of the next water is the place to go.
func _way(w) -> void:
	var hz := Engine.physics_ticks_per_second
	var p = game.player
	var d = w.mount_driver
	var vent = game.world.contraptions[1].launchers.filter(func(l): return l.spec.id == Dam.YARD_VENT)[0]
	_place(1.05, Vector3.BACK)
	for i in 6:
		await physics_frame
	t.check("the vent is shut while the Warden stands", vent.lid != null and vent.lid.visible and not vent.ring.visible and not vent.arm.visible)
	var highest := func(seconds: float) -> float:
		var most := -INF
		p.reset_to(vent.mouth + Vector3.UP * 0.5)
		for i in int(seconds * hz):
			await physics_frame
			most = maxf(most, p.shown_position().y - vent.mouth.y)
		return most
	var rose: float = await highest.call(5.0)
	t.check("and a ball on it stays down", rose < 3.0, "%.1f m" % rose)
	t.check("the fight goes on from there", game.flow.engaged())
	d.count.time = -1.0
	var go: Array = game.hud.edge_markers.targets().filter(func(mark): return mark.has("go"))
	t.check("from the vent the gate that opens next is marked", go.size() == 1 and (go[0].at - d.gate(w)).slide(Vector3.UP).length() < 0.1, str(go))
	t.check("with a sign on the mark", go.size() == 1 and go[0].icon != "")
	d.count.time = Count.COUNT + 0.1
	t.check("while the water runs its gate is still the mark", w.where_now() == d.gate(w) and d.plate_targets(w).is_empty())
	d.riding = true
	t.check("on the water the drum is", w.where_now() == null and d.plate_targets(w).size() == 1)
	d.riding = false
	await _behind(w)
	w.hp = 0.0
	for i in 2:
		await physics_frame
	t.check("once it has fallen the vent has its ring, its steam and its landing back", (vent.lid == null or not vent.lid.visible) and vent.ring.visible and vent.arm.visible and vent.guide.visible)
	rose = await highest.call(5.0)
	t.check("and throws a ball again", rose > 10.0, "%.1f m" % rose)


# The ball stands in the yard with the dam behind the lens. The water that starts there calls at the edge.
func _behind(w) -> void:
	var p = game.player
	var d = w.mount_driver
	var hz := Engine.physics_ticks_per_second
	var marks = game.hud.edge_markers
	var at_edge := func() -> Array:
		return marks.shown().filter(func(mark): return mark.has("head")).map(func(mark): return mark.head)
	# How large the sign is drawn, 1 while it is calm. Not there: 0.
	var swell := func() -> float:
		if at_edge.call() != ["dam"] or T.plant_active("--plant-sign-gone") and d.count.time > Count.COUNT + 0.6:
			return 0.0
		if T.plant_active("--plant-always-swollen"):
			return 1.3
		var signs: Array = marks.shown().filter(func(mark): return mark.has("head"))
		return 1.0 if T.plant_active("--plant-no-call") else signs[0].get("swell", 1.0)
	# The sign swells by the clock of the pictures. Told in game time, a busy computer cannot skip its peak.
	var clock_was: bool = SimClock.movie_input
	SimClock.movie_input = true
	for look in [Vector3.FORWARD, Vector3.LEFT]:
		_place(1.05, look)
		# The yard slopes to the water: a ball nobody holds rolls until that place is in the picture.
		# How the sign hands over to the mark in the picture is not looked at here: that waits for the signs step.
		var stands: Vector3 = p.shown_position()
		var ran := 0
		while ran < hz:
			d.count.time = -1.0
			p.reset_to(stands)
			game.camera.snap(look)
			ran += await _picture()
		var calm: float = swell.call()
		t.eq("before the water runs its sign stands calm at the edge", calm, 1.0)
		d.count.time = Count.COUNT
		ran = 0
		var called := -1
		var largest := 0.0
		var kept := true
		while ran < hz:
			p.reset_to(stands)
			game.camera.snap(look)
			ran += await _picture()
			var now: float = swell.call()
			called = ran if now > 1.0 and called < 0 else called
			kept = kept and now > 0.0
			largest = maxf(largest, now)
		t.check("water that starts out of the picture calls with it within 0.2 s", d.sheet_live() and called >= 0 and called <= 0.2 * hz, "%d steps, %s" % [called, at_edge.call()])
		t.check("the sign swells once and stays", kept and largest > 1.2 and swell.call() == 1.0, "kept %s, largest %.2f, %s" % [kept, largest, marks.shown()])
	SimClock.movie_input = clock_was
	# Onto the water with the lens still looking out.
	d.count.time = Count.COUNT + 0.1
	var foot: Vector3 = d.foot(w)
	p.reset_to(game.ctx.terrain.drop_point(foot.x, foot.z + 1.0, 1.05), Vector3.BACK * 30.0)
	var heads := []
	var right := true
	var rode := 0
	var led := 0
	while rode < hz:
		game.camera.snap(Vector3.FORWARD)
		var steps: int = await _picture()
		rode += steps
		if steps == 0:
			continue
		if not d.riding:
			break
		heads.append(at_edge.call())
		led += steps if heads[-1] == ["dam"] else 0
		# High on the water the ball passes the drum, and a lens that looks out then has the part to strike in the picture.
		var cam := root.get_viewport().get_camera_3d()
		var strike: Vector3 = w.family_point_at()
		var picture := root.get_viewport().get_visible_rect().grow(marks.EDGE_HIDE_INSET)
		var needs_none := not cam.is_position_behind(strike) and picture.has_point(cam.unproject_position(strike))
		right = right and (heads.size() <= 2 or heads[-1] == ["dam"] or (needs_none and heads[-1].is_empty()))
	t.check("once the ball is on the water the pin leads to the drum", led > 10 and right, "%d steps, %s" % [led, heads])


# Its drum has no guard to break, so it wears no cross and the hook neither offers nor bites it.
func _no_hook(w) -> void:
	t.check("an aim that holds the drum wears no cross either", not Harpoon.warden_guarded({"body": w}))
	for gap in [16.0, 26.0, 38.0]:
		var at: Vector3 = game.ctx.terrain.drop_point(w.global_position.x, w.global_position.z - gap, 1.05)
		var aim := _aim_from(w, at)
		t.check("%d m before the drum: no cross and no grip" % gap, aim.get("body") != w and not Harpoon.warden_guarded(aim), str(aim))
		w.set_meta("guardless", false)
		aim = _aim_from(w, at)
		t.check("%d m before the drum: with a guard the same aim would hold it" % gap, aim.get("body") == w and Harpoon.warden_guarded(aim), str(aim))
		w.set_meta("guardless", true)
	var p = game.player
	p.source.hold = {"harpoon_held": true}
	var at: Vector3 = game.ctx.terrain.drop_point(0, 550, 1.05)
	p.reset_to(at)
	game.camera.snap(Vector3.LEFT)
	var wall := at + Vector3(-14, 9, 0)
	p.grapple_to(wall, Vector3.RIGHT)
	var kept: bool = p.kit.hooked
	var bite: Vector3 = p.kit.anchor
	for i in Engine.physics_ticks_per_second:
		game.camera.snap(Vector3.LEFT.slerp(Vector3.BACK, minf(1.0, 2.0 * i / Engine.physics_ticks_per_second)))
		await physics_frame
		kept = kept and p.kit.hooked and p.kit.anchor.is_equal_approx(bite)
	t.check("a hook that holds something else keeps it while the aim crosses the drum", kept)
	p.source.hold = {}


# What the water did not carry is answered, and never like a hit that counted.
func _shrugs(w) -> void:
	var view = _winch(w)
	var d = w.mount_driver
	var hz := Engine.physics_ticks_per_second
	_place(1.05, Vector3.BACK)
	game.ctx.spawner.strike(w, "bolt", 1.0)
	for i in 2 * hz:
		await physics_frame
	for blow in ["ram", "slam"]:
		_place(1.05, Vector3.BACK)
		d.count.time = -2.0
		game.ctx.spawner.strike(w, blow, 300.0)
		var away := 0.0
		var swings := 0
		var was := 0.0
		var vfx = game.presentation.vfx
		var sprays: int = vfx.spawned.get("impact_spray", 0)
		var kicks := func() -> int: return game.presentation.juice.hook_log.count(["kick", "enemy_struck"])
		var kicked: int = kicks.call()
		for i in int(1.7 * hz):
			if i == int(0.3 * hz):
				game.ctx.spawner.strike(w, blow, 300.0)
			await physics_frame
			var now: float = view.wreck_at().z - w.family_point_at().z
			away = maxf(away, now)
			swings += int(now > 1.0 and was <= 1.0)
			was = now
		t.check("a %s on the dry drum: it swings away once and hangs still again" % blow, away > 7.0 and swings == 1 and absf(was) < 0.1, str([away, swings, was]))
		t.eq("a %s on the dry drum breaks nothing" % blow, w.chunks_left(), 3)
		t.eq("a %s on the dry drum throws no spray and no kick" % blow, [vfx.spawned.get("impact_spray", 0) - sprays, kicks.call() - kicked], [0, 0])
	game.ctx.spawner.strike(w, "bolt", 300.0)
	var still := 0.0
	for i in hz / 2:
		await physics_frame
		still = maxf(still, view.wreck_at().z - w.family_point_at().z)
	t.check("a shot does not swing it", still < 0.1, "%.1f m" % still)
	d.count.time = -2.0
	game.player.reset_to(_hung(w) + Vector3.FORWARD * 4.0, Vector3.BACK * 6.0)
	var touched := 0.0
	for i in hz / 2:
		await physics_frame
		touched = maxf(touched, view.wreck_at().z - w.family_point_at().z)
	t.check("a ball that jumps into the dry drum is answered too", touched > 7.0 and w.chunks_left() == 3, "%.1f m" % touched)
	for i in 2 * hz:
		await physics_frame
	d.count.time = Count.COUNT
	game.player.reset_to(game.ctx.terrain.drop_point(d.foot(w).x, d.foot(w).z + 1.0, 1.05), Vector3.BACK * 24.0)
	for i in 2 * hz:
		if w.chunks_left() < 3:
			break
		await physics_frame
	var near := INF
	var ahead := []
	for i in hz:
		await physics_frame
		var to: Vector3 = (w.family_point_at() if T.plant_active("--plant-no-knock") else view.wreck_at()) - game.player.shown_position()
		near = minf(near, to.length())
		if i % (hz / 4) == 0:
			ahead.append(snappedf(to.z, 0.1))
	t.check("a blow that counts is not shrugged off", w.chunks_left() == 2 and not view.shrugs(), str([w.chunks_left(), view.shrugs()]))
	t.check("it knocks the drum up the yard: for a second it is drawn before the ball, farther and farther, and never on it", near > 4.5 and ahead[1] > ahead[0] + 3.0 and ahead[3] > ahead[1], str([near, ahead]))
	var pool: MeshInstance3D = view.find_child("YardWater", true, false)
	if T.plant_active("--plant-river-goes"):
		pool.set_meta(NearLens.OWN_RULE, false)
	var hood: MeshInstance3D = view.find_child("Headlamp_1", true, false)
	for flies: bool in [true, false]:
		var lens := Camera3D.new()
		root.add_child(lens)
		lens.global_position = view.wreck_at() + Vector3.FORWARD * 3.0
		var near_lens := NearLens.new()
		for i in 3:
			near_lens.step([w], lens, w.global_position, 1.0)
		t.eq("at the lens the river is drawn, and the drum only while it flies from a blow" + (" (it flies)" if flies else ""), [near_lens.hides(hood), near_lens.hides(pool)], [not flies, false])
		near_lens.clear()
		lens.free()
		for i in hz:
			await physics_frame


# The slats leave a gap for the eye while water stands at a gate, and at no other time.
func _dial(w) -> void:
	var shutter = _winch(w).find_children("*", "MultiMeshInstance3D", true, false).filter(func(node): return node.has_method("shut"))[0]
	var d = w.mount_driver
	var hz := Engine.physics_ticks_per_second
	game.player.reset_to(game.ctx.terrain.drop_point(w.home.x, w.home.z - 90.0, 1.05))
	d.count.time = 1.0
	var since := 0
	var was: bool = d.sheet_live()
	var wrong := 0
	var seen := {}
	for i in 8 * hz:
		await physics_frame
		since = since + 1 if d.sheet_live() == was else 0
		was = d.sheet_live()
		if since > hz * 0.3:
			seen[was] = true
			wrong += int((shutter.shut() < 1.0) != was)
	t.eq("the eye is shut without water and shines with it", [seen.size(), wrong], [2, 0])


# Shots and the hook glance off the drum where it is drawn.
func _glances(w) -> void:
	var view = _winch(w)
	var glance = view.find_children("*", "Node", false, false).filter(func(node): return node.has_signal("ticked"))[0]
	var p = game.player
	var hz := Engine.physics_ticks_per_second
	var ticks := []
	glance.ticked.connect(func(at: Vector3): ticks.append(at))
	for kind in ["bolt", "ram"]:
		t.check("a %s that costs it nothing shows no damage" % kind, w.judge_hit(kind, 300.0, false, 0).get("absorbed", false))
	var at: Vector3 = game.ctx.terrain.drop_point(0, 552, 1.05)
	p.reset_to(at)
	game.camera.snap(Vector3.BACK)
	for i in hz / 2:
		w.mount_driver.count.time = -2.0
		await physics_frame
	var health: float = w.hp
	var ball: Vector3 = p.shown_position()
	var past := func(aside: float) -> Vector3:
		return ball + (view.wreck_at() + Vector3.RIGHT * aside - ball) * 1.5
	game.events.shot_fired.emit("rapid_laser", ball, past.call(0.0))
	for i in hz / 2:
		await physics_frame
	t.check("a shot at the drum ticks once, on its shell", ticks.size() == 1 and absf(ticks[0].distance_to(view.wreck_at()) - 4.6) < 0.5, str(ticks))
	ticks.clear()
	for i in hz:
		game.events.shot_fired.emit("rapid_laser", ball, past.call(0.0))
		await physics_frame
	t.check("a stream of shots does not rattle", ticks.size() in [5, 6, 7], str(ticks.size()))
	for i in hz / 2:
		await physics_frame
	ticks.clear()
	game.events.shot_fired.emit("rapid_laser", ball, past.call(8.0))
	game.events.shot_fired.emit("rapid_laser", ball, ball.lerp(view.wreck_at(), 0.5))
	for i in hz / 2:
		await physics_frame
	t.eq("a shot past it or short of it does not", ticks.size(), 0)
	game.events.shot_fired.emit("rapid_laser", ball, past.call(6.5))
	for i in hz / 2:
		await physics_frame
	t.check("one close beside it does, on its shell", ticks.size() == 1 and absf(ticks[0].distance_to(view.wreck_at()) - 4.6) < 0.5, str(ticks))
	# The answer has to be seen from where players try it, in a picture 1280 wide.
	for gap in [40.0, 60.0, 80.0]:
		p.reset_to(game.ctx.terrain.drop_point(w.home.x, view.wreck_at().z - gap, 1.05))
		for i in hz:
			w.mount_driver.count.time = -2.0
			_look_at_drum(view)
			await physics_frame
		ball = p.shown_position()
		var way: Vector3 = ball.direction_to(view.wreck_at())
		ticks.clear()
		game.events.shot_fired.emit("claw_sweep", ball, ball + way * 19.0)
		for i in hz:
			await physics_frame
		t.eq("from %d m a claw's sweep is not answered" % gap, ticks.size(), 0)
		# No further than the fox's lightning is aimed.
		game.events.shot_fired.emit("forked_lead", ball, ball + way * minf(gap, 60.0))
		var seen := Vector2.ZERO
		for i in hz:
			await physics_frame
			for streak in glance.flying():
				seen = seen.max(_in_picture(streak))
		t.check("from %d m a shot at the drum is seen to fly off it" % gap, ticks.size() == 1 and seen.x > 40.0 and seen.y > 4.0, "%d ticks, %s px" % [ticks.size(), seen])
		t.eq("and then nothing of it is left", glance.flying().size(), 0)
	p.reset_to(at)
	for i in 4 * hz:
		w.mount_driver.count.time = -2.0
		_look_at_drum(view)
		# Some guns want a press for each shot.
		p.source.hold = {"fire_held": i > hz and i % 30 < 20}
		if i > hz and i % 30 == 0:
			p.source.press = {"fire_pressed": true}
		await physics_frame
	p.source.hold = {}
	t.check("the pilot's own gun is answered too", ticks.size() > 1 and w.hp == health and w.chunks_left() == 3, str(ticks.size()))
	p.reset_to(game.ctx.terrain.drop_point(w.home.x, w.home.z - 44.0, 1.05))
	for i in hz:
		w.mount_driver.count.time = -2.0
		_look_at_drum(view)
		await physics_frame
	ticks.clear()
	p.source.press = {"harpoon_pressed": true}
	var arrives := 0
	for i in hz:
		_look_at_drum(view)
		await physics_frame
		arrives += int(ticks.is_empty())
	t.check("the rope is seen on its way before that", arrives > 0.2 * hz and arrives < 0.6 * hz, "%d ticks" % arrives)
	t.eq("the hook slides off with the same tick", ticks.size(), 1)
	game.camera.snap(Vector3.LEFT)
	for i in 2 * hz:
		await physics_frame
	p.source.press = {"harpoon_pressed": true}
	for i in hz:
		await physics_frame
	t.eq("and not when it was thrown elsewhere", ticks.size(), 1)
	var ropes := []
	glance.thrown.connect(func(to: Vector3): ropes.append(to.distance_to(p.shown_position())))
	for throw in [[70.0, 1], [100.0, 0]]:
		p.reset_to(game.ctx.terrain.drop_point(w.home.x, view.wreck_at().z - throw[0], 1.05))
		for i in hz:
			w.mount_driver.count.time = -2.0
			_look_at_drum(view)
			await physics_frame
		ropes.clear()
		ticks.clear()
		# No gate has been asked for yet.
		w.mount_driver.count = Count.new()
		p.source.press = {"harpoon_pressed": true}
		for i in hz:
			w.mount_driver.count.time = minf(w.mount_driver.count.time, -1.0)
			_look_at_drum(view)
			await physics_frame
		t.check("a hook thrown at the drum from %d m: the rope is %sseen, falls short and wakes nothing" % [throw[0], "" if throw[1] else "not "],
			ropes.size() == throw[1] and ropes.all(func(far): return absf(far - p.tuning.f("rope_range")) < 1.5) and ticks.is_empty()
			and w.mount_driver.count.duration < Count.ASKED_OPEN, str([ropes, ticks, w.mount_driver.count.duration]))


# How long and how thick a streak is drawn, in pixels of a picture 1280 wide.
func _in_picture(streak: Node3D) -> Vector2:
	var lens := root.get_viewport().get_camera_3d()
	var size := root.get_viewport().get_visible_rect().size
	var tail := streak.global_position
	var tip := streak.to_global(Vector3.FORWARD * streak.get_child(0).mesh.height)
	if not (lens.is_position_in_frustum(tail) and lens.is_position_in_frustum(tip)):
		return Vector2.ZERO
	var thick: float = streak.get_child(0).mesh.top_radius * 2.0 * streak.scale.x
	return Vector2(lens.unproject_position(tail).distance_to(lens.unproject_position(tip)),
		lens.unproject_position(tail).distance_to(lens.unproject_position(tail + lens.global_basis.x * thick))) * 1280.0 / size.x


# The drum rises with a camera that looks up, so the look closes in on it.
func _look_at_drum(view) -> void:
	var want: Vector3 = game.camera.aim_origin().direction_to(view.wreck_at())
	var now: float = asin(game.camera.aim_forward().y)
	game.camera.snap(Vector3.BACK, clampf(now + 0.2 * (asin(want.y) - now), -1.0, 1.0))


# Where the shut drum hangs over a ball that comes under it.
func _hung(w) -> Vector3:
	var at: Vector3 = w.mount_driver.crest(w)
	return Vector3(at.x, w.mount_driver.HANGS, at.z)


func _winch(w):
	if w.has_node("GateWinch"):
		return w.get_node("GateWinch")
	var view := Winch.new()
	w.add_child(view)
	w.mount_driver.bind_winch(view)
	view.build(w)
	return view


# The chase lens rides low: a floor lamp the ball has reached would lie across the ball in the picture.
func _floor_lamps(w) -> void:
	var lamps: Array = _winch(w).find_children("Chevron", "MeshInstance3D", true, false)
	var p = game.player
	# One gate at a time, as after the first ride.
	w.mount_driver.count = Count.new()
	for z in [518.0, 528.0, 536.0]:
		p.reset_to(game.ctx.terrain.drop_point(w.home.x, z, 1.05))
		game.camera.snap(Vector3.BACK)
		var ahead := 0
		var behind := 0
		var waited := 0
		while waited < Engine.physics_ticks_per_second / 2:
			waited += await _picture()
		var ball: Vector3 = p.shown_position()
		for lamp in lamps:
			if lamp.is_visible_in_tree():
				ahead += int(lamp.global_position.z > ball.z)
				behind += int(lamp.global_position.z < ball.z - 0.5)
		t.eq("ball at z %d: the lamps before it lie there, those it has passed do not" % z, [ahead, behind], [ceili((540.5 - z) / 7.0) if z > 526.0 else 3, 0])


# The winner is on the last wave. It sinks away under them as a picture, and the ball flies on as if there were none.
# Returns how many physics steps that took.
func _sinks(view) -> int:
	var hz := Engine.physics_ticks_per_second
	var body = game.player.body()
	var from: Vector3 = body.linear_velocity
	var full: float = view.wave_high()
	var began := Engine.get_physics_frames()
	var later := [from]
	var note := func() -> void:
		if Engine.get_physics_frames() - began <= int(0.3 * hz) + 1:
			later[0] = body.linear_velocity
	physics_frame.connect(note)
	var ran := 0
	var stood_for := 0
	var high := full
	var evenly := true
	while ran < int(SINK_LOOK * hz):
		var steps: int = await _picture()
		ran += steps
		var was := high
		high = view.wave_high()
		stood_for += steps if high > 0.0 else 0
		evenly = evenly and high <= was and was - high < full * 0.1 * maxi(steps, 1)
	physics_frame.disconnect(note)
	var stood := stood_for / float(hz)
	var slowed := Vector2(from.x, from.z).distance_to(Vector2(later[0].x, later[0].z))
	var fell: float = from.y - later[0].y
	t.check("the last wave sinks for more than half a second", full > 3.0 and stood > 0.5 and evenly and high == 0.0, str([full, stood, evenly]))
	t.check("and neither carries nor slows the ball", slowed < 0.5 and fell > 0.3 * 20.0, str([from, slowed, fell]))
	return ran


# The torn-off drum may not come down on the ball or fill the picture.
func _wreck(at: Vector3, speed: Vector3, label: String) -> void:
	var w = await _again()
	var view = _winch(w)
	var p = game.player
	p.reset_to(at, speed)
	game.camera.snap(speed if speed != Vector3.ZERO else Vector3.BACK)
	await physics_frame
	view.release(w.world_root, p, game.events)
	var nearest := INF
	var most := 0.0
	for i in int(DamRide.STILL * Engine.physics_ticks_per_second):
		await physics_frame
		if not is_instance_valid(view):
			break
		var drum: Vector3 = view.wreck_at()
		if i > 0.2 * Engine.physics_ticks_per_second:
			nearest = minf(nearest, drum.distance_to(p.shown_position()))
		var lens := root.get_viewport().get_camera_3d()
		var gap := lens.global_position.distance_to(drum)
		if gap >= Winch.WRECK_NEAR and lens.is_position_in_frustum(drum):
			var tall := Dam.CORE_RADIUS / (gap * tan(deg_to_rad(lens.fov * 0.5)))
			most = maxf(most, PI * 0.25 * tall * tall * 9.0 / 16.0)
	t.check(label + ": the wreck never comes down on the ball", nearest > Dam.CORE_RADIUS + 1.0, "%.1f m" % nearest)
	t.check(label + ": the wreck covers less than a third of the picture", most < 1.0 / 3.0, "%.2f" % most)
	t.check(label + ": the wreck has nothing to stop a ball with",
		view.find_children("*", "CollisionObject3D", true, false).is_empty() if is_instance_valid(view) else true)


# The yard's ground may turn a ball, the fight may not. Roll it out from the doors at 25 m/s with no key
# held, once with the fight's driver taken off and then with it on, in the dry and in the flooded yard.
func _roll_out(w, d) -> void:
	w.set_mount_driver(null)
	var ground: Dictionary = await _south(null)
	w.set_mount_driver(d)
	t.check("the open ground lets a ball roll out south", ground.at.z < 495.0 and ground.v.z < -15.0, str(ground))
	for phase in [1, 2]:
		d.count.phase = phase
		var fight: Dictionary = await _south(d)
		var label := "phase %d " % phase
		t.check(label + "leaves a ball that rolls south alone", fight.at.distance_to(ground.at) < 1.5
			and fight.v.distance_to(ground.v) < 1.5, str([fight, ground]))
		t.check(label + "counts the way back from the doors and its end", fight.back and not d.in_backwash())
	d.count.phase = 1


func _south(d) -> Dictionary:
	var p = game.player
	p.reset_to(game.ctx.terrain.drop_point(13, 584, 1.05), Vector3.FORWARD * 25.0)
	var back := false
	for tick in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		if d != null:
			d.vent.cooldown = 1.0
			back = back or d.in_backwash()
		if p.shown_position().z < 490.0:
			break
	return {"at": p.shown_position(), "v": p.planar_velocity(), "back": back}


# Whoever sets off from rest a second after the gate has opened still gets up: the water stays for a ball on it.
func _late(w) -> void:
	var p = game.player
	var d = w.mount_driver
	var hz := Engine.physics_ticks_per_second
	game.ctx.spawner.strike(w, "bolt", 1.0)
	for tick in hz * 10:
		if d.count.time >= Count.COUNT + 1.0:
			break
		await physics_frame
	p.reset_to(game.ctx.terrain.drop_point(d.foot(w).x, d.foot(w).z - Count.LAMP_RUN, 1.05))
	game.camera.yaw = PI
	p.source.hold = {"move": Vector2.UP * -1.0}
	for tick in hz * 6:
		await physics_frame
		if w.chunks_left() < 3:
			break
	p.source.hold.clear()
	t.check("a late start from rest still reaches the drum", w.chunks_left() == 2, str([p.shown_position(), d.count.time]))


func _roll(w, d, i: int) -> void:
	var p = game.player
	var hz := Engine.physics_ticks_per_second
	# Drive out from the doors like a player: back down the yard, then the brake.
	for tick in hz * 20:
		var out: bool = p.shown_position().z < d.foot(w).z
		if out and not d.in_backwash():
			break
		game.camera.yaw = PI
		p.source.hold = {"brake_held": true} if out else {"move": Vector2.UP}
		await physics_frame
	t.check("ride %d starts once the way back from the doors has ended" % (i + 1),
		p.shown_position().z < d.foot(w).z and not d.in_backwash(), str(p.shown_position()))
	# The gate moves on after every opening, so the lane counts once its lamps are lit.
	for tick in hz * 20:
		if d.count.lit_steps() > 0 and d.count.time < maxf(Count.COUNT, Count.COUNT + d.count.duration - 5.0):
			break
		await physics_frame
	var base: Vector3 = d.foot(w)
	# The wave is lower than the drum: it lifts the ball a little, and they meet before its crest.
	var rests := 1.0
	var line := Vector3(base.x, 0, base.z - Count.LAMP_RUN)
	if i == 2:
		line.x += -20.0 if "--left" in OS.get_cmdline_user_args() else 20.0
	p.reset_to(game.ctx.terrain.drop_point(line.x, line.z, 1.05))
	game.camera.yaw = PI
	p.source.hold = {"move": Vector2.UP * -1.0}
	writes = 0
	var peak := 0.0
	var arrival := 0.0
	var start: int = w.chunks_left()
	for tick in hz * 6:
		await physics_frame
		var at: Vector3 = p.shown_position()
		if at.z >= base.z and arrival == 0.0:
			arrival = p.planar_velocity().length()
		peak = maxf(peak, at.y)
		if not is_instance_valid(w) or w.chunks_left() < start:
			break
	p.source.hold.clear()
	var label := "ride %d" % (i + 1)
	t.check(label + " reaches the water fast enough from rest without boost", arrival >= Count.SKIM, str(arrival))
	t.check(label + " lift without velocity writes", peak > rests + 0.1 and writes == 0, str([peak, rests, writes]))
	t.check(label + " costs one chunk", (not game.flow.sealed if i == 2 else w.chunks_left() == start - 1), str(p.shown_position()))


# A separate lens samples the three approaches without changing gameplay aim.
func _sight_lines() -> void:
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.fov = 75.0
	for lane in [-1, 0, 1]:
		var low := INF
		var visible := true
		for pitch in [-0.30, 0.0, 0.22]:
			for gap in range(12, 46):
				var height := 10.0 * pow(maxf(0.0, 1.0 - gap / 34.0), 2.0)
				var ball := Vector3(lane * 22.0, height + 1.0, 578.0 - gap)
				var drum := Vector3(ball.x, 16.0, 578.0)
				lens.rotation = Vector3(pitch, PI, 0)
				lens.global_position = ball + Vector3.UP * 0.8 + lens.basis.z * 8.0
				var eye := Winch.framed_eye(lens, ball, drum)
				var top := lens.unproject_position(ball + Vector3.UP).y
				var bottom := lens.unproject_position(ball - Vector3.UP).y
				var edge := lens.unproject_position(eye - Vector3.UP * 4.6).y
				low = minf(low, (top - edge) / (bottom - top))
				visible = visible and lens.is_position_in_frustum(eye)
		t.check("lane %d eye clear over 12–45 m" % lane, visible and low >= 0.5, str(low))
	lens.free()
