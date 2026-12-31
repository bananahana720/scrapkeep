# smoke: timeout=2400s (six parks, each built once for every order in which its parts can become ready)
extends SceneTree
# guards: src/world/terrain.gd _on_park_built
# guards: src/world/park/cliff_skin.gd finish
# guards: src/world/park/park_terrain.gd stop_build

# A park is made of parts that are built side by side, and which is ready first depends on the computer. Whatever the
# order, the cover over a Continue, over a new run and over the way between two parks must open with everything standing.
# And where a part never comes, the wait ends all the same and the entry builds what is missing.
# PLANT --plant-impatient -> [Continue, park 1: every order opens the cover on a whole park]
# PLANT --plant-half -> [the way between parks: every order ends with a whole park]
# PLANT --plant-old-rock -> [given back: the park stays gone]
# PLANT --plant-for-ever -> [Continue: a part that never comes does not hold the cover]

# Words: continue1 to continue6, new, gone, never, between, between2 to between6. `every` forces all orders in all parks (25 minutes). Without it the
# first park gets all of them and the others eight, in which each part is once first, once last, and before and after
# every other.

const Game := preload("res://src/game.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const NoProgress := preload("res://src/core/no_progress.gd")
const LayeredTextures := preload("res://src/core/layered_textures.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const World := preload("res://src/world/world.gd")
const T := preload("res://tests/support/t.gd")
# The last four are hung on the ground, so they come after it. The rock is loaded beside it.
const ON_THE_GROUND := ["rows", "scatter", "machines", "scenery"]
# What these need themselves. Let go before it, they still come after it.
const WAITS := {"machines": ["rows", "rock"], "scenery": ["rows", "rock", "machines"]}
const PLANTED := {"--plant-impatient": "continue1", "--plant-half": "between", "--plant-for-ever": "never", "--plant-old-rock": "gone"}
const FRAMES_MAX := 3000
const SHORT_S := 0.5


# Goes behind the cover of a Continue without a saved run: the park is what is looked at here.
class CoveredGame extends "res://src/game.gd":
	var entered := 0

	func _enter_saved_run() -> void:
		entered += 1

	func continue_opens(stage: int) -> bool:
		return _step_continue(stage)

	func new_run_opens() -> bool:
		return _first_ground_ready()

	func dress(stage: int) -> void:
		_ensure_world_scenery(ctx.stages.world_of(stage))

	func on_the_title_again() -> void:
		_going_on = false
		_first_start = false
		no_progress.start()


var _t := T.new("loading_ends_test")
var _game
var _world
var _terrain
var _held := []
var _stage := 0
var _all_rides := false
# Orders that could not be forced.
var _in_one_go := 0
# Every news of a built park: which, and whether it was whole then.
var _told := []


func _initialize() -> void:
	if T.plant_active("--plant-impatient"):
		_change(Terrain, "not _grounds[i].stands():", "not _grounds[i].is_ready():")
		_change(World, "		_begin_machines(_lead)\n", "		pass\n")
	if T.plant_active("--plant-half"):
		_change(Terrain, "		_grounds[target].finish()\n", "		pass\n")
	if T.plant_active("--plant-old-rock"):
		_change(Terrain, "if _grounds[i] == ground:", "if true:")
		_change(ParkTerrain, "		_skin.set_process(false)\n", "		pass\n")
	_run.call_deferred()


func _change(code: GDScript, was: String, now: String) -> void:
	assert(code.source_code.contains(was))
	code.source_code = code.source_code.replace(was, now)
	code.reload()


func _run() -> void:
	_game = CoveredGame.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	# As on the title of the real game: built on threads, the first park too.
	_game.ground_behind_menu = true
	Terrain.threaded_in_bot_runs = true
	root.add_child(_game)
	while _game.flow == null or not _game.gameplay_ready():
		await process_frame
	await process_frame
	_world = _game.world
	_terrain = _game.ctx.terrain
	_terrain.stage_built.connect(func(stage: int) -> void: _told.append([stage, _terrain.is_ready(stage)]))
	var every := T.plays("every", false)
	for stage in range(1, 7):
		# Both words together: all orders of that park alone.
		if _plays("continue%d" % stage) or (every and not _names_a_park()):
			await _continue(stage, _orders(stage == 1 or every))
	if _plays("new"):
		await _new_run()
	if _plays("gone"):
		await _gone()
	if _plays("never"):
		await _never_comes()
	_all_rides = _plays("between")
	if _all_rides or range(2, 7).any(func(stage: int) -> bool: return T.plays("between%d" % stage, false)):
		await _between()
	_game.free()
	quit(_t.verdict())


# With a fault planted only the part that has to notice it.
func _plays(part: String) -> bool:
	for flag: String in PLANTED:
		if T.plant_active(flag):
			return PLANTED[flag] == part
	return T.plays(part)


func _names_a_park() -> bool:
	return range(1, 7).any(func(stage: int) -> bool: return T.plays("continue%d" % stage, false))


# Orders in which the parts can become ready.
func _orders(all: bool) -> Array:
	var out := []
	var after := []
	if all:
		_permute([], ON_THE_GROUND, after)
		for row: Array in after:
			for at in row.size() + 2:
				out.append(_with_rock(row, at))
		return out
	for way in [ON_THE_GROUND, _backwards(ON_THE_GROUND)]:
		for turn in way.size():
			out.append(_with_rock(way.slice(turn) + way.slice(0, turn), (out.size() + 5) % 6))
	return out


func _backwards(row: Array) -> Array:
	var out := row.duplicate()
	out.reverse()
	return out


func _with_rock(row: Array, at: int) -> Array:
	var out := ["ground"] + row
	out.insert(at, "rock")
	return out


func _permute(done: Array, left: Array, out: Array) -> void:
	if left.is_empty():
		out.append(done)
	for part in left:
		_permute(done + [part], left.filter(func(other: String) -> bool: return other != part), out)


# What a part is made of right now, null while it is not begun.
func _node(part: String) -> Node:
	var ground: Node = _terrain.park_ground(_stage)
	if ground == null or not is_instance_valid(ground):
		return null
	var home: Node = ground.get_parent()
	match part:
		"ground":
			return ground
		"rock":
			return ground.get_node_or_null("Cliffs")
		"rows":
			return home.get_node_or_null("ParkRows")
		"scatter":
			return home.get_node_or_null("GroundScatter")
		"machines":
			for child in home.get_children():
				if child is Contraptions:
					return child
			return null
	for child in home.get_children():
		if child.has_node("ParkBuild"):
			return child.get_node("ParkBuild")
	return null


func _stands(part: String) -> bool:
	var node := _node(part)
	match part:
		"ground":
			return node != null and node.stands()
		"machines":
			return _world.contraptions.has(_stage)
		"scenery":
			return _node("rows") != null and (node == null or node.is_queued_for_deletion())
	return node != null and node.is_ready()


# Keeps whatever may not go on yet from working, from its first moment on.
func _hold() -> void:
	for part: String in _held:
		var node := _node(part)
		if node != null:
			node.process_mode = Node.PROCESS_MODE_DISABLED


func _release(part: String) -> void:
	_held.erase(part)
	var node := _node(part)
	if node != null:
		node.process_mode = Node.PROCESS_MODE_ALWAYS if part == "rock" else Node.PROCESS_MODE_INHERIT


func _clear() -> void:
	for i in _terrain.maps.size():
		if _terrain.park_ground(i + 1) != null:
			_terrain.free_stage(i + 1)
	_let_go()
	_told.clear()
	_world.lead_behind_title(0)
	_game.on_the_title_again()
	await process_frame


# So many parks in a row would not fit into the memory: their textures wait half a minute for a graphics card.
func _let_go() -> void:
	var now := LayeredTextures.now()
	LayeredTextures.step(now.x, now.y)
	LayeredTextures.step(now.x + 2 * LayeredTextures.HOLD_MS, now.y + 2 * LayeredTextures.HOLD_FRAMES)


# Lets the parts of the park come in this order while `gate` is asked once a picture, and says what went wrong.
func _come_in(order: Array, gate: Callable, may_open_early := false) -> String:
	_held = order.duplicate()
	var opened: bool = gate.call()
	_hold()
	for part: String in order:
		_release(part)
		if _held.any(func(other: String) -> bool: return other in WAITS.get(part, [])):
			continue
		var frames := 0
		while not _stands(part) and not opened:
			if frames > FRAMES_MAX:
				return "%s never came, %s" % [part, _world.how_far(_stage)]
			await process_frame
			opened = gate.call()
			_hold()
			frames += 1
		if _held.any(func(other: String) -> bool: return _stands(other) and _node(other) != null):
			# Somebody needed the park at once, and it was built in one go. The cover must open all the same.
			_in_one_go += 1
			for left: String in _held.duplicate():
				_release(left)
			break
		if opened and not may_open_early and not _held.is_empty():
			return "the cover opened before %s stood" % [_held]
	for frames in FRAMES_MAX:
		if opened:
			return ""
		await process_frame
		opened = gate.call()
	return "the cover stayed shut, %s" % [_world.how_far(_stage)]


func _continue(stage: int, orders: Array) -> void:
	_game.no_progress.limit_s = INF
	_stage = stage
	_game.dress(stage)
	var bad := []
	_in_one_go = 0
	for order: Array in orders:
		await _clear()
		var before: int = _game.entered
		var fault: String = await _come_in(order, _game.continue_opens.bind(stage))
		if fault == "" and _game.entered != before + 1:
			fault = "the run was entered %d times" % (_game.entered - before)
		if fault == "" and not _told_whole(stage):
			fault = "it was told of as %s" % [_told]
		if fault == "" and not _world.park_stands(stage):
			fault = "the park does not stand, %s" % [_world.how_far(stage)]
		if fault != "":
			bad.append("%s: %s" % [" ".join(order), fault])
			if bad.size() >= 3:
				break
	_t.check("Continue, park %d: every order opens the cover on a whole park" % stage, bad.is_empty(), "%d orders %s" % [orders.size(), bad])
	_t.check("Continue, park %d: the orders were really forced" % stage, _in_one_go * 8 <= orders.size(), "%d not" % _in_one_go)


# The scenery and the events of a park are prepared by those who hear that it is built. They need the rock for it.
func _told_whole(stage: int) -> bool:
	return _told == [[stage, true]]


# A new run needs the ground, the rock and the machines behind its cover. The entry sees to the rest.
func _new_run() -> void:
	_game.no_progress.limit_s = INF
	_stage = 1
	var bad := []
	var orders := _orders(false)
	_in_one_go = 0
	for order: Array in orders:
		await _leave_the_first()
		_terrain.prepare(1)
		var fault: String = await _come_in(order, _game.new_run_opens, true)
		if fault == "":
			fault = await _enters(1)
		if fault != "":
			bad.append("%s: %s" % [" ".join(order), fault])
	_t.check("a new run: every order ends with a whole park", bad.is_empty(), "%d orders %s" % [orders.size(), bad])
	_t.check("a new run: the orders were really forced", _in_one_go * 8 <= orders.size(), "%d not" % _in_one_go)


# The game stands on its title over another park, so nothing asks for the first one but the cover.
func _leave_the_first() -> void:
	_game.flow.enter_stage(2, Vector3(0.0, 0.0, 14.0), false)
	_game.flow.show_title()
	await _clear()


# Goes into the park as it is now. Everything may go on from here.
func _enters(stage: int) -> String:
	_game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	if not _terrain.is_ready(stage):
		return "the ball is let into a park without its ground or rock"
	for part in _held.duplicate():
		_release(part)
	for frames in FRAMES_MAX:
		if _world.park_stands(stage) and _terrain.is_ready(stage) and _game.far_land_stands():
			return ""
		await process_frame
	return "it never stands, %s" % [_world.how_far(stage)]


# The next park is built while the last one is played, and the player may ride there at any moment: here after the
# second part, the third and so on, with the rock before and behind the ground.
func _between() -> void:
	var bad := []
	var rides := 0
	for stage in range(2, 7):
		if not (_all_rides or T.plays("between%d" % stage, false)):
			continue
		_stage = stage
		var orders := _orders(false)
		for i in orders.size():
			_game.flow.enter_stage(stage - 1, Vector3(0.0, 0.0, 14.0), false)
			if _terrain.park_ground(stage) != null:
				_terrain.free_stage(stage)
			_let_go()
			await process_frame
			_game.ctx.calm = true
			_terrain.prepare(stage)
			var order: Array = orders[i]
			var come: int = (i + 2) % 6
			var fault := ""
			_held = order.duplicate()
			_hold()
			if come > 0:
				fault = await _come_part_way(order, come)
			if fault == "":
				fault = await _enters(stage)
			rides += 1
			if fault != "":
				bad.append("park %d, %s, ride after %d: %s" % [stage, " ".join(order), come, fault])
	_t.check("the way between parks: every order ends with a whole park", bad.is_empty(), "%d rides %s" % [rides, bad])


func _come_part_way(order: Array, come: int) -> String:
	for part: String in order.slice(0, come):
		_release(part)
		if _held.any(func(other: String) -> bool: return other in WAITS.get(part, [])):
			continue
		var frames := 0
		while not _stands(part):
			if frames > FRAMES_MAX:
				return "%s never came" % part
			_hold()
			await process_frame
			frames += 1
	return ""


# A park is given back while its rock is still out, and in the second round another one takes its place at once. The rock
# of the old one may bring neither of them back or forward.
func _gone() -> void:
	_stage = 3
	for again in [false, true]:
		await _leave_the_first()
		_terrain.prepare(_stage)
		_held = ["rock"]
		_hold()
		for frames in FRAMES_MAX:
			if _stands("ground"):
				break
			await process_frame
		var rock := _node("rock")
		_t.check("given back%s: the rock was still out" % (", built again" if again else ""), _stands("ground") and not _stands("rock"))
		_told.clear()
		_terrain.free_stage(_stage)
		if again:
			_terrain.prepare(_stage)
		_held = []
		if is_instance_valid(rock):
			rock.process_mode = Node.PROCESS_MODE_ALWAYS
		for frames in FRAMES_MAX if again else 240:
			await process_frame
			if again and _terrain.is_ready(_stage):
				break
		if again:
			_t.check("given back, built again: only the new park is told of, once and whole", _told == [[_stage, true]], str(_told))
		else:
			_t.check("given back: the park stays gone", _told.is_empty() and _terrain.park_ground(_stage) == null, str(_told))


# One part never goes on: the wait ends and the entry builds the park.
func _never_comes() -> void:
	var limit := INF if T.plant_active("--plant-for-ever") else SHORT_S
	_game.launch_take.phase = _game.launch_take.COVER
	_game.launch_take.set_process(false)
	for told in ["Continue", "a new run"]:
		var bad := []
		for part: String in ["ground", "rock"] + ON_THE_GROUND:
			_stage = 1
			await _leave_the_first()
			_game.no_progress.limit_s = limit
			_terrain.prepare(1)
			_held = [part]
			var gate: Callable = _game.continue_opens.bind(1) if told == "Continue" else _game.new_run_opens
			var frames := 0
			while frames < FRAMES_MAX and not gate.call():
				_hold()
				await process_frame
				frames += 1
			if frames == FRAMES_MAX:
				bad.append("%s: the cover stayed shut" % part)
				continue
			var fault: String = await _enters(1)
			if fault != "":
				bad.append("%s: %s" % [part, fault])
		_t.check("%s: a part that never comes does not hold the cover" % told, bad.is_empty(), str(bad))
	_game.launch_take.phase = _game.launch_take.IDLE
	_t.check("the real limit is one a player sits out", NoProgress.LIMIT_S >= 15.0 and NoProgress.LIMIT_S <= 45.0)
