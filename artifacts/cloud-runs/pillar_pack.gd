extends SceneTree
# Scratch: a pack of four and a ball beside a pillar. How many attacks a minute, and the longest quiet. Trunk and branch.
# args: PACK(kinds joined with +) THING(open|pillar|crate|loose) WAY(sits|orbits) [seconds]
const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
class YardGame extends Game:
	func _chosen_table():
		return YardTable
const AT := Vector2(-40.0, -85.0)
const SIZE := {"pillar": Vector3(3, 9, 3), "crate": Vector3(5, 4.5, 5), "loose": Vector3(2.5, 2.5, 2.5)}
var _hits := 0
func _initialize() -> void:
	var game := YardGame.new()
	game.test_mode = true
	root.add_child(game)
	_run(game)
func _run(game) -> void:
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var args := OS.get_cmdline_user_args()
	var kinds := Array(args[0].split("+"))
	var thing: String = args[1]
	var way: String = args[2]
	var seconds := float(args[3]) if args.size() > 3 else 60.0
	var yard = Yard.hook(game, "one_chaser")
	game.player.source = Intent.Scripted.new()
	while yard.pack.is_empty():
		await physics_frame
	var hz := 90
	Engine.physics_ticks_per_second = hz
	for group in ["enemy", "enemy_shot"]:
		for node in get_nodes_in_group(group):
			node.queue_free()
	var player = game.player
	var ball: Vector3 = game.ctx.terrain.drop_point(AT.x, AT.y, 1.0)
	player.reset_to(ball)
	game.flow.beacon.duration = INF
	game.run.set_max_hp(9000.0)
	game.run.hp = 9000.0
	AttackBudget.reset_tree(self)
	var pillar := ball + Vector3(0, 0, 5.0)
	if thing != "open":
		var body: PhysicsBody3D = RigidBody3D.new() if thing == "loose" else StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = SIZE[thing]
		shape.shape = box
		body.add_child(shape)
		game.add_child(body)
		body.global_position = pillar + Vector3.UP * (box.size.y * 0.5 - 1.0)
		if body is RigidBody3D:
			body.mass = 60.0
	var units := []
	var ranks := PackMuster.ranks(kinds)
	for i in ranks.size():
		var spot: Vector3 = game.ctx.terrain.drop_point(AT.x + (i - (ranks.size() - 1) * 0.5) * 3.0, AT.y + 14.0, 2.4)
		var body: Node3D = PackMuster.send(game.ctx.spawner, ranks[i], spot)
		body.set_meta(AttackBudget.PACK_META, 1)
		units.append({"body": body, "kind": String(ranks[i].kind), "at": [], "bearings": []})
	var clock := [0.0]
	var all := []
	for unit in units:
		var body = unit.body
		body.attack_phase.connect(func(facts):
			if facts.phase == body.PHASE_WINDUP:
				unit.at.append(clock[0])
				all.append(clock[0]))
	game.events.player_hit.connect(func(_a, _s): _hits += 1)
	for i in roundi(2.2 * hz):
		_sit(player, ball)
		await physics_frame
	_hits = 0
	all.clear()
	for unit in units:
		unit.at.clear()
	for i in roundi(seconds * hz):
		clock[0] = i / float(hz)
		if way == "sits":
			_sit(player, ball)
		else:
			var out: Vector3 = player.ball_position() - pillar
			out.y = 0.0
			var r := out.normalized()
			var go := (Vector3(-r.z, 0, r.x) + r * clampf((6.0 - out.length()) * 0.2, -0.6, 0.6)).normalized()
			player.set_velocity_now(go * 10.0 + Vector3.UP * player.state.velocity.y)
		game.run.hp = 9000.0
		if i % (2 * hz) == 0:
			for unit in units:
				if is_instance_valid(unit.body) and not unit.body.is_dead():
					var off: Vector3 = unit.body.global_position - player.ball_position()
					unit.bearings.append("%d/%d" % [roundi(rad_to_deg(atan2(off.x, off.z))), roundi(Vector2(off.x, off.z).length())])
		await physics_frame
	print("pack | %s | %s | %s | %d attacks | %.1f a minute | %d hits | first after %.1f s | longest quiet %.1f s | alive %d" % [args[0], thing, way, all.size(),
		all.size() * 60.0 / seconds, _hits, all[0] if not all.is_empty() else -1.0, _quiet(all, seconds), units.filter(func(u): return is_instance_valid(u.body) and not u.body.is_dead()).size()])
	for unit in units:
		print("one | %s | %s | %s | %s | %d attacks | longest quiet %.1f s | bearing/metres every 2 s: %s" % [args[0], thing, way, unit.kind, unit.at.size(), _quiet(unit.at, seconds), " ".join(unit.bearings.slice(0, 10))])
	quit(0)
static func _quiet(times: Array, seconds: float) -> float:
	var most := 0.0
	var last := 0.0
	for t in times + [seconds]:
		most = maxf(most, t - last)
		last = t
	return most
func _sit(player, at: Vector3) -> void:
	var off: Vector3 = player.ball_position() - at
	if Vector2(off.x, off.z).length() > 0.5:
		player.reset_to(at)
	player.set_velocity_now(Vector3(0.0, player.state.velocity.y, 0.0))
