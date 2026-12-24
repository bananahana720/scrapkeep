extends SceneTree

# What the player sees in the gate crane's first fight, at 60, 90 and 120 Hz. Its boiler opens round the
# ball and goes near the lens, carried and lying, stands on its base and is not red. While it winds up the
# mark says "hit now" only to a ball that could break it off: fast enough for a good ram, on its way in,
# in time, and by a way it can roll. The plate reads every other machine as it did before.

const Game := preload("res://src/game.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const Rival := preload("res://src/combat/rival.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")

# The flat bed of the canal: level from z -10 to 34 and 16 m wide, so a ball rolls in straight.
const CANAL_X := 140.0
const CRANE_Z := 20.0

var failures := 0
var game
var lens: Camera3D


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	lens = Camera3D.new()
	root.add_child(lens)
	var usual := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for _i in 600:
			await physics_frame
			if is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
				break
		_check(is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz), "%d Hz: bodies move at the rate the test steps" % hz)
		_boiler_in_flight(hz)
		await _boiler_lying(hz)
		_ring_by_speed_way_and_time(hz)
		await _ring_needs_a_way_there(hz)
		_ring_ends_with_the_windup(hz)
		for act in ["CAST", "LIFT"]:
			await _a_ram_under_the_ring_breaks_it(hz, act, 19.0, 16.0)
			await _a_ram_under_the_ring_breaks_it(hz, act, 11.0, 10.0)
	Engine.physics_ticks_per_second = usual
	_others_read_as_before()
	_numbers_stay()
	print("crane_first_fight_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	game.free()
	quit(0 if failures == 0 else 1)


func _floor(x: float, z: float, clearance: float) -> Vector3:
	return game.ctx.terrain.drop_point(x, z, clearance)


# A crane in its fight, on the canal floor unless `at` says where else.
func _crane(at := Vector2(CANAL_X, CRANE_Z)) -> Node3D:
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", _floor(at.x, at.y, 4.8))
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place({})
	rogue.started = true
	return rogue


# The ball this far down the canal from the crane, rolling at it. A speed under 0 rolls away.
func _ball(rogue: Node3D, metres: float, speed: float) -> void:
	game.player.reset_to(_floor(rogue.global_position.x, rogue.global_position.z - metres, 1.05), Vector3(0.0, 0.0, speed))


func _boilers() -> Array:
	return get_nodes_in_group(NearLens.STANDS).filter(func(node): return node is MeshInstance3D and not node.is_queued_for_deletion() \
		and node.mesh != null and node.mesh.get_surface_count() > 0 and node.mesh.surface_get_name(0) == "rogue_boiler")


# Looks at the boiler from `metres` beyond it, the ball on the near side of it.
func _look(near_lens: NearLens, boiler: Node3D, ball: Vector3, metres: float) -> bool:
	var away := boiler.global_position - ball
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.BACK
	lens.global_position = boiler.global_position + away * metres + Vector3.UP * 0.4
	lens.look_at(ball, Vector3.UP)
	near_lens.step([], lens, ball, 0.5, [boiler])
	return near_lens.hides(boiler)


func _clear_boilers() -> void:
	for boiler in _boilers():
		boiler.free()


func _boiler_in_flight(hz: int) -> void:
	_clear_boilers()
	var rogue := _crane()
	_ball(rogue, 22.0, 0.0)
	rogue.begin_act(rogue.Act.LIFT)
	var found := _boilers()
	_check(found.size() == 1, "%d Hz: with nobody to lift it takes its boiler up" % hz)
	if found.size() != 1:
		rogue.free()
		return
	var boiler: MeshInstance3D = found[0]
	var paint := boiler.material_override as ShaderMaterial
	_check(not boiler.top_level and paint != null and EnemyModelKit.uses_sightline(paint.shader), "%d Hz: it wears the paint that opens round the ball and draws its ink line" % hz)
	var colors: PackedColorArray = boiler.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	_check(not colors.is_empty() and not Array(colors).any(func(c): return c.r > 0.5 and c.g < c.r * 0.6), "%d Hz: nothing on it is red" % hz)
	var near_lens := NearLens.new()
	var lowest := INF
	var seconds := 0.0
	var ring_seen := true
	while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and seconds < 6.0:
		var mark: Node3D = rogue.telegraph()
		if mark != null:
			ring_seen = ring_seen and mark.is_visible_in_tree()
			# The ball stays where the boiler comes down.
			game.player.reset_to(_floor(mark.center.x, mark.center.z, 1.05), Vector3.ZERO)
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
		if rogue.act == rogue.Act.THROW and is_instance_valid(boiler):
			var base: float = boiler.global_position.y - boiler.mesh.get_aabb().size.y * 0.5
			lowest = minf(lowest, base - game.ctx.terrain.height(boiler.global_position.x, boiler.global_position.z))
			if seconds > 0.0 and boiler.global_position.distance_to(game.player.ball_position()) < 2.5:
				var gone := _look(near_lens, boiler, game.player.ball_position(), 3.0)
				_check(gone, "%d Hz: coming down on the ball, it goes from before the lens" % hz)
				_check(mark == null or mark.is_visible_in_tree(), "%d Hz: and its red mark stays" % hz)
				break
	_check(ring_seen, "%d Hz: the mark on the ground is up all the way" % hz)
	_check(lowest > -0.4, "%d Hz: carried down, it does not sink into the floor (%.2f m)" % [hz, lowest])
	rogue.free()
	near_lens.clear()


func _boiler_lying(hz: int) -> void:
	_clear_boilers()
	var rogue := _crane()
	_ball(rogue, 22.0, 0.0)
	rogue.begin_act(rogue.Act.LIFT)
	var seconds := 0.0
	while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and seconds < 6.0:
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
	rogue.free()
	for _i in hz * 3:
		await physics_frame
	var found := _boilers()
	_check(found.size() == 1, "%d Hz: thrown, one boiler lies there (%d)" % [hz, found.size()])
	if found.size() != 1:
		return
	var boiler: MeshInstance3D = found[0]
	var floor_y: float = game.ctx.terrain.height(boiler.global_position.x, boiler.global_position.z)
	var base: float = boiler.global_position.y - boiler.mesh.get_aabb().size.y * 0.5 - floor_y
	_check(boiler.global_basis.y.dot(Vector3.UP) > 0.99 and absf(base) < 0.3, "%d Hz: it stands on its base (%.2f m off the floor)" % [hz, base])
	var beside := Vector2(boiler.global_position.x + 0.6, boiler.global_position.z)
	var ball := _floor(beside.x, beside.y, 1.0)
	var near_lens := NearLens.new()
	_check(_look(near_lens, boiler, ball, 3.0), "%d Hz: lying, with the ball beside it, it goes from before the lens" % hz)
	_check(not _look(near_lens, boiler, ball, 12.0), "%d Hz: and is drawn again from further off" % hz)
	near_lens.clear()
	boiler.free()


# Held at one spot with one speed, so that only the rule of the mark is judged.
func _ring_by_speed_way_and_time(hz: int) -> void:
	for act in ["CAST", "LIFT"]:
		for row in [[18.0, 12.0, true, "a fast ball on its way in"], [Rival.GOOD_RAM - 4.0, 12.0, false, "a ball too slow to break it"],
				[-18.0, 12.0, false, "a ball that rolls away"], [18.0, 40.0, false, "a ball too far to arrive in time"]]:
			var rogue := _crane()
			var plate := BossPlate.new()
			plate.bind(rogue)
			_ball(rogue, row[1], row[0])
			rogue.begin_act(rogue.Act[act])
			var shown := false
			var left := 0.0
			for _i in hz / 2:
				_ball(rogue, row[1], row[0])
				rogue.step_sim(1.0 / hz)
				shown = shown or rogue.ram_breaks()
				left = maxf(left, plate.open_left())
			_check(rogue.ball_can_come(rogue.global_position, game.player.ball_position()), "%d Hz: (control) a ball gets there" % hz)
			_check(shown == row[2] and (left > 0.0) == row[2], "%d Hz: %s, %s: mark %s" % [hz, act.to_lower(), row[3], "on" if row[2] else "off"])
			plate.free()
			rogue.free()


# The same ball and speed with a long wall between them: nothing rolls through or round it.
func _ring_needs_a_way_there(hz: int) -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = Hitscan.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(48.0, 10.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = _floor(CANAL_X, CRANE_Z - 6.0, 2.0)
	await physics_frame
	for act in ["CAST", "LIFT"]:
		var rogue := _crane()
		_ball(rogue, 12.0, 18.0)
		rogue.begin_act(rogue.Act[act])
		var shown := false
		for _i in hz / 2:
			_ball(rogue, 12.0, 18.0)
			rogue.step_sim(1.0 / hz)
			shown = shown or rogue.ram_breaks()
		_check(not rogue.ball_can_come(rogue.global_position, game.player.ball_position()), "%d Hz: (control) no way round the wall" % hz)
		_check(not shown, "%d Hz: %s out of the ball's reach: mark off" % [hz, act.to_lower()])
		rogue.free()
	wall.free()
	await physics_frame


func _ring_ends_with_the_windup(hz: int) -> void:
	var rogue := _crane()
	_ball(rogue, 5.0, 18.0)
	rogue.begin_act(rogue.Act.LIFT)
	var in_lift := false
	var later := false
	var seconds := 0.0
	while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and seconds < 6.0:
		_ball(rogue, 5.0, 18.0)
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
		if rogue.act == rogue.Act.LIFT:
			in_lift = in_lift or rogue.ram_breaks()
		else:
			later = later or rogue.ram_breaks()
	_check(in_lift and not later, "%d Hz: on while it lifts, never once it throws" % hz)
	rogue.free()
	rogue = _crane()
	_ball(rogue, 12.0, 18.0)
	rogue.begin_act(rogue.Act.LIFT)
	for _i in hz / 2:
		_ball(rogue, 12.0, 18.0)
		rogue.step_sim(1.0 / hz)
	var before: bool = rogue.ram_breaks()
	_ball(rogue, 5.0, 22.0)
	rogue.judge_afresh()
	game.ctx.spawner.strike(rogue, "ram", 22.0)
	_check(before and rogue.act == rogue.Act.OPEN and not rogue.ram_breaks(), "%d Hz: a ram breaks the lift and the mark's claim ends in the same tick" % hz)
	rogue.free()


# The ball itself rolls in: whenever the mark came up, its ram breaks the wind-up off.
func _a_ram_under_the_ring_breaks_it(hz: int, act: String, speed: float, metres: float) -> void:
	var rogue := _crane()
	_ball(rogue, metres, speed)
	rogue.begin_act(rogue.Act[act])
	var on := 0
	var ticks := 0
	while rogue.act == rogue.Act[act] and ticks < hz * 4:
		await physics_frame
		rogue.step_sim(1.0 / hz)
		on += int(rogue.ram_breaks())
		ticks += 1
	var broke: bool = rogue.act == rogue.Act.OPEN and rogue.good_rams > 0
	print("  ends %s, good rams %d, ball %s at %.0f m/s, crane %s, after %.2f s" % [rogue.Act.keys()[rogue.act], rogue.good_rams,
		game.player.ball_position().round(), game.player.state.velocity.length(), rogue.global_position.round(), ticks / float(hz)])
	if speed >= Rival.GOOD_RAM:
		_check(broke and on >= hz * 0.3, "%d Hz: %s, ball rolling in at %.0f m/s: mark up %.2f s and the ram broke it off" % [hz, act.to_lower(), speed, on / float(hz)])
	else:
		_check(on == 0 or broke, "%d Hz: %s, ball rolling in at %.0f m/s: no mark for a ram that does nothing (up %.2f s, broke %s)" % [hz, act.to_lower(), speed, on / float(hz), broke])
	rogue.free()


func _others_read_as_before() -> void:
	var skip = game.ctx.spawner.spawn_enemy("rogue_skip", _floor(CANAL_X, CRANE_Z, 4.8))
	skip.set_physics_process(false)
	var plate := BossPlate.new()
	plate.bind(skip)
	var shut := plate.open_left()
	skip.state = skip.State.WEAK
	_check(not skip.has_method("ram_breaks") and shut == 0.0 and plate.open_left() == 1.0, "a rogue without ram_breaks(): the plate reads it as before (%.1f, %.1f)" % [shut, plate.open_left()])
	skip.free()
	var warden = game.ctx.spawner.spawn_enemy("warden", _floor(CANAL_X, CRANE_Z, 6.0))
	warden.set_physics_process(false)
	plate.bind(warden)
	shut = plate.open_left()
	var guard = warden.posture_model()
	guard.staggered = true
	guard.stagger_left = 2.0
	var opened := plate.open_left()
	_check(not warden.has_method("ram_breaks") and shut == 0.0 and opened > 0.0, "a big boss: shut 0, open %.2f, as before" % opened)
	plate.free()
	warden.free()


# The claim changes the mark and nothing else.
func _numbers_stay() -> void:
	var rogue := _crane()
	var plate := BossPlate.new()
	plate.bind(rogue)
	var read := func() -> Array:
		return [plate.health(), plate.guard(), plate.glyph_id(), plate.bar_color(), rogue.is_weak(), rogue.weight, rogue.hit_mult("ram", ""), rogue.plating_for("ram", ""), rogue.hp]
	# Both are read at one ball speed, which is what decides the damage of a ram.
	var judged := func(claim: bool) -> Array:
		_claims(rogue, claim)
		_ball(rogue, 12.0, 18.0)
		rogue.judge_afresh()
		return read.call()
	var with: Array = judged.call(true)
	var without: Array = judged.call(false)
	_check(with == without, "health, guard, weight and damage are the same with and without the mark: %s and %s" % [with, without])
	var hurt := []
	for claim in [true, false]:
		var other := _crane()
		_claims(other, claim)
		hurt.append(other.take_damage(40.0))
		other.free()
	_check(hurt[0] == hurt[1] and hurt[0] > 0.0, "a blow of 40 takes %s with and without it" % [hurt])
	plate.free()
	rogue.free()


# Winds up a cast and holds the ball where it makes the crane claim the mark, or not.
func _claims(rogue: Node3D, claim: bool) -> void:
	var speed := 18.0 if claim else Rival.GOOD_RAM - 4.0
	var hz := Engine.physics_ticks_per_second
	_ball(rogue, 12.0, speed)
	if rogue.act != rogue.Act.CAST:
		rogue.begin_act(rogue.Act.CAST)
	for _i in hz / 4:
		_ball(rogue, 12.0, speed)
		rogue.step_sim(1.0 / hz)
	_check(rogue.act == rogue.Act.CAST and rogue.ram_breaks() == claim, "(control) in its cast the crane claims %s" % claim)
