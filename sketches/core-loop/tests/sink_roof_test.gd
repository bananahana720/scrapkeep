extends SceneTree
# guards: src/presentation/daylight.gd shaft
# guards: src/world/world.gd _park_sfx

# The Sinkhole's roof on six timbers, in the real park with the real ball and physics tick.
# 1. Each slab, brought down at two speeds with a light and a heavy ball: the ball never drops below
#    KEEP of what it keeps on the same drive with no fall, the slab comes down and breaks. A ball
#    passing under the landing comes out the far side still moving.
# 2. Planted fault: a break that stops the ball turns check 1 red.
# 3. The crew under the first slab dies and its nest stops; daylight comes in and stays over a retry.
# A still ball underneath and the physics rates are sink_roof_rest_test.

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 4
const KEEP := 0.95
# Below this share of its speed a ball has been stopped, not slowed.
const STOPPED := 0.4
const SPEEDS := [10.0, 30.0]
const NEST := "roof_prop_crew"
const SLABS := ["great_roof_crew", "great_roof_east"]
# Scrap that puts the ball well up the weight classes.
const HEAVY_SCRAP := 2000

var _t := T.new("sink_roof_test")
var _game
# The drive with no fall, by slab and speed.
var _coasts := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await _until(func() -> bool: return _game.flow != null)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(20)

	# Every light drive first: the scrap that makes a ball heavy stays with the run.
	for heavy in [false, true]:
		for i in SLABS.size():
			for speed: float in SPEEDS:
				await _check_break(i, speed, heavy)
	for i in SLABS.size():
		for speed: float in SPEEDS:
			await _check_under(i, speed)
	await _check_planted_stop()
	await _check_crew_and_retry()
	_game.queue_free()
	await process_frame
	await process_frame
	quit(_t.verdict())


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _until(done: Callable, ticks := 900) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _fresh() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _ticks(4)


func _falls() -> Node:
	return _game.world.falls


func _dest() -> Node:
	return _game.ctx.destructibles


func _on_ground(x: float, z: float, lift := 1.05) -> Vector3:
	return Vector3(x, _game.ctx.terrain.height(x, z) + lift, z)


func _timbers() -> Array:
	return _falls().parts_of(SLABS[0])


func _strike(id: String) -> void:
	_dest().hit_piece(id, "ram", 1000.0, _dest().bounds_of(id).get_center(), Vector3.FORWARD, 14.0)


func _flat() -> float:
	var v: Vector3 = _game.player.state.velocity
	return Vector2(v.x, v.z).length()


## Drives the ball through the timber that brings the slab down, or with `fall` off through the same
## timber with the roof left one short. `ticks` is how long to watch after the timber goes; 0 watches
## until the slab is down.
func _drive(slab: int, speed: float, fall := true, ticks := 0) -> Dictionary:
	var posts := _timbers()
	if fall:
		for i in slab * 2:
			_strike(posts[i])
		if slab > 0:
			await _until(func() -> bool: return _falls().state_of(SLABS[0]) == "down")
		_strike(posts[slab * 2])
	var last: String = posts[slab * 2 + 1]
	var at: Vector3 = _dest().bounds_of(last).get_center()
	var lead := 3.0 + speed * 0.12
	# Northwards, where the room is open for longer than the fall lasts.
	_game.player.reset_to(_on_ground(at.x, at.z + lead), Vector3.FORWARD * speed)
	var before := speed
	var went := false
	for i in 240:
		var was := _flat()
		await physics_frame
		if _dest().state_of(last) != "intact":
			before = was
			went = true
			break
	var lowest := _flat()
	var watched := 0
	for i in 400:
		await physics_frame
		watched += 1
		lowest = minf(lowest, _flat())
		if (ticks > 0 and watched >= ticks) or (ticks == 0 and _falls().state_of(SLABS[slab]) == "down"):
			break
	return {"went": went, "before": before, "lowest": lowest, "ticks": watched}


func _heavy(heavy: bool) -> void:
	if heavy:
		_game.ctx.run.add_scrap(HEAVY_SCRAP, _game.player.shown_position())


func _check_break(slab: int, speed: float, heavy: bool) -> void:
	await _fresh()
	_heavy(heavy)
	var tag := "%s at %d, %s ball (class %d)" % [SLABS[slab], int(speed), "heavy" if heavy else "light", _game.ctx.run.heft_class()]
	_t.check("%s: the ball is the weight it says" % tag, _game.ctx.run.heft_class() >= 4 if heavy else _game.ctx.run.heft_class() <= 2,
		"class %d" % _game.ctx.run.heft_class())
	_t.check("%s: it hangs at the start" % tag, _falls().state_of(SLABS[slab]) == "held")
	var got := await _drive(slab, speed)
	_t.check("%s: the ball takes the second timber" % tag, got.went)
	_t.check("%s: it comes down" % tag, _falls().state_of(SLABS[slab]) == "down", _falls().state_of(SLABS[slab]))
	var key := "%d@%d@%s" % [slab, int(speed), heavy]
	if not _coasts.has(key):
		await _fresh()
		_coasts[key] = await _drive(slab, speed, false, got.ticks)
		_t.check("%s: the control drive leaves the slab up" % tag, _falls().state_of(SLABS[slab]) == "held")
	var coast: Dictionary = _coasts[key]
	_t.check("%s: the fall costs the ball nothing" % tag, got.lowest >= coast.lowest * KEEP,
		"lowest %.1f, with no fall %.1f" % [got.lowest, coast.lowest])
	print("MEASURE %s: speed %.1f, lowest during the fall %.1f, same drive with no fall %.1f"
		% [tag, got.before, got.lowest, coast.lowest])


# A ball timed to be under the slab as it lands.
func _check_under(slab: int, speed: float) -> void:
	await _fresh()
	for i in (slab + 1) * 2 - 1:
		_strike(_timbers()[i])
	if slab > 0:
		await _until(func() -> bool: return _falls().state_of(SLABS[0]) == "down")
	_strike(_timbers()[(slab + 1) * 2 - 1])
	var lands := 0
	while _falls().state_of(SLABS[slab]) != "down" and lands < 600:
		await physics_frame
		lands += 1
	await _fresh()
	for i in (slab + 1) * 2 - 1:
		_strike(_timbers()[i])
	if slab > 0:
		await _until(func() -> bool: return _falls().state_of(SLABS[0]) == "down")
	_strike(_timbers()[(slab + 1) * 2 - 1])
	var mid: Vector3 = _falls().rest_of(SLABS[slab])
	var lead := 12.0
	var wait := maxi(0, lands - int(lead / speed * Engine.physics_ticks_per_second))
	await _ticks(wait)
	_game.player.reset_to(_on_ground(mid.x, mid.z + lead), Vector3.FORWARD * speed)
	var lowest := speed
	for i in int(2.0 * Engine.physics_ticks_per_second):
		await physics_frame
		lowest = minf(lowest, _flat())
	var ball: Vector3 = _game.player.ball_position()
	var past: float = mid.z - ball.z
	_t.check("%s at %d under the landing: it comes out" % [SLABS[slab], int(speed)],
		Vector2(ball.x - mid.x, ball.z - mid.z).length() > 8.0, "ball %s, slab %s" % [str(ball), str(mid)])
	_t.check("%s at %d under the landing: it is never stopped" % [SLABS[slab], int(speed)], lowest >= speed * STOPPED,
		"lowest %.1f of %.1f" % [lowest, speed])
	print("MEASURE %s under the landing: in at %.1f, lowest %.1f, %.1f m past the middle" % [SLABS[slab], speed, lowest, past])


# Planted faults: a break that stops the ball turns both speed checks red.
func _check_planted_stop() -> void:
	await _fresh()
	var stop := func(_bounds: AABB) -> void: _game.player.set_velocity_now(Vector3.ZERO)
	_dest().piece_shattered.connect(stop)
	var got := await _drive(0, 30.0)
	_dest().piece_shattered.disconnect(stop)
	await _fresh()
	var coast := await _drive(0, 30.0, false, got.ticks)
	_t.check("planted fault: a stopped ball fails the cost check", not got.lowest >= coast.lowest * KEEP,
		"lowest %.1f, with no fall %.1f" % [got.lowest, coast.lowest])
	_t.check("planted fault: a stopped ball fails the stopped check", not got.lowest >= 30.0 * STOPPED, "lowest %.1f" % got.lowest)


func _lamp_on() -> bool:
	var lamps: Node = _game.world.ctx.root.get_node_or_null("Presentation/Daylight")
	return lamps != null and lamps.get_children().any(func(l: Node) -> bool: return (l as Light3D).visible)


func _check_crew_and_retry() -> void:
	await _fresh()
	_game.player.reset_to(_on_ground(0.0, -70.0), Vector3.ZERO)
	_t.check("the nest stands at the start", _game.world.director.home_live(NEST))
	var under: Vector3 = _falls().rest_of(SLABS[0])
	var crew: Node = _game.ctx.spawner.spawn_enemy("chaser", _on_ground(under.x + 2.0, under.z - 1.0, 0.9))
	crew.set_physics_process(false)
	await _ticks(2)
	_strike(_timbers()[2])
	_t.check("one timber holds the roof", _falls().state_of(SLABS[0]) == "held")
	_strike(_timbers()[5])
	_t.check("any two bring the first slab down", await _until(func() -> bool: return _falls().state_of(SLABS[0]) == "down"))
	var light: Array = _game.get_tree().root.find_children("DayShaft*", "Node3D", true, false)
	var drawn: Array = light[0].get_children().filter(func(n: Node) -> bool: return (n as MeshInstance3D).mesh != null) if not light.is_empty() else []
	_t.check("daylight falls through the new hole: a shaft, its core and a lit floor", light.size() == 1 and drawn.size() == 3 and _lamp_on(), "shafts=%d drawn=%d" % [light.size(), drawn.size()])
	await _ticks(3)
	_t.check("the second slab still hangs", _falls().state_of(SLABS[1]) == "held")
	_t.check("what stood under it dies", not is_instance_valid(crew) or crew.is_dead())
	_t.check("its nest is flattened", not _game.world.director.home_live(NEST))
	_game.flow.retry_stage()
	await _ticks(4)
	_t.check("retry: the slab is still down", _falls().state_of(SLABS[0]) == "down")
	_t.check("retry: the nest is still flat", not _game.world.director.home_live(NEST))
	_t.check("retry: the other slab still hangs", _falls().state_of(SLABS[1]) == "held")
	_strike(_timbers()[0])
	_strike(_timbers()[1])
	_t.check("retry: two more timbers bring the second slab down", await _until(func() -> bool: return _falls().state_of(SLABS[1]) == "down"))
	await _fresh()
	_t.check("a fresh entry hangs both again", _falls().state_of(SLABS[0]) == "held" and _falls().state_of(SLABS[1]) == "held"
		and _game.world.director.home_live(NEST) and not _lamp_on())
