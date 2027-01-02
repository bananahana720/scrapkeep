# smoke: timeout=150s
extends SceneTree
# guards: tools/bot_climb_thinker.gd
# guards: tools/bot_driver.gd _ask_way take_way _want_climb_map _build_climb_graph _search_climb

# Rule: in a drawn game the robot makes its map of the ways up, and looks for a way, without holding a picture back
# (tools/bot_climb_thinker.gd). In the park of stage 1 and in the largest one:
#   - the map and the way are the very ones it makes at once;
#   - no step holds the game for more than LIMIT_MS. Time that the system gave to other programs does not count, time
#     spent waiting for the work beside the game does;
#   - an answer to an older question, to one taken back, or about a park that was left reaches nobody;
#   - a robot let go in the middle of the work waits for it, so nothing works on for a robot that is gone.
# A headless robot has no thinker: there one seed plays one game.
#
# Evidence limit: no picture is drawn here, so that a drawn game's robot gets a thinker is not shown.

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const ClimbThinker := preload("res://tools/bot_climb_thinker.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Flow := preload("res://src/core/flow.gd")
const T := preload("res://tests/support/t.gd")

const EXPECTED_CHECKS := 18
const PARKS := [1, 6]
const LIMIT_MS := 20.0
# Every so many points of a graph are compared.
const EVERY := 31
# So long the thinker may take for one job, in seconds of the game.
const MOST_S := 60


# Times each step, and shows what is at work.
class Watched extends ClimbThinker:
	var worst_ms := 0.0
	var steps := 0

	func step(driver: BotDriver) -> void:
		var waited := _waited_usec()
		var began := SimClock.device_usec()
		super(driver)
		var took := SimClock.device_usec() - began - (_waited_usec() - waited)
		worst_ms = maxf(worst_ms, took / 1000.0)
		steps += 1

	# How long this thread was ready to run while the system ran others. Only Linux tells.
	func _waited_usec() -> int:
		var file := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
		return roundi(file.get_line().get_slice(" ", 1).to_float() / 1000.0) if file != null else 0

	func builds() -> Array[Job]:
		var at_work: Array[Job] = []
		if _making != null:
			at_work.append(_making)
		return at_work

	func search() -> Job:
		return _way

	func reads() -> bool:
		return _row > 0 and _making == null and not _span.is_empty()

	func given_up() -> int:
		return _left.size()


class Pilot extends BotDriver:
	var given: Array[Dictionary] = []

	# Between two games the ball is nowhere near the place the test asks from.
	func climb_from(asked: Vector3) -> Vector3:
		return asked

	func take_way(who: String, way: Array[Vector3]) -> void:
		given.append({"who": who, "way": way})

	func stand_in(park: int) -> void:
		_stage = park

	func span() -> Array[Vector3]:
		return _stage_climb_span()

	func map_at_once() -> Dictionary:
		_climb_cache = {}
		return _ensure_climb_cache(span()[0], span()[1])

	func way_at_once(from: Vector3, to: Vector3) -> Array[Vector3]:
		return _climb_route_any(from, to)

	func lose_map() -> void:
		_climb_cache = {}

	func climb_map() -> Dictionary:
		return _climb_cache

	func want() -> void:
		_want_climb_map(span()[0], span()[1])

	func ask(from: Vector3, to: Vector3) -> void:
		_ask_way("site", from, to)


var _t := T.new("bot_thinks_in_pieces_test")
var _game: Game
var _terrain: Terrain
# The goal of the last park that was looked at.
var _far := Vector3.ZERO


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	var flow: Flow = _game.flow
	_terrain = _game.ctx.terrain
	var pilot := Pilot.new(_game, "skipper", 1)
	var _headless := _t.check("a headless robot has no thinker", pilot.climb_thinker == null)
	pilot.start()
	while flow.state_name() != "stage":
		var _over := pilot.tick(1.0 / Engine.physics_ticks_per_second)
		await physics_frame
	await _same_as_at_once(pilot, PARKS[0])
	await _leaves_while_building(pilot, flow)
	await _same_as_at_once(pilot, PARKS[1])
	await _drops_old_answers(pilot, PARKS[1])
	await _leaves_while_searching(pilot, flow)
	pilot.climb_thinker = null
	await _let_go()
	_game.queue_free()
	_game = null
	for i in 3:
		await process_frame
	var _count := _t.eq("check count", _t.checks, EXPECTED_CHECKS - 1)
	quit(_t.verdict())


func _same_as_at_once(pilot: Pilot, park: int) -> void:
	var from := _terrain.spawn_point(park)
	pilot.climb_thinker = null
	var map := pilot.map_at_once()
	var to := _goal(pilot, park)
	_far = to
	var way := pilot.way_at_once(from, to)
	var _there := _t.check("park %d: there is a way to look for" % park, way.size() > 1, str(way.size()))
	var thinker := await _think(pilot, from, to)
	var made := pilot.climb_map()
	var given: Array[Vector3] = []
	if pilot.given.size() == 1:
		given = pilot.given[0]["way"]
	var _way := _t.check("park %d: the same way, told once" % park, given == way, "%d points for %d, told %d times" % [given.size(), way.size(), pilot.given.size()])
	var differs := _differs(map, made)
	var _map := _t.check("park %d: the same map" % park, differs == "", differs)
	var worst := thinker.worst_ms
	if worst > LIMIT_MS:
		# Once more: a fault holds the game each time, a hiccup of the machine does not.
		worst = minf(worst, (await _think(pilot, from, to)).worst_ms)
	print("[pieces] park=%d steps=%d worst_ms=%.1f" % [park, thinker.steps, worst])
	var _held := _t.check("park %d: no step holds the game over %d ms" % [park, LIMIT_MS], worst <= LIMIT_MS, "%.1f ms" % worst)


# The farthest place towards the beacon that has a way. In the last park no way leads to the beacon itself.
func _goal(pilot: Pilot, park: int) -> Vector3:
	var from := _terrain.spawn_point(park)
	var beacon := _terrain.beacon_point(park)
	for tenths in range(10, 0, -1):
		var to := from.lerp(beacon, tenths / 10.0)
		if pilot.way_at_once(from, to).size() > 1:
			return to
	return beacon


# The map and one way, by a new thinker.
func _think(pilot: Pilot, from: Vector3, to: Vector3) -> Watched:
	pilot.lose_map()
	pilot.given.clear()
	var thinker := Watched.new()
	pilot.climb_thinker = thinker
	pilot.want()
	pilot.ask(from, to)
	await _until(pilot, func() -> bool: return not thinker.is_busy())
	return thinker


func _until(pilot: Pilot, done: Callable) -> void:
	for i in MOST_S * Engine.physics_ticks_per_second:
		if done.call():
			return
		pilot.climb_thinker.step(pilot)
		await physics_frame
	var _ends := _t.check("the thinker comes to an end", false)


func _drops_old_answers(pilot: Pilot, park: int) -> void:
	var from := _terrain.spawn_point(park)
	var to := _far
	var way_back := pilot.way_at_once(to, from)
	var thinker := Watched.new()
	pilot.climb_thinker = thinker
	pilot.given.clear()
	pilot.ask(from, to)
	thinker.step(pilot)
	var _at_work := _t.check("a question is at work", thinker.search() != null)
	pilot.ask(to, from)
	await _until(pilot, func() -> bool: return not thinker.is_busy())
	var _newest := _t.check("only the newest question is answered", pilot.given.size() == 1 and pilot.given[0]["way"] == way_back, "%d answers" % pilot.given.size())
	pilot.given.clear()
	pilot.ask(from, to)
	thinker.step(pilot)
	var _erased := thinker.asks.erase("site")
	await _until(pilot, func() -> bool: return not thinker.is_busy())
	var _back := _t.eq("a question taken back is not answered", pilot.given.size(), 0)


# The game itself goes on to the other park while the graphs of this one are made.
func _leaves_while_building(pilot: Pilot, flow: Flow) -> void:
	var thinker := Watched.new()
	pilot.climb_thinker = thinker
	pilot.lose_map()
	pilot.want()
	await _until(pilot, func() -> bool: return not thinker.builds().is_empty())
	flow.enter_stage(PARKS[1], Vector3(0, 0, 14), false)
	var given_up := thinker.given_up()
	await _until(pilot, func() -> bool: return not thinker.is_busy() and thinker.given_up() == 0)
	var _no_map := _t.check("the map of a park that was left is not kept", given_up > 0 and pilot.climb_map().is_empty(), "%d graphs given up" % given_up)


# And back, while a way is looked for.
func _leaves_while_searching(pilot: Pilot, flow: Flow) -> void:
	var thinker := Watched.new()
	pilot.climb_thinker = thinker
	pilot.given.clear()
	pilot.ask(_terrain.spawn_point(PARKS[1]), _terrain.beacon_point(PARKS[1]))
	thinker.step(pilot)
	var searched := thinker.search() != null
	flow.enter_stage(PARKS[0], Vector3(0, 0, 14), false)
	await _until(pilot, func() -> bool: return not thinker.is_busy() and thinker.given_up() == 0)
	var _no_way := _t.check("a way in a park that was left reaches nobody", searched and pilot.given.is_empty(), "%s, %d answers" % [searched, pilot.given.size()])


func _let_go() -> void:
	var read := await _part_way(func(thinker: Watched) -> bool: return thinker.reads())
	await physics_frame
	var _reads := _t.check("a robot is let go while it reads the ground", not read["building"] and _is_gone(read))
	var built := await _part_way(func(thinker: Watched) -> bool: return not thinker.builds().is_empty())
	await physics_frame
	var jobs: Array[ClimbThinker.Job] = built["jobs"]
	var early: bool = built["early"]
	var _gone := _t.check("a robot is let go while it makes its graphs", early and _is_gone(built))
	var open := jobs.filter(func(job: ClimbThinker.Job) -> bool: return job.made == null).size()
	var _waits := _t.eq("nothing works on for a robot that is gone", open, 0)


# A new robot works until `there`. It is gone one step after this returns.
func _part_way(there: Callable) -> Dictionary:
	var pilot := Pilot.new(_game, "skipper", 2)
	pilot.stand_in(PARKS[0])
	var thinker := Watched.new()
	pilot.climb_thinker = thinker
	pilot.want()
	await _until(pilot, there.bind(thinker))
	var jobs := thinker.builds()
	return {"jobs": jobs, "building": not jobs.is_empty(), "early": jobs.any(func(job: ClimbThinker.Job) -> bool: return not job.is_done()), "pilot": weakref(pilot)}


func _is_gone(robot: Dictionary) -> bool:
	var pilot: WeakRef = robot["pilot"]
	return pilot.get_ref() == null


# In what two maps differ, or nothing.
func _differs(one: Dictionary, two: Dictionary) -> String:
	if one["map"] != two.get("map") or one["lo"] != two["lo"] or one["hi"] != two["hi"]:
		return "the ground or its corners"
	var ones: Array = one["tiers"]
	var twos: Array = two["tiers"]
	if ones.size() != twos.size():
		return "%d and %d graphs" % [ones.size(), twos.size()]
	for i in ones.size():
		var here: Dictionary = ones[i]
		var there: Dictionary = twos[i]
		for what: String in ["lifted", "lips", "mouth_disabled"]:
			if here[what] != there[what]:
				return "graph %d, %s" % [i, what]
		var a: AStar2D = here["graph"]
		var b: AStar2D = there["graph"]
		if a.get_point_count() != b.get_point_count():
			return "graph %d, %d and %d points" % [i, a.get_point_count(), b.get_point_count()]
		for id in range(0, a.get_point_count(), EVERY):
			if a.get_point_connections(id) != b.get_point_connections(id) or a.get_point_weight_scale(id) != b.get_point_weight_scale(id):
				return "graph %d, point %d" % [i, id]
	return ""
