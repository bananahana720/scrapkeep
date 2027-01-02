extends SceneTree
# guards: src/world/world.gd director_held

# Which enemies hold the director's cap (director.gd HOLD_M, NEVER_HOLDS, FAR_CEILING; world.gd director_held):
# 1. Rule: an enemy within HOLD_M of the ball holds a slot, one past it does not, the Warden never does, and once
#    FAR_CEILING enemies are alive in all the count is the hard cap, so nothing more comes. A pack member past LEAVE_M
#    leaves, and LEAVE_M is past HOLD_M.
# 2. The dam's opening as the bot traces showed it (13 Nov 2026, stage/alpha-w40): a pack of 3 passed at the drop-in
#    plus the Warden left 2 of the 6 slots, so every 3-pack was refused for 37 s. Replayed on the dam's staged
#    director with the ball rolled 200 m on: counted the new way, a pack places inside a minute. Planted: counted the
#    old way (every enemy), none does until the threat tier raises the cap at 45 s.
# 3. Elites: asked to, director_held sends an elite pack past LEAVE_M away too, and counts it no more. One inside it and
#    a yard crew past it stay. The real World, with stand-ins for the game, the ball and the park's errands.
# 4. Far off: director_held tells the director how many living pack machines are past LEFT_M. One at a post is none of them.
# PLANT --plant-untold -> [the machines of a pack past LEFT_M are told as far off]: the world keeps the count to itself

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const World := preload("res://src/world/world.gd")


class Ball:
	func shown_position() -> Vector3:
		return Vector3.ZERO


class Ctx:
	var player := Ball.new()
	# The world looks for it as it leaves the tree.
	var events: Object = null


class Errands:
	func keeps(_enemy: Node) -> bool:
		return false

var t := T.new("director_hold_test")


func _initialize() -> void:
	if T.plant_active("--plant-untold"):
		var code: GDScript = World
		var line := "	crowd.far_off = far_off\n"
		t.check("the fault is planted", code.source_code.contains(line))
		code.source_code = code.source_code.replace(line, "")
		code.reload()
	_rule()
	_dam_opening()
	_run.call_deferred()


# The groups of the tree answer only once it runs.
func _run() -> void:
	_elites_left_behind()
	_far_off()
	quit(t.verdict())


func _world() -> World:
	var world := World.new()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.ctx = Ctx.new()
	world.director = Director.new(3)
	world.activities = Errands.new()
	return world


func _far_off() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
	var world := _world()
	# As [metres from the ball, of a pack].
	for row: Array in [[World.LEFT_M - 1.0, true], [World.LEFT_M + 1.0, true], [Director.HOLD_M + 1.0, true], [World.LEFT_M + 1.0, false]]:
		var enemy := Node3D.new()
		enemy.position = Vector3(row[0], 0.0, 0.0)
		if row[1]:
			enemy.set_meta("pack_seq", 1)
		enemy.add_to_group("enemy")
		root.add_child(enemy)
	var _held := world.director_held()
	# By name: a director that is not told must turn red here, not at a script error.
	var told: Variant = world.director.get("far_off")
	var _told := t.eq("the machines of a pack past LEFT_M are told as far off", told, 2)
	var _all := t.eq("and all four are counted as living", world.director.alive_in_all, 4)


func _elites_left_behind() -> void:
	var world := _world()
	var machine := func(away_m: float, mark: String) -> Node3D:
		var enemy := Node3D.new()
		enemy.position = Vector3(away_m, 0.0, 0.0)
		enemy.set_meta("pack_seq", 1)
		enemy.set_meta(mark, true)
		enemy.add_to_group("enemy")
		root.add_child(enemy)
		return enemy
	var far: Node3D = machine.call(Director.LEAVE_M + 1.0, "elite_pack")
	var near: Node3D = machine.call(Director.LEAVE_M - 1.0, "elite_pack")
	var crew: Node3D = machine.call(Director.LEAVE_M + 1.0, "yard_crew")
	var _held := world.director_held(true)
	var _far := t.check("an elite past LEAVE_M leaves", far.is_queued_for_deletion())
	var _counted := t.eq("and is counted no more", world.director.alive_in_all, 2)
	var _near := t.check("an elite inside LEAVE_M stays", not near.is_queued_for_deletion())
	var _crew := t.check("a yard crew past LEAVE_M stays", not crew.is_queued_for_deletion())


func _rule() -> void:
	var ball := Vector2(10.0, 20.0)
	t.check("a chaser beside the ball holds a slot", Director.holds("chaser", ball + Vector2(30.0, 0.0), ball))
	t.check("one on HOLD_M holds a slot", Director.holds("chaser", ball + Vector2(0.0, Director.HOLD_M), ball))
	t.check("one past HOLD_M does not", not Director.holds("chaser", ball + Vector2(0.0, Director.HOLD_M + 1.0), ball))
	t.check("the Warden never holds one, however near", not Director.holds("warden", ball, ball))
	t.eq("under the near-fighter threshold the count is the near enemies", Director.held_count(2, Director.NEAR_FIGHTER_CAP - 1), 2)
	t.eq("past the near-fighter threshold the count tracks total horde", Director.held_count(2, 30), 30)
	t.eq("at the ceiling the count is the horde total base", Director.held_count(2, Director.HORDE_TOTAL_BASE), Director.HORDE_TOTAL_BASE)
	t.check("the horde ceiling sits above the near-fighter cap", Director.HORDE_TOTAL_BASE > Director.NEAR_FIGHTER_CAP)
	t.check("a pack member past LEAVE_M leaves", Director.leaves(ball + Vector2(Director.LEAVE_M + 1.0, 0.0), ball))
	t.check("one on LEAVE_M stays", not Director.leaves(ball + Vector2(Director.LEAVE_M, 0.0), ball))
	t.check("one leaves only after it stops holding a slot", Director.LEAVE_M > Director.HOLD_M)


# Seconds until the staged dam director places its next pack, with `counted` enemies given to advance(); -1 if none in `limit`.
static func _first_place(counted: Callable, limit: float) -> float:
	var d := Director.new(3101)
	var row: Dictionary = ParkDefs.DEFS[0]
	d.author(row, ParkDefs)
	d.use_row(row)
	d.breathers = []
	# This is about the clock: a horde would come at about 12 s whatever the count says.
	d.rhythm = null
	# The drop-in pack and the Warden: the pack stands at the drop-in, the ball has rolled 200 m on.
	var spawn := Vector2(128.0, -450.0)
	# The horde has room of its own, so it comes whatever is counted: this measures the packs of the clock.
	d.rhythm = null
	var ball := spawn + Vector2(0.0, 200.0)
	var standing := [["chaser", spawn], ["chaser", spawn + Vector2(4.0, 0.0)], ["boom_tender", spawn + Vector2(-4.0, 0.0)],
		["warden", Vector2(-46.0, -12.0)]]
	var steps := int(limit * 30.0)
	for i in steps:
		d.advance(1.0 / 30.0, counted.call(standing, ball), ball, Vector2(0.0, 18.0), Vector2(0.0, 1.0))
		if not d.arrivals.is_empty():
			return i / 30.0
	return -1.0


func _dam_opening() -> void:
	var held := func(standing: Array, ball: Vector2) -> int:
		var n := 0
		for e in standing:
			if Director.holds(e[0], e[1], ball):
				n += 1
		return Director.held_count(n, standing.size())
	var every := func(standing: Array, _ball: Vector2) -> int:
		return standing.size()
	var now := _first_place(held, 60.0)
	print("[hold] dam opening: next pack after %.1f s counted near the ball" % now)
	t.check("dam: with the passed pack and the Warden not holding slots, a pack places inside a minute", now >= 0.0, "%.1f" % now)
	var old := _first_place(every, 60.0)
	print("[hold] dam opening: next pack after %.1f s counting every enemy" % old)
	t.check("planted: counting every enemy delays the 3-packs much longer until continuous scaling raises the cap", old > now + 8.0 and old >= 12.0, "%.1f vs %.1f" % [old, now])
