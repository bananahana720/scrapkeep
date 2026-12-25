# smoke: fixed-fps=90 (one boss arena; gates opened from a grid of ball places and headings)
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# The first world's boss bowl as its win leaves it, with its ramps and kickers and the hull it ejected
# from standing as part of the world (boss.gd jump_to_phase(4), the scooter landed): reward gates are
# opened on the arena's own ground, as boss.gd opens the win's two, from a grid of ball places across
# the bowl floor, each with eight headings. A gate is taken by rolling in through it, so wherever a
# place passes the gate's own rules, every gate must leave a ball-sized sphere free along the last
# RewardGates.RUN_IN metres straight into its middle and RewardGates.RUN_OUT past it. Where no place
# passes, the gates still stand on the best place left; those openings are counted apart. The sweep
# asks the physics world directly, with what the ball itself collides with: the sphere rests on the
# ground as a ball does, its middle a radius off the ground along the ground's normal and lifted just
# clear of it, so a bank is no wall. A cast ignores whatever it starts inside, so the sweep first asks
# whether its start is free. It does not reuse reward_gates.gd's own probe.
#
# The rule turns some gates away from the ball's line. One such win is played out: the first place of
# the grid and heading whose gates the rule stands one of well out of the picture, the ball held there
# rolling along that heading when Brindle falls. Its gates open with one of them out of the picture;
# the edge marks keep both as their goals. With the picture turned away from both (an arrow is drawn
# only while no goal is in the picture), one edge arrow points the way.
#
# Evidence limit: the gates are placed, not rolled through; the sweep stands for a ball rolling the
# lane straight. alpha_flow_run_test rolls a ball into the win's first gate.

const DIR := "user://arena_gate_lane_test/"
const STEP_M := 10.0
const STEPS := 3
const HEADINGS := 8
const LIFT_M := 0.05
# The ground's normal is read over this step.
const NORMAL_STEP := 0.5
const MIN_PLACES := 20
# The held win: only a gate this far off the heading is looked for in the picture.
const HIDDEN_DEG := 45.0
const HIDDEN_ROLL_MS := 1.0
const OPEN_TICKS := 90 * 8
const EJECT_TICKS := 90 * 20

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
		if await _hidden_gate(boss):
			await _sweep(boss)
	_game.free()
	await _frames(2)
	quit(_t.verdict())


# The win played out from the held place; true once its gates stand open.
func _hidden_gate(boss) -> bool:
	var marks = _game.hud.edge_markers
	boss.jump_to_phase(4)
	for i in EJECT_TICKS:
		if boss.scooter_landed():
			break
		await physics_frame
	if not _t.check("the hull ejects its scooter and the scooter lands", boss.scooter_landed(), boss.state_name()):
		return false
	var held: Array = await _held_place(boss)
	if not _t.check("a place on the bowl floor opens a gate out of the picture", not held.is_empty()):
		return false
	var ball: Vector3 = held[0]
	var heading: Vector3 = held[1]
	Harness.put_ball(_game, ball, heading * HIDDEN_ROLL_MS)
	_game.camera.snap(heading)
	await _frames(1)
	# The fight's last frame may leave the marks aiming at it, its spot open.
	marks.engaged = true
	marks.foe_open = true
	Harness.defeat(_game)
	if not _t.check("the win offers two parts", boss.brindle_cobalt_offers.size() == 2, str(boss.brindle_cobalt_offers)):
		return false
	var gates = null
	var ticks := 0
	while ticks < OPEN_TICKS and not (gates != null and gates.is_open()):
		Harness.put_ball(_game, ball, heading * HIDDEN_ROLL_MS)
		_game.camera.snap(heading)
		await physics_frame
		ticks += 1
		gates = boss.arena.get_node_or_null("BrindleCobaltGates")
	if not _t.check("the held win's gates open", gates != null and gates.is_open(), "after %d ticks" % ticks):
		return false
	Harness.put_ball(_game, ball)
	await process_frame
	await process_frame
	var size: Vector2 = root.get_visible_rect().size
	var cam: Camera3D = root.get_camera_3d()
	var hidden: Array = gates.offers.filter(func(offer): return not _in_picture(cam, offer["at"], size))
	var gate_marks: Array = marks.targets().filter(func(target): return target.get("kind", "") == "reward_offered")
	var places := "gates %s, out of the picture %s" % [gates.offers.map(func(offer): return offer["at"].snapped(Vector3.ONE * 0.1)),
		hidden.map(func(offer): return offer["at"].snapped(Vector3.ONE * 0.1))]
	_t.check("the held win opens a gate out of the picture", hidden.size() >= 1, places)
	_t.check("the edge marks keep every waiting gate as a goal, the one out of the picture too", gate_marks.size() == gates.offers.size()
		and gates.offers.all(func(offer): return gate_marks.any(func(target): return target["at"] == offer["at"]))
		and not marks.fighting() and not marks.foe_open, "%s; marked %s" % [places, gate_marks.map(func(target): return target["at"])])
	var middle := Vector3.ZERO
	for offer in gates.offers:
		middle += (offer["at"] - ball) / gates.offers.size()
	_game.camera.snap(Vector3(-middle.x, 0.0, -middle.z).normalized())
	await process_frame
	await process_frame
	var away: Array = gates.offers.filter(func(offer): return not _in_picture(cam, offer["at"], size))
	var arrows: Array = marks.markers(size).filter(func(mark): return mark.has("dir"))
	_t.check("with the picture turned from both gates, one edge arrow points the way", away.size() == gates.offers.size() and arrows.size() == 1,
		"%d of %d out of the picture, %d arrows" % [away.size(), gates.offers.size(), arrows.size()])
	return true


# The first place of the grid and heading whose gates the rule stands one of out of the picture, planned with the
# ball standing there and the picture turned along the heading: [ball, heading], or empty.
func _held_place(boss) -> Array:
	var ground = boss.arena.ground_query()
	var gates := RewardGates.new()
	gates.name = "HeldProbeGates"
	boss.arena.add_child(gates)
	gates.setup(ground)
	await _frames(1)
	var centre: Vector3 = boss.arena.global_position
	var size: Vector2 = root.get_visible_rect().size
	var found := []
	for i in range(-STEPS, STEPS + 1):
		for k in range(-STEPS, STEPS + 1):
			var at := centre + Vector3(i * STEP_M, 0.0, k * STEP_M)
			if not found.is_empty() or not ground.contains(at):
				continue
			var ball: Vector3 = ground.drop_point(at.x, at.z, Tuning.RADIUS)
			Harness.put_ball(_game, ball)
			await _frames(1)
			for h in HEADINGS:
				var heading := Vector3.FORWARD.rotated(Vector3.UP, TAU * h / HEADINGS)
				var plan: Dictionary = gates.choose_placement(ball, heading)
				var off: bool = (plan["spots"] as Array).any(func(spot): return rad_to_deg(heading.angle_to(Vector3(spot.x - ball.x, 0.0, spot.z - ball.z))) >= HIDDEN_DEG)
				if not found.is_empty() or plan["blocked"] or plan["climb"] > RewardGates.CLIMB_TOLERANCE or not off:
					continue
				_game.camera.snap(heading)
				await process_frame
				await process_frame
				var cam: Camera3D = root.get_camera_3d()
				if (plan["spots"] as Array).any(func(spot): return not _in_picture(cam, spot, size)):
					found = [ball, heading]
	gates.queue_free()
	return found


func _in_picture(cam: Camera3D, at: Vector3, size: Vector2) -> bool:
	return not cam.is_position_behind(at) and Rect2(Vector2.ZERO, size).has_point(cam.unproject_position(at))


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
	# Openings where no place passes the gate's own rules: the gates still stand, on the best place left.
	var none := 0
	var forced: Array[String] = []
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
				var plan: Dictionary = gates.choose_placement(ball, heading)
				var passes: bool = not plan["blocked"] and plan["climb"] <= RewardGates.CLIMB_TOLERANCE
				if not passes:
					none += 1
				var into: Array[String] = bad if passes else forced
				for offer in offers:
					var gate: Vector3 = offer["at"]
					var facing: Vector3 = offer["facing"]
					var label := "ball %s heading %d deg, gate %s" % [ball.snapped(Vector3.ONE * 0.1), 360 * h / HEADINGS, gate.snapped(Vector3.ONE * 0.1)]
					var run_in := _free(space, ground, gate - facing * RewardGates.RUN_IN, gate, body)
					if run_in != "":
						into.append("%s: run-in %s" % [label, run_in])
					var run_out := _free(space, ground, gate, gate + facing * RewardGates.RUN_OUT, body)
					if run_out != "":
						into.append("%s: run-out %s" % [label, run_out])
	gates.close()
	gates.queue_free()
	_t.check("gates opened from at least %d places on the bowl floor, two from every heading" % MIN_PLACES,
		places >= MIN_PLACES and opened == places * HEADINGS, "%d places, %d of %d openings gave two gates" % [places, opened, places * HEADINGS])
	_t.check("where a place passes, every gate can be rolled into straight: %.0f m in and %.0f m out are clear for the ball" % [RewardGates.RUN_IN, RewardGates.RUN_OUT],
		bad.is_empty(), "%d blocked: %s; %d openings of %d had no place that passes, %d lanes blocked there: %s" % [bad.size(),
		"; ".join(bad.slice(0, 6)), none, places * HEADINGS, forced.size(), "; ".join(forced.slice(0, 4))])


# Empty when a ball-sized sphere resting on the bowl's ground rolls free from `from` to `to`; else what it starts
# inside, or how far it got and what stopped it.
func _free(space: PhysicsDirectSpaceState3D, ground, from: Vector3, to: Vector3, body) -> String:
	var a := _resting(ground, from)
	var b := _resting(ground, to)
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.transform = Transform3D(Basis.IDENTITY, a)
	var inside: Array = space.intersect_shape(query, 4)
	if not inside.is_empty():
		return "starts inside %s" % ", ".join(inside.map(func(hit): return str(hit["collider"].get_path()) if is_instance_valid(hit["collider"]) else "?"))
	query.motion = b - a
	var part: PackedFloat32Array = space.cast_motion(query)
	if part[0] >= 1.0:
		return ""
	query.transform = Transform3D(Basis.IDENTITY, a + (b - a) * part[1])
	query.motion = Vector3.ZERO
	var names: Array = space.intersect_shape(query, 4).map(func(hit): return str(hit["collider"].get_path()) if is_instance_valid(hit["collider"]) else "?")
	return "free for %.1f of %.1f m, then %s" % [a.distance_to(b) * part[0], a.distance_to(b), ", ".join(names)]


# The middle of a ball resting on the ground at `at`: a radius and LIFT_M off it along its normal.
func _resting(ground, at: Vector3) -> Vector3:
	var dx: float = (ground.height(at.x + NORMAL_STEP, at.z) - ground.height(at.x - NORMAL_STEP, at.z)) / (2.0 * NORMAL_STEP)
	var dz: float = (ground.height(at.x, at.z + NORMAL_STEP) - ground.height(at.x, at.z - NORMAL_STEP)) / (2.0 * NORMAL_STEP)
	var normal := Vector3(-dx, 1.0, -dz).normalized()
	return Vector3(at.x, ground.height(at.x, at.z), at.z) + normal * (Tuning.RADIUS + LIFT_M)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
