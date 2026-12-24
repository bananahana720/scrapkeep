extends SceneTree
# Scratch: how many blows of a pack hit in a minute, how close together, and how many chasers cut the corner at once.
# args: ROW SPEED (0 stands, else it rolls round and round through the pack). Works on the trunk and on both branches.
const Yard := preload("res://src/dev/yard.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
var _hits := []
var _clock := 0.0
func _initialize() -> void:
	var game = load("res://src/game.gd").new()
	var fixed: Dictionary = game.get_script().get_script_constant_map()
	if fixed.has("YARD_TABLE"):
		game.table = fixed.YARD_TABLE
	else:
		var way := GDScript.new()
		way.source_code = "extends \"res://src/game.gd\"\nfunc _chosen_table():\n\treturn load(\"res://src/dev/yard_table.gd\")\n"
		way.reload()
		game.free()
		game = way.new()
	game.test_mode = true
	root.add_child(game)
	_run(game)
func _run(game) -> void:
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var args := OS.get_cmdline_user_args()
	var pace := float(args[1])
	var yard = Yard.hook(game, args[0])
	game.player.source = Intent.Scripted.new()
	Engine.physics_ticks_per_second = 90
	game.events.player_hit.connect(func(_a, _s): _hits.append(_clock))
	var hurt := 0
	var last_hp := 9000.0
	var gaps := []
	var most_cut := 0
	var rounds := 1 if pace == 0.0 else 3
	var seconds := 60.0 / rounds
	var shown := []
	for round in rounds:
		yard.pack.clear()
		game.flow.retry_stage()
		while yard.pack.is_empty():
			await physics_frame
		game.flow.beacon.duration = INF
		game.run.set_max_hp(9000.0)
		AttackBudget.reset_tree(self)
		var spot: Vector3 = game.player.ball_position()
		_hits = []
		for body in yard.pack:
			if body.has_signal("hit_player"):
				body.hit_player.connect(func(amount, _shove):
					var c = game.combat
					print("blow | %.2f | %s | %.1f | scale %s | live %s | shielded %s | grace %.2f | won %s | in play %s | armour %s | booked open %s | speed %.1f | hp %.0f of %.0f" % [_clock, body.kind, amount, c._director().damage_scale() if c._director() != null else "none", c.blows_live(), game.run.shielded(), game.run.consumable_grace_left, game.run.fight_won(), game.flow.in_play(), game.run.armor_mode, LandingBook.open(), game.player.planar_velocity().length(), game.run.hp, game.run.max_hp]))
		for i in roundi(seconds * 90):
			_clock = i / 90.0
			if game.run.hp < last_hp and i > 0:
				hurt += 1
			game.run.hp = 9000.0
			last_hp = 9000.0
			var ball: Vector3 = game.player.ball_position()
			var go := Vector3.ZERO
			if pace > 0.0:
				var out := Vector3(ball.x, 0.0, ball.z + 60.0)
				var r := out.normalized() if out.length() > 0.1 else Vector3.RIGHT
				go = (Vector3(-r.z, 0.0, r.x) + r * clampf((16.0 - out.length()) * 0.1, -0.5, 0.5)).normalized() * pace
			elif Vector2(ball.x - spot.x, ball.z - spot.z).length() > 0.5:
				game.player.reset_to(spot)
			game.player.set_velocity_now(go + Vector3.UP * game.player.state.velocity.y)
			var cut := 0
			for body in yard.pack:
				if is_instance_valid(body) and body.has_method("cuts_corners") and body.cuts_corners():
					cut += 1
			most_cut = maxi(most_cut, cut)
			await physics_frame
		for i in range(1, _hits.size()):
			gaps.append(_hits[i] - _hits[i - 1])
		shown.append(_hits.size())
	gaps.sort()
	print("step4 | %s | %.0f m/s | hits %s in %.0f s | %d cost health | closest %s | under 0.6 s: %d | corner cutters at once %d" % [args[0], pace, shown, seconds * rounds, hurt,
		gaps.slice(0, 8).map(func(g): return snappedf(g, 0.01)), gaps.filter(func(g): return g < 0.595).size(), most_cut])
	quit(0)
