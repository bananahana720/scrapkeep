extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const CanalRake := preload("res://src/world/canal_rake.gd")
const HungLine := preload("res://src/world/hung_line.gd")
const HungMachine := preload("res://src/world/hung_machine.gd")
const PigRun := preload("res://src/world/pig_run.gd")
const T := preload("res://tests/support/t.gd")
const WorkCrew := preload("res://src/world/work_crew.gd")

# Machines that stand in a park from the start and were beaten stay beaten after Continue. The one that was only passed
# stands there again.

const WAIT_S := 6.0

var _t := T.new("run_continue_machines_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_machines_test")
	_run.call_deferred()


# Every machine that a row of the park's file places, by the name of what holds it.
func _standing() -> Dictionary:
	var out := {}
	var nodes: Array[Node] = [_c.game]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		nodes.append_array(node.get_children())
		var held := []
		if node is WorkCrew:
			held = node.machines()
		elif node is CanalRake or node is HungLine:
			held = [node.machine()]
		elif node is PigRun:
			held = [node.guard()]
		for machine in held:
			if machine is HungMachine:
				out[machine.holder()] = machine
	return out


func _hanging() -> Array:
	var out := []
	var all := _standing()
	for id in all:
		if all[id].body() != null:
			out.append(id)
	out.sort()
	return out


func _at_the_start() -> void:
	_c.game.player.reset_to(_c.game.ctx.terrain.spawn_point(1) + Vector3.UP * 2.0)
	await _c.ticks(int(WAIT_S * Engine.physics_ticks_per_second))


func _run() -> void:
	await _c.start(1)
	var all := _standing()
	var first: Array = all.keys().filter(func(id): return String(id).begins_with("headworks_crew"))
	_t.check("a crew stands at the entrance", first.size() == 3 and first.all(func(id): return id in _hanging()), str(_hanging()))
	_t.check("other machines hang further on", all.size() > first.size(), str(all.keys()))

	# The crew is beaten where it stands, the one on the rake's magnet after it has dropped off.
	var cogs: int = _c.game.run.cogs
	var beaten: Array = first.duplicate()
	for id in first:
		_beat(all[id].body())
	var torn: String = "headrace_rake"
	if _t.check("a machine hangs on the rake", all.has(torn) and all[torn].body() != null):
		var body: Node3D = all[torn].body()
		all[torn].let_go()
		await _c.ticks(2)
		_beat(body)
		beaten.append(torn)
	await _at_the_start()
	_t.check("they paid", _c.game.run.cogs > cogs or not _c.game.build.scrap.lying().is_empty(), "%d after %d" % [_c.game.run.cogs, cogs])
	_t.eq("none of them stands", beaten.filter(func(id): return id in _hanging()), [])
	_c.game.flow.keep_now()
	cogs = _c.game.run.cogs
	var kills: int = _c.game.run.kills
	for time in ["once", "twice"]:
		_t.check("%s: Continue goes on" % time, await _c.again())
		await _c.built()
		await _at_the_start()
		_t.eq("%s: the beaten stay beaten" % time, beaten.filter(func(id): return id in _hanging()), [])
		_t.eq("%s: the cogs do not rise by themselves" % time, [_c.game.run.cogs, _c.game.run.kills], [cogs, kills])
		_t.eq("%s: every other machine is still to come" % time, _standing().values().filter(func(m): return m.phase == HungMachine.GONE).map(func(m): return m.holder()).filter(func(id): return not id in beaten), [])
		_c.game.flow.keep_now()

	# The magnet's first loads of scrap pay, and Continue does not start the count again.
	_t.eq("the first load pays", await _drop_load(), 10)
	_c.game.flow.keep_now()
	_t.check("Continue after the first load", await _c.again())
	await _c.built()
	_t.eq("the second load pays", await _drop_load(), 10)
	_c.game.flow.keep_now()
	_t.check("Continue after the second load", await _c.again())
	await _c.built()
	_t.eq("the third load pays nothing", await _drop_load(), 0)

	# The cage that sleeps while its lookout sits on the perch is awake once that one is beaten.
	var lookout := "headrace_pigs"
	all = _standing()
	if _t.check("a lookout guards a cage", all.has(lookout)):
		_c.game.player.reset_to(_cage().global_position + Vector3(0.0, 2.0, 60.0))
		await _c.ticks(4)
		_t.check("its cage sleeps", all[lookout].body() != null and _cage().asleep())
		_beat(all[lookout].body())
		await _c.ticks(2)
		_c.game.flow.keep_now()
		_t.check("Continue with the lookout beaten", await _c.again())
		await _c.built()
		_t.check("its cage is awake", not _cage().asleep())

	# A retry within the game is a new try: they all stand there again.
	_c.game.flow.retry_stage()
	await _c.built()
	await _c.ticks(4)
	_t.eq("a retry stands the crew up again", first.filter(func(id): return not id in _hanging()), [])
	_c.close()
	quit(_t.verdict())


# Shoots the load off the magnet; how much scrap lies there for it once it has landed.
func _drop_load() -> int:
	var rake: CanalRake = _c.game.find_children("Rake_*", "", true, false)[0]
	if not await _until(func(): return rake.phase == CanalRake.CARRYING):
		return -1
	var before := _scrap_lying()
	_c.game.ctx.destructibles.hit_piece(rake.load_id(), "damage", INF, rake.load_point(), Vector3.DOWN, 0.0)
	if not await _until(func(): return rake.phase == CanalRake.EMPTY):
		return -1
	return _scrap_lying() - before


func _until(done: Callable) -> bool:
	for i in 300:
		if done.call():
			return true
		await _c.ticks(9)
	return false


func _scrap_lying() -> int:
	var sum := 0
	for row in _c.game.build.scrap.lying():
		if row[0] == "scrap":
			sum += int(row[4])
	return sum


func _beat(body: Node3D) -> void:
	body.take_damage(1.0e6)


func _cage() -> Node3D:
	for site in _c.game.world.rescue.cages:
		if "spec" in site and String(site.spec.get("quiet_until", "")) != "":
			return site
	return null
