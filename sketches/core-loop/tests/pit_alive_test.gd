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
const RIDE_S := 30.0
const STEP_S := 0.1
const FAR_M := 45.0
const NEAR_M := 24.0
const ROLL_MPS := 14.0

var _t := T.new("pit_alive_test")
var _game
var _sent_last := 0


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
	var director = _game.world.director
	var twice := 0
	for kind: String in Dig.DIG_KINDS:
		var camps: Array = director.homes.filter(func(home: Dictionary) -> bool: return home.enemy == kind and home.stops_kind and not home.dormant)
		for i in camps.size():
			director.break_home(camps[i].id)
			var last: bool = i == camps.size() - 1
			_t.check("%s: camp %d of %d broken, the kind %s" % [kind, i + 1, camps.size(), "stops" if last else "still comes"], director.kind_stopped(kind) == last)
		twice += int(camps.size() > 1)
	_t.check("the Pit has kinds with more than one camp", twice > 0, str(twice))


func _groups() -> void:
	var director = _game.world.director
	for kind: String in director.KIND_NAMES:
		director._stopped_kinds.erase(kind)
	var gone: Dictionary = director.authored[0]
	for kind: String in gone.kinds:
		director._stopped_kinds[kind] = true
	var others: Array = director.authored.filter(func(pack: Dictionary) -> bool: return pack.kinds.any(func(kind: String) -> bool: return not gone.kinds.has(kind)))
	_t.check("the Pit has groups of other kinds", not others.is_empty())
	director._next_pack = gone
	_t.check("groups go on coming when the next one has nobody left", _sent() >= 5, "%d machines in %.0f s" % [_sent_last, RIDE_S])
	for kind: String in director.KIND_NAMES:
		director._stopped_kinds[kind] = true
	director._next_pack = gone
	_t.check("with every kind stopped nobody comes", _sent() == 0, "%d machines" % _sent_last)


# How many machines the director sends in a ride through the park with nobody else in it.
func _sent() -> int:
	var director = _game.world.director
	director.arrivals.clear()
	director._timer = 0.0
	var at: Vector3 = _game.player.ball_position()
	_sent_last = 0
	for i in int(RIDE_S / STEP_S):
		_sent_last += director.advance(STEP_S, 0, Vector2(at.x, at.z), Vector2(0.0, ROLL_MPS), Vector2(0.0, 1.0)).size()
	return _sent_last


func _runs() -> void:
	var ball: Vector3 = _game.player.ball_position()
	for kind: String in Dig.DIG_KINDS:
		var unit = _game.combat.spawn_enemy(kind, ball + Vector3(FAR_M, 3.0, 0.0))
		await _roll(ball, ROLL_MPS)
		var far: Vector3 = unit._roam(Vector3(-FAR_M, 0.0, 0.0))
		_t.check("%s runs to a rolling ball far off" % kind, far.length() >= 8.0 and far.x < 0.0, "%.1f m/s" % far.length())
		var near: float = unit._roam(Vector3(-NEAR_M, 0.0, 0.0)).length()
		_t.check("%s walks near it" % kind, near <= unit.walk_speed + 0.01, "%.1f m/s" % near)
		_t.check("%s walks before it could strike" % kind, unit.HURRY_FROM_M > unit.attack_range, "%.0f m, reach %.0f m" % [unit.HURRY_FROM_M, unit.attack_range])
		await _roll(ball, 0.0)
		var still: float = unit._roam(Vector3(-FAR_M, 0.0, 0.0)).length()
		_t.check("%s walks to a ball that stands" % kind, still <= unit.walk_speed + 0.01, "%.1f m/s" % still)
		unit.free()


func _roll(at: Vector3, speed: float) -> void:
	_game.player.reset_to(at, Vector3(0.0, 0.0, speed))
	await physics_frame
	await physics_frame
