# smoke: fixed-fps=60 timeout=600s
extends SceneTree

# One thing at a time in a park.
# (a) flow.duel_on() is true from the first tick of a rival's or a woken Warden's fight, stays true while the rival is
#     gone for a second, ends DUEL_CALM_S after it is over, and ends for a ball that has left the fight far behind;
# (b) a relay does not begin for a ball that rolls through its ring at 14, 20 or 30 m/s, coasting or driving, in every
#     park that has one, at 60, 90 and 120 Hz; its ring stays open and nothing is said;
# (c) it begins for a ball that brakes in the ring, and the ring closes on the way there; a hit on its mast begins it;
# (d) during a rival's and during a Warden's fight no kind of site begins; the same ball at the same place begins it
#     afterwards, and nothing begins while the ball is elsewhere;
# (e) a running relay stands still during a fight, says nothing, sends nobody, and goes on with the time it had;
# (f) "lost" is told near the relay and never from far away.
# Plants, each must turn this red: --plant-any-speed (rolling through is enough), --plant-no-stay (slowing down is not),
# --plant-soft-mast (a hit is not), --plant-deaf (nobody hears of a fight), --plant-no-pause (a running relay runs on),
# --plant-near (the ball is near when it should be far), --plant-long-gone (the rival stays away too long),
# --plant-behind (a fight left behind never ends).
# --measure prints every roll instead: how slow, how long, how far the ring closed.
# It writes them to the file CALM_SITES_OUT names. --only-60, --only-90, --only-120 and --only-fights run one part,
# --rolls or --rest half of a rate, --stage-1 to --stage-6 and --warden a share of the fights, so that parts can run side by side.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Activities := preload("res://src/world/activities.gd")
const Flow := preload("res://src/core/flow.gd")
const HoldRelay := preload("res://src/world/hold_relay.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEEDS := [14.0, 20.0, 30.0]
const RELAY_STAGES := [3, 4, 5]
const ELSEWHERE_M := 60.0
# Two headings a ball can roll through each ring on, out of those --measure tries.
const LANES := {3: [0.0, 90.0], 4: [90.0, 180.0], 5: [0.0, 90.0]}
const PIT := 3
const RUN_IN_M := 8.0
const ROLL_S := 8.0
const POCKETS_OUT_M := 60.0
const POCKETS := ["movement_course", "arena", "elite_arena", "objective_limit", "round_arena", "ambush"]

var t := T.new("calm_sites_test")
var g
var source := Intent.Scripted.new()
var told := []


class Foe extends Node3D:
	var fights := true

	func in_the_fight() -> bool:
		return fights


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	while g.flow == null:
		await physics_frame
	g.ctx.rng.seed = 23
	g.player.source = source
	g.events.event_started.connect(func(id: String): told.append(["started", id]))
	g.events.event_ended.connect(func(id: String, outcome: String): told.append([outcome, id]))
	g.flow.press_start()
	g.flow.choose_class(0)
	g.run.set_max_hp(99999.0)
	await _frames(4)
	var measure := T.plant_active("--measure")
	var parts := RATES.map(func(hz): return "--only-%d" % hz) + ["--only-fights"]
	var whole := not parts.any(func(flag): return T.plant_active(flag))
	for hz: int in RATES:
		if not whole and not T.plant_active("--only-%d" % hz):
			continue
		Engine.physics_ticks_per_second = hz
		for stage: int in RELAY_STAGES:
			await _enter(stage)
			if not T.plant_active("--rest"):
				await _rolls("%d Hz stage %d" % [hz, stage], range(0, 360, 45) if measure else LANES[stage], measure)
			if not measure and stage == PIT and not T.plant_active("--rolls"):
				await _mast("%d Hz" % hz)
				await _pause("%d Hz" % hz)
				await _far("%d Hz" % hz)
		if not measure and not T.plant_active("--rolls"):
			await _question("%d Hz" % hz)
	if not measure and (whole or T.plant_active("--only-fights")):
		Engine.physics_ticks_per_second = 60
		var some := T.plant_active("--warden") or range(1, 7).any(func(stage): return T.plant_active("--stage-%d" % stage))
		for stage: int in range(1, 7):
			if some and not T.plant_active("--stage-%d" % stage):
				continue
			await _enter(stage)
			await _held_back("stage %d" % stage, "a rival", stage == PIT)
		if not some or T.plant_active("--warden"):
			await _enter(PIT)
			await _held_back("stage %d" % PIT, "the Warden", true)
	g.free()
	await _frames(2)
	quit(t.verdict())


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(s: float) -> void:
	await _frames(ceili(s * Engine.physics_ticks_per_second))


# A park with its sites and without the crews, rivals and weather that come by themselves.
func _enter(stage: int) -> void:
	g.ctx.calm = false
	g.flow.enter_stage(stage, Vector3.ZERO, false)
	g.world.activities.finish_build()
	await _frames(2)
	g.world.rogue_plan = {}
	g.world.rogue = null
	g.ctx.calm = true
	source.hold = {}
	told.clear()


func _relay():
	var s = g.world.activities.site("hold_the_relay")
	if T.plant_active("--plant-any-speed"):
		s.relay.rule.merge({"slow_mps": INF, "go_mps": INF}, true)
	if T.plant_active("--plant-no-stay"):
		s.relay.rule["slow_mps"] = -1.0
	if T.plant_active("--plant-soft-mast"):
		s.relay.rule["hit_m"] = 0.0
	return s


func _clear_crews() -> void:
	for enemy in get_nodes_in_group("enemy"):
		if enemy != g.flow.warden:
			enemy.queue_free()


# A relay that runs is brought back to where nothing was asked of it.
func _stand_down(s) -> void:
	source.hold = {}
	if s.started:
		s.relay.elapsed = HoldRelay.WINDOW
		await _frames(2)
	s.relay_cooldown = 0.0
	s.relay.ask_afresh()
	_clear_crews()
	await _frames(2)
	told.clear()


func _lane(s, turn: float, out: float) -> Vector3:
	var at: Vector3 = s.global_position - Vector3(sin(turn), 0.0, cos(turn)) * out
	return g.ctx.terrain.drop_point(at.x, at.z, 1.05)


func _write(line: String) -> void:
	print(line)
	var path := OS.get_environment("CALM_SITES_OUT")
	if path == "":
		return
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	file.seek_end()
	file.store_line(line)


# What stands behind a failing check of a fight.
func _now() -> String:
	return "state %s, paused %s, duel %s, engaged %s, hull %.0f, ball %s" % [g.flow.state_name(), paused, g.flow.duel_on(), g.flow.engaged(),
		g.run.hp, g.player.ball_position().round()] + ", frozen %s, start pick open %s waits %s, sites step %s" % [g.player.frozen(),
		g.flow.start_pick_open(), g.flow.pick_waiting(), g.world.activities.can_process()]


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _speed() -> float:
	return g.player.planar_velocity().length()


# One roll through the ring's middle. `brake_at`: metres before the middle where the ball brakes, or NAN.
func _roll(s, turn: float, speed: float, drive: bool, brake_at := NAN) -> Dictionary:
	await _stand_down(s)
	var way := Vector3(sin(turn), 0.0, cos(turn))
	var ring := float(s.rule.ring)
	g.camera.snap(way)
	source.hold = {"move": Vector2(0.0, 1.0)} if drive else {}
	g.player.reset_to(_lane(s, turn, ring + RUN_IN_M), way * speed)
	var out := {"least": INF, "slow_s": 0.0, "spells": {4: 0.0, 6: 0.0, 8: 0.0, 10: 0.0}, "closed": 0.0, "started": false, "crossed": false, "stay_s": 0.0}
	var slow := {}
	var step := 1.0 / Engine.physics_ticks_per_second
	var braked := -1
	for i in int(ROLL_S * Engine.physics_ticks_per_second):
		await physics_frame
		var ball: Vector3 = g.player.ball_position()
		var along: float = (ball - s.global_position).dot(way)
		var now := _speed()
		out.closed = maxf(out.closed, s.relay.asking())
		if _flat(ball, s.global_position) <= ring:
			out.least = minf(out.least, now)
			for mps in out.spells:
				slow[mps] = slow.get(mps, 0.0) + step if now <= mps else 0.0
				out.spells[mps] = maxf(out.spells[mps], slow[mps])
			out.slow_s = out.spells[8]
		elif along > 0.0:
			out.crossed = true
			break
		if not is_nan(brake_at) and along >= -brake_at:
			if braked < 0:
				braked = i
			source.hold = {"brake_held": true}
		if s.started:
			out.started = true
			out.stay_s = (i - braked) * step if braked >= 0 else 0.0
			break
	source.hold = {}
	return out


func _rolls(what: String, headings: Array, measure: bool) -> void:
	var s = _relay()
	if not t.check("%s: a relay stands" % what, s != null):
		return
	if measure:
		# Nothing starts by itself, so that a slow spell is read to its end.
		s.relay.rule["slow_mps"] = -1.0
	var crossed := 0
	for k: float in headings:
		var turn := deg_to_rad(k)
		for speed: float in SPEEDS:
			for drive in [false, true]:
				var r := await _roll(s, turn, speed, drive)
				var row := "%.0f m/s %s heading %d: least %.1f, under 8 m/s for %.2f s, ring closed %.2f, crossed %s, started %s" \
					% [speed, "driving" if drive else "coasting", roundi(rad_to_deg(turn)), r.least, r.slow_s, r.closed, r.crossed, r.started]
				if measure:
					_write("%s crossed %s %.0f %s %d least %.1f spells %s" % [what, r.crossed, speed, "drive" if drive else "coast", roundi(rad_to_deg(turn)), r.least, r.spells])
					continue
				crossed += int(r.crossed)
				t.check("%s: rolling through starts nothing, at %.0f m/s %s on %.0f" % [what, speed, "driving" if drive else "coasting", k],
					not r.started and told.is_empty(), row)
			if measure:
				continue
			var stay := await _roll(s, turn, speed, false, 14.0)
			var words := "%.0f m/s heading %d: started %.2f s after the brake, ring closed %.2f" % [speed, roundi(rad_to_deg(turn)), stay.stay_s, stay.closed]
			t.check("%s: slowing down in the ring starts it, from %.0f m/s on %.0f" % [what, speed, k], stay.started and told == [["started", s.id]], words)
	if not measure:
		t.check("%s: the balls did roll through" % what, crossed == headings.size() * SPEEDS.size() * 2, "%d crossed" % crossed)
	await _stand_down(s)


func _mast(what: String) -> void:
	var s = _relay()
	await _stand_down(s)
	var post: Vector3 = s.stake_post.global_position
	var out: Vector3 = post - s.global_position
	var side := Vector3(out.z, 0.0, -out.x).normalized()
	for miss in [false, true]:
		var from := post - side * 12.0 + (out.normalized() * 6.0 if miss else Vector3.ZERO)
		g.player.reset_to(g.ctx.terrain.drop_point(from.x, from.z, 1.05), side * 16.0)
		await _seconds(1.2)
		if miss:
			t.check("%s: passing 6 m beside the mast starts nothing" % what, not s.started and told.is_empty())
		else:
			t.check("%s: a hit on the mast starts the relay" % what, s.started and told == [["started", s.id]], str(told))
		await _stand_down(s)
	g.player.reset_to(g.ctx.terrain.drop_point(post.x, post.z, 1.05) + side * 0.8)
	await _seconds(1.5)
	t.check("%s: a ball that rests at the mast to raise the stake starts nothing" % what, not s.started)


func _foe(at: Vector3) -> Foe:
	var foe := Foe.new()
	g.world.add_child(foe)
	foe.global_position = at
	if not T.plant_active("--plant-deaf"):
		g.flow.meet_rival(foe)
	return foe


func _no_foe(foe: Foe) -> void:
	foe.free()
	g.flow.meet_rival(null)
	await _seconds(Flow.DUEL_CALM_S + 0.2)


func _question(what: String) -> void:
	await _enter(PIT)
	t.check("%s: no fight, no" % what, not g.flow.duel_on())
	var here: Vector3 = g.player.ball_position()
	var foe := _foe(here + Vector3(30, 0, 0))
	await _frames(2)
	t.check("%s: a rival's fight is on in its first tick" % what, g.flow.duel_on())
	foe.fights = false
	var held := true
	for i in ceili((4.0 if T.plant_active("--plant-long-gone") else 1.0) * Engine.physics_ticks_per_second):
		await physics_frame
		held = held and g.flow.duel_on()
	foe.fights = true
	await _frames(2)
	t.check("%s: a rival gone for a second does not end it" % what, held and g.flow.duel_on())
	foe.fights = false
	await _seconds(Flow.DUEL_CALM_S - 0.2)
	var before: bool = g.flow.duel_on()
	await _seconds(0.4)
	t.check("%s: it ends when the calm has lasted" % what, before and not g.flow.duel_on(), "%s then %s" % [before, g.flow.duel_on()])
	foe.fights = true
	await _frames(2)
	foe.global_position = here + Vector3(700, 0, 0)
	await _seconds(9.5)
	before = g.flow.duel_on()
	if T.plant_active("--plant-behind"):
		foe.global_position = g.player.ball_position()
	await _seconds(1.0)
	t.check("%s: a fight left 700 m behind ends, but not at once" % what, before and not g.flow.duel_on(), "%s then %s" % [before, g.flow.duel_on()])
	# The ball has rolled on meanwhile: what counts is where it is now.
	foe.global_position = g.player.ball_position() + Vector3(100, 0, 0)
	await _frames(2)
	t.check("%s: and it is on again for a ball that comes back" % what, g.flow.duel_on(), _now())
	await _no_foe(foe)
	# The real one, handed over by the world.
	var rogue = g.ctx.spawner.spawn_enemy("rogue_skip", g.player.ball_position() + Vector3(40, 4, 0))
	g.world.rogue = rogue
	await _frames(2)
	t.check("%s: a machine the world met counts" % what, g.flow.duel_on(), _now())
	g.flow.enter_stage(PIT, Vector3.ZERO, false)
	await _frames(1)
	t.check("%s: a new entrance begins without a fight" % what, not g.flow.duel_on())


func _pause(what: String) -> void:
	var s = _relay()
	if T.plant_active("--plant-no-pause"):
		s.rule["waits_begun"] = false
	await _stand_down(s)
	var at := _lane(s, 0.0, 0.0)
	g.player.reset_to(at)
	await _seconds(3.0)
	if not t.check("%s: (premise) the relay runs" % what, s.started and s.relay.elapsed > 1.0, "%.2f s" % s.relay.elapsed):
		return
	s.relay.elapsed = HoldRelay.WINDOW - 2.0
	var foe := _foe(at + Vector3(35, 0, 0))
	await _frames(2)
	var elapsed: float = s.relay.elapsed
	var held: float = s.relay.held
	var crew: int = s.pack.size()
	var wave := [s.relay_wave_s, s.relay_gap_s, s.relay_credit]
	told.clear()
	await _seconds(5.0)
	t.check("%s: its clock and its charge stand still in a fight" % what, s.started and s.relay.elapsed == elapsed and s.relay.held == held,
		"%.2f of %.2f s" % [s.relay.elapsed, elapsed])
	t.check("%s: it sends nobody and says nothing" % what, [s.relay_wave_s, s.relay_gap_s, s.relay_credit] == wave and s.pack.size() <= crew
		and told.is_empty() and s.view.status() == "", "%s %s" % [told, s.view.status()])
	await _no_foe(foe)
	await _frames(2)
	var on: float = s.relay.elapsed - elapsed
	t.check("%s: it goes on afterwards with the same time" % what, s.started and on > 0.0 and on < 0.5, "%.2f s later, %s" % [on, _now()])
	await _stand_down(s)


func _far(what: String) -> void:
	var s = _relay()
	for far in [false, true]:
		await _stand_down(s)
		g.player.reset_to(_lane(s, 0.0, 0.0))
		await _seconds(2.0)
		if not t.check("%s: (premise) the relay runs" % what, s.started):
			return
		told.clear()
		if far and not T.plant_active("--plant-near"):
			g.player.reset_to(g.ctx.terrain.spawn_point(PIT) + Vector3.UP)
		await _frames(3)
		s.relay.elapsed = HoldRelay.WINDOW - 0.01
		await _frames(6)
		var words := told.filter(func(row): return row[1] == s.id)
		if far:
			t.check("%s: from %.0f m away nothing is lost aloud" % [what, _flat(g.player.ball_position(), s.global_position)],
				words == [["canceled", s.id]] and not s.started, "%s %s" % [words, _now()])
		else:
			t.check("%s: beside it the loss is told" % what, words == [["lost", s.id]] and not s.started, "%s %s" % [words, _now()])
	await _stand_down(s)


func _begun(s) -> bool:
	return s.brute.bounty_woken if s.id == "hauler_bounty" and is_instance_valid(s.brute) else s.started or s.warning_left >= 0.0 or s.yard_called


func _held_back(what: String, who: String, pockets: bool) -> void:
	var acts = g.world.activities
	if pockets:
		var at: Vector3 = acts.site("hold_the_relay").global_position
		for i in POCKETS.size():
			var spot := Vector2(at.x, at.z) + Vector2.from_angle(TAU * i / POCKETS.size()) * POCKETS_OUT_M
			acts.stand_site(POCKETS[i], spot)
	await _frames(3)
	var waiting: Array = acts.sites.filter(func(s): return is_instance_valid(s) and s.rule.starts != "none" and not s.done and not s.failed and not _begun(s))
	var kinds := {}
	for s in waiting:
		if s.course != null and s.course.has_method("ready_to_ride"):
			continue
		kinds[s.id] = true
		_clear_crews_but(waiting)
		var at: Vector3 = s.brute.global_position if s.id == "hauler_bounty" else s.global_position
		var beside := Vector3(12.0 if s.id == "hauler_bounty" else 0.5, 0.0, 0.0)
		if s.id == "enemy_camp":
			# Behind the camp: its door stays shut for a ball that stands where the crew comes out.
			beside = -s.crew_forward * float(s.rule.ring) * 0.8
		at = g.ctx.terrain.drop_point(at.x + beside.x, at.z + beside.z, 1.05)
		var foe: Foe = null
		if who == "a rival":
			foe = _foe(at + Vector3(35, 0, 0))
		else:
			var warden = g.flow.warden
			for name in ["home", "global_position"]:
				if warden.get(name) is Vector3:
					warden.set(name, at + Vector3(60, 0, 0))
			if not T.plant_active("--plant-deaf"):
				g.flow.begin_fight()
		await _frames(2)
		told.clear()
		# Crews come only where the stage is not calm: without this their sites would wait with no fight at all.
		g.ctx.calm = false
		for i in Engine.physics_ticks_per_second:
			g.player.reset_to(at)
			await physics_frame
		var waited: bool = not _begun(s) and not told.any(func(row): return row[0] == "started") and s.visible == (s.id != "stocktake_muster")
		t.check("%s: %s holds back %s" % [what, who, s.id], waited, str(told))
		if foe != null:
			# The fight ends while the ball is somewhere else: nothing begins. It begins once the ball is there.
			var elsewhere: Vector3 = g.ctx.terrain.spawn_point(g.run.stage) + Vector3.UP
			t.check("%s: (premise) the ball is far from %s meanwhile" % [what, s.id], _flat(elsewhere, at) > ELSEWHERE_M, "%.0f m" % _flat(elsewhere, at))
			foe.free()
			g.flow.meet_rival(null)
			for i in ceili((Flow.DUEL_CALM_S + 0.5) * Engine.physics_ticks_per_second):
				g.player.reset_to(elsewhere)
				await physics_frame
			if s.id != "stocktake_muster":
				t.check("%s: after it %s does not begin behind the ball's back" % [what, s.id], not _begun(s))
			for i in ceili(1.5 * Engine.physics_ticks_per_second):
				g.player.reset_to(at)
				await physics_frame
				if _begun(s):
					break
			t.check("%s: and %s begins for a ball that is there" % [what, s.id], _begun(s) or s.done or s.failed)
		g.ctx.calm = true
		s.done = true
	print("%s, %s: kinds asked %s" % [what, who, kinds.keys()])


func _clear_crews_but(waiting: Array) -> void:
	var kept := waiting.map(func(s): return s.brute)
	for enemy in get_nodes_in_group("enemy"):
		if enemy != g.flow.warden and not enemy in kept:
			enemy.queue_free()
