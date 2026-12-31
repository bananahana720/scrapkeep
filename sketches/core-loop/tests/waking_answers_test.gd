extends SceneTree
# guards: src/boss/waking.gd _breathe
# guards: src/ui/edge_markers.gd _told_place _face_of head_of

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const T := preload("res://tests/support/t.gd")

# Nothing the player does to the Waking stays without an answer, and nobody loses it.
# A right slam and a wrong one are both heard and seen at once; a slam that comes too early calls
# the machine to that leaf; the bar fills with the work. When it leaves the picture an arrow says
# where it is, without flicker, and its own sound comes from there.
#
# Evidence limit: sounds are the ones asked for, not heard; the arrow is read from the display's list.

var t := T.new("waking_answers_test")
var game
var boss
var ball
var f: Floors


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _boot()
	await _slams()
	await _says_open()
	await _crew()
	await _slow_rolls()
	await _help()
	await _found()
	t.check("every check was reached", t.checks == 27, "%d of 27" % t.checks)
	game.free()
	quit(t.verdict())


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player


func _fresh(phase: int) -> void:
	boss.exit_arena()
	boss.enter_arena(Vector3.ZERO)
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	f = boss.floors
	if phase > 1:
		boss.jump_to_phase(phase)
	await _ticks(3)


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


# Slams there and returns the sounds of the next 0.2 s.
func _slam(at: Vector3) -> Array:
	var audio = game.presentation.audio
	var mark: int = audio.cue_log_total
	var there: Vector3 = boss.arena_center() + at
	there.y = boss.ground_height_at(there)
	game.events.slammed.emit(there, 1.0, 1.0)
	await _ticks(ceili(0.2 * Engine.physics_ticks_per_second))
	return audio.cues_since(mark).map(func(cue): return String(cue[1]))


func _slams() -> void:
	await _fresh(1)
	var plate = game.hud.boss_plate
	ball.reset_to(boss.arena_center() + Vector3.UP * (f.floor_height(1) + 1.0) + Floors.spoke(0) * 8.0, Vector3.ZERO)
	f.hump = Floors.spoke(3) * 22.0
	await _ticks(60)
	var empty: float = plate.wear()
	var wrong: Array = await _slam(Vector3.ZERO)
	t.check("a slam on nothing gives a dull knock within 0.2 s", wrong.has("clank") and not wrong.has("armor_crack"), str(wrong))
	f.hump = Floors.spoke(3) * 22.0
	var right: Array = await _slam(f.target(0))
	t.check("a right slam cracks the leaf and is heard within 0.2 s", right.has("armor_crack") and not right.has("clank"), str(right))
	t.check("the piece of this floor breaks with it", empty == 0.0 and plate.wear() > 0.05, "%.2f to %.2f" % [empty, plate.wear()])
	t.check("nothing on the machine asks to be hit", plate.guard() == 0.0 and not game.hud.boss_spot.shown())
	await _ticks(60)
	f.leaves[4] = Floors.TORN
	f.hump = Floors.spoke(3) * 22.0
	var early: Array = await _slam(f.target(0))
	t.check("a second slam before the machine is there is answered by the machine", early.has("clank") and early.has("scrap_rip") and f.called == 0, "%s, called %d" % [early, f.called])
	var came := -1.0
	var bitten := false
	var soon := -1.0
	for i in 9 * Engine.physics_ticks_per_second:
		await physics_frame
		if came < 0.0 and f.hump.distance_to(f.target(0)) <= 8.0:
			came = float(i) / Engine.physics_ticks_per_second
		bitten = bitten or f.landed >= 0.0
		if f.ready(0):
			soon = float(i) / Engine.physics_ticks_per_second
			break
	t.check("and it is there within four seconds", came >= 0.0 and came < 4.0, "%.1f s" % came)
	t.check("it bites there first, and then the leaf is ready", bitten and soon >= came and f.landed <= Floors.FIRST_LATEST + 1.05, "ready after %.1f s, bitten at %.1f" % [soon, f.landed])
	await _slam(f.target(0))
	t.check("then the same slam breaks the floor", f.shattered > 0 or f.opening == 0 or boss.phase == 2, "phase %d" % boss.phase)


# The whole floor says that it can go, with one bell, and stops when the crew mends a leaf. A roll
# over the open leaf that is too slow for a blow is answered, a fast one opens it.
# --plant-mute-floor keeps the fifth leaf shut.
func _says_open() -> void:
	await _fresh(2)
	await _ticks(20)
	var audio = game.presentation.audio
	for i in 9:
		f.strike(Floors.spoke(i / 2) * Floors.RING, true, 0.0)
	await _ticks(20)
	t.check("with four leaves torn the floor says nothing", not boss.says_open())
	var mark: int = audio.cue_log_total
	if not T.plant_active("--plant-mute-floor"):
		f.strike(Floors.spoke(4) * Floors.RING, true, 0.0)
	await _ticks(60)
	var bells: int = audio.cues_since(mark).filter(func(cue): return cue[1] == "arena_unlock_bells").size()
	t.check("with five the whole floor says it, with one bell", boss.says_open() and bells == 1, "%s, %d bells" % [boss.says_open(), bells])
	mark = audio.cue_log_total
	var leaf := Floors.spoke(1) * Floors.RING
	var way := Vector3.UP.cross(leaf.normalized())
	await _roll_over(leaf, way * 10.0)
	var knocks: int = audio.cues_since(mark).filter(func(cue): return cue[1] == "clank").size()
	t.check("a roll too slow to open it is answered once", f.opening < 0 and knocks == 1, "%d knocks, opening %d" % [knocks, f.opening])
	f.fitted = f.mend_time()
	await _ticks(90)
	t.check("a mended leaf ends it", f.repairs.size() == 4 and not boss.says_open(), "%d torn" % f.repairs.size())
	f.strike(Floors.spoke(0) * Floors.RING, true, 0.0)
	await _ticks(60)
	await _roll_over(Floors.spoke(3) * Floors.RING, Vector3.UP.cross(Floors.spoke(3)) * 20.0)
	t.check("a fast one opens the floor", f.opening == 3 or boss.phase == 3, "opening %d" % f.opening)


# Every right blow shakes the crew off its leaf, seen and heard, and its time starts over. Whoever
# strikes once in twelve seconds loses no leaf, whoever stops does. The first leaf of a fight goes in
# half the time, and a new fight starts with that again.
# --plant-stubborn-crew gives it back the time it had.
func _crew() -> void:
	await _fresh(2)
	await _ticks(20)
	for i in 2:
		f.strike(Floors.spoke(0) * Floors.RING, true, 0.0)
	var second := Engine.physics_ticks_per_second
	await _ticks(roundi(6.5 * second))
	t.check("the first leaf is mended after six seconds", f.repaired == 1 and is_equal_approx(f.mend_time(), f.patch_time), "%d mended, next in %.1f s" % [f.repaired, f.mend_time()])
	await _slam(Floors.spoke(0) * Floors.RING)
	if f.leaves[0] != Floors.TORN:
		f.strike(Floors.spoke(0) * Floors.RING, true, 0.0)
	var kept := 0.0
	var audio = game.presentation.audio
	for round_number in 3:
		await _ticks(9 * second)
		kept = f.fitted
		var near: float = f.brood[0].distance_to(f.target(0))
		var mark: int = audio.cue_log_total
		await _slam(Floors.spoke(2 + round_number) * Floors.RING)
		if T.plant_active("--plant-stubborn-crew"):
			f.fitted = kept
		if round_number == 0:
			await _ticks(second / 2)
			var ran: bool = audio.cues_since(mark).any(func(cue): return cue[1] == "swarm_scatter")
			t.check("a right blow drives the carts off, and they are heard", ran and f.brood[0].distance_to(f.target(0)) > near + 3.0,
				"heard %s, from %.1f to %.1f m" % [ran, near, f.brood[0].distance_to(f.target(0))])
	t.check("one blow in nine seconds is enough to lose no leaf", f.repaired == 1 and f.leaves[0] == Floors.TORN, "%d mended" % f.repaired)
	await _ticks(roundi(12.5 * second))
	t.check("and whoever stops striking loses one", f.repaired == 2, "%d mended" % f.repaired)
	await _fresh(2)
	t.near("a new try starts with the short time again", f.mend_time(), f.patch_time * Floors.FIRST_PATCH, 0.01)


# A roll that is too slow says so, low and hollow. Not twice within a second and a half on one leaf,
# and a roll that is fast enough cracks instead.
func _slow_rolls() -> void:
	var audio = game.presentation.audio
	var heard := []
	for speed: float in [9.0, 9.0, 16.0]:
		if speed != 9.0 or heard.is_empty():
			await _fresh(3)
			await _ticks(140)
		var mark: int = audio.cue_log_total
		var leaf := Floors.spoke(1) * Floors.RING
		var way := Vector3.UP.cross(leaf.normalized()) * speed
		var from: Vector3 = boss.arena_center() + leaf - way.normalized() * 4.5
		from.y = boss.ground_height_at(from) + 1.0
		ball.reset_to(from, way)
		await _ticks(roundi(10.0 / speed * Engine.physics_ticks_per_second))
		var cues: Array = audio.cues_since(mark).map(func(cue): return String(cue[1]))
		heard.append([cues.count("clank"), cues.count("armor_crack")])
	t.check("a roll too slow for a blow is answered, once in a while, and is no blow", heard[0] == [1, 0] and heard[1] == [0, 0], str(heard))
	t.check("a fast one cracks and does not knock", heard[2] == [0, 1], str(heard))
	# On the first floor a cracked leaf wants a slam. There a roll is told no at any speed.
	await _fresh(1)
	await _ticks(10)
	f.next_attack = f.age + 60.0
	f.strike(Floors.spoke(1) * Floors.RING, true, 0.0)
	f.last_struck = -1
	var before: int = audio.cue_log_total
	var over := Floors.spoke(1) * Floors.RING
	await _roll_over(over, Vector3.UP.cross(over.normalized()) * 18.0)
	var told: int = audio.cues_since(before).filter(func(cue): return cue[1] == "clank").size()
	t.check("a roll over a cracked leaf of the first floor is not met with silence", told == 1 and f.leaves[1] == Floors.CRACK, "%d knocks" % told)


func _roll_over(leaf: Vector3, travel: Vector3) -> void:
	var from: Vector3 = boss.arena_center() + leaf - travel.normalized() * 7.0
	from.y = boss.ground_height_at(from) + 1.0
	ball.reset_to(from, travel)
	await _ticks(roundi(14.0 / travel.length() * Engine.physics_ticks_per_second))


func _help() -> void:
	var g := Floors.new()
	var seconds := 0.0
	var tick := 1.0 / Engine.physics_ticks_per_second
	while not g.guided and seconds < 30.0:
		g.tick(tick, Floors.spoke(1) * 9.0)
		seconds += tick
	t.check("whoever has struck nothing is shown a leaf after ten seconds", seconds < 11.5, "%.1f s" % seconds)


# Only its own head counts: any other mark at the edge would be a second answer.
# --plant-deaf-arrow lets the arrow miss where the machine says it is.
func _arrows() -> int:
	var size: Vector2 = root.get_visible_rect().size
	var told = game.ctx.boss
	if T.plant_active("--plant-deaf-arrow"):
		game.ctx.boss = null
	var marks: Array = game.hud.edge_markers.markers(size).filter(func(mark): return mark.has("dir") and mark.get("head", "") != "blow")
	game.ctx.boss = told
	return marks.size() if marks.all(func(mark): return mark.get("head", "") == "waking") else 99


func _found() -> void:
	for phase in [1, 2, 3]:
		await _fresh(phase)
		ball.reset_to(boss.arena_center() + Vector3.UP * (f.floor_height(phase) + 1.0) + Vector3.BACK * 24.0, Vector3.ZERO)
		await _ticks(120)
		var to: Vector3 = (boss.whereabouts() - ball.shown_position()) * Vector3(1, 0, 1)
		game.ctx.camera.snap(to.normalized())
		await _ticks(30)
		var ahead := _arrows()
		to = (boss.whereabouts() - ball.shown_position()) * Vector3(1, 0, 1)
		game.ctx.camera.snap(-to.normalized())
		await _ticks(2)
		t.check("floor %d: no arrow while it is in the picture, one when it is behind" % phase, ahead == 0 and _arrows() == 1, "%d and %d" % [ahead, _arrows()])
	# Turned slowly past it and trembling: the arrow comes once and stays.
	var changes := 0
	var last := _arrows()
	var mark: int = game.presentation.audio.cue_log_total
	boss.set_physics_process(false)
	for i in 360:
		game.ctx.camera.yaw += TAU / 360.0 + 0.006 * sin(i * 2.0)
		await physics_frame
		var now := _arrows()
		changes += int(now != last)
		last = now
	boss.set_physics_process(true)
	t.check("a full turn of the head switches the arrow twice, no flicker", changes == 2, "%d changes" % changes)
	mark = game.presentation.audio.cue_log_total
	await _ticks(4 * Engine.physics_ticks_per_second)
	var heard: int = game.presentation.audio.cues_since(mark).filter(func(cue): return cue[1] == "seal_ratchet").size()
	t.check("the machine is heard about every two seconds", heard >= 2, "%d in 4 s" % heard)
