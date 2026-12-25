# smoke: fixed-fps=90 (one boss arena; gates opened from a grid of ball places and headings)
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# The first world's boss bowl as its win leaves it, with its ramps and kickers: reward gates are
# opened on the arena's own ground, as boss.gd opens the win's two, from a grid of ball places across
# the bowl floor, each with eight headings. A gate is taken by rolling in through it, so every gate
# must leave a ball-sized sphere free along the last RewardGates.RUN_IN metres straight into its
# middle and RewardGates.RUN_OUT past it. The sweep asks the physics world directly, with what the
# ball itself collides with, lifted just clear of the floor it starts on; it does not reuse
# reward_gates.gd's own probe.
#
# Evidence limit: the gates are placed, not rolled through; the sweep stands for a ball rolling the
# lane straight. alpha_flow_run_test rolls a ball into the win's first gate.

const DIR := "user://arena_gate_lane_test/"
const STEP_M := 10.0
const STEPS := 3
const HEADINGS := 8
const LIFT_M := 0.05
const MIN_PLACES := 20

var _t := T.new("arena_gate_lane_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	_game = Game.new()
	_game.test_mode = true
	_game.run_store_path = DIR + "run.json"
	root.add_child(_game)
	Harness.install(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	await _frames(2)
	Harness.start_run(_game)
	await _frames(5)
	_game.flow.enter_stage(_game.ctx.stages.last_of(1), Vector3.ZERO, false)
	Harness.enter(_game, Vector3(0.0, 0.0, 16.0))
	await _frames(2)
	var boss = _game.boss
	if _t.check("the first world's arena stands", _game.flow.state_name() == "boss" and is_instance_valid(boss.arena), _game.flow.state_name()):
		Harness.put_ball(_game, Harness.ground_spot(boss, 0.0, 0.0, 1.0))
		await _frames(1)
		Harness.defeat(_game)
		await _frames(2)
		if _t.check("the win offers two parts", boss.brindle_cobalt_offers.size() == 2, str(boss.brindle_cobalt_offers)):
			await _sweep(boss)
	_game.free()
	await _frames(2)
	quit(_t.verdict())


func _sweep(boss) -> void:
	var ground = boss.arena.ground_query()
	var gates := RewardGates.new()
	gates.name = "LaneProbeGates"
	boss.arena.add_child(gates)
	gates.setup(ground)
	await _frames(1)
	var centre: Vector3 = boss.arena.global_position
	var body = _game.player.body()
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var places := 0
	var opened := 0
	var bad: Array[String] = []
	for i in range(-STEPS, STEPS + 1):
		for k in range(-STEPS, STEPS + 1):
			var at := centre + Vector3(i * STEP_M, 0.0, k * STEP_M)
			if not ground.contains(at):
				continue
			var ball: Vector3 = ground.drop_point(at.x, at.z, Tuning.RADIUS)
			places += 1
			for h in HEADINGS:
				var heading := Vector3.FORWARD.rotated(Vector3.UP, TAU * h / HEADINGS)
				var offers: Array = gates.open(boss.brindle_cobalt_offers, ball, heading)
				if offers.size() == 2:
					opened += 1
				for offer in offers:
					var gate: Vector3 = offer["at"]
					var facing: Vector3 = offer["facing"]
					var label := "ball %s heading %d deg, gate %s" % [ball.snapped(Vector3.ONE * 0.1), 360 * h / HEADINGS, gate.snapped(Vector3.ONE * 0.1)]
					var run_in := _free(space, ground, gate - facing * RewardGates.RUN_IN, gate, body)
					if run_in != "":
						bad.append("%s: run-in %s" % [label, run_in])
					var run_out := _free(space, ground, gate, gate + facing * RewardGates.RUN_OUT, body)
					if run_out != "":
						bad.append("%s: run-out %s" % [label, run_out])
	gates.close()
	gates.queue_free()
	_t.check("gates opened from at least %d places on the bowl floor, two from every heading" % MIN_PLACES,
		places >= MIN_PLACES and opened == places * HEADINGS, "%d places, %d of %d openings gave two gates" % [places, opened, places * HEADINGS])
	_t.check("every gate can be rolled into straight: %.0f m in and %.0f m out are clear for the ball" % [RewardGates.RUN_IN, RewardGates.RUN_OUT],
		bad.is_empty(), "%d blocked: %s" % [bad.size(), "; ".join(bad.slice(0, 6))])


# Empty when a ball-sized sphere rolls free from `from` to `to` just above the bowl's ground; else how far it got
# and what stopped it.
func _free(space: PhysicsDirectSpaceState3D, ground, from: Vector3, to: Vector3, body) -> String:
	var a := Vector3(from.x, ground.height(from.x, from.z) + Tuning.RADIUS + LIFT_M, from.z)
	var b := Vector3(to.x, ground.height(to.x, to.z) + Tuning.RADIUS + LIFT_M, to.z)
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.transform = Transform3D(Basis.IDENTITY, a)
	query.motion = b - a
	var part: PackedFloat32Array = space.cast_motion(query)
	if part[0] >= 1.0:
		return ""
	query.transform = Transform3D(Basis.IDENTITY, a + (b - a) * part[1])
	query.motion = Vector3.ZERO
	var names: Array = space.intersect_shape(query, 4).map(func(hit): return str(hit["collider"].get_path()) if is_instance_valid(hit["collider"]) else "?")
	return "free for %.1f of %.1f m, then %s" % [a.distance_to(b) * part[0], a.distance_to(b), ", ".join(names)]


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
