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
# the bowl floor, each with eight headings. A gate is taken by rolling in through it, so wherever the
# gates open, every gate must leave a ball-sized sphere free along the last RewardGates.RUN_IN metres
# straight into its middle and RewardGates.RUN_OUT past it, and both must stand in the player's view.
# Where no such place is, the gates wait; those openings are counted apart. The sweep asks the physics world directly, with what the ball itself collides with: the sphere rests on the
# ground as a ball does, its middle a radius off the ground along the ground's normal and lifted just
# clear of it, so a bank is no wall. A cast ignores whatever it starts inside, so the sweep first asks
# whether its start is free. It does not reuse reward_gates.gd's own probe.
#
# One win is played out where the gates have to wait: the first place of the grid and heading that opens
# none, the ball held there rolling along that heading when Brindle falls. No gate opens while it is held.
# Once the ball is held at the same place along a heading that has a place for them, both gates open in
# the picture, and the edge marks keep both as their goals. With the picture turned away from both (an
# arrow is drawn only while no goal is in the picture), one edge arrow points the way.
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
const HELD_ROLL_MS := 1.0
# How long the held ball is watched with no gate opening once the win's own pause is over.
const WAIT_TICKS := 90 * 2
# Both gates in the picture, as gate_seen_test has it: within this angle of the ball's heading.
const VIEW_DEG := 50.0
# The player looks this far aside of the ball's way; a fast ball rolls at FAST_MS.
const LOOK_ASIDE_DEG := 40.0
const FAST_MS := 28.0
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
		if await _waiting_gates(boss):
			await _sweep(boss)
			await _two_views(boss)
	_game.free()
	await _frames(2)
	quit(_t.verdict())


# The win played out from the held place; true once its gates stand open.
func _waiting_gates(boss) -> bool:
	var marks = _game.hud.edge_markers
	boss.jump_to_phase(4)
	for i in EJECT_TICKS:
		if boss.scooter_landed():
			break
		await physics_frame
	if not _t.check("the hull ejects its scooter and the scooter lands", boss.scooter_landed(), boss.state_name()):
		return false
	var held: Array = await _held_place(boss)
	if not _t.check("a place on the bowl floor has a heading that opens no gates and one that does", not held.is_empty()):
		return false
	var ball: Vector3 = held[0]
	await _hold(ball, held[1])
	# The fight's last frame may leave the marks aiming at it, its spot open.
	marks.engaged = true
	marks.foe_open = true
	Harness.defeat(_game)
	if not _t.check("the win offers two parts", boss.brindle_cobalt_offers.size() == 2, str(boss.brindle_cobalt_offers)):
		return false
	var gates = null
	for i in OPEN_TICKS:
		await _hold(ball, held[1])
		gates = boss.arena.get_node_or_null("BrindleCobaltGates")
		if gates != null:
			break
	var early := false
	for i in WAIT_TICKS:
		await _hold(ball, held[1])
		early = early or gates != null and gates.is_open()
	_t.check("no gate opens while there is no place for it in view, and the win waits", gates != null and not early
		and _game.flow.choice_open() and _game.flow.choice_points().is_empty(), "ball %.1v heading %.2v" % [ball, held[1]])
	var ticks := 0
	while ticks < WAIT_TICKS and gates != null and not gates.is_open():
		await _hold(ball, held[2])
		ticks += 1
	if not _t.check("the waiting gates open once the ball goes where there is a place", gates != null and gates.is_open(), "after %d ticks" % ticks):
		return false
	Harness.put_ball(_game, ball)
	await process_frame
	await process_frame
	var size: Vector2 = root.get_visible_rect().size
	var cam: Camera3D = root.get_camera_3d()
	var gate_marks: Array = marks.targets().filter(func(target): return target.get("kind", "") == "reward_offered")
	_t.check("both waiting gates open in the picture", gates.offers.size() == 2 and gates.offers.all(func(offer): return _in_picture(cam, offer["at"], size)),
		"gates %s" % [gates.offers.map(func(offer): return offer["at"].snapped(Vector3.ONE * 0.1))])
	_t.check("the edge marks keep every waiting gate as a goal", gate_marks.size() == gates.offers.size()
		and gates.offers.all(func(offer): return gate_marks.any(func(target): return target["at"] == offer["at"]))
		and not marks.fighting() and not marks.foe_open, "marked %s" % [gate_marks.map(func(target): return target["at"])])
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


func _hold(ball: Vector3, heading: Vector3) -> void:
	Harness.put_ball(_game, ball, heading * HELD_ROLL_MS)
	_game.camera.snap(heading)
	await physics_frame


# The first place of the grid with a heading that opens no gates and one that does: [ball, the first, the second],
# or empty.
func _held_place(boss) -> Array:
	var ground = boss.arena.ground_query()
	var gates := RewardGates.new()
	gates.name = "HeldProbeGates"
	boss.arena.add_child(gates)
	gates.setup(ground)
	await _frames(1)
	var centre: Vector3 = boss.arena.global_position
	var found := []
	for i in range(-STEPS, STEPS + 1):
		for k in range(-STEPS, STEPS + 1):
			var at := centre + Vector3(i * STEP_M, 0.0, k * STEP_M)
			if not found.is_empty() or not ground.contains(at):
				continue
			var ball: Vector3 = ground.drop_point(at.x, at.z, Tuning.RADIUS)
			var none := Vector3.ZERO
			var some := Vector3.ZERO
			for h in HEADINGS:
				var heading := Vector3.FORWARD.rotated(Vector3.UP, TAU * h / HEADINGS)
				if gates.open(["impact_driver", "impact_driver"], ball, heading).is_empty():
					none = heading
				else:
					some = heading
			if none != Vector3.ZERO and some != Vector3.ZERO:
				found = [ball, none, some]
	gates.close()
	gates.queue_free()
	await _frames(1)
	return found


# Where the player looks another way than the ball rolls, both gates stand in both views or wait; and a fast ball does
# not get gates it passes while they are shut where farther ones would do.
func _two_views(boss) -> void:
	var ground = boss.arena.ground_query()
	var gates := RewardGates.new()
	boss.arena.add_child(gates)
	gates.setup(ground)
	await _frames(1)
	var opened := 0
	var hidden := 0
	var behind := 0
	var passed := 0
	var fast := 0
	for h in HEADINGS:
		for k in HEADINGS:
			var at: Vector3 = boss.arena.point_at(TAU * k / HEADINGS, 2.0 * STEP_M)
			var ball: Vector3 = ground.drop_point(at.x, at.z, Tuning.RADIUS)
			var heading := Vector3.FORWARD.rotated(Vector3.UP, TAU * h / HEADINGS)
			var look := heading.rotated(Vector3.UP, deg_to_rad(LOOK_ASIDE_DEG if k % 2 == 0 else -LOOK_ASIDE_DEG))
			var plan: Dictionary = gates.choose_placement(ball, heading, look)
			opened += int(not plan.is_empty())
			for spot: Vector3 in plan.get("spots", []):
				var rel := Vector3(spot.x - ball.x, 0.0, spot.z - ball.z)
				hidden += int(maxf(rel.angle_to(look), rel.angle_to(heading)) > deg_to_rad(VIEW_DEG))
			behind += int(not gates.choose_placement(ball, heading, -heading).is_empty())
			plan = gates.choose_placement(ball, heading * FAST_MS)
			fast += int(not plan.is_empty())
			passed += int(not plan.is_empty() and plan["distance"] < FAST_MS * RewardGates.READY_S)
	_t.check("gates stand in the player's picture and before the ball at once, or wait", opened > 0 and hidden == 0 and behind == 0,
		"looking %.0f deg aside %d of %d open, %d gates out of a view; looking back %d open" % [LOOK_ASIDE_DEG, opened, HEADINGS * HEADINGS, hidden, behind])
	_t.check("a fast ball mostly gets gates that open before it is there", fast > 0 and passed * 2 < fast, "%d of %d nearer than %.0f m" % [passed, fast, FAST_MS * RewardGates.READY_S])
	gates.close()
	gates.queue_free()
	await _frames(1)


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
	var hidden: Array[String] = []
	# Places and headings where no place passes the gate's own rules: the gates wait.
	var waits := 0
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
				elif offers.is_empty():
					waits += 1
				for offer in offers:
					var gate: Vector3 = offer["at"]
					var facing: Vector3 = offer["facing"]
					var label := "ball %s heading %d deg, gate %s" % [ball.snapped(Vector3.ONE * 0.1), 360 * h / HEADINGS, gate.snapped(Vector3.ONE * 0.1)]
					var off := rad_to_deg(heading.angle_to(Vector3(gate.x - ball.x, 0.0, gate.z - ball.z)))
					if off > VIEW_DEG:
						hidden.append("%s: %.0f deg off the heading" % [label, off])
					var run_in := _free(space, ground, gate - facing * RewardGates.RUN_IN, gate, body)
					if run_in != "":
						bad.append("%s: run-in %s" % [label, run_in])
					var run_out := _free(space, ground, gate, gate + facing * RewardGates.RUN_OUT, body)
					if run_out != "":
						bad.append("%s: run-out %s" % [label, run_out])
	gates.close()
	gates.queue_free()
	_t.check("gates opened by twos or not at all, and from more places and headings than they waited at",
		places >= MIN_PLACES and opened + waits == places * HEADINGS and opened > waits, "%d places, %d openings of two gates, %d waits" % [places, opened, waits])
	_t.check("no gate opens out of the player's view", hidden.is_empty(), "%d: %s" % [hidden.size(), "; ".join(hidden.slice(0, 6))])
	_t.check("every gate can be rolled into straight: %.0f m in and %.0f m out are clear for the ball" % [RewardGates.RUN_IN, RewardGates.RUN_OUT],
		bad.is_empty(), "%d blocked: %s" % [bad.size(), "; ".join(bad.slice(0, 6))])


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
