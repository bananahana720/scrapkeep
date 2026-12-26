# smoke: timeout=300s fixed-fps=60
extends SceneTree

# The drill crew's bore against a ball that rolls, with real controls on level ground, at 60, 90 and 120 physics
# ticks a second and 10, 14, 20 and 28 m/s:
#   straight   who rolls on without a turn is hit most times, and a turn a player makes within the warning is never hit
#   ring       it shows its place at once and stays there, for the whole warning
#   momentum   its hit neither shoves nor slows nor turns a ball at cruise
#   wall       no ring where both sides of it are shut
#   booking    the jet is booked by its own warning
# The jet, fired along the way of a ball that comes at it: it leaves a ball at cruise alone, way, speed and hull, and
# hits a slower one. A slower and a standing ball is out of either mark by steering alone.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const DrillCrew := preload("res://src/combat/drill_crew.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEEDS := [10.0, 14.0, 20.0, 28.0]
const OFFS := [-9.0, -5.0, 5.0, 9.0]
# A player sees the ring, then turns: a hard turn, and an easy one that keeps rolling forward.
const PROVOKE_S := 0.4
const REACT_S := 0.45
const TURNS := {"hard": Vector2(1.0, 0.0), "easy": Vector2(0.7, 0.7)}


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var game
var source := Intent.Scripted.new()
var _t := T.new("drill_bore_test")


func _initialize() -> void:
	_run.call_deferred()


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
	# Each blow comes when the test asks for it.
	game.set_meta(AttackBudget.OFF_META, true)
	game.player.source = source
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _run() -> void:
	await _boot()
	var before := Engine.physics_ticks_per_second
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		for speed: float in SPEEDS:
			await _passes("%d Hz, %.0f m/s" % [rate, speed], speed)
			await _jet_at_cruise("%d Hz, %.0f m/s" % [rate, speed], speed)
		await _slow_ways_out("%d Hz" % rate)
	Engine.physics_ticks_per_second = before
	await _between_walls()
	await _jet_booking()
	quit(_t.verdict())


func _passes(label: String, speed: float) -> void:
	var straight := 0
	var turned := 0
	var turns := 0
	var least := INF
	var moved := 0.0
	var lost := 0.0
	for off: float in OFFS:
		var row := await _pass(speed, off, Vector2.ZERO)
		straight += int(row.hit)
		moved = maxf(moved, row.moved)
		if row.hit:
			lost = maxf(lost, row.change)
		for kind: String in TURNS if absf(off) < 6.0 else {}:
			for side: float in [-1.0, 1.0]:
				var turn: Vector2 = TURNS[kind]
				row = await _pass(speed, off, Vector2(turn.x * side, turn.y))
				turned += int(row.hit)
				turns += 1
				least = minf(least, row.gap)
				moved = maxf(moved, row.moved)
	_t.check(label + ": straight on is hit most times", straight > OFFS.size() / 2, "%d of %d" % [straight, OFFS.size()])
	_t.check(label + ": a turn is never hit", turned == 0, "%d of %d, %.1f m from the rim at least" % [turned, turns, least])
	_t.check(label + ": the ring stays where it came up", moved < 0.01, "%.2f m" % moved)
	_t.check(label + ": the hit leaves way and speed alone", lost < 0.2, "%.2f m/s in the tick of the hit" % lost)


# One bore at a ball that comes by. `turn` is where the stick goes after the player has seen the ring, x to the side
# and y ahead; none keeps the speed straight on.
func _pass(speed: float, off: float, turn: Vector2) -> Dictionary:
	source.hold = {}
	var at: Vector3 = game.ctx.terrain.drop_point(-60.0, -40.0, 1.05)
	game.player.reset_to(at, Vector3(speed, 0.0, 0.0))
	game.camera.snap(Vector3.RIGHT)
	await physics_frame
	var spot: Vector3 = game.ctx.terrain.drop_point(at.x - 6.0, at.z + off, 1.5)
	var unit = game.combat.spawn_enemy("drill_crew", spot)
	unit.next_attack = "bore"
	var hits := []
	unit.hit_player.connect(func(_amount: float, _shove: Vector3): hits.append(1))
	await _provoke(unit, speed)
	var ring = unit.telegraph()
	var out := {"hit": false, "gap": INF, "moved": 0.0, "change": 0.0}
	if ring == null:
		unit.free()
		return out
	var centre: Vector3 = ring.center
	var tick := 0
	while unit.bores == 0 and tick < Engine.physics_ticks_per_second * 2:
		var was: Vector3 = game.player.planar_velocity()
		if turn == Vector2.ZERO or tick < REACT_S * Engine.physics_ticks_per_second:
			_steer(speed)
		else:
			source.hold = {"move": _stick(Vector3(turn.y, 0.0, turn.x).normalized())}
		# In calm a hit pushes nobody, and out of it others come. So it ends for the tick of the strike.
		game.ctx.calm = unit._t < unit.warn_seconds - 2.5 / Engine.physics_ticks_per_second
		await physics_frame
		tick += 1
		if is_instance_valid(ring):
			out.moved = maxf(out.moved, ring.center.distance_to(centre))
		out.change = (game.player.planar_velocity() - was).length()
	# The shove would arrive with the next tick.
	var struck: Vector3 = game.player.planar_velocity()
	await physics_frame
	out.change = maxf(out.change, (game.player.planar_velocity() - struck).length())
	game.ctx.calm = true
	var ball: Vector3 = game.player.ball_position()
	out.hit = not hits.is_empty()
	out.gap = Vector2(ball.x - centre.x, ball.z - centre.z).length() - unit.grown(DrillCrew.BORE_RADIUS)
	unit.free()
	return out


# The jet at a ball that rolls straight up its lane, 8 m before the machine when it bursts out.
func _jet(speed: float, turn := Vector2.ZERO) -> Dictionary:
	source.hold = {}
	var at: Vector3 = game.ctx.terrain.drop_point(-60.0, -40.0, 1.05)
	game.player.reset_to(at, Vector3(speed, 0.0, 0.0))
	game.camera.snap(Vector3.RIGHT)
	await physics_frame
	var unit = game.combat.spawn_enemy("drill_crew", game.ctx.terrain.drop_point(-20.0, at.z, 1.5))
	unit.next_attack = "core_jet"
	var hits := []
	unit.hit_player.connect(func(_amount: float, _shove: Vector3): hits.append(1))
	game.player.reset_to(game.ctx.terrain.drop_point(unit.global_position.x - 14.0, at.z, 1.05))
	await _provoke(unit, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(unit.global_position.x - speed * DrillCrew.JET_WARN - 8.0, at.z, 1.05), Vector3(speed, 0.0, 0.0))
	var out := {"fired": false, "hit": false, "change": 0.0, "inside": false}
	var tick := 0
	var after := 0
	while unit.telegraph() != null and tick < Engine.physics_ticks_per_second * 2:
		if turn == Vector2.ZERO or tick < REACT_S * Engine.physics_ticks_per_second:
			_steer(speed)
		else:
			source.hold = {"move": _stick(Vector3(turn.y, 0.0, turn.x).normalized())}
		game.ctx.calm = unit._t < unit.warn_seconds - 2.5 / Engine.physics_ticks_per_second and not out.fired
		var was: Vector3 = game.player.planar_velocity()
		await physics_frame
		tick += 1
		out.fired = unit.core_jets > 0
		if out.fired:
			after += 1
			out.change = maxf(out.change, (game.player.planar_velocity() - was).length())
			out.inside = out.inside or unit.telegraph() != null and unit.telegraph().contains(game.player.ball_position())
			# Then it would run into the machine. A turn is watched to the end of the jet.
			if after >= 5 and turn == Vector2.ZERO:
				break
	game.ctx.calm = true
	out.hit = not hits.is_empty()
	unit.free()
	return out


func _jet_at_cruise(label: String, speed: float) -> void:
	var row := await _jet(speed)
	_t.check(label + ": the jet bursts out over the ball", row.fired and row.inside, str(row))
	_t.check(label + ": it takes neither way nor speed nor hull", not row.hit and row.change < 0.2, "%.2f m/s in a tick, hit %s" % [row.change, row.hit])


func _slow_ways_out(label: String) -> void:
	for speed: float in [0.0, 5.0]:
		var name := "%s, %.0f m/s" % [label, speed]
		var row := await _jet(speed)
		_t.check(name + ": who stays in the jet's lane is hit", row.hit, str(row))
		var stays := await _pass(speed, 5.0, Vector2.ZERO)
		_t.check(name + ": who stays in the ring is hit", stays.hit, str(stays))
		for side: float in [-1.0, 1.0]:
			row = await _jet(speed, Vector2(side, 0.0))
			_t.check(name + ": steering takes it out of the jet's lane", row.fired and not row.hit, str(row))
			row = await _pass(speed, 5.0, Vector2(side, 0.0))
			_t.check(name + ": and out of the ring", not row.hit, "%.1f m from the rim" % row.gap)


# Rolls the ball on at one speed until the machine shows a ring, for as long as it is in reach.
func _provoke(unit: Node3D, speed: float) -> void:
	unit.prime_attack()
	for i in ceili(PROVOKE_S * Engine.physics_ticks_per_second):
		game.player.set_velocity_now(Vector3(speed, minf(game.player.state.velocity.y, 0.0), 0.0))
		await physics_frame
		if unit.telegraph() != null:
			return


func _steer(speed: float) -> void:
	source.hold = {"move": _stick(Vector3.RIGHT)} if game.player.planar_velocity().length() < speed else {}


func _stick(way: Vector3) -> Vector2:
	var frame: Basis = game.camera.yaw_basis()
	return Vector2(way.dot(frame.x), way.dot(-frame.z)).normalized()


# Between two walls closer together than the ring is wide there is no turning out of it. With one of them gone there is.
func _between_walls() -> void:
	var walls := []
	for side: float in [-1.0, 1.0]:
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(80.0, 6.0, 1.0)
		wall.add_child(shape)
		root.add_child(wall)
		wall.global_position = game.ctx.terrain.drop_point(-40.0, -40.0, 2.0) + Vector3(0.0, 0.0, side * 3.0)
		walls.append(wall)
	await physics_frame
	var rings := []
	for wall in walls:
		game.player.reset_to(game.ctx.terrain.drop_point(-60.0, -40.0, 1.05), Vector3(14.0, 0.0, 0.0))
		var unit = game.combat.spawn_enemy("drill_crew", game.ctx.terrain.drop_point(-50.0, -20.0, 1.5))
		unit.next_attack = "bore"
		await _provoke(unit, 14.0)
		rings.append(unit.telegraph() != null)
		unit.free()
		wall.free()
		await physics_frame
	_t.eq("a ring between two walls, and with one of them gone", rings, [false, true])


func _jet_booking() -> void:
	var unit = game.combat.spawn_enemy("drill_crew", game.ctx.terrain.drop_point(-50.0, -20.0, 1.5))
	game.player.reset_to(game.ctx.terrain.drop_point(-60.0, -40.0, 1.05))
	await physics_frame
	var leads := []
	for attack: String in ["bore", "core_jet"]:
		unit.next_attack = attack
		leads.append(unit.attack_lead(Vector3.RIGHT))
	_t.eq("each blow is booked by its own warning", leads, [DrillCrew.PRIMARY_WARN, DrillCrew.JET_WARN])
	unit.free()
