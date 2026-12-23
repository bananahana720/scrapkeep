extends SceneTree

const DamageRule := preload("res://src/core/damage_rule.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Flood := preload("res://src/boss/bank_flood.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")
const Poured := preload("res://tests/support/poured.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Arena := preload("res://src/boss/arena.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# Regression test for W46-FIX2: Brindle's Phase 3 Scuttle charge hit (and Furnace slag / crane
# tug) must never impart a 100+ m/s kinematic/impulse explosion or launch the ball over the Slag
# Bowl's rim wall, including across Engine.time_scale transitions (hit-stop ending on the frame
# after a hit, which previously divided dv by 0.05/90 and integrated it over 1/90 for a ~20x
# ~478 m/s sky launch), near the bowl bank/rim, or with the ball leaning on the hull flank
# through brace, turn, and live charge run.
#
# Evidence limit: scripted unsteered ball on real RigidBody3D physics and real Slag Bowl geometry;
# proves bounded post-hit kinematics, bowl containment, damage, lateral shove, CC immunity gating,
# and collision exception clearance.

const HIT_STOP_SCALE := 0.05
const HIT_STOP_DELTA_MAX := 0.005
const NORMAL_DELTA_MIN := 0.008
const MAX_SPEED := 45.0
const MAX_Y_REL := 20.0
const MAX_R := Arena.BANK_R + 1.5
const PRESS := 25.0

# PLANT --plant-unscaled-hit -> [90 Hz crane lands on a stopped bare ball]
# PLANT --plant-late-paint -> [90 Hz crane clears the entire strip at 14 m/s]
# PLANT --plant-early-bank -> [90 Hz overlapping bank burns wait for landing and share one hit]
# PLANT --plant-eager-bank -> [90 Hz the bank burns when the drawn front reaches the ball, not before]
var _t := T.new("brindle_rim_throw_test")
var _game
var _boss
var _hits: Array = []
var _cc_ignored: Array = []
# Armed by a test case before a hit so the player_hit signal callback flips Engine.time_scale
# synchronously inside _charge_hit() / _slag_hit() (before the next tick's _integrate_forces).
var _on_hit_source := ""
var _on_hit_ts_next := -1.0
var _on_hit_delta := -1.0
var _on_hit_armed := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _reset_fight(phase: int) -> void:
	Engine.time_scale = 1.0
	_hits.clear()
	_cc_ignored.clear()
	_on_hit_source = ""
	_on_hit_ts_next = -1.0
	_on_hit_delta = -1.0
	_on_hit_armed = false
	_game.flow.retry_stage()
	_game.run.heal(1000.0)
	_game.ctx.calm = false
	_boss.jump_to_phase(phase)


func _arm_hit_flip(source: String, ts_next: float) -> void:
	_on_hit_source = source
	_on_hit_ts_next = ts_next
	_on_hit_delta = -1.0
	_on_hit_armed = true


func _on_player_hit(amount: float, source: String) -> void:
	_hits.append({"amount": amount, "source": source})
	if _on_hit_armed and source == _on_hit_source:
		_on_hit_armed = false
		_on_hit_delta = float(_boss._delta)
		if _on_hit_ts_next > 0.0:
			Engine.time_scale = _on_hit_ts_next


func _wait_for_scale(scale: float) -> float:
	Engine.time_scale = scale
	for _i in 30:
		await process_frame
		var d: float = float(_boss._delta)
		if (scale < 0.5 and d < HIT_STOP_DELTA_MAX) or (scale >= 0.5 and d >= NORMAL_DELTA_MIN):
			return d
	return float(_boss._delta)


# Advances past the phase transition and commits a Phase 3 charge aimed from `ship_pos` along `dir`.
func _stage_charge(ship_pos: Vector3, dir: Vector3, bait_dist: float) -> Node3D:
	var arena = _boss.arena
	var ship = _boss.ship
	var bait: Vector3 = ship_pos + dir * bait_dist
	bait.y = arena.ground(bait) + Tuning.RADIUS + 0.05
	for _i in int((FightPhases.TRANSITION_SECONDS + 0.15) * 90):
		ship.move_to(ship_pos, dir)
		Harness.put_ball(_game, bait + Vector3.UP * 25.0)
		await physics_frame
	for _i in 90 * 5:
		var st: String = _boss._charge.get("state", "")
		if st == _boss.CHARGE_REST:
			ship.move_to(ship_pos, dir)
			Harness.put_ball(_game, bait)
		elif st == _boss.CHARGE_BRACE:
			return _boss._charge["hazard"]
		await physics_frame
	return null


# Runs a real Phase 3 Scuttle charge into a ball placed in its lane, switching Engine.time_scale
# to `ts_hit` right before the bow reaches the ball and to `ts_next` on the tick after `_charge_hit`.
func _run_charge_case(label: String, ship_r: float, ball_dist: float, ball_lat: float,
		incoming_speed: float, ts_hit: float, ts_next: float, immune := false) -> Dictionary:
	_reset_fight(3)
	var arena = _boss.arena
	var ship = _boss.ship
	# The 10 m/s approach reaches the 45 degree mast at 27 m radius.
	# Fire outwards from farther up the same spoke so the whole shove clears it.
	var angle := deg_to_rad(20.0)
	var dir := Arena.dir(angle)
	var ship_pos: Vector3 = arena.point_at(angle, ship_r)
	var lane := await _stage_charge(ship_pos, dir, ball_dist)
	if lane == null:
		return {"ok": false, "reason": "no lane committed"}
	# Wait until the tell is almost done so the ship is square in the lane.
	for _i in 90 * 3:
		if not is_instance_valid(lane) or lane.age >= lane.warn_seconds - 0.02:
			break
		Harness.put_ball(_game, ship_pos + dir * 20.0 + Vector3.UP * 30.0)
		await physics_frame
	var hdg: Vector3 = lane.heading
	var sd: Vector3 = lane.side()
	var at: Vector3 = ship.global_position + hdg * ball_dist + sd * ball_lat
	at.y = arena.ground(at) + Tuning.RADIUS + 0.02
	Harness.put_ball(_game, at, -hdg * incoming_speed)
	if immune:
		_game.player.grant_immunity(2.0)

	var body: RigidBody3D = _game.player.body()
	var hit_tick := -1
	var hit_delta := -1.0
	var exc_on_hit := false
	var exc_cleared := false
	var max_spd := 0.0
	var max_y_rel := 0.0
	var max_r := 0.0
	var escaped := false
	var post_lat_v := 0.0
	var post_up_v := -INF
	var away_dir: Vector3 = sd * (1.0 if ball_lat >= 0.0 else -1.0)
	var lane_centre: Vector3 = lane.centre
	var lane_half: float = lane.half_width
	var scale_set := false
	_arm_hit_flip("brindle_charge", ts_next)

	# Count physics ticks: a drawn frame lasts as long as the machine likes.
	var began := Engine.get_physics_frames()
	var restored := false
	while Engine.get_physics_frames() - began < 90 * 6:
		if hit_tick < 0 and not scale_set and is_instance_valid(lane) and lane.is_live():
			var along: float = lane.lane_along(_game.player.ball_position())
			# Arm ts_hit early enough that Main::iteration() reads it at least one frame before impact.
			if along <= lane.lane_front + 2.5:
				Engine.time_scale = ts_hit
				scale_set = true
		await process_frame
		var tick := Engine.get_physics_frames() - began
		if hit_tick < 0 and _hits.any(func(h): return h["source"] == "brindle_charge"):
			hit_tick = tick
			hit_delta = _on_hit_delta
			exc_on_hit = ship.hull.get_collision_exceptions().has(body)
		elif hit_tick >= 0 and not restored and tick >= hit_tick + 3:
			restored = true
			# After the transition tick has integrated, restore normal scale so the flight plays out.
			Engine.time_scale = 1.0
		if hit_tick >= 0:
			var pos: Vector3 = _game.player.ball_position()
			var v: Vector3 = _game.player.state.velocity
			max_spd = maxf(max_spd, v.length())
			max_y_rel = maxf(max_y_rel, pos.y - arena.global_position.y)
			max_r = maxf(max_r, arena.radius_of(pos))
			if not arena.contains(pos):
				escaped = true
			if tick - hit_tick <= 6:
				post_lat_v = maxf(post_lat_v, v.dot(away_dir))
				post_up_v = maxf(post_up_v, v.y)
			if exc_on_hit and not exc_cleared and not ship.hull.get_collision_exceptions().has(body):
				exc_cleared = true
			if tick - hit_tick >= int((Rules.CHARGE_GRACE + 0.6) * 90) and (exc_cleared or not exc_on_hit):
				break

	Engine.time_scale = 1.0
	var end_pos: Vector3 = _game.player.ball_position()
	var end_lat: float = absf(Vector3(end_pos.x - lane_centre.x, 0.0, end_pos.z - lane_centre.z).dot(sd))
	var dmg := 0.0
	for h in _hits:
		if h["source"] == "brindle_charge":
			dmg += float(h["amount"])
	var delta_ok := (hit_delta > 0.0 and hit_delta < HIT_STOP_DELTA_MAX) if ts_hit < 0.5 else (hit_delta >= NORMAL_DELTA_MIN)
	return {
		"ok": hit_tick >= 0,
		"label": label,
		"hit_delta": hit_delta,
		"delta_ok": delta_ok,
		"dmg": dmg,
		"exc_on_hit": exc_on_hit,
		"exc_cleared": exc_cleared,
		"max_spd": max_spd,
		"max_y_rel": max_y_rel,
		"max_r": max_r,
		"escaped": escaped,
		"post_lat_v": post_lat_v,
		"post_up_v": post_up_v,
		"end_lat": end_lat,
		"lane_half": lane_half,
		"cc_ignored": _cc_ignored.duplicate(),
	}


# Tests a ball leaning on the hull flank through brace, turn, AND the entire live charge run.
func _check_flank_lean_through_charge() -> void:
	_reset_fight(3)
	var arena = _boss.arena
	var ship = _boss.ship
	for _i in int((FightPhases.TRANSITION_SECONDS + 0.15) * 90):
		await physics_frame
	var placed := false
	var press := Vector3.ZERO
	var saw_brace := false
	var saw_run := false
	var max_spd := 0.0
	var max_y_rel := 0.0
	var max_r := 0.0
	var escaped := false
	for _tick in 90 * 6:
		var st: String = _boss._charge.get("state", "")
		if not placed and st == _boss.CHARGE_REST:
			var starboard: Vector3 = (ship.heading as Vector3).rotated(Vector3.UP, -PI * 0.5)
			var at: Vector3 = ship.global_position + ship.heading * 3.5 + starboard * 5.52
			at.y = arena.ground(at) + Tuning.RADIUS + 0.02
			Harness.put_ball(_game, at)
			press = -starboard * PRESS
			placed = true
		if placed:
			_game.player.add_external_accel(press)
		await physics_frame
		st = _boss._charge.get("state", "")
		if st == _boss.CHARGE_BRACE:
			saw_brace = true
		elif st == _boss.CHARGE_RUN:
			saw_run = true
		var pos: Vector3 = _game.player.ball_position()
		var v: Vector3 = _game.player.state.velocity
		max_spd = maxf(max_spd, v.length())
		max_y_rel = maxf(max_y_rel, pos.y - arena.global_position.y)
		max_r = maxf(max_r, arena.radius_of(pos))
		if not arena.contains(pos):
			escaped = true
		if saw_run and st != _boss.CHARGE_RUN:
			break
	var local: Vector3 = ship.hull.to_local(_game.player.ball_position())
	var half := Requisition.HULL * 0.5
	var inside: bool = absf(local.x) < half.x and absf(local.y) < half.y and absf(local.z) < half.z
	_t.check("flank-leaning ball through brace, turn, and live charge run stays bounded inside the bowl",
		saw_brace and saw_run and not inside and not escaped and max_spd <= MAX_SPEED and max_y_rel <= MAX_Y_REL and max_r <= MAX_R,
		"brace=%s run=%s inside=%s escaped=%s max_spd=%.1f max_y=%.1f max_r=%.1f"
			% [saw_brace, saw_run, inside, escaped, max_spd, max_y_rel, max_r])


# Tests Furnace slag hit across a hit-stop end transition (0.05 -> 1.0): bounded bounce, no rim throw.
func _check_slag_hitstop_end() -> void:
	_reset_fight(2)
	var arena = _boss.arena
	var mid := (Arena.RING_A.x + Arena.RING_A.y) * 0.5
	var spot: Vector3 = arena.point_at(deg_to_rad(200.0), mid, Tuning.RADIUS + 0.02)
	var aside: Vector3 = arena.point_at(deg_to_rad(290.0), mid, Tuning.RADIUS + 0.02)
	var hit_tick := -1
	var hit_delta := -1.0
	var max_spd := 0.0
	var max_y_rel := 0.0
	var escaped := false
	_arm_hit_flip("brindle_slag", 1.0)
	var began := Engine.get_physics_frames()
	while Engine.get_physics_frames() - began < 90 * 18:
		if hit_tick < 0:
			# A crate is thrown at the place where the ball waits, and its blow would take the slag's turn.
			# So the ball waits a quarter of the way round until the ring burns.
			var at := aside
			for h in _boss.active_hazards():
				if h.attack_id == "slag_ring_a" and h.is_live():
					at = spot
					if h.age >= h.warn_seconds + 0.46:
						Engine.time_scale = HIT_STOP_SCALE
			Harness.put_ball(_game, at)
		await process_frame
		var tick := Engine.get_physics_frames() - began
		if hit_tick < 0 and _hits.any(func(h): return h["source"] == "brindle_slag"):
			hit_tick = tick
			hit_delta = _on_hit_delta
		if hit_tick >= 0:
			var pos: Vector3 = _game.player.ball_position()
			var v: Vector3 = _game.player.state.velocity
			max_spd = maxf(max_spd, v.length())
			max_y_rel = maxf(max_y_rel, pos.y - arena.global_position.y)
			if not arena.contains(pos):
				escaped = true
			if tick - hit_tick >= int(1.5 * 90):
				break
	Engine.time_scale = 1.0
	var r_end: float = arena.radius_of(_game.player.ball_position())
	var cleared_ring: bool = r_end < Arena.RING_A.x or r_end > Arena.RING_A.y
	var delta_ok := hit_delta > 0.0 and hit_delta < HIT_STOP_DELTA_MAX
	_t.check("Furnace slag hit across hit-stop end stays bounded and still clears the ring",
		hit_tick >= 0 and delta_ok and cleared_ring and not escaped and max_spd <= MAX_SPEED and max_y_rel <= MAX_Y_REL,
		"hit=%s hit_delta=%.5f (< %.3f) cleared_ring=%s (r=%.1f) escaped=%s max_spd=%.1f max_y=%.1f"
			% [hit_tick >= 0, hit_delta, HIT_STOP_DELTA_MAX, cleared_ring, r_end, escaped, max_spd, max_y_rel])


# Tests Phase 1 crane theft across a hit-stop end transition (0.05 -> 1.0): bounded external_accel, no launch.
func _check_lift_hitstop_end() -> void:
	_reset_fight(1)
	var arena = _boss.arena
	var ball: Vector3 = arena.point_at(deg_to_rad(20.0), 20.0, Tuning.RADIUS + 0.02)
	Harness.put_ball(_game, ball)
	await process_frame
	# Wait until Main::iteration() has actually stepped boss._delta under HIT_STOP_SCALE.
	var lift_delta := await _wait_for_scale(HIT_STOP_SCALE)
	# The cable must only lift the cargo, even across the clock change.
	_boss.works.lift(0, ball, _game.run)
	Engine.time_scale = 1.0
	var max_spd := 0.0
	var max_y_rel := 0.0
	for _i in 30:
		await process_frame
		var pos: Vector3 = _game.player.ball_position()
		max_spd = maxf(max_spd, _game.player.state.velocity.length())
		max_y_rel = maxf(max_y_rel, pos.y - arena.global_position.y)
	_t.check("Phase 1 crane theft across hit-stop end stays bounded and never launches",
		lift_delta > 0.0 and lift_delta < HIT_STOP_DELTA_MAX and max_spd <= 1.0 and max_y_rel <= 1.2,
		"lift_delta=%.5f (< %.3f) max_spd=%.1f (<= 1) max_y=%.1f (<= 1.2)"
			% [lift_delta, HIT_STOP_DELTA_MAX, max_spd, max_y_rel])


func _run() -> void:
	# The clock is switched once a drawn frame. A busy machine puts several steps into one frame, and the blow
	# would land before the switch counts.
	Engine.max_physics_steps_per_frame = 1
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.spawner = _game.combat
	_boss = _game.boss
	_game.player.source = Intent.Scripted.new()
	_game.events.player_hit.connect(_on_player_hit)
	_game.events.cc_ignored.connect(func(kind: String):
		_cc_ignored.append(kind))
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	await physics_frame

	# 1. Exact seed-4 failure mode: head-on incoming ball hit by Scuttle charge on a hit-stop tick
	#    whose Engine.time_scale returns to 1.0 on the very next physics step. Negative lateral offset
	#    pushes counter-clockwise into open floor (away from the 0 deg deck ramp).
	var incoming := 20.0
	var side := minf(Rules.CHARGE_SHOVE_SIDE, incoming * DamageRule.KEEP_SIDE)
	var lift := minf(Rules.CHARGE_SHOVE_UP, DamageRule.KEEP_LIFT)
	var r_end := await _run_charge_case("hit-stop end (0.05 -> 1.0)", 16.0, 18.0, -1.5, incoming, HIT_STOP_SCALE, 1.0)
	_t.check("charge hit across hit-stop end (0.05 -> 1.0) stays bounded and inside the bowl",
		r_end["ok"] and r_end["delta_ok"] and not r_end["escaped"] and r_end["max_spd"] <= MAX_SPEED
			and r_end["max_y_rel"] <= MAX_Y_REL and r_end["max_r"] <= MAX_R,
		"hit=%s hit_delta=%.5f max_spd=%.1f (<= %.0f) max_y=%.1f (<= %.0f) max_r=%.1f escaped=%s"
			% [r_end["ok"], r_end["hit_delta"], r_end["max_spd"], MAX_SPEED, r_end["max_y_rel"], MAX_Y_REL, r_end["max_r"], r_end["escaped"]])
	_t.check("charge hit across hit-stop end still deals full damage, shoves out of lane, and clears exception",
		r_end["ok"] and r_end["delta_ok"] and r_end["dmg"] >= DamageRule.marked(float(_game.flow.boss_row(1).big_hit)) - 0.01
			and r_end["post_lat_v"] >= side * 0.75 and r_end["post_lat_v"] <= side + 0.1
			and r_end["post_up_v"] >= lift * 0.75 and r_end["post_up_v"] <= lift + 0.1 and r_end["end_lat"] > r_end["lane_half"]
			and r_end["exc_on_hit"] and r_end["exc_cleared"],
		"hit_delta=%.5f dmg=%.1f lat_v=%.1f up_v=%.1f end_lat=%.1f (> %.1f) exc=%s->cleared=%s"
			% [r_end["hit_delta"], r_end["dmg"], r_end["post_lat_v"], r_end["post_up_v"], r_end["end_lat"], r_end["lane_half"],
				r_end["exc_on_hit"], r_end["exc_cleared"]])

	# 2. Hit-stop sustained (0.05 -> 0.05) and hit-stop starting (1.0 -> 0.05): shove must stay full, not 0.05x.
	var r_cont := await _run_charge_case("hit-stop sustained (0.05 -> 0.05)", 16.0, 14.0, 1.0, 0.0, HIT_STOP_SCALE, HIT_STOP_SCALE)
	_t.check("charge hit during sustained hit-stop (0.05 -> 0.05) still delivers full crisp shove",
		r_cont["ok"] and r_cont["delta_ok"] and r_cont["post_lat_v"] >= Rules.CHARGE_SHOVE_SIDE * 0.75
			and r_cont["post_up_v"] >= Rules.CHARGE_SHOVE_UP * 0.75
			and r_cont["max_spd"] <= MAX_SPEED and r_cont["max_y_rel"] <= MAX_Y_REL and r_cont["exc_cleared"],
		"hit_delta=%.5f lat_v=%.1f up_v=%.1f max_spd=%.1f max_y=%.1f exc_cleared=%s"
			% [r_cont["hit_delta"], r_cont["post_lat_v"], r_cont["post_up_v"], r_cont["max_spd"], r_cont["max_y_rel"], r_cont["exc_cleared"]])

	var r_start := await _run_charge_case("hit-stop start (1.0 -> 0.05)", 16.0, 14.0, 1.0, 0.0, 1.0, HIT_STOP_SCALE)
	_t.check("charge hit into hit-stop start (1.0 -> 0.05) still delivers full crisp shove",
		r_start["ok"] and r_start["delta_ok"] and r_start["post_lat_v"] >= Rules.CHARGE_SHOVE_SIDE * 0.75
			and r_start["post_up_v"] >= Rules.CHARGE_SHOVE_UP * 0.75
			and r_start["max_spd"] <= MAX_SPEED and r_start["max_y_rel"] <= MAX_Y_REL and r_start["exc_cleared"],
		"hit_delta=%.5f lat_v=%.1f up_v=%.1f max_spd=%.1f max_y=%.1f exc_cleared=%s"
			% [r_start["hit_delta"], r_start["post_lat_v"], r_start["post_up_v"], r_start["max_spd"], r_start["max_y_rel"], r_start["exc_cleared"]])

	# 3. Direct nose/side hit near the bank/rim (r = 55 m) under hit-stop end transition.
	var r_rim := await _run_charge_case("near rim bank (r=55, 0.05 -> 1.0)", 38.0, 17.0, 0.5, 10.0, HIT_STOP_SCALE, 1.0)
	_t.check("direct nose hit near the Slag Bowl bank/rim stays inside the bowl and never throws over the rim",
		r_rim["ok"] and r_rim["delta_ok"] and not r_rim["escaped"] and r_rim["max_spd"] <= MAX_SPEED
			and r_rim["max_y_rel"] <= MAX_Y_REL and r_rim["max_r"] <= MAX_R and r_rim["exc_cleared"],
		"hit=%s hit_delta=%.5f max_spd=%.1f max_y=%.1f max_r=%.1f escaped=%s exc_cleared=%s"
			% [r_rim["ok"], r_rim["hit_delta"], r_rim["max_spd"], r_rim["max_y_rel"], r_rim["max_r"], r_rim["escaped"], r_rim["exc_cleared"]])

	# 4. CC-immune ball still honours crowd_control gate and ghosts past the hull.
	var r_imm := await _run_charge_case("cc-immune charge hit", 16.0, 14.0, 0.5, 0.0, 1.0, 1.0, true)
	_t.check("CC-immune ball refuses the shove impulse while still ghosting clear of the hull",
		r_imm["ok"] and r_imm["cc_ignored"].has("brindle_charge") and r_imm["post_lat_v"] < 3.0
			and r_imm["exc_on_hit"] and r_imm["exc_cleared"] and r_imm["max_spd"] <= MAX_SPEED,
		"cc_ignored=%s lat_v=%.1f exc=%s->cleared=%s max_spd=%.1f"
			% [str(r_imm["cc_ignored"]), r_imm["post_lat_v"], r_imm["exc_on_hit"], r_imm["exc_cleared"], r_imm["max_spd"]])

	# 5. Ball leaning on the hull flank through brace, turn, and live charge run.
	await _check_flank_lean_through_charge()

	# 6. Furnace slag hit and Phase 1 crane theft across hit-stop end transitions.
	await _check_slag_hitstop_end()
	await _check_lift_hitstop_end()

	Engine.time_scale = 1.0
	for hz in [60, 90, 120]:
		_check_orbit(hz)
		_check_bank(hz)
		for phase in [1, 2, 3]:
			_check_marks(hz, phase, false)
			_check_marks(hz, phase, true)
			_check_marks(hz, phase, false, true)
	ChallengeDials.reset()
	_game.free()
	quit(_t.verdict())


# Leave a bare ball in the middle of each committed mark through impact.
# Re-run at the cruising threshold on the very same spot. This isolates
# the speed rule from the simpler case of rolling off the painted lane.
func _check_marks(hz: int, phase: int, cruise: bool, armored := false) -> void:
	_reset_fight(phase)
	var source: String = ["", "crane", "brindle_slag", "brindle_charge"][phase]
	var at: Vector3 = _boss.arena.point_at(0.4, 18.5, 1.0)
	var mark
	var scale_hook: Callable = _game.run.fight_scale_hook
	if hz == 90 and phase == 1 and not cruise and not armored and T.plant_active("--plant-unscaled-hit"):
		_game.run.fight_scale_hook = Callable()
	var drive := Vector3.RIGHT * 14.1 if cruise else Vector3.ZERO
	# A spill pickup on contact can grant a hull upgrade, raising both
	# current and maximum health. Compare missing health across the hit.
	var missing := 0.0
	var fed := [0]
	var feed := func(amount: int, _at: Vector3, _total: int) -> void: fed[0] += amount
	_game.events.scrap_collected.connect(feed)
	for tick in 13 * hz:
		_game.run.mass = 400.0 if armored else 0.0
		missing = _game.run.max_hp - _game.run.hp
		fed[0] = 0 if _hits.is_empty() else fed[0]
		Harness.put_ball(_game, at, drive)
		_boss.advance(1.0 / hz)
		if mark == null:
			for h in _boss.active_hazards():
				if h.attack_id.begins_with("preview"):
					continue
				mark = h
				break
		if mark != null and is_instance_valid(mark) and (mark.aiming() or mark.age <= mark.aim_seconds + 1.5 / hz):
			# The empty edge still slides. The ball waits where it stops.
			match phase:
				1:
					at = mark.centre + Arena.dir((mark.a_from + mark.a_to) * 0.5) * (mark.r_in + mark.r_out) * 0.5
				2:
					at = mark.centre + Vector3.RIGHT * (mark.r_in + mark.r_out) * 0.5
				3:
					at = mark.centre + mark.heading * (mark.length * 0.65)
			at.y = _boss.arena.ground(at) + 1.0
		elif mark != null and (not _hits.is_empty() or mark.is_done()):
			break
	_game.run.fight_scale_hook = scale_hook
	var cost: float = _game.run.max_hp - _game.run.hp - missing
	var landed: bool = not _hits.is_empty() and _hits[0].source == source
	var valid: bool = mark != null and mark.warn_seconds >= 0.9
	var share := 1.0 - DamageRule.ARMOUR_SHARE if armored else 1.0
	var expected: float = DamageRule.marked(Worlds.BOSSES.brindle.big_hit) * share * (1.0 - _game.run.mitigation if _game.run.armor_mode else 1.0)
	# Scrap picked up in the very step of the hit is armour already and takes its share. Then the hit itself is read.
	_game.events.scrap_collected.disconnect(feed)
	valid = valid and landed and (is_equal_approx(cost, expected) or (not armored and fed[0] > 0 and cost < expected and is_equal_approx(_hits[0].amount, expected)))
	if cruise and mark != null and phase != 2:
		_cross(hz, mark, source)
	var verdict := "halves damage through armour" if armored else "lands on a stopped bare ball"
	_t.check("%d Hz %s %s" % [hz, source, "lands at cruise in the mark" if cruise else verdict],
		valid, "at %s, hits %s, lost %.1f of %.1f" % [at, _hits, cost, _game.run.max_hp])


# A burn that does not wait for its slag to be drawn.
class EagerFlood extends Flood:
	func _shows(_point: Vector3) -> bool:
		return true


# Put a second burn under the ball one tick later. Leaving a stopped
# ball on two simultaneous marks must still cost just one hit.
func _check_bank(hz: int) -> void:
	_reset_fight(4)
	var at: Vector3 = _boss.arena.point_at(0.4, 50.0, 1.0)
	var tick_seconds := 1.0 / hz
	var doubled := false
	var first := -1.0
	var drawn := -1.0
	var pour: Hazard
	for tick in 6 * hz:
		Harness.put_ball(_game, at)
		_boss.advance(tick_seconds)
		if not doubled and not _boss.active_hazards().is_empty():
			pour = _boss.active_hazards()[0]
			var eager := hz == 90 and T.plant_active("--plant-eager-bank")
			var twin: Flood = EagerFlood.new() if eager else Flood.new()
			twin.ground = _boss.arena.ground
			Works.heat_bank(twin, _boss.arena, at, Vector3.ZERO)
			if hz == 90 and T.plant_active("--plant-early-bank"):
				twin.warn_seconds = Hazard.MIN_WARN
			_boss.arena.add_child(twin)
			_boss.hazards.append(twin)
			doubled = true
		if first < 0.0 and not _hits.is_empty():
			first = (tick + 1) * tick_seconds
		if drawn < 0.0 and is_instance_valid(pour) and Poured.over(pour, at):
			drawn = (tick + 1) * tick_seconds
	# The warning keeps its whole length; the pour's run down the bank can only add to it.
	var landed_at := Rules.EJECT_FLIGHT + Rules.SLAG_WARN
	_t.check("%d Hz overlapping bank burns wait for landing and share one hit" % hz,
		doubled and first >= landed_at + HotFloor.FIRST_S - 3 * tick_seconds and _hits.size() == 1
			and _hits[0].source == "brindle_slag", "first %.3f, hits %s" % [first, _hits])
	# A hot floor hits after FIRST_S in contact, and contact starts when the slag is seen there.
	var due := drawn + HotFloor.FIRST_S
	_t.check("%d Hz the bank burns when the drawn front reaches the ball, not before" % hz,
		drawn > 0.0 and first >= due - 2 * tick_seconds and first <= due + 3 * tick_seconds,
		"drawn over the ball at %.3f, first burn %.3f" % [drawn, first])


# Cross straight through the entire width, from either far edge as well
# as the middle. Include the shortest cued charge and round down a tick.
func _cross(hz: int, mark: Hazard, source: String) -> void:
	var sector := mark.shape == Hazard.Shape.SECTOR
	var warn := mark.warn_seconds if sector else minf(0.9, mark.warn_seconds)
	if hz == 90 and T.plant_active("--plant-late-paint"):
		warn = 0.3
	var distance := 14.0 * floorf(warn * hz - 1.0) / hz
	var width := mark.r_out - mark.r_in if sector else 2.0 * mark.half_width
	var safe := true
	for i in 17:
		var f := i / 16.0
		var way := Arena.dir(lerpf(mark.a_from, mark.a_to, f)) if sector else mark.side()
		var mid := mark.centre + (way * (mark.r_in + mark.r_out) * 0.5 if sector else mark.heading * mark.length * f)
		for sign_x in [-1.0, 1.0]:
			for offset in [0.0, width * 0.5]:
				var finish: Vector3 = mid + way * sign_x * (distance - offset)
				finish.y = mark.ground_at(finish) + Tuning.RADIUS
				safe = safe and not mark.contains(finish)
	_t.check("%d Hz %s clears the entire strip at 14 m/s" % [hz, source], safe,
		"%.2f m travel across %.2f m in %.2f s of warning" % [distance, width, warn])


# The old clock forced a wall crash every 7.5 s, even if Brindle aimed
# at a ball deep inside the bowl and no fallen crane lay on his line.
func _check_orbit(hz: int) -> void:
	_reset_fight(3)
	var dt := 1.0 / hz
	var heading := 0.0
	var charges := 0
	var running := false
	for i in 32 * hz:
		var radius := 18.0 if i < 16 * hz else 47.0
		heading += 14.0 * dt / radius
		Harness.put_ball(_game, _boss.arena.point_at(heading, radius, Tuning.RADIUS), Arena.tangent(heading) * 14.0)
		_game.run.heal(1000.0)
		_boss.advance(dt)
		if _boss.charging() and not running:
			charges += 1
		running = _boss.charging()
		if i + 1 == 16 * hz:
			_t.check("%d Hz circling the flat never gives free wall hits" % hz,
				charges >= 2 and _boss.works.hits == 0, "%d charges, %d hits" % [charges, _boss.works.hits])
	_t.check("%d Hz moving out to the bank can bait a wall hit" % hz, _boss.works.hits > 0,
		"%d charges, %d hits" % [charges, _boss.works.hits])
