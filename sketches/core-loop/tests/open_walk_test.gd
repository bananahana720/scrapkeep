# smoke: solo fixed-fps=90 timeout=360s
extends SceneTree

# Down the crowd a near machine walks between two thoughts without sweeping its body through the park (open_walk.gd). That may
# save time and nothing else: it goes where the sweep takes it, its feet stay on the ground, walls and decks still stop it,
# and long before the ball can touch it, it has the whole step back, so a ram lands the same.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const OpenWalk := preload("res://src/combat/open_walk.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 2
const RATES := [60, 90, 120]
const KINDS := ["chaser", "mag_trapper", "plated_brute"]
const RANK := 5
const WALK_S := 1.0
const FAR_BALL := 40.0
const REST_STEPS := 90
const SAME_PLACE_M := 0.05
const FEET_M := 0.03
# In the step after the blow. A ball that meets a corner leaves it differently for a tenth of a millimetre. So where the two
# speeds differ, the same ram with the sweep runs again a millimetre to each side, and the speed must lie among those.
const A_HAIR_M := [Vector3(0.001, 0, 0), Vector3(-0.001, 0, 0), Vector3(0, 0, 0.001), Vector3(0, 0, -0.001)]
const SAME_SPEED_MPS := 0.1
# The ball starts so far off and is shifted by a tenth of the way it makes in ten steps, so that the machine takes its whole
# step back at every point of its turn.
const RUN_UP_M := 14.0
const RAMS_MPS := [20.0, 60.0]
# Off the middle, or which side the machine leans to is chance.
const ASIDE_M := 0.3
const HP := 100000.0
const PHASES := [0, 3, 7]

var _t := T.new("open_walk_test")
var _game
var _flat := Vector3.ZERO
var _last_slot := 0


class Shut:
	extends OpenWalk

	func is_open(_body: CharacterBody3D, _reach: float, _delta: float) -> bool:
		return false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_game.world.director.paused = true
	_game.combat.horde_lod_enabled = false
	for i in 30:
		await physics_frame
	_clear()
	_flat = _find_flat()
	await _stand(KINDS[0], true)
	_clear()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for kind: String in KINDS:
			await _goes_where_the_sweep_goes(kind, hz)
			for mps: float in RAMS_MPS:
				await _a_ram_lands_the_same(kind, mps, hz)
		await _a_wall_brings_the_sweep_back(hz)
	_game.free()
	quit(_t.verdict())


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _ground(at: Vector3) -> float:
	return _game.combat.ground.height(at.x, at.z)


# The flattest place in the park with nothing solid but the ground for the whole run-up.
func _find_flat() -> Vector3:
	var home: Vector3 = _game.player.ball_position()
	var best := Vector3.INF
	var least := INF
	var room := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(16.0, 8.0, 34.0)
	room.shape = box
	room.collision_mask = 1
	for x in range(-160, 161, 8):
		for z in range(-160, 161, 8):
			var at := Vector3(home.x + x, 0.0, home.z + z)
			at.y = _ground(at)
			var low := at.y
			var high := at.y
			for dz in range(-16, 17, 4):
				for dx in [-4, 0, 4]:
					var y := _ground(at + Vector3(dx, 0, dz))
					low = minf(low, y)
					high = maxf(high, y)
			if high - low >= least:
				continue
			room.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 2.0)
			var solid := root.get_world_3d().direct_space_state.intersect_shape(room, 32).any(func(hit: Dictionary) -> bool:
				return PhysicsServer3D.shape_get_type(PhysicsServer3D.body_get_shape(hit["rid"], hit["shape"])) != PhysicsServer3D.SHAPE_HEIGHTMAP)
			if not solid:
				least = high - low
				best = at
	_t.check("the park has an open place to walk on", best.is_finite(), "%.2f m of rise in it" % least)
	return best


# Stands on the flat and has swept.
func _stand(kind: String, swept: bool) -> Node3D:
	# The ball is gone from the last ram, and what it built up in it.
	for i in REST_STEPS:
		_game.player.reset_to(_flat + Vector3(0.0, Tuning.RADIUS, FAR_BALL), Vector3.ZERO)
		await physics_frame
	# The slots are handed out one after another, so the next machine always starts at the same point of its turn.
	while (Engine.get_physics_frames() - _last_slot) % 10 != 0:
		_game.player.reset_to(_flat + Vector3(0.0, Tuning.RADIUS, FAR_BALL), Vector3.ZERO)
		await physics_frame
	seed(1)
	var enemy = _game.combat.spawn_enemy(kind, _flat + Vector3.UP * 1.5)
	_last_slot = enemy.lod_slot_id()
	# Every other machine comes round the other side. The next one comes round the same.
	enemy.world_root.set_meta("counter_spawn_serial", 0)
	if swept:
		enemy.open_walk = Shut.new()
	for i in 60:
		_game.player.reset_to(_flat + Vector3(0.0, Tuning.RADIUS, FAR_BALL), Vector3.ZERO)
		await physics_frame
	return enemy


# One step as a machine far down the crowd takes it.
func _step(enemy, hz: int) -> void:
	enemy.set_lod_horde_context(RANK, true)
	enemy.step_near_due(1.0 / hz, Engine.get_physics_frames())
	await physics_frame


func _walk(kind: String, swept: bool, hz: int) -> Dictionary:
	var enemy = await _stand(kind, swept)
	var out := {"places": [], "short": 0, "feet": 0.0}
	var was_short := false
	var gap := INF
	for i in roundi(WALK_S * hz):
		_game.player.reset_to(_flat + Vector3(0.0, Tuning.RADIUS, FAR_BALL), Vector3.ZERO)
		await _step(enemy, hz)
		var at: Vector3 = enemy.global_position
		var now: float = at.y - enemy.half_height - _ground(at)
		if gap != INF and was_short != enemy.open_walk.unswept:
			out.feet = maxf(out.feet, absf(now - gap))
		gap = now
		was_short = enemy.open_walk.unswept
		out.short += int(was_short)
		out.places.append(at)
	_clear()
	return out


func _goes_where_the_sweep_goes(kind: String, hz: int) -> void:
	var short := await _walk(kind, false, hz)
	var whole := await _walk(kind, true, hz)
	var went: float = whole.places[0].distance_to(whole.places[-1])
	var apart := 0.0
	for i in short.places.size():
		apart = maxf(apart, short.places[i].distance_to(whole.places[i]))
	_t.check("%s walks, and in most steps without a sweep (%d Hz)" % [kind, hz], went > 0.5 and short.short > WALK_S * hz * 0.5 and whole.short == 0,
		"%.2f m, %d of %d steps" % [went, short.short, short.places.size()])
	_t.check("%s goes where the sweep takes it (%d Hz)" % [kind, hz], apart <= SAME_PLACE_M, "%.3f m apart" % apart)
	_t.check("%s keeps its feet where they were when it changes over (%d Hz)" % [kind, hz], short.feet <= FEET_M, "%.4f m" % short.feet)


func _ram(kind: String, mps: float, phase: int, swept: bool, hz: int, off := Vector3.ZERO) -> Dictionary:
	var enemy = await _stand(kind, swept)
	enemy.max_hp = HP
	enemy.hp = HP
	var hp: float = enemy.hp
	var out := {"short": 0, "near": INF, "speed": 0.0, "hurt": 0.0, "met": -1, "at": Vector3.INF}
	var start := RUN_UP_M + mps / hz * phase
	_game.player.reset_to(_flat + Vector3(ASIDE_M, Tuning.RADIUS, start) + off, Vector3(0.0, 0.0, -mps))
	for i in ceili(start / mps * hz) + hz / 3:
		await _step(enemy, hz)
		var gap: float = enemy.global_position.distance_to(_game.player.ball_position())
		if enemy.open_walk.unswept:
			out.short += 1
			out.near = minf(out.near, gap - maxf(enemy.body_reach, enemy.radius) - Tuning.RADIUS)
		if out.met < 0 and enemy.knocks > 0:
			out.met = i
			out.at = enemy.global_position
		if out.met >= 0 and i == out.met + 1:
			out.speed = _game.player.state.velocity.length()
	out.hurt = hp - enemy.hp
	_clear()
	return out


func _a_ram_lands_the_same(kind: String, mps: float, hz: int) -> void:
	var near := INF
	var short := 0
	var worst := {"steps": 0, "metres": 0.0, "speed": 0.0, "hurt": 0.0}
	var met := true
	var said := []
	# The first ram after a pause hits differently, with or without a sweep.
	await _ram(kind, mps, 0, true, hz)
	for phase: int in PHASES:
		var a := await _ram(kind, mps, phase, false, hz)
		var b := await _ram(kind, mps, phase, true, hz)
		near = minf(near, a.near)
		short += a.short
		met = met and a.met >= 0 and b.met >= 0
		worst.steps = maxi(worst.steps, absi(a.met - b.met))
		worst.metres = maxf(worst.metres, a.at.distance_to(b.at)) if met else INF
		var speeds := [b.speed]
		if absf(a.speed - b.speed) > SAME_SPEED_MPS:
			for off: Vector3 in A_HAIR_M:
				speeds.append((await _ram(kind, mps, phase, true, hz, off)).speed)
		worst.speed = maxf(worst.speed, maxf(speeds.min() - a.speed, a.speed - speeds.max()))
		worst.hurt = maxf(worst.hurt, absf(a.hurt - b.hurt) / maxf(b.hurt, 1.0))
		said.append("%.2f/%s m/s, %.1f/%.1f hurt" % [a.speed, "|".join(speeds.map(func(v: float) -> String: return "%.2f" % v)), a.hurt, b.hurt])
	var name := "%s, ball at %.0f m/s, %d Hz" % [kind, mps, hz]
	_t.check("it walked without a sweep until the ball came, and was met (%s)" % name, short > 0 and met, "%d steps" % short)
	_t.check("it has the whole step back a metre before the ball (%s)" % name, near >= 1.0, "%.2f m" % near)
	_t.check("the ram lands the same and leaves the ball the same speed (%s)" % name,
		worst.steps == 0 and worst.metres <= SAME_PLACE_M and worst.speed <= SAME_SPEED_MPS and worst.hurt <= 0.05, "%s; %s" % [worst, "; ".join(said)])


func _a_wall_brings_the_sweep_back(hz: int) -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(8.0, 4.0, 0.3)
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = _flat + Vector3(0.0, 1.0, 6.0)
	var enemy = await _stand("mag_trapper", false)
	enemy.global_position.z = _flat.z + 1.0
	var short := 0
	var nearest := INF
	for i in hz * 3:
		_game.player.reset_to(_flat + Vector3(0.0, Tuning.RADIUS, FAR_BALL), Vector3.ZERO)
		await _step(enemy, hz)
		if enemy.open_walk.unswept:
			short += 1
			nearest = minf(nearest, wall.global_position.z - enemy.global_position.z - enemy.radius)
	_t.check("a machine sweeps again a metre before a wall (%d Hz)" % hz, short > 0 and nearest >= 1.0, "%d steps without, the last %.2f m off" % [short, nearest])
	wall.free()
	_clear()
