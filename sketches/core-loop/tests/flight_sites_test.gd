# smoke: solo timeout=300s
extends SceneTree

# FLIGHT-SITES (perf lane, flume entry): where stages build on workers (a played game, a frame-capture bot run),
# the launch toward the next park stage builds that stage's activity sites during the flight, under a hidden and
# disabled holder, and the entry takes every one it would build again (activities._on_launched, _adopt). The 4080
# probe on c3abb730 (scrapkeep#512) had the flume entry's sites at 37 ms of 105.
#
# Plays the park table headless through the real flow with SimClock.ticks off, as a played game, and checks:
#   - the launch's own tick plans nothing; the flight plans, then builds the flume's sites, with no body in the physics
#     space and nothing shown;
#   - the entry takes all of them, shows them, and Interact knows their devices and posts;
#   - the taken sites equal a stage 2 retry's own build node for node (class, name, place) and read the same graph;
#   - a run change in the flight (parts, health, class) leaves them untaken;
#   - a retry of stage 1 during the flight drops the flight's sites and builds stage 1 as before;
#   - a bot run (SimClock.ticks) builds nothing ahead.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CrewSign := preload("res://src/world/crew_sign.gd")
const Flow := preload("res://src/core/flow.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# The splash of the flooded trough follows the ball from its first drawn picture on.
const AT_THE_BALL := "WorldFx_spill_surge_ball"
const SETTLE_TICKS := 30
const WAIT_TICKS_MAX := 3600

var _game
var _t := T.new("flight_sites_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SimClock.ticks = false
	seed(11)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await physics_frame
	await physics_frame
	_game.run.run_seed_override = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(SETTLE_TICKS)
	_t.check("the run is on park stage 1", _game.flow.stage() == 1, "stage %d" % _game.flow.stage())
	var activities = _game.world.activities
	var terrain = _game.ctx.terrain
	terrain.prepare(2)
	var waited := 0
	while not terrain.is_ready(2) and waited < WAIT_TICKS_MAX:
		await physics_frame
		waited += 1
	_t.check("stage 2's ground is ready before the launch, as in play", terrain.is_ready(2), "%d ticks" % waited)

	# A retry of stage 1 in the flight: the flight's sites go, stage 1 builds as before.
	await _launch()
	await _ticks(20)
	var holder = activities._ahead.get("holder")
	_t.check("the flight starts stage 2's sites", is_instance_valid(holder) and activities._ahead.built.size() > 0,
		"%s" % [activities._ahead.get("built", []).size()])
	_game.flow.retry_stage()
	var retry1_wait := 0
	while retry1_wait < 600 and not activities.is_built():
		await process_frame
		retry1_wait += 1
	await _ticks(2)
	_t.check("a retry in the flight drops the flight's sites", not is_instance_valid(holder) or holder.is_queued_for_deletion(), "")
	_t.check("the retry built stage 1 itself", _game.flow.stage() == 1 and activities.last_entry_adopted == 0 and not activities.sites.is_empty(),
		"stage %d adopted %d sites %d" % [_game.flow.stage(), activities.last_entry_adopted, activities.sites.size()])

	# The launch: stage 2's sites are built in the flight and taken whole at the entry.
	await _launch()
	var ahead: Dictionary = activities._ahead
	_t.check("the launch's own tick plans nothing (the kick's frame)", not ahead.is_empty() and ahead.plan.is_empty(), "")
	var plan_wait := 0
	while plan_wait < 60 and not ahead.is_empty() and ahead.plan.is_empty():
		await process_frame
		plan_wait += 1
	print("flight_sites_test: the flight's plan took %.1f ms" % (activities.last_ahead_plan_usec / 1000.0))
	var plan_size: int = ahead.plan.sites.size() if not ahead.is_empty() and not ahead.plan.is_empty() else 0
	var ticks := 0
	while ahead.get("built", []).size() < plan_size and _game.flow.state_name() == "launch" and ticks < 200:
		await physics_frame
		ticks += 1
	var siphon := "activity_camp_siphon_camp"
	_t.check("Siphon stays out of the departing Dam", not _game.ctx.destructibles.has_piece(siphon))
	holder = ahead.get("holder")
	print("flight_sites_test: the flight's builds [%s]" % ", ".join(activities.last_ahead_steps))
	_t.check("the flight built every planned site before the entry", plan_size > 0 and ahead.built.size() == plan_size
		and _game.flow.state_name() == "launch", "%d of %d, %s after %d ticks" % [ahead.get("built", []).size(), plan_size, _game.flow.state_name(), ticks])
	_t.check("the flight's sites are hidden and out of the physics space", is_instance_valid(holder) and not holder.visible
		and holder.process_mode == Node.PROCESS_MODE_DISABLED and _bodies_in_space(holder) == 0, "%d bodies in space" % _bodies_in_space(holder))
	# A run change in the flight (a part, a health step) moves prices and rewards: no site is taken then.
	var max_hp: float = _game.run.max_hp
	_game.run.max_hp += 10
	var stale = activities._adopt(ahead, 0, ahead.plan.sites[0])
	_game.run.max_hp = max_hp
	_t.check("a run change in the flight leaves the flight's sites untaken", stale == null, "%s" % [stale])
	while _game.flow.state_name() == "launch" and ticks < WAIT_TICKS_MAX:
		await physics_frame
		ticks += 1
	_t.check("the launch entered stage 2", _game.flow.stage() == 2, "stage %d %s" % [_game.flow.stage(), _game.flow.state_name()])
	_t.check("the entry took every site the flight built", activities.last_entry_adopted == plan_size and activities.sites.size() == plan_size,
		"adopted %d of %d, sites %d" % [activities.last_entry_adopted, plan_size, activities.sites.size()])
	_t.check("the taken sites show and run", is_instance_valid(holder) and holder.visible and holder.process_mode == Node.PROCESS_MODE_INHERIT
		and activities.sites.all(func(s): return s.is_visible_in_tree()), "")
	var interact = _game.ctx.root.get_node("Interact")
	var armed := true
	var devices := 0
	for s in activities.sites:
		for device in s.trade_devices:
			armed = armed and interact.devices.has(device)
			devices += 1
		if s.stake_post != null:
			armed = armed and interact.devices.has(s.stake_post)
			devices += 1
	_t.check("Interact knows the taken sites' devices and posts", armed and devices > 0, "%d devices" % devices)
	_t.check("Siphon has a solid body on Flume adoption", _game.ctx.destructibles.has_piece(siphon)
		and _game.ctx.destructibles.body_of(siphon).collision_layer == 1)
	await _drawn()
	var taken := _signature(activities.sites)
	await _ticks(2)
	_t.check("the taken sites' bodies are in the physics space", _bodies_in_space(holder) > 0, "%d" % _bodies_in_space(holder))

	# A retry builds stage 2 at the entry, from the same plan: the same nodes in the same places.
	_game.flow.retry_stage()
	var retry2_wait := 0
	while retry2_wait < 600 and not activities.is_built():
		await process_frame
		retry2_wait += 1
	await _ticks(2)
	_t.check("the stage 2 retry built its own sites", _game.flow.stage() == 2 and activities.last_entry_adopted == 0, "adopted %d" % activities.last_entry_adopted)
	_t.check("Siphon also exists on Flume retry", _game.ctx.destructibles.has_piece(siphon))
	await _drawn()
	var built := _signature(activities.sites)
	_t.check("the taken sites equal the entry's own build node for node", taken == built and taken.size() > plan_size,
		"%d vs %d nodes, first difference %s" % [taken.size(), built.size(), _first_difference(taken, built)])

	# A bot run builds nothing ahead.
	SimClock.ticks = true
	activities._on_launched(Vector3.ZERO)
	_t.check("a bot run builds nothing ahead", activities._ahead.is_empty(), "")
	SimClock.ticks = false

	_game.queue_free()
	await process_frame
	quit(_t.verdict())


# As in play, the beaten Warden's weight is on the ball before it flies. It changes the hull, and a flight that built
# before that would build in vain.
func _launch() -> void:
	var player: PlayerBall = _game.player
	var from: Vector3 = _game.ctx.terrain.drop_point(0.0, 581.0, player.tuning.RADIUS + 0.05)
	_game.run.hp = _game.run.max_hp * 0.3
	_game.flow.unseal()
	var given: ParkGiven = _game.ctx.given
	var waited := 0
	while not given.taken(Flow.WARDEN_WEIGHT) and waited < WAIT_TICKS_MAX:
		player.reset_to(from)
		await physics_frame
		waited += 1
	@warning_ignore("return_value_discarded")
	_t.check("the Warden's weight is on the ball before the launch", given.taken(Flow.WARDEN_WEIGHT), "%d ticks" % waited)
	@warning_ignore("return_value_discarded")
	_t.near("a beaten Warden makes the ball whole", _game.run.hp, _game.run.max_hp, 0.01)
	player.reset_to(from, Vector3.BACK * 30)
	_game.build.gates.close()
	_game.events.reward_chosen.emit("")


func _bodies_in_space(node: Node) -> int:
	if not is_instance_valid(node):
		return 0
	var n := 0
	if node is CollisionObject3D and PhysicsServer3D.body_get_space(node.get_rid()).is_valid():
		n += 1
	for child in node.get_children():
		n += _bodies_in_space(child)
	return n


# Every node under the sites, sorted per site (staggered retry builds near-first, flight builds in plan order):
# class, name without Godot's @ suffix, and place to the centimetre.
# The flooded trough puts its spray in place with its first drawn picture, so both sides of the comparison get some.
func _drawn() -> void:
	for i in 3:
		await process_frame


func _signature(sites: Array) -> PackedStringArray:
	var blocks: Array[String] = []
	for s in sites:
		var lines := PackedStringArray()
		lines.append("graph %s" % [s.graph.get_instance_id() if s.graph != null else 0])
		var root_name: String = "Activity_" + String(s.id) if String(s.name).begins_with("@") else String(s.name)
		lines.append("%s %s %s" % [s.get_class(), root_name, s.global_position.snapped(Vector3.ONE * 0.01)])
		for child in s.get_children():
			_walk(child, lines)
		blocks.append("\n".join(lines))
	blocks.sort()
	var out := PackedStringArray()
	for block in blocks:
		out.append_array(block.split("\n"))
	return out


# A crew sign turns and sways as it stands there, so inside one a part's place counts from the part that carries it.
func _walk(node: Node, out: PackedStringArray, on_sign := false) -> void:
	var line := "%s %s" % [node.get_class(), String(node.name).get_slice("@", 0) if not String(node.name).begins_with("@") else String(node.name).get_slice("@", 1)]
	if node is Node3D and not String(node.name).begins_with(AT_THE_BALL) and not String(node.get_parent().name).begins_with(AT_THE_BALL):
		var at: Vector3 = (node as Node3D).position if on_sign else (node as Node3D).global_position
		line += " %s" % [at.snapped(Vector3.ONE * 0.01)]
	out.append(line)
	for child in node.get_children():
		_walk(child, out, on_sign or node is CrewSign)


static func _first_difference(a: PackedStringArray, b: PackedStringArray) -> String:
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return "%d: %s | %s" % [i, a[i], b[i]]
	return "none" if a.size() == b.size() else "length"


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
