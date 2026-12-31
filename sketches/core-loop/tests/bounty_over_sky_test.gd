# smoke: fixed-fps=60
extends "res://tests/support/stay_rig.gd"
# guards: src/world/activities.gd _finish_on_surface

# A hauler that is knocked off its raft in the open sky still pays: its crate lies on a deck the ball can roll to, and
# not on the ground under the net. One that dies on its deck leaves the crate where it fell.

const RINGS := 48


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("bounty_over_sky_test")
	g.run.set_max_hp(99999.0)
	await _over_the_edge(6)
	await _on_its_deck(6)
	quit(t.verdict())


func _bounty(stage: int):
	await _enter(stage, false)
	var site = null
	for s in g.world.activities.sites:
		if s.id == "hauler_bounty":
			site = s
	if site == null:
		return null
	g.ctx.calm = false
	for i in 600:
		if is_instance_valid(site.brute):
			break
		await physics_frame
	g.ctx.calm = true
	return site


# The nearest spot round `from` with open sky a few metres further out, and the way out there.
func _edge(from: Vector3) -> Array:
	var sky: float = g.ctx.terrain.map().sky_below()
	for reach in range(6, 80, 2):
		for k in RINGS:
			var way := Vector2.from_angle(TAU * k / RINGS)
			var here := Vector2(from.x, from.z) + way * reach
			var out := here + way * 5.0
			var far := here + way * 22.0
			if absf(g.ctx.terrain.height(here.x, here.y) - from.y) < 3.0 and g.ctx.terrain.height(out.x, out.y) < sky \
					and g.ctx.terrain.height(far.x, far.y) < sky:
				return [Vector3(here.x, g.ctx.terrain.height(here.x, here.y), here.y), Vector3(way.x, 0.0, way.y)]
	return []


func _until_paid(site) -> int:
	for i in 300:
		if site.pickup != null:
			return i
		await physics_frame
	return -1


func _over_the_edge(stage: int) -> void:
	var site = await _bounty(stage)
	if not t.check("stage %d has a hauler with a bounty" % stage, site != null and is_instance_valid(site.brute), ""):
		return
	var edge := _edge(site.global_position)
	if not t.check("stage %d has an edge near it" % stage, not edge.is_empty(), ""):
		return
	# The ball stands on the deck, on the side away from the edge.
	var ball: Vector3 = _on_ground([edge[0].x - edge[1].x * 14.0, edge[0].z - edge[1].z * 14.0]) + Vector3.UP * 1.2
	var brute = site.brute
	brute.hp = 100000.0
	brute.global_position = edge[0] + Vector3.UP * 1.6
	g.player.reset_to(ball, Vector3.ZERO)
	for i in 20:
		await physics_frame
	# Its stake holds it on the first fall, the next knock throws it off.
	var frames := 0
	var knocks := 0
	while is_instance_valid(brute) and not brute.is_dead() and frames < 1200:
		if brute.is_on_floor() and not brute.is_knocked():
			brute.knock(edge[1], 30.0 * brute.weight)
			knocks += 1
		await physics_frame
		frames += 1
	t.check("stage %d: it takes %d knocks" % [stage, knocks], knocks > 0 and knocks <= 6, "%d frames" % frames)
	await _until_paid(site)
	t.check("stage %d: a hauler knocked off its raft is rung out" % stage, not is_instance_valid(brute) or brute.ringed_out, "%d frames" % frames)
	if not t.check("stage %d: and it pays" % stage, site.pickup != null, ""):
		return
	var at: Vector3 = site.pickup.global_position
	var sky: float = g.ctx.terrain.map().sky_below()
	t.check("stage %d: its crate lies on a deck, not under the net" % stage, at.y >= sky and g.ctx.terrain.height(at.x, at.z) >= sky,
		"crate at %s, the net at %.0f" % [at, sky])
	g.player.reset_to(at + Vector3.UP * 1.2, Vector3.ZERO)
	for i in 4:
		await physics_frame
	if not site.pickup_taken:
		# A crate that fell on the ball is taken once the ball has left it.
		g.player.reset_to(ball, Vector3.ZERO)
		await physics_frame
		await physics_frame
		g.player.reset_to(at + Vector3.UP * 1.2, Vector3.ZERO)
		for i in 4:
			await physics_frame
	t.check("stage %d: and the ball gets it there" % stage, site.pickup_taken and gained.any(func(row): return row[1] == "activity_bounty"), str(gained))
	gained.clear()


func _on_its_deck(stage: int) -> void:
	var site = await _bounty(stage)
	if not t.check("the next visit has its hauler", site != null and is_instance_valid(site.brute), ""):
		return
	for i in 60:
		await physics_frame
	var where: Vector3 = site.brute.global_position
	site.brute.take_damage(1.0e9)
	await _until_paid(site)
	t.check("one that dies on its deck leaves the crate there", site.pickup != null and Vector2(site.pickup.global_position.x - where.x, site.pickup.global_position.z - where.z).length() < 1.0,
		"died at %s, crate %s" % [where, site.pickup.global_position if site.pickup != null else null])
