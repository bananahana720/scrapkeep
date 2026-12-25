# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends SceneTree

# The Pit stays alive for a ball that rolls and breaks camps.
# 1. A kind stops coming with the last of its camps, not with the first.
# 2. A group nobody can come from any more does not hold up the next ones.
# 3. The slow machines of the Dig run to a ball that rolls far off. They walk near it, and to a ball that stands.
#    Their feet do not slide at a run. A prop crew goes to the middle of its mates, and keeps up with them all the same.
#    One that runs turns aside before an edge it could only fall over.
# 4. A machine that leaves its work turns back without a jerk.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Dig := preload("res://src/combat/roster_dig.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 3
const RIDE_S := 120.0
const WATCH_TICKS := 90
const STEP_S := 0.1
const FAR_M := 45.0
const NEAR_M := 24.0
const ROLL_MPS := 14.0
const EDGES := 6

var _t := T.new("pit_alive_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 6000:
		if _game.ctx.terrain.is_ready(STAGE) and _game.flow.state_name() == "stage":
			break
		await process_frame
	for i in 20:
		await physics_frame
	await _runs()
	await _keeps_up()
	await _edges()
	await _bounds()
	await _turns_back()
	_camps()
	_groups()
	_game.queue_free()
	await process_frame
	await process_frame
	quit(_t.verdict())


func _camps() -> void:
	_wait_for_room()
	var twice := 0
	for kind: String in ["burrower", "lamp_swarm"]:
		twice += int(_break(kind) > 1)
	_t.check("the Pit has kinds with more than one camp", twice > 0, str(twice))


# Breaks every camp of a kind, and says how many there were.
func _break(kind: String) -> int:
	var director = _game.world.director
	var camps: Array = director.homes.filter(func(home: Dictionary) -> bool: return home.enemy == kind and home.stops_kind and not home.dormant)
	for i in camps.size():
		director.break_home(camps[i].id)
		var last: bool = i == camps.size() - 1
		_t.check("%s: camp %d of %d broken, the kind %s" % [kind, i + 1, camps.size(), "stops" if last else "still comes"], director.kind_stopped(kind) == last)
	return camps.size()


# A group of burrowers and lamps is the next one and waits for room while their camps are broken.
func _wait_for_room() -> void:
	var director = _game.world.director
	var all: Array = director.authored
	director.authored = all.filter(func(pack: Dictionary) -> bool: return pack.kinds.all(func(kind: String) -> bool: return kind in ["burrower", "lamp_swarm"]))
	for i in int(10.0 / STEP_S):
		director.advance(STEP_S, director.cap() - 1, Vector2.ZERO, Vector2(0.0, ROLL_MPS), Vector2(0.0, 1.0))
	director.authored = all


# Two kinds are gone here, and one of the Pit's groups has only those two.
func _groups() -> void:
	var director = _game.world.director
	var gone: Array = director.authored.filter(func(pack: Dictionary) -> bool: return pack.kinds.all(director.kind_stopped))
	_t.check("a group of the Pit has nobody left", not gone.is_empty(), str(gone.map(func(pack: Dictionary) -> String: return pack.id)))
	_sent()
	var late := _sent()
	_t.check("and groups go on coming all the same", late >= 5, "%d machines in the second %.0f s" % [late, RIDE_S])
	for home: Dictionary in director.homes:
		director.break_home(home.id)
	_sent()
	late = _sent()
	_t.check("with every camp broken nobody comes", late == 0, "%d machines" % late)


# How many machines the director sends in a ride through the park with nobody else in it.
func _sent() -> int:
	var at: Vector3 = _game.player.ball_position()
	var sent := 0
	for i in int(RIDE_S / STEP_S):
		sent += _game.world.director.advance(STEP_S, 0, Vector2(at.x, at.z), Vector2(0.0, ROLL_MPS), Vector2(0.0, 1.0)).size()
	return sent


func _runs() -> void:
	for kind: String in Dig.DIG_KINDS:
		var far := await _pace(kind, FAR_M, ROLL_MPS)
		_t.check("%s runs to a rolling ball far off" % kind, far[0] >= 7.0, "%.1f m/s" % far[0])
		var near := await _pace(kind, NEAR_M, ROLL_MPS)
		_t.check("%s walks near it" % kind, near[0] <= near[1] + 0.5, "%.1f m/s" % near[0])
		var still := await _pace(kind, FAR_M, 0.0)
		_t.check("%s walks to a ball that stands" % kind, still[0] <= still[1] + 0.5, "%.1f m/s" % still[0])


# Level ground that ends in a drop, with the ball straight on beyond it: at a run nobody goes over the edge.
func _edges() -> void:
	var terrain = _game.ctx.terrain
	var found := []
	for z in range(-440, 240, 20):
		for x in range(-220, 220, 10):
			for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
				var at := Vector3(x, terrain.height(x, z), z)
				var level := range(2, 17, 2).all(func(m: int) -> bool: return absf(terrain.height(x + way.x * m, z + way.z * m) - at.y) < 0.5)
				if found.size() < EDGES and level and terrain.height(x + way.x * 20, z + way.z * 20) < at.y - 8.0 and terrain.height(x + way.x * 24, z + way.z * 24) < at.y - 8.0:
					if found.all(func(row: Array) -> bool: return row[0].distance_to(at) > 60.0):
						found.append([at, way])
	var home: Vector3 = _game.player.ball_position()
	var over := 0
	var fastest := 0.0
	for row: Array in found:
		var ball: Vector3 = row[0] + row[1] * (FAR_M + 25.0)
		var unit = _game.combat.spawn_enemy("drill_crew", row[0] + Vector3.UP * 1.2)
		var lowest := INF
		for i in WATCH_TICKS * 4:
			_game.player.reset_to(ball, Vector3(0.0, 0.0, ROLL_MPS))
			await physics_frame
			lowest = minf(lowest, unit.global_position.y)
			fastest = maxf(fastest, Vector2(unit.velocity.x, unit.velocity.z).length())
		over += int(lowest < row[0].y - 6.0)
		unit.free()
	_game.player.reset_to(home, Vector3.ZERO)
	_t.check("nobody runs over an edge", found.size() == EDGES and over == 0 and fastest >= 7.0, "%d of %d went down, %.1f m/s" % [over, found.size(), fastest])


# A prop crew with two mates beside it, on the better of two sides: how far it falls behind them.
func _keeps_up() -> void:
	for speed: float in [ROLL_MPS, 0.0]:
		var best := [INF, 0.0]
		for off: Vector3 in [Vector3(FAR_M + 10.0, 0.0, 0.0), Vector3(0.0, 0.0, FAR_M + 10.0)]:
			var ball: Vector3 = _game.player.ball_position()
			var units := []
			for row: Array in [["prop_crew", 6.0], ["drill_crew", 0.0], ["drill_crew", 3.0]]:
				var at: Vector3 = ball + off + off.normalized() * float(row[1])
				at.y = _game.ctx.terrain.height(at.x, at.z) + 1.2
				units.append(_game.combat.spawn_enemy(row[0], at))
			var start: Vector3 = units[0].global_position
			var most := 0.0
			for i in WATCH_TICKS * 2:
				_game.player.reset_to(ball, Vector3(0.0, 0.0, speed))
				await physics_frame
				most = maxf(most, Vector2(units[0].velocity.x, units[0].velocity.z).length())
			var behind: float = units[0].global_position.distance_to(ball) - maxf(units[1].global_position.distance_to(ball), units[2].global_position.distance_to(ball))
			if behind < best[0]:
				best = [behind, most, start.distance_to(units[0].global_position), units[0].walk_speed]
			for unit in units:
				unit.free()
		if speed > 0.0:
			_t.check("prop crew with mates: it keeps up with them at a run", best[0] < 6.0 and best[1] >= 7.0, "%.1f m behind the last, %.1f m/s" % [best[0], best[1]])
		else:
			_t.check("prop crew with mates: it walks while the ball stands", best[1] <= best[3] + 0.5, "%.1f m/s" % best[1])


# At a run the feet of a lamp swarm and a prop crew stay where they came down until they leave the ground.
func _bounds() -> void:
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	for kind: String in ["lamp_swarm", "prop_crew"]:
		var ball: Vector3 = _game.player.ball_position()
		var at := ball + Vector3(FAR_M + 8.0, 0.0, 0.0)
		at.y = _game.ctx.terrain.height(at.x, at.z) + 1.2
		var unit = _game.combat.spawn_enemy(kind, at)
		var body: Node3D = unit.machine
		var root_bone: int = body.skeleton.get_parentless_bones()[0]
		var feet := []
		for i in WATCH_TICKS * 2:
			_game.player.reset_to(ball, Vector3(0.0, 0.0, ROLL_MPS))
			await physics_frame
			if i > WATCH_TICKS / 2 and Vector2(unit.velocity.x, unit.velocity.z).length() > 9.5:
				feet.append(body.skeleton.global_transform * body.skeleton.get_bone_global_pose(root_bone).origin)
		var still := 0
		for i in range(1, feet.size()):
			still += int(Vector2(feet[i].x - feet[i - 1].x, feet[i].z - feet[i - 1].z).length() < 0.03)
		_t.check("%s: its feet stand while they are down" % kind, still >= feet.size() / 8 and feet.size() > 20, "%d of %d steps" % [still, feet.size()])
		unit.free()
	EnemyClips.reset_for_tests()
	EnemyMotion.headless_idle = false


# One that leaves its work turns back slowly enough not to bat away a ball beside it.
func _turns_back() -> void:
	var ball: Vector3 = _game.player.ball_position()
	var unit = _game.combat.spawn_enemy("prop_crew", ball + Vector3(FAR_M, 3.0, 0.0))
	await physics_frame
	unit.rotation.y = 2.5
	unit.end_work()
	var most := 0.0
	var was: float = unit.rotation.y
	for i in WATCH_TICKS * 2:
		_game.player.reset_to(ball, Vector3.ZERO)
		await physics_frame
		most = maxf(most, absf(angle_difference(was, unit.rotation.y)) * Engine.physics_ticks_per_second)
		was = unit.rotation.y
	_t.check("a prop crew turns back from its work no faster than 5 rad/s", most <= 5.0 and most > 1.0 and absf(was) < 0.02, "%.1f rad/s, left at %.2f" % [most, was])
	unit.free()


# How fast one gets, and its walking speed, from the better of two sides: on one it may stand against a wall.
func _pace(kind: String, gap: float, speed: float) -> Array:
	var one := await _pace_from(kind, Vector3(gap, 0.0, 0.0), speed)
	var other := await _pace_from(kind, Vector3(0.0, 0.0, gap), speed)
	return one if one[0] >= other[0] else other


# The ball is held at its place and only its speed is real.
func _pace_from(kind: String, off: Vector3, speed: float) -> Array:
	var ball: Vector3 = _game.player.ball_position()
	var at := ball + off
	at.y = _game.ctx.terrain.height(at.x, at.z) + 1.2
	var unit = _game.combat.spawn_enemy(kind, at)
	var most := 0.0
	for i in WATCH_TICKS:
		_game.player.reset_to(ball, Vector3(0.0, 0.0, speed))
		await physics_frame
		most = maxf(most, Vector2(unit.velocity.x, unit.velocity.z).length())
	var walk: float = unit.walk_speed
	if unit.HURRY_FROM_M <= unit.attack_range:
		_t.check("%s walks before it could strike" % kind, false, "%.0f m, reach %.0f m" % [unit.HURRY_FROM_M, unit.attack_range])
	unit.free()
	return [most, walk]
