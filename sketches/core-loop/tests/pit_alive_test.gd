# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends SceneTree

# The Pit stays alive for a ball that rolls and breaks camps.
# 1. A kind stops coming with the last of its camps, not with the first.
# 2. A group nobody can come from any more does not hold up the next ones.
# 3. The slow machines of the Dig run to a ball that rolls far off. They walk near it, and to a ball that stands.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Dig := preload("res://src/combat/roster_dig.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 3
const RIDE_S := 120.0
const WATCH_TICKS := 90
const STEP_S := 0.1
const FAR_M := 45.0
const NEAR_M := 24.0
const ROLL_MPS := 14.0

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


# How fast one gets, and its walking speed. The ball is held at its place and only its speed is real.
func _pace(kind: String, gap: float, speed: float) -> Array:
	var ball: Vector3 = _game.player.ball_position()
	var at := ball + Vector3(gap, 0.0, 0.0)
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
