extends SceneTree

# smoke: timeout=480s fixed-fps=15

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# Red means danger. For every attack of the Waking: whoever stands in the mark when it falls loses
# health on that very tick, whoever rolls in while it is still lit does too, whoever stands beside
# it does not, and each mark hits once. The broom reaches no further than its strip, out and in. No mark outlives the blow it stands for.
# PLANT --plant-close-blows -> [no blow falls so soon after another that it could not hurt]: short warnings, no pause
# --plant-deaf lets every strip of the broom sound from the middle of the hall.
# --plant-solid gives the broom and the carts paint that never opens before the ball.
# --plant-refused spends the player's big-hit slot on every tick, so no blow can land.
#
# Evidence limit: the ball is held in place, armour off. What the eye makes of a mark is for the film.

const ATTACKS := [["bite", 1], ["row of teeth", 2], ["slab", 2], ["slab on the ramp", 4]]

var t
var game
var boss
var ball
var f: Floors
var ticks := 0
var hits: Array = []


func _suite_name() -> String:
	return "waking_marks_hit_test"


func _initialize() -> void:
	t = T.new(_suite_name())
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	await _boot()
	game.run.armor_mode = false
	game.events.player_hit.connect(func(_amount: float, source: String): hits.append([source, ticks]))
	for attack: Array in ATTACKS:
		await _stand(attack)
		await _roll_in_late(attack)
		await _stand_beside(attack)
	await _broom()
	await _broom_ends()
	await _broom_heard_and_seen_past()
	await _floor_goes_first()
	_far_apart()
	t.check("every check was reached", t.checks == 34, "%d of 34" % t.checks)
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
	hits.clear()


# Holds the ball there for one tick.
func _hold(at: Vector3) -> void:
	at.y = boss.ground_height_at(at) + 1.0
	ball.reset_to(at, Vector3.ZERO)
	if T.plant_active("--plant-refused"):
		game.run.claim_big_hit()
	await physics_frame
	ticks += 1


# Waits, on a safe spot, until the attack is marked. The mark, or null.
func _marked(attack: Array) -> Node3D:
	await _fresh(attack[1])
	var wait: Vector3 = boss.arena_center() + Vector3.RIGHT * 14.0
	if attack[1] == 4:
		wait = boss.arena_center() + f.ramp_at(1.3)
		f.riding = true
	for i in 20 * Engine.physics_ticks_per_second:
		if attack[0] == "slab":
			f.slab_due = true
			f.next_attack = f.age + 60.0
		await _hold(wait)
		if boss.blow() != null:
			hits.clear()
			return boss.blow()
	return null


func _middle(mark) -> Vector3:
	return mark.centre + (mark.heading * mark.length * 0.5 if mark.shape == mark.Shape.LANE else Vector3.ZERO)


# As close as a ball can lie without touching the red: 0.2 m between them.
func _beside(mark) -> Vector3:
	var far: float = (mark.half_width if mark.shape == mark.Shape.LANE else mark.r_out) + Tuning.RADIUS + 0.2
	return _middle(mark) + (mark.side() if mark.shape == mark.Shape.LANE else Vector3(mark.centre - boss.arena_center()).slide(Vector3.UP).normalized() * -1.0) * far


func _stand(attack: Array) -> void:
	var mark = await _marked(attack)
	if not t.check("%s is marked" % attack[0], mark != null):
		return
	var at := _middle(mark)
	var from := ticks
	var lit := -1
	while is_instance_valid(mark) and not mark.is_done() and boss.blow() == mark:
		await _hold(at)
		if lit < 0 and is_instance_valid(mark) and mark.is_live():
			lit = ticks
	t.check("%s hits whoever stands in it, once, on the tick it lights" % attack[0],
		hits.size() == 1 and lit > 0 and absi(int(hits[0][1]) - lit) <= 1, "lit %d, hits %s" % [lit, hits])
	t.check("%s is marked for 0.9 s or more" % attack[0], lit - from >= 0.9 * Engine.physics_ticks_per_second - 1, "%d ticks" % (lit - from))


func _roll_in_late(attack: Array) -> void:
	var mark = await _marked(attack)
	if mark == null:
		return
	var at := _middle(mark)
	var beside := _beside(mark)
	while is_instance_valid(mark) and not mark.is_live() and boss.blow() == mark:
		await _hold(beside)
	var early := hits.size()
	while is_instance_valid(mark) and boss.blow() == mark:
		await _hold(at)
	t.check("%s still hits whoever comes in while it is lit" % attack[0], early == 0 and hits.size() == 1, "before %d, hits %s" % [early, hits])


func _stand_beside(attack: Array) -> void:
	var mark = await _marked(attack)
	if mark == null:
		return
	var at := _beside(mark)
	while is_instance_valid(mark) and boss.blow() == mark:
		await _hold(at)
	t.check("%s spares whoever stands beside it" % attack[0], hits.is_empty(), str(hits))


# The broom has a strip for each leaf. Whoever is in it when the arm comes is hit there. The strips
# lie flat, so a rolling ball is over them, not in them: ask for the angle.
func _broom() -> void:
	for turn in [0.0, 0.5, 0.97]:
		await _fresh(3)
		var at: Vector3 = boss.arena_center() + Floors.spoke(1).rotated(Vector3.UP, turn * Floors.ARC) * 18.0
		var marked := -1
		var lit := false
		for i in 14 * Engine.physics_ticks_per_second:
			await _hold(at)
			var over: Array = boss.active_hazards().filter(func(mark): return _covers(mark, at))
			if marked < 0 and not over.is_empty():
				marked = ticks
			lit = over.any(func(mark): return mark.is_live())
			if not hits.is_empty():
				break
		t.check("the broom hits whoever stands %.2f into its strip, while a strip there is lit" % turn,
			hits.size() == 1 and hits[0][0] == "waking_broom" and lit, "%s, lit %s" % [hits, lit])
		t.check("and that place was marked for 0.9 s or more", marked > 0 and ticks - marked >= 0.9 * Engine.physics_ticks_per_second, "%d ticks" % (ticks - marked))


# A ball held still for a whole pass of the arm, its own edge 0.2 m inside of the red and 0.2 m outside.
func _broom_ends() -> void:
	for inside in [0.2, -0.2]:
		for out in [Floors.BROOM_OUT + Tuning.RADIUS - inside, Floors.BROOM_IN - Tuning.RADIUS + inside]:
			await _fresh(3)
			var at: Vector3 = boss.arena_center() + Floors.spoke(1).rotated(Vector3.UP, 0.5 * Floors.ARC) * out
			for i in roundi((Floors.BROOM_START + TAU / Floors.BROOM_RATE) * Engine.physics_ticks_per_second):
				await _hold(at)
				if not hits.is_empty():
					break
			t.check("a ball with its edge 0.2 m %s the strip, %.1f m out, is %s" % ["inside of" if inside > 0.0 else "beside", out, "hit" if inside > 0.0 else "not hit"],
				hits.is_empty() == (inside < 0.0), str(hits))


# Whoever looks elsewhere hears the side the broom comes from. It may stop right before the eye,
# and a cart may lie there: both open up to the ball.
func _broom_heard_and_seen_past() -> void:
	await _fresh(3)
	var strips := {}
	var wrong := 0
	for i in 8 * Engine.physics_ticks_per_second:
		await _hold(boss.arena_center() + Vector3.RIGHT * 28.5)
		for mark in boss.active_hazards():
			if strips.has(mark):
				continue
			strips[mark] = true
			if T.plant_active("--plant-deaf"):
				mark.heard_at = Vector3.INF
			var from: Vector3 = mark.threat_at()
			var away := Vector2(from.x - mark.centre.x, from.z - mark.centre.z).length()
			wrong += int(away < mark.r_in or away > mark.r_out or not _covers(mark, from))
	t.check("every strip of the broom sounds from where it lies", strips.size() >= 3 and wrong == 0, "%d of %d elsewhere" % [wrong, strips.size()])
	var solid := []
	var paints := 0
	for part in ["Broom", "Cart_0", "Cart_1", "Cart_2", "Cart_3", "Cart_4", "Cart_5"]:
		for view: MeshInstance3D in boss.find_child(part, true, false).find_children("*", "MeshInstance3D", true, false):
			for i in view.mesh.get_surface_count():
				if T.plant_active("--plant-solid"):
					view.set_surface_override_material(i, StandardMaterial3D.new())
				var paint := view.get_active_material(i) as ShaderMaterial
				paints += 1
				if paint == null or not paint.shader.code.contains("chase_cut"):
					solid.append(view.name)
	t.check("the broom and the carts open before the ball", paints > 6 and solid.is_empty(), "%d paints, solid %s" % [paints, solid])


func _covers(mark, at: Vector3) -> bool:
	var slack: float = (Floors.BROOM_HALF + 0.2) / 18.0
	var into: float = mark.sweep_offset(at)
	return into >= -slack and into <= absf(mark.a_to - mark.a_from) + slack


# The floor breaks under a blow that is already marked. The mark goes with the floor.
func _floor_goes_first() -> void:
	await _fresh(2)
	for i in Floors.LEAVES:
		f.leaves[i] = Floors.TORN
		f.repairs.append(i)
	f.patch_time = 60.0
	for i in 12 * Engine.physics_ticks_per_second:
		await _hold(boss.arena_center() + Vector3.RIGHT * 14.0)
		if boss.blow() != null:
			break
	var marked: bool = boss.blow() != null
	hits.clear()
	var at: Vector3 = boss.arena_center() + f.target(0)
	at.y = boss.ground_height_at(at)
	game.events.slammed.emit(at, 1.0, 1.0)
	await physics_frame
	await physics_frame
	t.check("a floor that breaks takes the marked blow with it", marked and f.opening == 0 and boss.blow() == null and hits.is_empty(),
		"marked %s, opening %d, mark left %s, hits %s" % [marked, f.opening, boss.blow() != null, hits])


# The game takes one big hit in a while. No two blows may lie closer, or the second is red and harmless.
func _far_apart() -> void:
	var least := INF
	var falls := 0
	var tick := 1.0 / Engine.physics_ticks_per_second
	for less in [0.0, Floors.SPARE]:
		for deck in [1, 2, 4]:
			var g := Floors.new()
			if deck > 1:
				g.descend(deck - 1)
			for kind in g.warns:
				g.warns[kind] -= less
			g.chain = 2
			var last := -INF
			for i in 40 * Engine.physics_ticks_per_second:
				g.slab_due = deck == 2
				if deck == 4:
					g.riding = true
					g.ride_angle = Floors.RAMP_ARC
				if T.plant_active("--plant-close-blows"):
					g.landed = -INF
					g.next_attack = g.age
					for kind: String in g.warns:
						g.warns[kind] = 0.3
				if g.tick(tick, Vector3.RIGHT * 14.0) in ["bite", "fall"]:
					least = minf(least, g.age - last)
					last = g.age
					falls += 1
	t.check("no blow falls so soon after another that it could not hurt", falls > 20 and least > DamageRule.BIG_HIT_GAP_S + 0.14, "%.2f s at the least, %d blows" % [least, falls])
