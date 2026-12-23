# smoke: solo (an 18 s relay charge runs at wall pace)
# PLANT --plant-ground-lane -> [the Crown has a Hauler and a raised charge lane]
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Activities := preload("res://src/world/activities.gd")
const Brute := preload("res://src/combat/plated_brute.gd")

# SR10 in the parks: Hold the Relay stands in the Pit (stage 3) and the Highdraft islands
# (stage 5) as an opt-in activity with a stake post at its mast.
# (a) each park builds one relay site with a registered stake post, and the word shows the
#     stake before commit;
# (b) the post stands outside the ring: a ball at the post is E's target and starts nothing;
#     holds walk the stake up and the prompt names what the next hold does;
# (c) on the Pit at k = 3, killing what arrives: rolling into the ring starts the event, the
#     charge completes, the relay buys exactly waves x (1 + k) packs, sends 1 + k minibosses,
#     never stands more than its attacker budget and keeps every two arrivals pack_gap_s apart;
# (d) both wins leave one pickup on the solid riding surface. Rolling across it adds 1 + k parts;
# (e) the islands' relay at k = 4, killing nothing, fills its budget and never passes it, and a
#     loss with the ball still in the ring does not restart it inside retry_s;
# (f) the Crown Hauler charges along a level lane on a raft, with a fall on both sides of it, and drops its prize
#     where the charge ends.

const Cards := preload("res://src/world/director_cards.gd")

const SEED := 23
const STAKE := 3
const CHARGE_SECONDS := 25.0
const PICKUP_S := 1.0
const FILL_SECONDS := 9.0
const EXPECTED_CHECKS := 27
# The Crown's raft is part of the ground, so the fall beside the lane is looked for outwards, this far.
const FALL_M := 2.0
const BESIDE_M := 90
const LEVEL_M := 0.3

var _game
var _t := preload("res://tests/support/t.gd").new("relay_park_test")
var _source := Intent.Scripted.new()
var _started := 0
var _ended := []


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = _source
	_game.events.event_started.connect(func(id: String): _started += int(id == "hold_the_relay"))
	_game.events.event_ended.connect(func(id: String, outcome: String): if id == "hold_the_relay": _ended.append(outcome))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)


func _site():
	return _game.world.activities.site("hold_the_relay")


func _run() -> void:
	await _boot()
	await _frames(4)
	_game.flow.enter_stage(3, Vector3.ZERO, false)
	await _frames(4)
	await _pit()
	_game.flow.enter_stage(5, Vector3.ZERO, false)
	await _frames(4)
	await _islands()
	_game.flow.enter_stage(6, Vector3.ZERO, false)
	await _frames(4)
	await _crown()
	_t.eq("expected check count", _t.checks + 1, EXPECTED_CHECKS)
	_game.free()
	await _frames(2)
	quit(_t.verdict())


func _pit() -> void:
	var s = _site()
	var interact = _game.ctx.root.get_node("Interact")
	_t.check("the Pit builds a relay site", s != null and s.relay != null, "no site")
	if s == null:
		return
	_t.check("its stake post is registered with interact", s.stake_post in interact.devices, "")
	_t.check("the site says the stake before commit", s.view.text == s.relay.stake_line() and "1 part roll" in s.view.text, s.view.text)
	var post_at: Vector3 = s.stake_post.global_position
	var out_m := Vector2(post_at.x - s.global_position.x, post_at.z - s.global_position.z).length()
	for frame in 6:
		_game.player.reset_to(post_at + Vector3(0.8, 1.05, 0.0), Vector3.ZERO)
		_game.player.set_velocity_now(Vector3.ZERO)
		await physics_frame
	_t.check("a ball at the post outside the ring is E's target and starts nothing",
		out_m > float(s.rule["ring"]) + 2.0 and interact.target == s.stake_post and not s.started, "post %.1f m out, started %s" % [out_m, s.started])
	var prompts := []
	for i in STAKE:
		prompts.append(s.stake_post.words())
		interact.fire(s.stake_post)
	_t.eq("holds walk the stake up", s.relay.stakes, STAKE)
	_t.check("the prompt names the next hold", prompts[0] == "Fight: x1 stake, 2 parts" and "x4 stake" in s.stake_post.words(), str(prompts) + " / " + s.stake_post.words())
	var arrivals := []
	var gap_ok := true
	var peak := 0
	var previous := []
	var at: Vector3 = _game.ctx.terrain.drop_point(s.global_position.x, s.global_position.z, 1.05)
	for frame in int(CHARGE_SECONDS * Engine.physics_ticks_per_second):
		_game.player.reset_to(at, Vector3.ZERO)
		_game.player.set_velocity_now(Vector3.ZERO)
		await physics_frame
		var standing: int = _game.world.activities.relay_standing(s)
		peak = maxi(peak, standing)
		var here: Array = s.pack + s.minibosses
		for enemy in here:
			if is_instance_valid(enemy) and not enemy in previous:
				arrivals.append(frame)
				break
		previous = here
		# Clear the packs each beat so the cap never holds a buy back; minibosses stay.
		if frame % 30 == 29:
			for enemy in s.pack + s.minibosses:
				if is_instance_valid(enemy):
					enemy.take_damage(100000.0)
		if s.done:
			break
	for i in range(1, arrivals.size()):
		gap_ok = gap_ok and float(arrivals[i] - arrivals[i - 1]) / Engine.physics_ticks_per_second >= float(s.rule["pack_gap_s"]) - 0.02
	var packs: int = int(s.rule["waves"]) * (1 + STAKE)
	_t.check("rolling in starts the relay and the charge wins", _started == 1 and _ended == ["won"] and s.done, "started %d ended %s" % [_started, _ended])
	_t.eq("relay buys waves x (1 + k) packs", arrivals.size() - s.minibosses_sent, packs)
	_t.eq("relay sends 1 + k minibosses", s.minibosses_sent, 1 + STAKE)
	var budget: int = _game.world.activities.relay_budget(s)
	_t.check("never past the attacker budget, arrivals pack_gap_s apart", peak <= budget and gap_ok,
		"peak %d budget %d arrivals %s" % [peak, budget, arrivals])
	await _collect(s, "Pit relay", 1 + s.relay.stakes)
	for enemy in s.minibosses:
		if is_instance_valid(enemy):
			enemy.queue_free()


func _islands() -> void:
	var s = _site()
	_t.check("islands build a relay with its authored pack", s != null and s.rule["pack"] == ["line_cutter", "kite_drone", "kite_drone"]
		and s.stake_post != null, str(s.rule["pack"]) if s != null else "no site")
	if s == null:
		return
	# The islands count their own starts and endings, whatever ran before them.
	var starts_at_entry := _started
	var ends_at_entry := _ended.size()
	s.relay.set_stakes(Cards.RELAY_STAKE_MAX)
	var at: Vector3 = _game.ctx.terrain.drop_point(s.global_position.x, s.global_position.z, 1.05)
	var peak := 0
	for frame in int(FILL_SECONDS * Engine.physics_ticks_per_second):
		_game.player.reset_to(at, Vector3.ZERO)
		_game.player.set_velocity_now(Vector3.ZERO)
		await physics_frame
		peak = maxi(peak, _game.world.activities.relay_standing(s))
	var budget: int = _game.world.activities.relay_budget(s)
	_t.check("a k = 4 relay left alone fills its budget and never passes it", peak <= budget and peak > budget - s.rule["pack"].size(),
		"peak %d budget %d" % [peak, budget])
	# A loss with the ball still in the ring waits out retry_s before the relay can start again.
	var starts_before := _started
	s.relay.elapsed = s.relay.WINDOW - 0.001
	for frame in 90:
		_game.player.reset_to(at, Vector3.ZERO)
		_game.player.set_velocity_now(Vector3.ZERO)
		await physics_frame
	_t.check("a loss frees the stake and waits retry_s before a restart", _ended.back() == "lost" and not s.started
		and not s.relay.charging() and _started == starts_before and s.relay_cooldown > 0.0, "ended %s started %s" % [_ended, s.started])
	# Skip the wait, then let the next occupied physics tick close a fresh charge.
	s.relay_cooldown = 0.0
	await _frames(2)
	s.relay.held = float(s.relay.rule["T"]) - 0.001
	_game.ctx.terrain.surface_moved()
	await _frames(4)
	_t.check("the islands charge wins once while the deck settles", s.done and _ended.slice(ends_at_entry) == ["lost", "won"] and _started > starts_at_entry,
		"ended %s started %d" % [_ended.slice(ends_at_entry), _started - starts_at_entry])
	await _collect(s, "islands relay", 1 + s.relay.stakes)
	for enemy in s.pack + s.minibosses:
		if is_instance_valid(enemy):
			enemy.queue_free()


func _crown() -> void:
	var s = _game.world.activities.site("hauler_bounty")
	var from: Vector3 = s.global_position if s != null else Vector3.INF
	if s != null and _t.plant_active("--plant-ground-lane"):
		from += Vector3.RIGHT * (_fall_beside(from, Vector3.RIGHT).x + 30.0)
		from.y = _game.ctx.terrain.height(from.x, from.z)
	var lip := _floor_at(from + Vector3.BACK * Brute.CHARGE_LENGTH) if s != null else Vector3.INF
	var uneven := _uneven(from, Vector3.BACK) if lip.is_finite() else INF
	var left := _fall_beside(lip, Vector3.LEFT) if lip.is_finite() else Vector2.ZERO
	var right := _fall_beside(lip, Vector3.RIGHT) if lip.is_finite() else Vector2.ZERO
	if not _t.check("the Crown has a Hauler and a raised charge lane", lip.is_finite() and is_instance_valid(s.brute)
			and uneven <= LEVEL_M and left.y > FALL_M and right.y > FALL_M,
			"lane end %s, uneven %.2f m, falls %.1f m at %d m on one side and %.1f m at %d m on the other" % [lip, uneven, left.y, left.x, right.y, right.x]):
		return
	# The highest surface at the kill can be the roof above the charge lane.
	var roof := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(14, 0.5, 14)
	shape.shape = slab
	roof.add_child(shape)
	_game.ctx.terrain.park_rows(6).add_child(roof)
	roof.global_position = lip + Vector3.UP * 10.0
	await _frames(3)
	var top: Dictionary = _game.ctx.terrain.top_surface(lip.x, lip.z)
	_t.check("the overhang is a real upper deck", not top.is_empty() and top.point.y > lip.y + 9.0)
	_game.ctx.terrain.surface_moved()
	s.brute.global_position = lip + Vector3.UP * s.brute.half_height
	s.brute.take_damage(100000.0)
	await _frames(3)
	_t.check("a drop under a roof stays on the raised lane", is_instance_valid(s.pickup)
			and s.pickup.global_position.distance_to(lip) < 0.1, str(s.pickup.global_position) if is_instance_valid(s.pickup) else "missing")
	roof.queue_free()
	await _frames(2)
	await _collect(s, "Crown bounty", 1)


# How far the floor of the lane strays from the height it starts at.
func _uneven(from: Vector3, way: Vector3) -> float:
	var start := _floor_at(from)
	var worst := 0.0
	for m in int(Brute.CHARGE_LENGTH) + 1:
		worst = maxf(worst, absf(_floor_at(from + way * m).y - start.y))
	return worst if is_finite(worst) else INF


# Going outwards from the lane: the distance at which the ground lies more than FALL_M lower, and how much lower it is a
# few metres further on. Without such a place, the deepest fall there is.
func _fall_beside(at: Vector3, out: Vector3) -> Vector2:
	var deepest := Vector2.ZERO
	for m in BESIDE_M:
		var p := at + out * m
		var fall: float = at.y - _game.ctx.terrain.height(p.x, p.z)
		if fall > FALL_M:
			p = at + out * (m + 4)
			return Vector2(m, maxf(fall, at.y - _game.ctx.terrain.height(p.x, p.z)))
		if fall > deepest.y:
			deepest = Vector2(m, fall)
	return deepest


func _floor_at(at: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 24.0, at + Vector3.DOWN * 24.0, 1)
	return space.intersect_ray(query).get("position", Vector3.INF)


func _collect(s, site: String, expected: int) -> void:
	if not _t.check("%s exposes a reward" % site, is_instance_valid(s.pickup)):
		return
	var gem: Vector3 = s.pickup.global_position
	var floor_point := _floor_at(gem)
	var start := _floor_at(gem + Vector3.RIGHT * 4.0)
	if not _t.check("%s prize rests on the ridden surface" % site,
			start.is_finite() and floor_point.distance_to(gem) < 0.1, "prize %s, floor %s" % [gem, floor_point]):
		return
	var pay_source: String = s.rule.pay.source
	var parts := [0]
	var on_part := func(_part_id: String, source: String):
		if source == pay_source:
			parts[0] += 1
	_game.events.part_gained.connect(on_part)
	_game.player.reset_to(start + Vector3.UP * 1.1, Vector3.LEFT * 12.0)
	for frame in int(PICKUP_S * Engine.physics_ticks_per_second):
		await physics_frame
		if s.pickup_taken:
			break
	_game.events.part_gained.disconnect(on_part)
	_t.eq("%s roll collects the promised parts" % site, parts[0], expected)
