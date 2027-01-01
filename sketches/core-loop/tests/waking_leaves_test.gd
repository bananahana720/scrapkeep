extends SceneTree

# PLANT --plant-double-landing -> [one landing strikes one leaf once]
# PLANT --plant-early-patch -> [the first leaf goes in half the time, the second needs all of it, at 60 Hz]
# PLANT --plant-always-short -> [the first leaf goes in half the time, the second needs all of it, at 60 Hz]
# PLANT --plant-left-behind -> [leaving the arena leaves nothing of the fight behind]

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const T := preload("res://tests/support/t.gd")

# The leaves, the crew and the lamps of the rebuilt Waking on the real module. This file took over
# from the tests of the old fight's hatches, override and fitters. Which promise went where:
#
#   a crew of two needs 3.5 s, not 3.4        -> the first leaf goes in half the time
#   three waves a phase, six fitters at most  -> it mends one leaf at a time, oldest first
#   a knock interrupts a fit                  -> one blow tears a patch open again
#   the carried plate and its glow            -> the patch is seen growing
#   the seal record and its counts            -> the lamps count open leaves, up and down
#   parts are no enemies, draw no line        -> nothing of the floor is an enemy or a hold
#   a body hit pays only the chip             -> hits on the machine and shots open nothing
#   one landing counts once                   -> one landing strikes one leaf once
#   a buried hatch is out of reach            -> a blow on another height does nothing
#   a shattered floor leaves no orphan        -> a broken floor is gone with its marks
#   a hatch opens only between attacks        -> no blow lands while the ball falls
#   the objective names the open hatch        -> every floor has its own short job
#   retire, freed without died, next entry    -> leaving the arena leaves nothing behind
#   the override is reachable last            -> waking_floors_test: no shortcut at the crest
#   dial 0 against dial 1                     -> waking_floors_test: a harder shift is felt
#   the six codex rows and Maintenance Crew   -> boss_codex_detectors_test
#   the bot goes for what is open             -> waking_bot_fight_test
#
# Evidence limit: slams are slammed emits and the ball is placed by the test. No human play.

const FIRST := Floors.PATCH_SECONDS * Floors.FIRST_PATCH
# To see the crew, roll to the next leaf from rest and slam it.
const RIGHT_BLOW := 3.0

var t := T.new("waking_leaves_test")
var game
var boss
var f: Floors
var hits := 0


func _initialize() -> void:
	for hz in [60, 90, 120]:
		_crew(hz)
		_first_mend(hz)
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	f = boss.floors
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	game.events.player_hit.connect(func(_amount: float, _source: String): hits += 1)
	await _bystanders()
	await _landing()
	await _jobs()
	await _behind()
	game.free()
	quit(t.verdict())


func _crew(hz: int) -> void:
	var late := Floors.new()
	late.descend(1)
	var ball := Vector3.BACK * 5.0
	for i in [2, 4]:
		for n in 2:
			late.strike(late.target(i), true, 0.0)
	var time := 0.0
	var order := []
	var early := false
	while order.size() < 2 and time < 40.0:
		time += 1.0 / hz
		if T.plant_active("--plant-early-patch") and time > 5.0:
			late.fitted = 99.0
		if late.tick(1.0 / hz, ball) == "patch":
			order.append(late.leaves.find(Floors.PATCH) if order.is_empty() else 4)
			early = early or time < FIRST + Floors.PATCH_SECONDS * (order.size() - 1) - 0.05
			if T.plant_active("--plant-always-short"):
				late.crew_shown = false
	t.check("the first leaf goes in half the time, the second needs all of it, at %d Hz" % hz, not early and absf(time - FIRST - Floors.PATCH_SECONDS) < 0.1, "%.3f s for two" % time)
	t.check("it mends one leaf at a time, oldest first, at %d Hz" % hz, order == [2, 4], str(order))
	t.eq("mended leaves put their lamps out", late.lamps(), 0)
	t.check("one blow tears a patch open again", late.strike(late.target(2), false, 9.0) and late.leaves[2] == Floors.TORN and late.lamps() == 1)


# The short first time is there to be seen once in a fight. A crew driven off before it is done has
# not shown anything yet, and a new floor does not start it again.
func _first_mend(hz: int) -> void:
	var crew := Floors.new()
	crew.descend(1)
	var ball := Vector3.BACK * 5.0
	for n in 2:
		crew.strike(crew.target(2), true, 0.0)
	for tick in 5 * hz:
		crew.tick(1.0 / hz, ball)
	crew.strike(crew.target(4), true, 0.0)
	var time := 0.0
	var nearest := INF
	var arrived := 0
	while crew.repaired == 0 and time < 20.0:
		time += 1.0 / hz
		crew.tick(1.0 / hz, ball)
		if is_equal_approx(snappedf(FIRST - time, 1.0 / hz), RIGHT_BLOW):
			for cart in crew.brood:
				nearest = minf(nearest, cart.distance_to(crew.target(2)))
				arrived += int(cart.distance_to(crew.target(2)) < Floors.CREW_FAR)
	t.near("a crew driven off still has its short time before it, at %d Hz" % hz, time, FIRST, 0.05)
	t.check("the carts are round the leaf and not on it while one right blow still fits, at %d Hz" % hz, nearest > 5.0 and arrived == crew.brood.size(),
		"nearest %.1f m, %d of %d near" % [nearest, arrived, crew.brood.size()])
	crew.descend(1)
	for n in 2:
		crew.strike(crew.target(1), true, 0.0)
	t.near("it is short once in a fight, not once on every floor", crew.mend_time(), Floors.PATCH_SECONDS, 0.01)


func _at(i: int, up := 0.0) -> Vector3:
	var at: Vector3 = boss.arena_center() + f.target(i)
	at.y = boss.ground_height_at(boss.arena_center()) + up
	return at


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _bystanders() -> void:
	var enemies: Array = boss.find_children("*", "Node", true, false).filter(func(n): return n != boss.warden and n.is_in_group("enemy"))
	var holds: Array = boss.find_children("*", "CollisionObject3D", true, false).filter(func(n): return n != boss.warden and n.has_method("hookable"))
	t.check("nothing of the floor is an enemy or a hold for the line", enemies.is_empty() and holds.is_empty(), "%s %s" % [enemies, holds])
	var before := f.leaves.duplicate()
	for i in 12:
		Harness.hit(boss)
	game.events.shot_fired.emit("test", _at(1, 6.0), _at(1))
	await _frames(3)
	t.check("hits on the machine and shots open nothing", f.leaves == before and boss.phase == 1, str(f.leaves))


func _landing() -> void:
	f.next_attack = f.age + 60.0
	game.player.reset_to(_at(1, 1.0), Vector3.ZERO)
	await _frames(20)
	game.events.slammed.emit(_at(1) + Vector3.DOWN * 9.0, 1.0, 1.0)
	await _frames(2)
	t.eq("a blow on another height does nothing", f.leaves[1], Floors.WHOLE)
	boss.jump_to_phase(2)
	f.next_attack = f.age + 60.0
	game.player.reset_to(_at(1, 1.0), Vector3.ZERO)
	while boss.falling():
		await physics_frame
	# At once, with no dead time after the landing.
	game.events.slammed.emit(_at(1), 1.0, 1.0)
	await _frames(1)
	if T.plant_active("--plant-double-landing"):
		f.strike(f.target(1), true, 0.0)
	await _frames(30)
	t.eq("one landing strikes one leaf once", f.leaves[1], Floors.CRACK)
	game.events.slammed.emit(_at(1), 1.0, 1.0)
	await _frames(20)
	var row: Dictionary = _sieve().leaves[2][1]
	var small: float = row.patch.scale.x
	f.fitted = f.mend_time() * 0.5
	f.slab_due = false
	await _frames(2)
	t.check("the patch is seen growing", row.patch.visible and small < 0.2 and row.patch.scale.x > small + 0.3, "%.2f then %.2f" % [small, row.patch.scale.x])
	# Break the floor while a bite is on its way.
	for i in Floors.LEAVES:
		f.leaves[i] = Floors.TORN
	f.repairs.assign([1, 2, 3, 4, 5])
	f.next_attack = f.age
	await _frames(20)
	var marked: bool = boss.blow() != null
	hits = 0
	game.events.slammed.emit(_at(0), 1.0, 1.0)
	for i in 400:
		await physics_frame
		if boss.phase == 3 and not boss.falling():
			break
	t.check("no blow lands while the ball falls", marked and boss.phase == 3 and hits == 0 and boss.blow() == null, "marked %s, %d hits" % [marked, hits])
	t.check("a broken floor is gone with its body", not boss.floor_bodies().has(2) and game.find_children("WakingFloor2", "StaticBody3D", true, false).is_empty())


func _sieve() -> Node:
	return boss.find_children("*", "Node3D", true, false).filter(func(n): return "leaves" in n)[0]


func _jobs() -> void:
	var jobs := [boss.objective_text()]
	boss.exit_arena()
	boss.enter_arena(Vector3.ZERO)
	f = boss.floors
	for k in [2, 4]:
		jobs.append(boss.objective_text())
		boss.jump_to_phase(k)
	jobs.append(boss.objective_text())
	var seen := {}
	for job: String in jobs:
		seen[job] = job.split(" ").size()
	t.check("every floor has its own short job", seen.size() == 4 and seen.values().all(func(n): return n > 0 and n <= 4) and jobs.all(func(job): return job.length() <= 27), str(jobs))


func _behind() -> void:
	boss.exit_arena()
	boss.enter_arena(Vector3.ZERO)
	f = boss.floors
	boss.jump_to_phase(3)
	await _frames(240)
	var strips: int = boss.active_hazards().size()
	boss.exit_arena()
	await _frames(2)
	if T.plant_active("--plant-left-behind"):
		var stray := Node3D.new()
		stray.name = "Hazard_waking_broom"
		game.add_child(stray)
	var left: Array = game.find_children("Hazard_waking*", "", true, false) + game.find_children("WakingFloor*", "StaticBody3D", true, false)
	t.check("leaving the arena leaves nothing of the fight behind", strips > 0 and left.is_empty() and boss.active_hazards().is_empty(), "%d strips, left %s" % [strips, left])
	boss.enter_arena(Vector3.ZERO)
	t.check("the next entry starts whole", boss.phase == 1 and boss.floors.leaves.count(Floors.WHOLE) == Floors.LEAVES and boss.floors.lamps() == 0)
