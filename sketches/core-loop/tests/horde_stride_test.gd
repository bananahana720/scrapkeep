extends SceneTree

const T := preload("res://tests/support/t.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Counter := preload("res://src/combat/counter.gd")
const Combat := preload("res://src/combat/combat.gd")


class Runner:
	extends Enemy
	var decision_s := 0.0

	func end_attack() -> void:
		_clear_telegraph()

	func start(player, stand: Node3D) -> void:
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		add_child(shape)
		_setup_common(player, null, stand, func(): return true)
	func _physics_process(delta: float) -> void:
		var dt := should_step_lod(delta)
		if dt > 0.0:
			decision_s += dt
			_move(dt, Vector3.RIGHT * 3.0)


class Walker:
	extends Counter

	func start(player, stand: Node3D) -> void:
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		add_child(shape)
		_setup_common(player, null, stand, func(): return true)
		keep_far = 1.0
		attack_range = 0.0


class Flyer:
	extends "res://src/combat/winch_drone.gd"
	var decisions := 0
	var decision_s := 0.0

	func start(player, stand: Node3D) -> void:
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		add_child(shape)
		_setup_common(player, null, stand, func(): return true)

	func _physics_process(delta: float) -> void:
		var dt := should_step_lod(delta)
		if dt > 0.0:
			decisions += 1
			decision_s += dt
			_move(dt, Vector3.RIGHT * 3.0)


class Rogue:
	extends "res://src/combat/rogue.gd"

	func start(player, stand: Node3D) -> void:
		row = ROWS["rogue_tender"]
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		add_child(shape)
		_setup_common(player, null, stand, func(): return true)

	func _physics_process(delta: float) -> void:
		var dt := should_step_lod(delta)
		if dt > 0.0:
			_move(dt, Vector3.RIGHT * 3.0)


class Kite:
	extends "res://src/combat/kite_drone.gd"
	var air_checks := 0

	func start(player, stand: Node3D) -> void:
		_setup_common(player, null, stand, func(): return true)
		attack_range = 0.0

	func start_wake() -> void:
		_start_slipstream(global_position, Vector3.FORWARD)

	func _watch_air_ram() -> void:
		air_checks += 1
		super._watch_air_ram()


class Layer:
	extends "res://src/combat/jolt_layer.gd"

	func start(player, stand: Node3D) -> void:
		_setup_common(player, null, stand, func(): return true)
		attack_range = 0.0
		_rest = 2.0
		_boost_grace = 2.0

	func timers() -> Vector2:
		return Vector2(2.0 - _boost_grace, 2.0 - _rest)


# Like Combat, wake the body while the tree is already visiting physics callbacks.
class WakeDriver:
	extends Node
	var actors: Array[Enemy]
	var mode: String
	var elapsed := 0.0
	var ticks := 0
	var retired_at := 0.0

	func _physics_process(delta: float) -> void:
		ticks += 1
		elapsed += delta
		for body in actors:
			if ticks == 8:
				if mode == "shrink" or mode == "retired":
					body.set_lod_tier(Enemy.LodTier.NEAR)
					body.set_lod_horde_context(0, false)
					if mode == "retired":
						if body is Runner:
							retired_at = body.decision_s
						body.process_mode = Node.PROCESS_MODE_DISABLED
					continue
				if mode == "after":
					body.step_lod_due(delta, Engine.get_physics_frames())
				body.set_windup_fact_progress(0.25)
			if body.lod_tier == Enemy.LodTier.MID:
				body.step_lod_due(delta, Engine.get_physics_frames())


# The longest wait between two decisions, in ticks: of runners that kept their rank meanwhile, and of those that did not.
class Gaps:
	var longest := 0
	var longest_moved := 0
	var _runners: Array
	var _decided: Array[float] = []
	var _ticks: Array[int] = []
	var _ranks: Array[int] = []
	var _moved: Array[bool] = []

	func _init(runners: Array) -> void:
		_runners = runners
		for runner: Runner in runners:
			_decided.append(runner.decision_s)
			_ticks.append(0)
			_ranks.append(runner.lod_tier)
			_moved.append(false)

	func look() -> void:
		for i in _runners.size():
			var runner: Runner = _runners[i]
			_ticks[i] += 1
			_moved[i] = _moved[i] or runner.lod_tier != _ranks[i]
			_ranks[i] = runner.lod_tier
			if _moved[i]:
				longest_moved = maxi(longest_moved, _ticks[i])
			else:
				longest = maxi(longest, _ticks[i])
			if runner.decision_s != _decided[i]:
				_decided[i] = runner.decision_s
				_ticks[i] = 0
				_moved[i] = false


class Crowd:
	extends Combat
	func step(delta: float, runners: Array) -> void:
		_step_horde_lod(delta, runners)


func _initialize() -> void:
	_run.call_deferred()


func ball_position() -> Vector3:
	return Vector3(0.0, 1.0, -3.0)


static func _solid(stand: Node3D, centre: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	body.position = centre
	stand.add_child(body)


func _run() -> void:
	var t := T.new("horde_stride_test")
	var old_hz := Engine.physics_ticks_per_second
	var stand := Node3D.new()
	root.add_child(stand)
	_solid(stand, Vector3(0, -0.5, 0), Vector3(100, 1, 100))
	_solid(stand, Vector3(6.5, 1, 0), Vector3(1, 4, 100))
	_solid(stand, Vector3(6.5, 6.0, -12.0), Vector3(1.0, 4.0, 5.0))
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var crowd := Crowd.new()
		crowd.ctx = {"player": self}
		var runners: Array[Enemy] = []
		for i in 26:
			var runner := Runner.new()
			runner.position = Vector3(0, 0.51, i * 0.75)
			runner.start(self, stand)
			stand.add_child(runner)
			runners.append(runner)
		var dt := 1.0 / float(hz)
		for tick in 24:
			await physics_frame
			crowd.step(dt, runners)
		var near := runners.filter(func(runner: Enemy) -> bool: return runner.lod_tier == Enemy.LodTier.NEAR or runner.is_whole())
		t.eq("all close bodies are present at %d Hz" % hz, near.size(), 24)
		var start := near.map(func(runner): return runner.position.x)
		var gaps := Gaps.new(near)
		for runner in near:
			runner.soak(0.5)
		var error := 0.0
		for tick in hz:
			await physics_frame
			crowd.step(dt, runners)
			gaps.look()
			# From some 2 m before the wall on each takes its own steps, which this driver sees a tick later.
			for i in near.size():
				error = maxf(error, absf(near[i].position.x - start[i] - (tick + 1) * 3.0 * dt) - (3.0 * dt if tick >= int(hz * 0.6) else 0.0))
			if tick == int(hz / 3):
				t.check("every runner shows the active frost at %d Hz" % hz, near.all(func(runner): return runner.diegetic_status_active("frost")))
		t.check("all frost clears at %d Hz" % hz, near.all(func(runner): return not runner.diegetic_status_active("frost")))
		# Past the nearest eight one decides anew in every sixteenth tick, among them in every tenth or sooner. One that
		# changes places between the two can wait for both turns, once.
		var _steered: bool = t.check("every runner steers by its turn at %d Hz" % hz, gaps.longest <= 16 and gaps.longest_moved <= 26, "%d ticks, %d where the rank changed" % [gaps.longest, gaps.longest_moved])
		t.check("all near runners hold 3 m/s every tick at %d Hz" % hz, error < 0.002, "peak position error %.4f m" % error)
		for tick in hz:
			await physics_frame
			crowd.step(dt, runners)
		t.check("all near bodies stop against the wall at %d Hz" % hz, near.all(func(runner): return absf(runner.position.x - 5.5) < 0.01))
		runners[0].free()
		var flyer := Flyer.new()
		flyer.start(self, stand)
		stand.add_child(flyer)
		runners[0] = flyer
		for i in runners.size():
			runners[i].position = Vector3(0, 0.51, 70 + 2 * i if i < 14 else 210 + i)
		for tick in 72:
			await physics_frame
			crowd.step(dt, runners)
		var last := PackedVector3Array(runners.map(func(runner): return runner.position))
		var mid_error := 0.0
		var far_error := 0.0
		for tick in hz:
			await physics_frame
			crowd.step(dt, runners)
			for i in runners.size():
				var pos := runners[i].position
				var travel := Vector2(pos.x - last[i].x, pos.z - last[i].z)
				if i < 14:
					mid_error = maxf(mid_error, travel.distance_to(Vector2(3, 0) * dt))
				else:
					far_error = maxf(far_error, travel.distance_to(Vector2(0, -4.5) * dt))
				last[i] = pos
		t.check("ground and flying units both advance every tick at %d Hz" % hz, mid_error < 0.001, "peak step error %.4f m" % mid_error)
		t.check("all far runners close smoothly at %d Hz" % hz, far_error < 0.001, "peak step error %.4f m" % far_error)
		for runner in runners:
			runner.free()
		crowd.free()
		await _test_mini_boss(stand, hz, t)
		await _test_handoffs(stand, hz, t)
		await _test_hover(stand, hz, t)
		await _wake_during_tick(stand, hz, t)
	Engine.physics_ticks_per_second = old_hz
	stand.free()
	quit(t.verdict())


# A mini-boss close to the ball, behind 23 closer machines, steps every tick. In the crowd's batch it steps
# once in ten and turns by up to 100 degrees at once.
func _test_mini_boss(stand: Node3D, hz: int, t: T) -> void:
	var crowd := Crowd.new()
	crowd.ctx = {"player": self}
	var actors: Array = []
	for i in 26:
		var body = Runner.new() if i != 23 else Rogue.new()
		body.position = Vector3(0, 0.51, i * 0.75)
		body.start(self, stand)
		stand.add_child(body)
		actors.append(body)
	var dt := 1.0 / float(hz)
	for tick in 24:
		await physics_frame
		crowd.step(dt, actors)
	var runners: Array = actors.filter(func(body): return body is Runner and body.lod_tier == Enemy.LodTier.NEAR)
	t.check("the crowd round a mini-boss is batched at %d Hz" % hz, runners.any(func(body): return not body.is_physics_processing()))
	t.check("a mini-boss near the ball steps every tick at %d Hz" % hz,
		actors[23].lod_tier == Enemy.LodTier.NEAR and actors[23].is_physics_processing(),
		"tier %d, own step %s" % [actors[23].lod_tier, actors[23].is_physics_processing()])
	for body in actors:
		body.free()
	crowd.free()


func _wake_during_tick(stand: Node3D, hz: int, t: T) -> void:
	for mode in ["before", "after", "shrink", "retired"]:
		var driver := WakeDriver.new()
		driver.mode = mode
		driver.process_physics_priority = -1
		stand.add_child(driver)
		var runner := Runner.new()
		var crew := Layer.new()
		runner.start(self, stand)
		crew.start(self, stand)
		driver.actors = [runner, crew]
		for body in driver.actors:
			stand.add_child(body)
			body.position = Vector3(0.0, 5.0, 80.0)
			body.set_lod_tier(Enemy.LodTier.MID)
			body.set_lod_horde_context(30, true)
			body.note_player_bait()
		while driver.ticks < 13:
			await physics_frame
		if mode == "retired":
			t.near("a retired body stays still when the deferred wake arrives at %d Hz" % hz, runner.decision_s, driver.retired_at)
			runner.free()
			crew.free()
			driver.free()
			continue
		var want := driver.elapsed
		var tag := "%s at %d Hz" % [mode, hz]
		t.near("wake keeps the whole steering interval " + tag, runner.decision_s, want)
		t.near("wake moves once each tick " + tag, runner.position.x, want * 3.0)
		t.near("wake keeps the bait clock " + tag, runner.player_bait_age(), want)
		t.near("wake aligns crew and attack timers " + tag, crew.timers().distance_to(Vector2.ONE * want), 0.0)
		runner.free()
		crew.free()
		driver.free()


func _test_handoffs(stand: Node3D, hz: int, t: T) -> void:
	var dt := 1.0 / float(hz)
	var runner := Runner.new()
	runner.position = Vector3(-12.0, 0.51, 0.0)
	runner.start(self, stand)
	stand.add_child(runner)
	for tick in 10:
		await physics_frame
	runner.set_lod_horde_context(12, true)
	var first := runner.decision_s
	for tick in 10:
		runner.step_near_due(dt, Engine.get_physics_frames())
		if runner.decision_s > first:
			break
		await physics_frame
	var mark := runner.decision_s
	runner.note_player_bait()
	var pending := 0.0
	for tick in 6:
		await physics_frame
		var step := 1.0 / float([60, 120, 90][tick % 3])
		pending += step
		runner.step_near_due(step, Engine.get_physics_frames())
	t.check("six skipped decisions at %d Hz" % hz, mark > first and runner.decision_s == mark)
	var before := runner.position.x
	runner.set_lod_horde_context(0, true)
	# physics_frame fires before native updates. The wake frame already moved manually.
	await physics_frame
	t.near("no second movement on wake at %d Hz" % hz, runner.position.x, before)
	await physics_frame
	t.near("wake consumes exactly seven ticks at %d Hz" % hz, runner.decision_s - mark, pending + dt)
	t.near("bait age agrees on wake at %d Hz" % hz, runner.player_bait_age(), pending + dt)
	runner.set_lod_tier(Enemy.LodTier.MID)
	var slot := Engine.get_physics_frames()
	while (slot + 2) % 16 != runner.lod_slot_id() % 16:
		runner.step_lod_due(dt, slot)
		slot += 1
	runner.step_lod_due(dt, slot)
	mark = runner.decision_s
	before = runner.position.x
	var elapsed := 0.0
	for i in 16:
		var step := 1.0 / float([60, 120, 90][i % 3])
		elapsed += step
		runner.step_lod_due(step, slot + i + 1)
	t.near("mid decisions sum mixed ticks at %d Hz" % hz, runner.decision_s - mark, elapsed)
	t.near("mid moves once per mixed tick at %d Hz" % hz, runner.position.x - before, 3.0 * elapsed)
	runner.end_attack()
	before = runner.position.x
	runner.step_lod_due(dt, slot + 17)
	t.near("attack motion ends before the next decision at %d Hz" % hz, runner.position.x, before)
	runner.set_lod_tier(Enemy.LodTier.FAR)
	var origin := runner.position
	runner.step_lod_due(dt, Engine.get_physics_frames() + 10)
	t.near("far jump covers ten slots at %d Hz" % hz, runner.position.distance_to(origin), 45.0 * dt)
	runner.set_lod_tier(Enemy.LodTier.MID)
	before = runner.position.x
	runner.step_lod_due(dt, Engine.get_physics_frames() + 11)
	t.near("mid sets a heading on return at %d Hz" % hz, runner.position.x - before, 3.0 * dt)
	runner.free()

	for mid in [false, true]:
		var walker := Walker.new()
		walker.position = Vector3(0.0, 0.51, 20.0)
		walker.start(self, stand)
		stand.add_child(walker)
		for tick in 20:
			await physics_frame
		walker.set_lod_horde_context(12, true)
		if mid:
			walker.set_lod_tier(Enemy.LodTier.MID)
			walker.stun_left = Counter.STAGGER_WINDOW
		else:
			walker.stagger()
		var hold := walker.position.z
		for tick in 5:
			await physics_frame
			if mid:
				walker.step_lod_due(dt, Engine.get_physics_frames())
			else:
				walker.step_near_due(dt, Engine.get_physics_frames())
		var label := "%d Hz, mid=%s" % [hz, mid]
		t.check("a moving counter holds its ground at " + label, hold < 19.9 and absf(walker.position.z - hold) < 0.0001)
		t.near("stun starts on contact at " + label, walker.stun_left, Counter.STAGGER_WINDOW - 4.0 * dt)
		walker.set_lod_tier(Enemy.LodTier.NEAR)
		walker.set_lod_horde_context(0, true)
		walker.stun_left = dt
		walker.recover_left = 0.5
		walker.note_player_bait()
		walker.set_hitstop_frozen(true)
		await physics_frame
		walker.advance_frozen_time(dt)
		walker.set_hitstop_frozen(false)
		await physics_frame
		t.near("stun expiry and release tick recovery once at " + label, walker.recover_left, 0.5 - dt)
		t.near("the release tick advances the body clock at " + label, walker.player_bait_age(), dt)
		walker.free()


func _test_hover(stand: Node3D, hz: int, t: T) -> void:
	var dt := 1.0 / float(hz)
	var flyer := Flyer.new()
	flyer.position = Vector3(4.0, 5.5, -12.0)
	flyer.start(self, stand)
	stand.add_child(flyer)
	var kite := Kite.new()
	kite.position = Vector3(0.0, 7.0, 20.0)
	kite.start(self, stand)
	stand.add_child(kite)
	for body in [flyer, kite]:
		body.set_lod_horde_context(12, true)
		body.step_near_due(dt, Engine.get_physics_frames())
	var decisions := flyer.decisions
	var checks := kite.air_checks
	var start := flyer.position.x
	var error := 0.0
	for tick in 20:
		await physics_frame
		flyer.step_near_due(dt, Engine.get_physics_frames())
		kite.step_near_due(dt, Engine.get_physics_frames())
		error = maxf(error, absf(flyer.position.x - start - (tick + 1) * 3.0 * dt))
	t.check("hoverers share the ten-tick schedule at %d Hz" % hz,
		not flyer.is_physics_processing() and not kite.is_physics_processing() and flyer.decisions - decisions == 2)
	t.near("hover movement is continuous at %d Hz" % hz, error, 0.0)
	t.eq("air rams stay live between decisions at %d Hz" % hz, kite.air_checks - checks, 20)
	kite.start_wake()
	for tier in [Enemy.LodTier.MID, Enemy.LodTier.FAR]:
		kite.set_lod_tier(tier)
		var left := kite.slipstream_left
		for tick in 3:
			await physics_frame
			flyer.step_near_due(dt, Engine.get_physics_frames())
			kite.step_lod_due(dt, Engine.get_physics_frames())
		# The first scheduled frame was already consumed before the wake started.
		var count := 2 if tier == Enemy.LodTier.MID else 3
		t.near("slipstream stays live in tier %d at %d Hz" % [tier, hz], left - kite.slipstream_left, count * dt)
	kite.free()
	for tick in 40:
		await physics_frame
		flyer.step_near_due(dt, Engine.get_physics_frames())
	t.near("near hover still hits the wall at %d Hz" % hz, flyer.position.x, 5.5, 0.01)
	flyer.set_lod_tier(Enemy.LodTier.FAR)
	var slot := Engine.get_physics_frames()
	flyer.position = Vector3(0.0, 7.5, 210.0)
	for tick in range(1, 11):
		flyer.step_lod_due(dt, slot + tick)
	var dense := flyer.position
	flyer.position = Vector3(0.0, 7.5, 210.0)
	flyer.step_lod_due(dt, slot + 20)
	t.near("ten far hover ticks at %d Hz" % hz, 210.0 - dense.z, 45.0 * dt, 0.001)
	t.near("one sparse hover span matches all ten at %d Hz" % hz, flyer.position.distance_to(dense), 0.0, 0.001)
	t.check("the winch descends toward its hover height at %d Hz" % hz, dense.y < 7.5 and dense.y > 5.5)
	flyer.set_lod_tier(Enemy.LodTier.MID)
	await physics_frame
	flyer.step_lod_due(dt, Engine.get_physics_frames())
	var age := flyer.decision_s
	var waited := 0.0
	for tick in 5:
		await physics_frame
		flyer.step_lod_due(dt, Engine.get_physics_frames())
		waited += dt
	flyer.set_windup_fact_progress(0.25)
	flyer.step_lod_due(dt, Engine.get_physics_frames())
	t.check("a mid hover attack wakes immediately at %d Hz" % hz, flyer.is_physics_processing())
	await physics_frame
	await physics_frame
	t.near("mid to native hover keeps all elapsed time at %d Hz" % hz, flyer.decision_s - age, waited + dt)
	flyer.free()
