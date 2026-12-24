extends SceneTree

# The gate crane's hanging box (combat/rogue_fisher.gd), met by the real ball at 60, 90 and 120 Hz: rolled into
# at 8, 14 and 22 m/s, in its middle and beside it, into the machine's own body from the side, and into its back
# and on into the box, or through the box and on into the body where it has no room to be dragged aside: each of
# those is one pass and one blow.
# `-- 60`, `-- 90` or `-- 120` runs one rate.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Leaf := preload("res://src/combat/rival_leaf.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Augments := preload("res://src/movement/augments.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const Intent := preload("res://src/movement/intent.gd")

const SPEEDS := [8.0, 14.0, 22.0]
# A flat floor of its own, high over the land.
const FLOOR := Vector3(0.0, 90.0, 0.0)
const AHEAD := 6.9

# Of the speed a ball has there that met nothing: the ground alone slows it a little.
const KEPT := 0.97
# A ram of 14 m/s leaves with at least 11.
const LEAVES := 11.0 / 14.0
# Half its foot: what stands on it is as wide. A hand of the ball may reach over its edge.
const FOOT_HALF := 1.9
const TOUCHES := 0.15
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
	_lay_floor()
	var usual := Engine.physics_ticks_per_second
	var asked := OS.get_cmdline_user_args()
	for hz in [60, 90, 120]:
		if not asked.is_empty() and str(hz) not in asked:
			continue
		Engine.physics_ticks_per_second = hz
		for i in 60:
			await physics_frame
		var swung := {}
		var costs := {}
		for speed in SPEEDS:
			var free := await _rolls_free(speed)
			for open in [false, true]:
				for row in ROWS:
					var got := await _roll(speed, open, row[1], row[2])
					var name := "%d Hz, %s, %s, %.0f m/s" % [hz, row[0], "open" if open else "shut", speed]
					var said := "%.1f with nothing there, met it at %.1f, slowest %.1f, after it %.1f, %.1f of that ahead, %d rams, %.1f %% of its health, swung %.0f degrees" % [free, got.met, got.slowest, got.after, got.along, got.rams, got.cost * 100.0, rad_to_deg(got.swung)]
					if row[2]:
						print("     %s: %s" % [name, said])
						continue
					t.check(name + ": the ball rolls on the way it went", minf(got.slowest, got.along) >= maxf(free * KEPT, speed * LEAVES), said)
					t.check(name + ": and it is hit once, if that was a ram", got.rams == (1 if got.met >= player.tuning.tier_cruise() * 0.55 else 0) and got.hurt == 0, said)
					t.check(name + ": and it rolls past beside the machine, not through it", got.gap >= -TOUCHES, "%.2f m between them, it moved %.1f m" % [got.gap, got.moved])
					costs["%s %.0f %s" % [row[0], speed, open]] = got.cost
					swung[row[0] + str(open)] = swung.get(row[0] + str(open), []) + [got.swung]
				for order in ["its back and then the box", "its box and then the body, hemmed in"]:
					var behind: bool = order.begins_with("its back")
					var through := await _roll(speed, open, 0.0, false, behind, not behind)
					t.check("%d Hz, %s, %s, %.0f m/s: one pass is one blow" % [hz, order, "open" if open else "shut", speed],
						through.rams <= 1 and (speed < 14.0 or through.rams == 1) and through.swung > 0.0 and through.gap < 0.0 and through.used,
						"%d rams, pass used %s, swung %.0f degrees, %.2f m between them" % [through.rams, through.used, rad_to_deg(through.swung), through.gap])
		for speed in SPEEDS.filter(func(v): return v > 14.0):
			for row in ROWS.filter(func(r): return not r[2]):
				var shut: float = costs["%s %.0f false" % [row[0], speed]]
				var opened: float = costs["%s %.0f true" % [row[0], speed]]
				t.check("%d Hz, %s, %.0f m/s: the box counts as the machine does, half as much while it is shut" % [hz, row[0], speed], shut > 0.0 and absf(opened / shut - 2.0) < 0.2, "%.1f %% shut, %.1f %% open" % [shut * 100.0, opened * 100.0])
		for from in swung:
			var wide: Array = swung[from]
			t.check("%d Hz, %s: the harder the hit, the wider it swings" % [hz, from], wide[0] > 0.3 and wide[1] > wide[0] + 0.1 and wide[2] > wide[1] + 0.1, str(wide.map(func(angle): return snappedf(rad_to_deg(angle), 0.1))))
		await _swings_back(hz)
	await _aimed_at()
	Engine.physics_ticks_per_second = usual
	game.free()
	quit(t.verdict())


func _lay_floor() -> void:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(160.0, 2.0, 160.0)
	slab.add_child(shape)
	slab.position = FLOOR + Vector3.DOWN
	game.add_child(slab)


func _over(at: Vector3, high: float) -> Vector3:
	return Vector3(at.x, FLOOR.y + high, at.z)


func _ticks(speed: float) -> int:
	var hz := Engine.physics_ticks_per_second
	return int(1.4 * 9.0 / speed * hz) + hz / 4


# The same roll with no machine there: what the ground leaves of its speed.
func _rolls_free(speed: float) -> float:
	player.reset_to(_over(FLOOR + Vector3(0.0, 0.0, AHEAD + 7.0), 1.05), Vector3.FORWARD * speed)
	for i in _ticks(speed):
		await physics_frame
	return player.planar_velocity().length()


# One roll at it. The machine looks along +z and stands still; into its body the ball comes from the side.
# With `behind` it comes at the machine's back, and the box is the far side of it. With `hemmed` a wall on either
# side leaves the machine no room, so the ball goes on through it.
func _roll(speed: float, open: bool, beside: float, body: bool, behind := false, hemmed := false) -> Dictionary:
	var way := Vector3.RIGHT if body else (Vector3.BACK if behind else Vector3.FORWARD)
	var from := FLOOR + (Vector3(-9.0, 0.0, beside) if body else Vector3(beside, 0.0, -10.0 if behind else AHEAD + 7.0))
	player.reset_to(_over(FLOOR + Vector3(-50.0, 0.0, 0.0), 1.05))
	await physics_frame
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", _over(FLOOR, 3.6))
	rogue.live = func(): return true
	rogue.meet(1)
	# It waits on its stand and does nothing but turn to the ball.
	rogue.take_place({"starts_past_z": 100000.0})
	rogue.rotation.y = PI
	rogue.begin_act(rogue.Act.OPEN if open else rogue.Act.STAND)
	rogue.started = open
	rogue.set_physics_process(not body)
	var walls: Array[Node] = []
	for side in [-1.0, 1.0] if hemmed else []:
		walls.append(_wall(FLOOR + Vector3(side * (rogue.radius + 0.5), 4.0, 0.0)))
	var rams := []
	# Whether each blow left its pass used, so that a ball that slows before the body strikes it no second time.
	var used := []
	var struck := func(enemy: Node3D, kind: String, _force: float):
		if enemy == rogue and kind == "ram":
			rams.append(true)
			(func(): used.append(player.exceptions.passing(enemy))).call_deferred()
	player.struck.connect(struck)
	var hurt := []
	rogue.hit_player.connect(func(_amount: float, _shove: Vector3): hurt.append(true))
	for i in 3:
		await physics_frame
	player.reset_to(_over(from, 1.05), way * speed)
	var had: float = rogue.hp
	var met := 0.0
	var slowest := INF
	var after := Vector3.ZERO
	var swung := 0.0
	var gap := INF
	var stood: Vector3 = rogue.global_position
	for i in _ticks(speed) * (2 if behind else 1):
		# From behind it would turn to the ball and the box would be on the near side after all.
		if behind:
			rogue.rotation.y = PI
		await physics_frame
		var v: Vector3 = player.planar_velocity()
		if met == 0.0 and rogue.hanging_leaf().out > 0.0:
			met = v.length()
		slowest = minf(slowest, v.length())
		after = v
		swung = maxf(swung, rogue.hanging_leaf().out)
		var at: Vector3 = rogue.global_transform.orthonormalized().affine_inverse() * player.ball_position()
		var half: float = FOOT_HALF * rogue.site_scale
		gap = minf(gap, Vector2(maxf(0.0, absf(at.x) - half), maxf(0.0, absf(at.z) - half)).length() - 1.0)
	var out := {"met": met, "slowest": slowest, "after": after.length(), "along": after.dot(way), "cost": (had - rogue.hp) / rogue.max_hp, "hp": rogue.max_hp,
		"rams": rams.size(), "used": not used.has(false), "hurt": hurt.size(), "swung": swung, "gap": gap, "moved": rogue.global_position.distance_to(stood)}
	player.struck.disconnect(struck)
	rogue.free()
	for wall in walls:
		wall.free()
	return out


func _wall(at: Vector3) -> StaticBody3D:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.6, 8.0, 5.0)
	slab.add_child(shape)
	slab.position = at
	game.add_child(slab)
	return slab


# The hook and a shot aimed at the box take the machine, from every side.
func _aimed_at() -> void:
	player.reset_to(_over(FLOOR + Vector3(-50.0, 0.0, 0.0), 1.05))
	await physics_frame
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", _over(FLOOR, 3.6))
	rogue.set_physics_process(false)
	rogue.rotation.y = PI
	for i in 3:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var box: Vector3 = rogue.hanging_leaf().pose(Transform3D(Basis(Vector3.UP, PI), rogue.global_position), rogue.site_scale, 0.0).origin
	for from in [["the front", Vector3(0.0, 0.0, 1.0)], ["aslant", Vector3(1.0, 0.0, 1.0).normalized()], ["the side", Vector3.RIGHT]]:
		for far in [12.0, 20.0, 30.0]:
			var ball: Vector3 = box + from[1] * far
			ball.y = FLOOR.y + 1.0
			var eye: Vector3 = ball + from[1] * 7.0 + Vector3.UP * 3.5
			player.kit.lock_body = null
			player.kit.aim = Augments.no_aim()
			var hook := Harpoon.target(player.kit, player.tuning, space, [rogue], eye, eye.direction_to(box), ball)
			t.check("a hook aimed at the box from %s, %.0f m away, takes the machine" % [from[0], far], hook.get("body") == rogue)
			var shot := _shoot(space, rogue, ball, Hitscan.aim(space, eye, eye.direction_to(box), ball, 60.0).point)
			t.check("a shot aimed at the box from %s, %.0f m away, hits the machine at the box" % [from[0], far], shot == ["leaf"], str(shot))
			print("     and one at 2 m beside it: %s" % [_shoot(space, rogue, ball, box + from[1].cross(Vector3.UP) * 3.2)])
	rogue.free()


# What of the machine a bolt from the ball to there meets.
func _shoot(space: PhysicsDirectSpaceState3D, rogue: Node3D, ball: Vector3, at: Vector3) -> Array:
	var bolts := Bolts.new()
	root.add_child(bolts)
	bolts.setup()
	var met := []
	bolts.on_hit = func(_bolt: Dictionary, enemy: Node3D, _point: Vector3, part: String):
		if enemy == rogue:
			met.append(part)
	bolts.fire({"origin": ball, "dir": ball.direction_to(at), "speed": 60.0, "max_dist": 45.0, "damage": 10.0, "kind": "arc", "weapon_id": "arc_caster", "radius": 0.25,
		"knock": 0.0, "chain_jumps": 0, "chain_range": 0.0, "chain_falloff": 1.0, "color": Color.WHITE, "wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0, "pierce": 0, "source": "weapon"})
	var hz := Engine.physics_ticks_per_second
	for i in hz:
		bolts.step(1.0 / hz, space, [rogue])
	bolts.free()
	return met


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
