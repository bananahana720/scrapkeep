extends SceneTree

const T := preload("res://tests/support/t.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Combat := preload("res://src/combat/combat.gd")


class Runner:
	extends Enemy
	func start(player, stand: Node3D) -> void:
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		add_child(shape)
		_setup_common(player, null, stand, func(): return true)
	func _physics_process(delta: float) -> void:
		var dt := should_step_lod(delta)
		if dt > 0.0:
			_move(dt, Vector3.RIGHT * 3.0)


class Flyer:
	extends "res://src/combat/winch_drone.gd"
	func start(player, stand: Node3D) -> void:
		_setup_common(player, null, stand, func(): return true)
	func _physics_process(delta: float) -> void:
		var dt := should_step_lod(delta)
		if dt > 0.0:
			_move(dt, Vector3.RIGHT * 3.0)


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
		var near := runners.filter(func(runner): return runner.lod_tier == Enemy.LodTier.NEAR)
		t.eq("all close bodies are present at %d Hz" % hz, near.size(), 24)
		var start := near.map(func(runner): return runner.position.x)
		for runner in near:
			runner.soak(0.5)
		var error := 0.0
		for tick in hz:
			await physics_frame
			crowd.step(dt, runners)
			for i in near.size():
				error = maxf(error, absf(near[i].position.x - start[i] - (tick + 1) * 3.0 * dt))
			if tick == int(hz / 3):
				t.check("every runner shows the active frost at %d Hz" % hz, near.all(func(runner): return runner.diegetic_status_active("frost")))
		t.check("all frost clears at %d Hz" % hz, near.all(func(runner): return not runner.diegetic_status_active("frost")))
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
	Engine.physics_ticks_per_second = old_hz
	stand.free()
	quit(t.verdict())
