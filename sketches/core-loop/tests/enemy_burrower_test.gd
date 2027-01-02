extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Motion := preload("res://src/presentation/enemy_motion.gd")
const Prefs := preload("res://src/core/motion_prefs.gd")
const Spoil := preload("res://src/combat/burrower_spoil.gd")

# The yard's flat, empty ground: on a slope a resting ball rolls out of the ring before a burst.
const MIDDLE := Vector2(0.0, -40.0)
# How much higher burrower_spoil.gd lifts the inner earth clods from the start of a wind-up to its end, without their bob.
const RISE_M := 0.08
const SPAWN_TICKS := 2


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var game
var t := T.new("enemy_burrower_test")
var ball := Vector3.ZERO
var facts := []
var hits := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_chaser", 11)
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	ball = game.ctx.terrain.drop_point(MIDDLE.x, MIDDLE.y, 1.05)
	game.player.reset_to(ball)
	await _frames(30)
	ball = game.player.ball_position()


func _spawn(offset: Vector3):
	var at := Vector3(ball.x + offset.x, 0.0, ball.z + offset.z)
	at.y = game.ctx.terrain.height(at.x, at.z) + 0.5
	var unit = game.combat.spawn_enemy("burrower", at)
	await _frames(SPAWN_TICKS)
	return unit


func _attack() -> void:
	facts.clear()
	hits = 0
	game.player.reset_to(ball)
	await _frames(30)
	var unit = await _spawn(Vector3(10.0, 0.0, 3.0))
	t.check("spawns hidden", unit.hidden and unit.collision_layer == 0, "layer %d" % unit.collision_layer)
	unit.attack_phase.connect(func(f: Dictionary): facts.append(f))
	unit.hit_player.connect(func(_amount: float, _shove: Vector3): hits += 1)
	unit.hp = 100000.0
	unit._rest = 0.05
	var stones = unit.find_child("BasaltClods", true, false)
	var contact = unit.find_child("BurrowContact", true, false)
	var claws = unit.find_child("BreachClaws", true, false)
	var body = unit.find_child("BurrowBody", true, false)
	var frames := 0
	# The ball sits still on the flat: a reset every tick would leave it ungrounded when the
	# enemy reads it, and the floor rule wants a ball on the floor.
	while unit.phase != unit.Phase.WARN and frames < 300:
		await physics_frame
		frames += 1
	t.check("it commits a wind-up", unit.phase == unit.Phase.WARN, "%d frames" % frames)
	var first: Dictionary = facts[0] if not facts.is_empty() else {}
	t.eq("first fact row", first.get("row"), "E19")
	t.eq("first fact phase", first.get("phase"), "windup")
	t.eq("telegraph is a floor ring", first.get("geometry", {}).get("form"), "radial")
	t.check("still hidden in the wind-up", unit.hidden and unit.collision_layer == 0, "layer %d" % unit.collision_layer)
	var tick := 1.0 / float(Engine.physics_ticks_per_second)
	var waited := 0.0
	var aim: Vector3 = unit.telegraph().center
	aim.y = game.ctx.terrain.height(aim.x, aim.z)
	# The clods bob with the time since the machine came, and that time is not the same in each attack. So each tick is
	# measured against a second mound that bobs alike and never rises.
	var still := Node3D.new()
	game.add_child(still)
	var rest := Spoil.new(still)
	rest.use_earth_clods()
	var flat_stones = still.find_child("BasaltClods", true, false)
	var seen := 0
	var low := []
	var astray := []
	while unit.phase == unit.Phase.WARN and waited < unit.warn_seconds + 1.0:
		await physics_frame
		waited += tick
		if unit.phase != unit.Phase.WARN or waited < 0.9 - 0.0001:
			continue
		rest.pose(aim, (SPAWN_TICKS + frames) * tick + waited, 0.0, -1.0, -1.0, Motion.motion_scale)
		var rise: float = stones.pose(0).origin.y - flat_stones.pose(0).origin.y
		if T.plant_active("--plant-burrow-half-rise"):
			rise *= 0.5
		if T.plant_active("--plant-burrow-elsewhere"):
			stones.global_position += Vector3.RIGHT * 0.5
		seen += 1
		if rise < RISE_M * (waited - tick) / unit.warn_seconds - 0.0005:
			low.append("%.3f m at %.3f s" % [rise, waited])
		if not stones.visible or stones.global_position.distance_to(aim) >= 0.1:
			astray.append("%.2f m off at %.3f s" % [stones.global_position.distance_to(aim), waited])
	still.free()
	t.check("mound rises to the strike", seen >= floori(0.1 / tick) - 1 and low.is_empty(), "%d ticks, low %s" % [seen, low])
	t.check("mound rises at committed ring", seen > 0 and astray.is_empty(), "%d ticks, astray %s" % [seen, astray])
	t.check("surfaces within one tick of warn_seconds", unit.phase == unit.Phase.LIVE and absf(waited - 1.0) <= tick + 0.0001,
		"waited %.3f of %.2f" % [waited, unit.warn_seconds])
	t.check("surfaced and solid", not unit.hidden and unit.get_collision_layer_value(3), "layer %d" % unit.collision_layer)
	var strike := false
	for f in facts:
		strike = strike or f.get("phase") == "strike"
	t.check("a strike fact", strike, "%d facts" % facts.size())
	t.eq("one burst", unit.bursts, 1)
	t.eq("one hit on the ball in the ring", hits, 1)
	t.eq("hit source", game.combat.last_player_hit.get("source"), "burrower")
	frames = 0
	var open: Basis = claws.pose(0).basis
	while unit.phase != unit.Phase.ROAM and frames < 2 * Engine.physics_ticks_per_second:
		if frames == roundi(0.08 / tick):
			if T.plant_active("--plant-burrow-snap"):
				claws.place(0, Transform3D(open, Vector3.ZERO))
			t.check("claws snap inward as clods erupt", claws.pose(0).basis.y.x < open.y.x - 0.35 and stones.pose(0).origin.y > 0.7)
		if frames == roundi(0.7 / tick):
			if T.plant_active("--plant-burrow-shadow"):
				contact.position.y += 1.0
			t.check("settled shadow sits on the floor", contact.visible and absf(contact.global_position.y - aim.y) < 0.1 and not stones.visible)
		if frames == roundi(1.16 / tick):
			t.check("body compresses before dive", body.visible and body.scale.y < 0.86 and unit.collision_layer == 4)
		await physics_frame
		frames += 1
	t.near("live window in seconds at %d Hz" % Engine.physics_ticks_per_second, frames * tick, 1.2, tick + 0.0001)
	t.check("hides again after the burst", unit.hidden and unit.collision_layer == 0, "layer %d" % unit.collision_layer)
	t.check("dive leaves dust and gravel", contact.visible and stones.multimesh.visible_instance_count > 14)
	await _frames(ceili(0.6 / tick))
	t.check("wake clears", not contact.visible and stones.multimesh.visible_instance_count == 14)
	unit.free()


# A thinned step can bring it up a stretch from where it was. The physics server takes such a step for speed, and a body
# that is solid in that tick strikes the ball with it. PLANT --plant-burrow-solid -> [it is not solid in the step].
func _comes_up_far_on() -> void:
	game.player.reset_to(ball)
	await _frames(30)
	var unit = await _spawn(Vector3(9.0, 0.0, 3.0))
	unit.hp = 100000.0
	var frames := 0
	while unit.phase != unit.Phase.WARN and frames < 10 * Engine.physics_ticks_per_second:
		await physics_frame
		frames += 1
	unit.warn_seconds = 0.0
	var was: Vector3 = unit.global_position
	while unit.phase == unit.Phase.WARN and frames < 12 * Engine.physics_ticks_per_second:
		was = unit.global_position
		await physics_frame
		frames += 1
	if T.plant_active("--plant-burrow-solid"):
		unit.set_collision_layer_value(3, true)
	var step: float = unit.global_position.distance_to(was)
	t.check("(premise) it comes up a stretch on", unit.phase == unit.Phase.LIVE and step > 1.0, "%.2f m" % step)
	t.check("it is not solid in the step that sets it down", not unit.hidden and not unit.get_collision_layer_value(3), "layer %d" % unit.collision_layer)
	await _frames(2)
	t.check("it is solid once it stands", unit.get_collision_layer_value(3), "layer %d" % unit.collision_layer)
	unit.free()


func _slam() -> void:
	var near = await _spawn(Vector3(10.0, 0.0, 3.0))
	var far = await _spawn(Vector3(-10.0, 0.0, -3.0))
	near.set_physics_process(false)
	far.set_physics_process(false)
	game.events.slammed.emit(far.global_position + Vector3(10.0, 0.0, 0.0), 1.0, 1.0)
	t.check("a slam 10 m away leaves it alive", not near.is_dead() and not far.is_dead(), "slam_kills %d" % (near.slam_kills + far.slam_kills))
	game.events.slammed.emit(near.global_position, 1.0, 1.0)
	t.check("a slam on the marker kills it", near.is_dead() and near.slam_kills == 1, "slam_kills %d" % near.slam_kills)
	t.check("the other stays alive", not far.is_dead(), "")
	far.hidden = false
	game.events.slammed.emit(far.global_position, 1.0, 1.0)
	t.check("a surfaced one is not killed by a slam", not far.is_dead(), "")
	far.free()


# The floor rule (design-v3/WORLD-ROSTERS.md): a ball on a bank, a wall or in the air is out of
# its reach. It never starts on one, and a burst that finds the ball off the floor misses it.
func _off_floor() -> void:
	game.player.reset_to(ball)
	await _frames(30)
	var unit = await _spawn(Vector3(8.0, 0.0, 2.0))
	unit.set_physics_process(false)
	var state = game.player.state
	var to: Vector3 = unit._flat_to_ball()
	state.grounded = true
	state.contact_normal = Vector3.UP
	t.check("wants a slow ball on the floor", unit._wants_attack(to), "")
	state.contact_normal = Vector3(0.6, 0.8, 0.0).normalized()
	t.check("leaves a ball on a 37 degree bank alone", not unit._wants_attack(to), "normal y %.2f" % state.contact_normal.y)
	state.grounded = false
	state.contact_normal = Vector3.UP
	t.check("leaves an airborne ball alone", not unit._wants_attack(to), "")
	state.grounded = true
	unit.hit_player.connect(func(_amount: float, _shove: Vector3): hits += 1)
	var before := hits
	unit._warn(to)
	state.grounded = false
	unit.phase = unit.Phase.LIVE
	unit._go_live()
	t.eq("a burst under a ball that left the floor misses", hits, before)
	var centre: Vector3 = unit.telegraph().center
	var off := Vector2(unit.global_position.x - centre.x, unit.global_position.z - centre.z).length()
	t.check("and it surfaced where it rang", not unit.hidden and unit.bursts == 1 and off < 0.05, "bursts %d, %.2f m off the ring" % [unit.bursts, off])
	state.grounded = true
	state.contact_normal = Vector3.UP
	state.tier = SpeedTier.CRUISE
	var tier: int = game.player.speed_tier()
	# How it heads one off is in burrower_head_off_test.gd.
	t.check("wants a ball on the floor at cruise too, to head it off", tier == SpeedTier.CRUISE and unit._wants_attack(unit._flat_to_ball()), "tier %d" % tier)
	unit.free()


func _run() -> void:
	await _boot()
	var old_rate := Engine.physics_ticks_per_second
	var old_idle := Motion.headless_idle
	var old_scale := Motion.motion_scale
	var old_reduced := Prefs.reduced_motion
	Motion.headless_idle = true
	Motion.motion_scale = 1.0
	Prefs.reduced_motion = false
	for rate in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		await _attack()
		await _comes_up_far_on()
	Engine.physics_ticks_per_second = old_rate
	Motion.headless_idle = old_idle
	Motion.motion_scale = old_scale
	Prefs.reduced_motion = old_reduced
	await _off_floor()
	await _slam()
	game.free()
	quit(t.verdict())
