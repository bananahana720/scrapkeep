# smoke: fixed-fps=90 timeout=600s (one boss arena; gates opened from a grid of ball places and headings)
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
# A ball at rest that faces a wall comes to no place in view. From 128 places and looks, at three clocks, its two gates
# stand within REST_LIMIT_S, out of view only after RewardGates.REST_S and with the way to them clear; a ball that rolls
# or looks round gets none out of view. Then the real ball lies so when a second win ends: the gates open out of the picture, one
# edge arrow points to their side, ball and camera are left alone, the gates stay where they are when the player turns,
# and the stick alone takes the ball through one.
#
# Evidence limit: the other gates are placed, not rolled through; the sweep stands for a ball rolling the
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

const REST_RINGS := [8.0, 22.0, 34.0, 46.0]
const REST_LIMIT_S := 5.0
const RATES := [60, 90, 120]
# A player who looks about turns this far from side to side, a ball that creeps rolls this fast to and fro.
const SWAY_DEG := 14.0
const SWAY_S := 1.0
const CREEP_MS := 4.0
const RIDE_S := 12.0
const RIDE_MS := 15.0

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
	_game.table = "park"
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
			var blocked: Array = []
			for hz: int in RATES:
				Engine.physics_ticks_per_second = hz
				blocked = await _rest_starts(boss, hz)
			Engine.physics_ticks_per_second = 90
			await _restless(boss, blocked)
			await _rest_win(blocked)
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
# not at once get gates that it passes while they are shut.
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
	_t.check("a fast ball gets gates that open before it is there, or waits for them", fast > 0 and passed == 0, "%d of %d nearer than %.0f m" % [passed, fast, FAST_MS * RewardGates.READY_S])
	gates.close()
	gates.queue_free()
	await _frames(1)


func _probe_gates(boss, starts: Array) -> Array:
	var out := []
	for start in starts:
		var gates := RewardGates.new()
		boss.arena.add_child(gates)
		gates.setup(boss.arena.ground_query())
		gates.open(["impact_driver", "impact_driver"], start[0], start[1], [], start[1])
		out.append(gates)
	return out


# The most a gate's middle stands aside of a look, in degrees.
func _aside(gates, ball: Vector3, look: Vector3) -> float:
	return gates.offers.map(func(offer): return rad_to_deg(look.angle_to((offer["at"] - ball) * Vector3(1.0, 0.0, 1.0)))).max()


# The starts with no place in view: [ball, look, how far aside a gate stands].
func _rest_starts(boss, hz: int) -> Array:
	var ground = boss.arena.ground_query()
	var starts := []
	var n := 0
	for ring: float in REST_RINGS:
		for k in HEADINGS:
			for h in HEADINGS:
				n += 1
				if n % 2 == 1:
					continue
				var angle := TAU * (k + 0.25) / HEADINGS
				var at: Vector3 = boss.arena.point_at(angle, ring)
				starts.append([ground.drop_point(at.x, at.z, Tuning.RADIUS), Vector3(-cos(angle), 0.0, -sin(angle)).rotated(Vector3.UP, TAU * h / HEADINGS)])
	var all := _probe_gates(boss, starts)
	var opened := all.map(func(gates): return 0.0 if gates.is_open() else -1.0)
	for i in roundi(REST_LIMIT_S * hz):
		await physics_frame
		for g in all.size():
			if opened[g] < 0.0:
				all[g].step(starts[g][0], starts[g][1], starts[g][1])
				if all[g].is_open():
					opened[g] = float(i + 1) / hz
	var none := 0
	var early := 0
	var turned := 0
	var least := INF
	var shut_ways: Array[String] = []
	var blocked := []
	for g in all.size():
		var ball: Vector3 = starts[g][0]
		if opened[g] < 0.0:
			none += 1
			blocked.append(starts[g] + [0.0])
			continue
		if _aside(all[g], ball, starts[g][1]) > VIEW_DEG:
			turned += 1
			blocked.append(starts[g] + [_aside(all[g], ball, starts[g][1])])
			least = minf(least, opened[g])
			early += int(opened[g] < RewardGates.REST_S)
		for offer in all[g].offers:
			var why := _way_free(boss, ball, offer["at"])
			if why == "":
				why = _way_free(boss, offer["at"] - offer["facing"] * RewardGates.RUN_IN, offer["at"] + offer["facing"] * RewardGates.RUN_OUT)
			if why != "":
				shut_ways.append("ball %.0v gate %.0v %s" % [ball, offer["at"], why])
	for gates in all:
		gates.close()
		gates.queue_free()
	_t.check("%d Hz: every ball at rest has its gates within %.0f s" % [hz, REST_LIMIT_S], none == 0 and turned > 0,
		"%d of %d none, %d out of view, the last after %.2f s" % [none, starts.size(), turned, opened.max()])
	_t.check("%d Hz: gates out of view open only once the ball has lain still" % hz, early == 0, "%d early, the first after %.2f s" % [early, least])
	_t.check("%d Hz: the ways to a resting ball's gates are clear" % hz, shut_ways.is_empty(), "%d: %s" % [shut_ways.size(), "; ".join(shut_ways.slice(0, 5))])
	return blocked


# What stops a ball that rolls over the ground from `from` to `to`, looked at in short pieces; what it touches where it
# starts does not count. Ground drawn in flat pieces stands up to PROBE_LIFT above its height.
func _way_free(boss, from: Vector3, to: Vector3) -> String:
	var body = _game.player.body()
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var ground = boss.arena.ground_query()
	var pieces := ceili(from.distance_to(to) / 1.5)
	for i in range(1, pieces):
		var why := _free(space, ground, from.lerp(to, float(i) / pieces), from.lerp(to, float(i + 1) / pieces), body, RewardGates.PROBE_LIFT)
		if why != "":
			return "%.0f m on: %s" % [from.distance_to(to) * i / pieces, why]
	return ""


# From the same starts a player who keeps looking about, and a ball that creeps to and fro, get no gate out of view.
func _restless(boss, starts: Array) -> void:
	for creeps: bool in [false, true]:
		var all := _probe_gates(boss, starts)
		var hidden := 0
		var opened := 0
		var hz := Engine.physics_ticks_per_second
		for i in roundi(2.0 * REST_LIMIT_S * hz):
			await physics_frame
			var side := 1.0 if int(i / (SWAY_S * hz)) % 2 == 0 else -1.0
			var part := fmod(i / float(hz), SWAY_S)
			for g in all.size():
				if all[g].is_open():
					continue
				var look: Vector3 = starts[g][1]
				var ball: Vector3 = starts[g][0]
				if creeps:
					ball += look.cross(Vector3.UP) * CREEP_MS * (part if side > 0.0 else SWAY_S - part)
				else:
					look = look.rotated(Vector3.UP, deg_to_rad(SWAY_DEG * 0.5 * side))
				all[g].step(ball, look, look)
				if all[g].is_open():
					opened += 1
					hidden += int(_aside(all[g], ball, look) > VIEW_DEG)
		for gates in all:
			gates.close()
			gates.queue_free()
		_t.check("%s gets no gate out of view" % ("a ball that creeps" if creeps else "a player who looks about"), hidden == 0 and not starts.is_empty(),
			"%d of %d opened, %d out of view" % [opened, starts.size(), hidden])


# A win of its own, the ball lying still in one of `starts`, off the steep bank.
func _rest_win(starts: Array) -> void:
	_game.flow.show_title()
	await _frames(2)
	Harness.start_run(_game)
	await _frames(5)
	_game.flow.enter_stage(_game.ctx.stages.last_of(1), Vector3.ZERO, false)
	Harness.enter(_game, Vector3(0.0, 0.0, 16.0))
	await _frames(2)
	var boss = _game.boss
	boss.jump_to_phase(4)
	for i in EJECT_TICKS:
		if boss.scooter_landed():
			break
		await physics_frame
	var near: Array = starts.filter(func(start): return boss.arena.radius_of(start[0]) < REST_RINGS[2] + 1.0)
	if not _t.check("a start off the steep bank has no place in view", boss.scooter_landed() and not near.is_empty()):
		return
	# The one that turns the player most.
	near.sort_custom(func(a, b): return a[2] > b[2])
	var look: Vector3 = near[0][1]
	Harness.defeat(_game)
	var gates = null
	var film := 0
	while film < OPEN_TICKS and gates == null:
		Harness.put_ball(_game, near[0][0])
		_game.camera.snap(look)
		await physics_frame
		film += 1
		gates = boss.arena.get_node_or_null("BrindleCobaltGates")
	var ball: Vector3 = _game.player.shown_position()
	var ticks := 0
	while ticks < REST_LIMIT_S * 90 and gates != null and not gates.is_open():
		await physics_frame
		ticks += 1
	if not _t.check("the real ball at rest has its gates in time", gates != null and gates.is_open(),
		"%.2f s after the win shows the bowl again, which is %.2f s after the catch" % [ticks / 90.0, film / 90.0]):
		return
	var now: Vector3 = _game.player.shown_position()
	_t.check("ball and camera are left alone", now.distance_to(ball) < 1.0 and rad_to_deg(_game.ctx.heading().angle_to(look)) < 2.0,
		"ball %.2f m, look %.1f deg" % [now.distance_to(ball), rad_to_deg(_game.ctx.heading().angle_to(look))])
	await process_frame
	await process_frame
	var size: Vector2 = root.get_visible_rect().size
	var cam: Camera3D = root.get_camera_3d()
	var spots: Array = gates.offers.map(func(offer): return offer["at"])
	var arrows: Array = _game.hud.edge_markers.markers(size).filter(func(mark): return mark.has("dir"))
	var side: float = cam.to_local((spots[0] + spots[1]) * 0.5).x
	_t.check("the gates stand out of the picture and one edge arrow points to their side", arrows.size() == 1
		and spots.all(func(at): return not _in_picture(cam, at, size)) and (absf(side) < 3.0 or arrows[0]["dir"].x * side > 0.0),
		"%.0f deg off the look: %d arrows %s, gates %.1f m to the right; %d goals, fighting %s, choice open %s" % [near[0][2], arrows.size(), arrows.map(func(mark): return mark["dir"].snapped(Vector2.ONE * 0.01)), side,
			_game.hud.edge_markers.targets().size(), _game.hud.edge_markers.fighting(), _game.flow.choice_open()])
	_game.camera.snap(((spots[0] + spots[1]) * 0.5 - now) * Vector3(1.0, 0.0, 1.0))
	await _frames(90)
	_t.check("the gates stay where they are when the player turns, and stand in the picture then", gates.offers.map(func(offer): return offer["at"]) == spots
		and spots.all(func(at): return _in_picture(root.get_camera_3d(), at, size)))
	var took := -1.0
	for i in roundi(RIDE_S * 90):
		if boss.brindle_cobalt_picked != "":
			took = i / 90.0
			break
		_ride(gates)
		await physics_frame
	_game.player.source.hold = {}
	_t.check("the stick alone takes the ball through one", took >= 0.0, "after %.1f s, '%s'" % [took, boss.brindle_cobalt_picked])


# At the nearest gate, through its front.
func _ride(gates) -> void:
	var ball: Vector3 = _game.player.shown_position()
	var offers: Array = gates.offers.duplicate()
	if offers.is_empty():
		return
	offers.sort_custom(func(a, b): return ball.distance_to(a["at"]) < ball.distance_to(b["at"]))
	var at: Vector3 = offers[0]["at"]
	var facing: Vector3 = offers[0]["facing"]
	var to := (at + facing * (4.0 if (ball - at).dot(facing) < 0.0 else -16.0) - ball) * Vector3(1.0, 0.0, 1.0)
	var velocity: Vector3 = _game.player.planar_velocity()
	var push := to.normalized() * maxf(RIDE_MS, velocity.length()) - velocity
	_game.camera.snap((push if push.length() > 1.0 else to).normalized())
	_game.player.source.hold = {"move": Vector2(0.0, 1.0)}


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
func _free(space: PhysicsDirectSpaceState3D, ground, from: Vector3, to: Vector3, body, lift := LIFT_M) -> String:
	var a := _resting(ground, from, lift)
	var b := _resting(ground, to, lift)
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


# The middle of a ball resting on the ground at `at`: a radius and `lift` off it along its normal.
func _resting(ground, at: Vector3, lift: float) -> Vector3:
	var dx: float = (ground.height(at.x + NORMAL_STEP, at.z) - ground.height(at.x - NORMAL_STEP, at.z)) / (2.0 * NORMAL_STEP)
	var dz: float = (ground.height(at.x, at.z + NORMAL_STEP) - ground.height(at.x, at.z - NORMAL_STEP)) / (2.0 * NORMAL_STEP)
	var normal := Vector3(-dx, 1.0, -dz).normalized()
	return Vector3(at.x, ground.height(at.x, at.z), at.z) + normal * (Tuning.RADIUS + lift)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
