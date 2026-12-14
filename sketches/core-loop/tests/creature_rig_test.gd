extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Motion := preload("res://src/presentation/enemy_motion.gd")
const Prefs := preload("res://src/core/motion_prefs.gd")
const Rig := preload("res://src/combat/creature_rig.gd")
const Dig := preload("res://src/combat/roster_dig.gd")
const Highdraft := preload("res://src/combat/roster_highdraft.gd")
const Specials := preload("res://src/combat/roster_specials.gd")
const Elite := preload("res://src/combat/elite_affixes.gd")
const T := preload("res://tests/support/t.gd")

var checks := T.new("creature_rig_test")
var plant := T.plant_active("--plant-creatures")
var game
var at: Vector3


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 7
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for frame in 3:
		await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	var ball: Vector3 = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	game.player.reset_to(ball)
	at = game.ctx.terrain.drop_point(ball.x + 8.0, ball.z, 1.2)
	var old_idle := Motion.headless_idle
	var old_scale := Motion.motion_scale
	var old_reduced := Prefs.reduced_motion
	Motion.headless_idle = true
	Motion.motion_scale = 1.0
	Prefs.reduced_motion = false
	for rows in [Dig.ROWS, Highdraft.ROWS, Specials.ROWS, Specials.FITTINGS]:
		for kind in rows:
			var fitting: Dictionary = rows[kind].get("fitting", rows[kind])
			var unit = game.combat.spawn_enemy(kind, at)
			var parts := unit.find_children(fitting.get("style", "HatchScutes"), "MultiMeshInstance3D", true, false) as Array
			if plant and not parts.is_empty():
				parts[0].multimesh.instance_count = 0
			checks.check(kind + " carries a shaped fitting", parts.size() == 1 and parts[0].multimesh.instance_count >= 2 and parts[0].multimesh.mesh.get_aabb().has_volume())
			unit.free()
	for hz in [60, 90, 120]:
		_stride(hz)
	await _bore()
	await _bite()
	await _fuse(ball)
	await _burst()
	await _split()
	_crown()
	Motion.headless_idle = old_idle
	Motion.motion_scale = old_scale
	Prefs.reduced_motion = old_reduced
	game.free()
	quit(checks.verdict())


func _stride(hz: int) -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var rig := Rig.new(parent, Dig.ROWS.drill_crew.fitting, parent, 1.1)
	var boots = parent.get_node("Treads")
	var ears = parent.get_node("BorerEars")
	var rest: Transform3D = ears.pose(0)
	var step := 1.0 / hz
	var travel := Vector3.BACK * step
	var planted := Vector3.ZERO
	for tick in roundi(hz * 0.3):
		parent.position += travel
		rig.step(step, Vector3.ZERO if plant else travel, 0.0, -1.0, 1.0)
		if tick + 1 == roundi(hz * 0.2):
			planted = parent.global_transform * boots.pose(0).origin
	checks.check("%d Hz stance foot stays planted" % hz, planted.is_equal_approx(parent.global_transform * boots.pose(0).origin))
	checks.check("%d Hz swing foot clears ground" % hz, boots.pose(1).origin.y > -1.02)
	rig.step(step, Vector3.ZERO, 0.0 if plant else 1.0, -1.0, 1.0)
	checks.check("%d Hz ears fold on charge" % hz, ears.pose(0).basis.x.y < -0.65)
	rig.step(step, Vector3.ZERO, 0.0, -1.0 if plant else 0.14, 1.0)
	checks.check("%d Hz ears rebound on release" % hz, ears.pose(0).basis.x.y > 0.28)
	if not plant:
		rig.reset()
	checks.check("%d Hz reset restores stance" % hz, ears.pose(0).is_equal_approx(rest) and boots.pose(0).origin.is_equal_approx(Vector3(0.57, -1.1, 0.0)))
	rig.step(step, travel, 0.0, 0.08, 1.0 if plant else 0.0)
	checks.check("%d Hz reduced motion suppresses idle and kick" % hz, ears.pose(0).is_equal_approx(rest))
	parent.free()


func _warn(kind: String, attack: String):
	var unit = game.combat.spawn_enemy(kind, at)
	unit.next_attack = attack
	unit.prime_attack()
	for tick in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		if unit.windup_run() > 0.92:
			break
	var descriptor: Dictionary = unit.telegraph().descriptor() if unit.telegraph() != null else {}
	if plant:
		descriptor.erase("ground_strike")
	checks.check(kind + " keeps the strike flush", descriptor.get("ground_strike", false))
	return unit


func _bore() -> void:
	var unit = await _warn("drill_crew", "bore")
	var bit := unit.find_child("DrillBit", true, false) as Node3D
	var teeth: Node3D
	for row in unit.find_children("Cutters", "MultiMeshInstance3D", true, false):
		if row.top_level:
			teeth = row
	var before := bit.basis
	await physics_frame
	if plant:
		bit.basis = before
		teeth.position.x += 1.0
	checks.check("auger turns under load", not before.is_equal_approx(bit.basis))
	checks.check("bore cutters rise at the target", teeth != null and teeth.visible and unit.telegraph() != null and teeth.global_position.distance_to(unit.telegraph().center) < 0.2)
	unit.stagger()
	if plant:
		teeth.visible = true
	checks.check("bore clears on interrupt", teeth != null and not teeth.visible)
	unit.free()


func _bite() -> void:
	var unit = await _warn("pit_jaw", "bite")
	var pivot := unit.find_child("PitJawPivot", true, false) as Node3D
	var front := pivot.get_node("PitJawA") as Node3D
	var rear := pivot.get_node("PitJawB") as Node3D
	if plant:
		front.get_node("Cutters").multimesh.instance_count = 0
	checks.check("deployed lips carry both rows of teeth", pivot.top_level and front.get_node("Cutters").multimesh.instance_count == 7 and rear.get_node("Cutters").multimesh.instance_count == 7)
	game.player.reset_to(at)
	for tick in roundi(0.19 * Engine.physics_ticks_per_second):
		await physics_frame
	if plant:
		front.rotation.x = 0.0
	checks.check("opposed lips bite shut", front.rotation.x < -1.2 and rear.rotation.x > 1.2)
	for tick in roundi(0.4 * Engine.physics_ticks_per_second):
		await physics_frame
	if plant:
		rear.rotation.x = 1.2
	checks.check("missed bite springs open", is_zero_approx(front.rotation.x) and is_zero_approx(rear.rotation.x))
	unit.stagger()
	unit.free()


func _burst() -> void:
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	game.player.reset_to(game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	var unit = await _warn("burrower", "burst")
	var claws := unit.find_child("BreachClaws", true, false) as Node3D
	var body := unit.find_child("BurrowBody", true, false) as Node3D
	if plant:
		claws.position.x += 1.0
	var aim: Vector3 = unit.telegraph().center if unit.telegraph() != null else at
	aim.y = game.ctx.terrain.height(aim.x, aim.z)
	checks.check("only claws breach the target before burst", not body.visible and claws.visible and claws.global_position.distance_to(aim) < 0.2)
	for tick in Engine.physics_ticks_per_second:
		await physics_frame
		if unit.bursts > 0:
			break
	if plant:
		body.position.y = 0.0
	checks.check("burrower emerges from below", body.visible and body.position.y < -0.5)
	for tick in ceili(0.4 * Engine.physics_ticks_per_second):
		await physics_frame
	if plant:
		claws.visible = true
	checks.check("breach recovers without drifting", not claws.visible and body.position.is_zero_approx() and body.scale.is_equal_approx(Vector3.ONE))
	unit.stagger()
	unit.free()


func _split() -> void:
	var unit = game.combat.spawn_enemy("splitter", at)
	var shells = unit.find_child("HatchScutes", true, false)
	var rest: Transform3D = shells.pose(0)
	var peak := rest.origin.y
	for tick in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if plant:
			shells.place(0, rest)
		if unit.buds > 0:
			break
		peak = maxf(peak, shells.pose(0).origin.y)
	checks.check("split shells fan up before budding", peak > rest.origin.y + 0.25)
	await physics_frame
	if plant:
		shells.place(0, rest)
	checks.check("released shell kicks back", shells.pose(0).basis.z.y > rest.basis.z.y + 0.35)
	for child in unit.pods():
		child.free()
	unit.free()


func _fuse(ball: Vector3) -> void:
	game.player.reset_to(ball)
	var pod = game.combat.spawn_enemy("splitter_pod", game.ctx.terrain.drop_point(ball.x + 2.5, ball.z, 1.2))
	pod.prime_attack()
	for tick in 4 * Engine.physics_ticks_per_second:
		game.player.reset_to(ball)
		await physics_frame
		if pod.fuse_progress() >= 0.8:
			break
	var harness := pod.find_child("FuseHarness", true, false) as Node3D
	var body := pod.find_child("PodBody", true, false) as Node3D
	if plant:
		harness.position.y += 1.0
	checks.check("fuse follows the wound body", pod.fuse_progress() >= 0.8 and harness.transform.is_equal_approx(body.transform) and harness.has_node("FuseCollar"), "burn %.2f" % pod.fuse_progress())
	pod.free()


func _crown() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var rig := Elite.attach_affix_rig(parent, "stamp")
	var crown := rig.get_node("AffixCrown") as Node3D
	Elite.step_affix_rig(rig, 0.1, 1.0, plant)
	checks.check("elite crown tips on warning", crown.rotation.x < -0.25)
	Elite.step_affix_rig(rig, 0.1, 1.0, not plant)
	checks.check("calm crown stays upright", is_zero_approx(crown.rotation.x))
	parent.free()
