# smoke: solo fixed-fps=90 timeout=600s
# PLANT --plant-crate-falls -> [90 Hz Crown: the crate stays on the ground it left]
# PLANT --plant-heavy -> [90 Hz Crown: a ram 0.3 s after its slam throws it over the edge, and that wins]
# PLANT --plant-no-rail -> [90 Hz Crown: a broken rail behind it shows the edge from both sides of the gap]
# PLANT --plant-at-the-edge -> [90 Hz Islands: whoever brakes 0.4 s after the ram stops before the edge]
extends SceneTree

# World 3's Hauler does not charge. It carries its crate near the nearest edge and stands heavy there. It slams its slab
# down and lies slumped over it for a moment, a cream light on its chest: then one hard ram sends it over. (a) it walks
# near an edge by itself; (b) that light is dark while it lifts its slab and lit when it lies slumped; (c) a ram then
# throws it over and that wins the job, from straight on and from the side; (d) the ball rolls on at its speed, and
# whoever brakes a moment later stops before the edge, and a ball that stood still when the light came gets there in time; (e) its crate stays on the ground it left, not in the gap; (f) a
# rolling ball picks it up there; (g) the job counts, once. All at 60, 90 and 120 Hz, each with another run; at one of
# them an early ram, while it still lifts, wins as well. (h) Every place of a Hauler or a Ballast Heavy has an edge,
# and a broken rail without a body shows it.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")
const IslandEdge := preload("res://src/combat/island_edge.gd")
const BallastHeavy := preload("res://src/combat/ballast_heavy.gd")
const EdgeRail := preload("res://src/combat/edge_rail.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const SEEDS := {60: 7, 90: 23, 120: 58}
const STAGES := {5: "Islands", 6: "Crown"}
const WALK_S := 45.0
const RAM_S := 4.0
const AFTER_SLAM_S := 0.3
const EARLY_HZ := 120
# How far to the side of the straight way each clock's ram comes from.
const ASIDE_DEG := {60: 0.0, 90: 55.0, 120: 0.0}
const KEEPS := 0.95
const BRAKES_AFTER_S := 0.4
# How fast the ball is when it sets off for its ram. At 60 Hz it stands there and sets off when it sees the light.
const RAM_MPS := {60: 0.0, 90: 34.0, 120: 34.0}
const RUN_UP_M := 7.0
const LIFT_S := 12.0
const BALL_UP_M := 1.05
const PICKUP_S := 1.5
const SHEER_M := 2.0
const GROUND_M := 4.0
const EXPECTED_CHECKS := 75

var _game
var _source := Intent.Scripted.new()
var _done := []
var _t := T.new("hauler_over_edge_test")


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.events.activity_done.connect(func(id: String, _at: Vector3): _done.append(id))
	var hz_before := Engine.physics_ticks_per_second
	var looked := false
	for hz: int in SEEDS:
		Engine.physics_ticks_per_second = hz
		_game.ctx.rng.seed = SEEDS[hz]
		for stage: int in STAGES:
			_game.run.run_seed = _hauler_run(stage, SEEDS[hz])
			_game.flow.enter_stage(stage, Vector3.ZERO, false)
			if not looked:
				_every_place(stage)
			await _frames(30)
			await _over_the_edge("%d Hz %s" % [hz, STAGES[stage]])
		looked = true
	Engine.physics_ticks_per_second = hz_before
	_t.eq("expected check count", _t.checks + 1, EXPECTED_CHECKS)
	_game.free()
	await _frames(2)
	quit(_t.verdict())


# The first run from `from` on whose job in this park is the Hauler.
func _hauler_run(stage: int, from: int) -> int:
	var title: String = _game.ctx.terrain.map_for(stage).title
	for run_seed in range(from, from + 64):
		_game.run.run_seed = run_seed
		if LockRows.job(title, ParkDefs.rotation_seed(_game.run)) == LockRows.HAULER:
			return run_seed
	return from


# The Hauler's places, and those of every crew and camp with a Ballast Heavy: both look for their edge the same way.
func _every_place(stage: int) -> void:
	var terrain: Terrain = _game.ctx.terrain
	var park: Dictionary = _game.ctx.terrain.map_for(stage).park
	var sites := {}
	for site: Dictionary in park.park_rows:
		sites[site.id] = site.at
	var without := []
	var places := 0
	for row: Dictionary in park.activity_rows + park.home_rows:
		if row.get("activity", "") != "hauler_bounty" and row.get("enemy", "") != "ballast_heavy" \
				and not "ballast_heavy" in row.get("pack", []):
			continue
		for place: Dictionary in [row] + row.get("alts", []):
			var post: Dictionary = row.get("post", {})
			var at: Array = place.get("at", row.get("at", post.get("at", sites.get(row.get("site", ""), []))))
			places += 1
			var spot := Vector3(at[0], 0.0, at[1])
			var edge := IslandEdge.nearest_break(terrain, spot, BallastHeavy.SEEK, BallastHeavy.RIM_DROP)
			if edge.is_empty():
				without.append(at)
	_t.check("%s: every place a run can give it has an edge" % STAGES[stage], places > 2 and without.is_empty(),
			"%d places, without an edge %s" % [places, without])


# The parked ball takes every blow meant for a player who moves, so it is kept alive.
func _put(at: Vector3, velocity := Vector3.ZERO) -> void:
	_game.run.hp = _game.run.max_hp
	_game.player.reset_to(at, velocity)


func _over_the_edge(land: String) -> void:
	var s = _game.world.activities.site("hauler_bounty")
	if not _t.check("%s: a Hauler waits" % land, s != null and is_instance_valid(s.brute) and s.brute.get("rim") != null):
		return
	var hauler = s.brute
	var home: Vector3 = s.global_position
	# From its own place, near enough to wake it.
	for i in int(WALK_S * Engine.physics_ticks_per_second):
		_put(_game.ctx.terrain.drop_point(home.x, home.z, BALL_UP_M))
		await physics_frame
		if hauler.posted and is_instance_valid(hauler.stake):
			break
	var rim: Dictionary = hauler.rim
	var beyond: Vector3 = rim.at + rim.dir * IslandEdge.STEP
	_t.check("%s: it walks to an edge by itself, not to a slope" % land, hauler.posted
			and _game.ctx.terrain.height(beyond.x, beyond.z) < _game.ctx.terrain.height(rim.at.x, rim.at.z) - SHEER_M,
			"%s, rim %s" % [hauler.global_position, rim])
	var rails := get_nodes_in_group(EdgeRail.GROUP).filter(func(rail): return rail.global_position.distance_to(rim.at) < EdgeRail.SAME_M)
	if T.plant_active("--plant-no-rail"):
		rails.clear()
	var sides := {}
	for rail in rails:
		for bay in rail.bays:
			sides[signf((bay.from - rail.global_position).dot(rim.dir.cross(Vector3.UP)))] = true
	_t.check("%s: a broken rail behind it shows the edge from both sides of the gap" % land, sides.size() == 2, "%d rails, sides %s" % [rails.size(), sides.keys()])
	_t.check("%s: and has nothing a ball could hit" % land, rails.all(func(rail): return rail.find_children("*", "CollisionObject3D", true, false).is_empty()))
	_t.check("%s: stopping it is this run's job" % land, "hauler_bounty" in _game.world.locks.job_remaining())
	_done.clear()
	var gone := [false]
	# Others may go over the edge after it, when it is freed already. So this keeps its name and not the machine.
	var its_kind: String = hauler.kind
	var on_gone := func(kind: String, _at: Vector3) -> void: gone[0] = gone[0] or kind == its_kind
	if T.plant_active("--plant-crate-falls"):
		on_gone = func(kind: String, _at: Vector3) -> void:
			gone[0] = gone[0] or kind == its_kind
			# It is kept twice: the carrier lets go of it on the ground, and what falls into open sky lands on a deck.
			hauler.ringed_out = false
			var rule: Dictionary = s.rule
			rule = rule.duplicate(true)
			var pay: Dictionary = rule.pay
			pay.where = "planted"
			s.rule = rule
	_game.events.enemy_ringed_out.connect(on_gone)
	var hz := Engine.physics_ticks_per_second
	var early := hz == EARLY_HZ
	var stands: Vector3 = hauler.global_position
	if T.plant_active("--plant-at-the-edge"):
		hauler.stands_in = 6.0
		stands = rim.at - rim.dir * 6.0
		hauler.global_position = _game.ctx.terrain.drop_point(stands.x, stands.z, BALL_UP_M)
	var come: Vector3 = rim.dir.rotated(Vector3.UP, deg_to_rad(ASIDE_DEG[hz]))
	var from: Vector3 = stands - come * RUN_UP_M
	from = _game.ctx.terrain.drop_point(from.x, from.z, BALL_UP_M)
	# Along the ground, as a rolling ball comes. Level, it would fly over the machine on a slope.
	var into: Vector3 = (_game.ctx.terrain.drop_point(stands.x, stands.z, BALL_UP_M) - from).normalized()
	var lit_early := false
	var slams: int = hauler.slams
	# It has walked from its place since the ball stopped there. A ball that only hops over would keep the way out chosen
	# then, which may now lead to the machine, and what stands in a way out does not strike. So it rolls up from farther off.
	for i in 2:
		_put(from - come * LandingBook.GO_DIST * 2.0)
		await physics_frame
	for i in int(LIFT_S * hz):
		_put(from)
		await physics_frame
		if hauler.phase == hauler.Phase.WARN and not hauler.tug_active:
			lit_early = lit_early or hauler.hit_here()
			if early and hauler._t > hauler.warn_seconds * 0.5:
				break
		if hauler.slams > slams:
			break
	if not early:
		for i in int(AFTER_SLAM_S * hz):
			_put(from)
			await physics_frame
	var lit: bool = hauler.hit_here()
	_t.check("%s: the light on its chest is dark while it lifts, and lit when it lies slumped" % land,
		not lit_early and lit == not early, "lifting %s, now %s" % [lit_early, lit])
	_put(from, into * RAM_MPS[hz])
	_game.camera.snap(come)
	var met := -1
	var kept := INF
	var came := 0.0
	var last := -INF
	for i in int(RAM_S * hz):
		if T.plant_active("--plant-heavy") and is_instance_valid(hauler):
			hauler.spent_left = 0.0
		_source.hold = {"brake_held": true, "move": Vector2(0.0, -1.0)} if met >= 0 and i - met > BRAKES_AFTER_S * hz \
			else ({"move": Vector2(0.0, 1.0)} if met < 0 else {})
		if met < 0:
			came = _game.player.state.velocity.dot(into)
		await physics_frame
		if met < 0 and is_instance_valid(hauler) and hauler.is_knocked():
			met = i
		if met >= 0 and i - met <= int(0.1 * hz):
			kept = minf(kept, _game.player.state.velocity.dot(into))
		last = maxf(last, (_game.player.shown_position() - rim.at).dot(rim.dir))
	_source.hold = {}
	_t.check("%s: the ball rolls on at its speed" % land, met >= 0 and came > 5.0 and kept >= came * KEEPS and kept < INF, "%.1f of %.1f m/s" % [kept, came])
	_t.check("%s: whoever brakes %.1f s after the ram stops before the edge" % [land, BRAKES_AFTER_S], last < 0.0, "%.1f m past it" % last)
	_game.events.enemy_ringed_out.disconnect(on_gone)
	_t.check("%s: a ram %s throws it over the edge, and that wins" % [land,
		"while it still lifts" if early else "%.1f s after its slam" % AFTER_SLAM_S], s.done and gone[0])
	_t.check("%s: the job counts, once" % land, _done.count("hauler_bounty") == 1
			and _game.world.locks.job_remaining().is_empty(), "%s, left %s" % [_done, _game.world.locks.job_remaining()])
	if not _t.check("%s: the crate stays on the ground it left" % land,
			is_instance_valid(s.pickup) and (rim.at - s.pickup.global_position).dot(rim.dir) > 0.0
			and absf(s.pickup.global_position.y - _game.ctx.terrain.height(s.pickup.global_position.x, s.pickup.global_position.z)) < GROUND_M,
			str(s.pickup.global_position) if is_instance_valid(s.pickup) else "no crate"):
		return
	var crate: Vector3 = s.pickup.global_position
	var parts := [0]
	var on_part := func(_id: String, source: String): parts[0] += int(source == s.rule.pay.source)
	_game.events.part_gained.connect(on_part)
	var along: Vector3 = rim.dir.cross(Vector3.UP)
	var start := crate - along * 5.0
	_put(_game.ctx.terrain.drop_point(start.x, start.z, BALL_UP_M), along * 12.0)
	for i in int(PICKUP_S * Engine.physics_ticks_per_second):
		await physics_frame
		if s.pickup_taken:
			break
	_game.events.part_gained.disconnect(on_part)
	_t.eq("%s: a rolling ball picks it up there" % land, parts[0], 1)
