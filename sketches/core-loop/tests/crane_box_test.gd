extends SceneTree

# The gate crane's hanging box (combat/rogue_fisher.gd), met by the real ball at 60, 90 and 120 Hz: rolled into
# at 8, 14 and 22 m/s, in its middle and beside it, and into the machine's own body from the side.
# `-- 60`, `-- 90` or `-- 120` runs one rate.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Leaf := preload("res://src/combat/rival_leaf.gd")
const Intent := preload("res://src/movement/intent.gd")

const SPEEDS := [8.0, 14.0, 22.0]
const FLOOR := Vector3(128.0, 0.0, 20.0)
const AHEAD := 6.9

const KEPT := 0.85
const ROWS := [["box, middle", 0.0, false], ["box, beside", 1.6, false], ["body, middle", 0.0, true], ["body, beside", 1.6, true]]

var t := T.new("crane_box_test")
var game
var player


func _initialize() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _run() -> void:
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	game.run.set_max_hp(99999.0)
	var usual := Engine.physics_ticks_per_second
	var asked := OS.get_cmdline_user_args()
	for hz in [60, 90, 120]:
		if not asked.is_empty() and str(hz) not in asked:
			continue
		Engine.physics_ticks_per_second = hz
		for i in 60:
			await physics_frame
		var swung := {}
		for speed in SPEEDS:
			for open in [false, true]:
				for row in ROWS:
					var got := await _roll(speed, open, row[1], row[2])
					var name := "%d Hz, %s, %s, %.0f m/s" % [hz, row[0], "open" if open else "shut", speed]
					var said := "slowest %.1f, after it %.1f, %.1f of that ahead, %d rams, %.1f %% of its health, swung %.0f degrees" % [got.slowest, got.after, got.along, got.rams, got.cost * 100.0, rad_to_deg(got.swung)]
					if row[2]:
						print("     %s: %s" % [name, said])
						continue
					t.check(name + ": the ball rolls on the way it went", got.slowest >= speed * KEPT and got.along >= speed * KEPT, said)
					t.check(name + ": and it is hit once, if that was a ram", got.rams == (1 if speed >= player.tuning.tier_cruise() * 0.55 else 0) and got.hurt == 0, said)
					swung[row[0] + str(open)] = swung.get(row[0] + str(open), []) + [got.swung]
		for from in swung:
			var wide: Array = swung[from]
			t.check("%d Hz, %s: the harder the hit, the wider it swings" % [hz, from], wide[0] > 0.3 and wide[1] > wide[0] + 0.1 and wide[2] > wide[1] + 0.1, str(wide.map(func(angle): return snappedf(rad_to_deg(angle), 0.1))))
		await _swings_back(hz)
	Engine.physics_ticks_per_second = usual
	game.free()
	quit(t.verdict())


# One roll at it. The machine looks along +z and stands still; into its body the ball comes from the side.
func _roll(speed: float, open: bool, beside: float, body: bool) -> Dictionary:
	var hz := Engine.physics_ticks_per_second
	var way := Vector3.RIGHT if body else Vector3.FORWARD
	var from := FLOOR + (Vector3(-9.0, 0.0, beside) if body else Vector3(beside, 0.0, AHEAD + 7.0))
	player.reset_to(game.ctx.terrain.drop_point(FLOOR.x - 60.0, FLOOR.z, 1.05))
	await physics_frame
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", game.ctx.terrain.drop_point(FLOOR.x, FLOOR.z, 3.6))
	rogue.live = func(): return true
	rogue.meet(1)
	# It waits on its stand and does nothing but turn to the ball.
	rogue.take_place({"starts_past_z": 100000.0})
	rogue.rotation.y = PI
	rogue.begin_act(rogue.Act.OPEN if open else rogue.Act.STAND)
	rogue.started = open
	rogue.set_physics_process(not body)
	var rams := []
	var struck := func(enemy: Node3D, kind: String, _force: float):
		if enemy == rogue and kind == "ram":
			rams.append(true)
	player.struck.connect(struck)
	var hurt := []
	rogue.hit_player.connect(func(_amount: float, _shove: Vector3): hurt.append(true))
	for i in 3:
		await physics_frame
	player.reset_to(game.ctx.terrain.drop_point(from.x, from.z, 1.05), way * speed)
	var had: float = rogue.hp
	var before := speed
	var slowest := INF
	var after := Vector3.ZERO
	var swung := 0.0
	for i in int(1.4 * 9.0 / speed * hz) + hz / 4:
		await physics_frame
		var v: Vector3 = player.planar_velocity()
		slowest = minf(slowest, v.length())
		after = v
		swung = maxf(swung, rogue.hanging_leaf().out)
	var out := {"before": before, "slowest": slowest, "after": after.length(), "along": after.dot(way), "cost": (had - rogue.hp) / rogue.max_hp, "hp": rogue.max_hp,
		"rams": rams.size(), "hurt": hurt.size(), "swung": swung}
	player.struck.disconnect(struck)
	rogue.free()
	return out


# With nothing rolling into it any more it comes to hang where it hung, and can then be hit again.
func _swings_back(hz: int) -> void:
	var leaf := Leaf.new()
	var at := Transform3D.IDENTITY
	var hung := leaf.pose(at, 1.0, 0.0).origin
	var hits := 0
	var again := 0
	var there := 0.0
	var ball := hung + Vector3(0.0, 0.0, -9.0)
	var rolls := Vector3(0.0, 0.0, 14.0)
	for i in hz * 12:
		ball += rolls / hz
		hits += 1 if leaf.step(1.0 / hz, at, 1.0, 0.0, ball, rolls, 1.0, true) else 0
		if leaf.pose(at, 1.0, 0.0).origin.distance_to(hung) > 0.05:
			there = float(i) / hz
	ball = hung + Vector3(0.0, 0.0, -9.0)
	for i in hz * 2:
		ball += rolls / hz
		again += 1 if leaf.step(1.0 / hz, at, 1.0, 0.0, ball, rolls, 1.0, true) else 0
	t.check("%d Hz: one hit a pass, then it hangs still where it hung, then it can be hit again" % hz, hits == 1 and again == 1 and there > 1.0 and there < 10.0, "%d, %d, still after %.1f s" % [hits, again, there])
