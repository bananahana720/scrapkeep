extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Motion := preload("res://src/presentation/enemy_motion.gd")
const Clips := preload("res://src/presentation/enemy_clips.gd")
const Prefs := preload("res://src/core/motion_prefs.gd")
const Rig := preload("res://src/combat/creature_rig.gd")
const Pod := preload("res://src/combat/splitter_pod.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Dig := preload("res://src/combat/roster_dig.gd")
const Highdraft := preload("res://src/combat/roster_highdraft.gd")
const Specials := preload("res://src/combat/roster_specials.gd")
const Elite := preload("res://src/combat/elite_affixes.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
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
	for rows in [Dig.FITTINGS, Highdraft.FITTINGS, Specials.FITTINGS]:
		for kind in rows:
			var fitting: Dictionary = rows[kind]
			var unit = game.combat.spawn_enemy(kind, at)
			# A kind with a machine body of its own wears no fitting over it. A burrower starts out of sight.
			if unit.machine != null:
				var skin: MeshInstance3D = unit.machine.skin
				if plant:
					skin.mesh = null
				checks.check(kind + " stands in its machine body", skin.visible != (unit.get("hidden") == true) and skin.mesh != null and skin.mesh.get_aabb().has_volume()
					and unit.find_child(fitting.get("style", "HatchScutes"), true, false) == null)
				unit.free()
				continue
			var parts := unit.find_children(fitting.get("style", "HatchScutes"), "MultiMeshInstance3D", true, false) as Array
			if plant and not parts.is_empty():
				parts[0].multimesh.instance_count = 0
			checks.check(kind + " carries a shaped fitting", parts.size() == 1 and parts[0].multimesh.instance_count >= 2 and parts[0].multimesh.mesh.get_aabb().has_volume())
			unit.free()
	for hz in [60, 90, 120]:
		_stride(hz)
		_landing(hz)
		for fitting in [Highdraft.FITTINGS.kite_drone, Dig.FITTINGS.lamp_swarm, Specials.FITTINGS.winch_drone]:
			_flight(hz, fitting)
	# The turning bit and the crew that rises out of the floor belong to the bodies behind the "machines off" switch.
	MachineBody.enabled = false
	await _bore()
	await _burst()
	MachineBody.enabled = true
	await _bite()
	await _burst()
	await _split()
	_crown()
	var original_hz := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _fuse(ball)
	Engine.physics_ticks_per_second = original_hz
	Motion.headless_idle = old_idle
	Motion.motion_scale = old_scale
	Prefs.reduced_motion = old_reduced
	game.free()
	quit(checks.verdict())


func _stride(hz: int) -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var rig := Rig.new(parent, Dig.FITTINGS.drill_crew, parent, 1.1)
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


func _landing(hz: int) -> void:
	var step := 1.0 / hz
	var motion := 0.0 if plant else 1.0
	var lead := Pod.pounce_pose(1.0, -1.0, motion)
	var land := Pod.pounce_pose(0.0, roundi(0.08 * hz) * step, motion)
	var spring := Pod.pounce_pose(0.0, roundi(0.23 * hz) * step, motion)
	checks.check("%d Hz pod leads with its face" % hz, lead.basis.z.y < -0.5 and lead.origin.z > 0.2)
	checks.check("%d Hz landing widens and lowers the pod" % hz, land.basis.x.length() > 1.2 and land.basis.y.length() < 0.7 and land.origin.y < -0.25)
	checks.check("%d Hz rebound reverses the pitch" % hz, spring.basis.z.y > 0.18 and spring.basis.y.length() > 1.14)
	checks.check("%d Hz pod settles" % hz, Pod.pounce_pose(0.0, 0.08 if plant else 0.4, 1.0).is_equal_approx(Transform3D.IDENTITY))
	checks.check("%d Hz calm pod stays level" % hz, Pod.pounce_pose(1.0, 0.08, 1.0 - motion).is_equal_approx(Transform3D.IDENTITY))
	var rest := Transform3D.IDENTITY
	var brace := Pod.slam_pose(rest, roundi(0.8 * hz) * step, motion)
	var impact := Pod.slam_pose(rest, hz * step, motion)
	var hold := Pod.slam_pose(rest, roundi(1.21 * hz) * step, motion)
	var haul := Pod.slam_pose(rest, roundi(1.46 * hz) * step, motion)
	var chin := Vector3(0.0, -0.15, 1.0)
	checks.check("%d Hz pod draws its chin up and back" % hz, (brace * chin).y > 0.35 and brace.origin.z < -0.2)
	checks.check("%d Hz chin reaches floor at blast" % hz, absf((impact * chin).y + Pod.BODY_HALF) < 0.06 and impact.origin.z > 0.3)
	checks.check("%d Hz chin stays down before hauling up" % hz, hold.is_equal_approx(impact) and (haul * chin).y > (hold * chin).y + 0.2 and (haul * chin).y < -0.32)
	checks.check("%d Hz calm strike preserves the authored pose" % hz, Pod.slam_pose(brace, 1.0, 1.0 - motion).is_equal_approx(brace))


func _flight(hz: int, fitting: Dictionary) -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var rig := Rig.new(parent, fitting, parent, 1.1)
	var wings = parent.get_node(fitting.style)
	var rest: Transform3D = wings.pose(0)
	var label := "%d Hz %s " % [hz, fitting.style]
	var step := 1.0 / hz
	var motion := 0.0 if plant else 1.0
	for tick in roundi(hz * 0.3):
		rig.step(step, Vector3.RIGHT * 5.0 * step, 0.0, -1.0, motion)
	checks.check(label + "banks into travel", wings.has_node("FlightYoke") and wings.basis.x.y < -0.12)
	checks.check(label + "staggers wingbeats", absf(wings.pose(0).basis.x.y - wings.pose(1).basis.x.y) > 0.09)
	for tick in roundi(hz * 0.3):
		rig.step(step, Vector3.ZERO, 1.0, -1.0, motion)
	checks.check(label + "leads the dive with swept wings", wings.basis.z.y < -0.45 and wings.pose(0).basis.x.z < -0.35 and wings.pose(1).basis.x.z < -0.35)
	if not plant:
		rig.reset()
	checks.check(label + "reset clears flight", wings.transform.is_equal_approx(Transform3D.IDENTITY) and wings.pose(0).is_equal_approx(rest))
	rig.step(step, Vector3.DOWN * 9.0 * step, 0.0, -1.0, 1.0 - motion)
	checks.check(label + "calm suppresses banking and diving", wings.transform.is_equal_approx(Transform3D.IDENTITY) and wings.pose(0).is_equal_approx(rest))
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
	# It wants a slow ball on the floor.
	game.player.reset_to(game.ctx.terrain.drop_point(at.x - 8.0, at.z, 1.05))
	for frame in 10:
		await physics_frame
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
	for tick in roundi(2.4 * Engine.physics_ticks_per_second):
		await physics_frame
	if plant:
		rear.rotation.x = 1.2
	checks.check("a bite on nothing opens again after it was stuck", absf(front.rotation.x) < 0.2 and absf(rear.rotation.x) < 0.2)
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
		body.visible = false
	checks.check("burrower emerges from below", body.visible and (unit.machine != null or body.position.y < -0.5))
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
	var old_clips := Clips.headless
	Clips.headless = not plant
	var pod = game.combat.spawn_enemy("splitter_pod", game.ctx.terrain.drop_point(ball.x + 2.5, ball.z, 1.2))
	var spring := pod.find_child("SplitterPieceRig", true, false) as Node3D
	var mask := pod.find_child("FuseMask", true, false) as Node3D
	var shoulders = pod.find_child("FuseShoulders", true, false)
	var plungers = pod.find_child("FusePlungers", true, false)
	var eyes = pod.find_child("PodEyes", true, false)
	var rings = pod.find_child("PodRings", true, false)
	var open_eye: Transform3D = eyes.pose(0)
	var label := "%d Hz pod " % Engine.physics_ticks_per_second
	var socket: Transform3D = shoulders.pose(0)
	var idle: Transform3D = plungers.pose(0)
	if not plant:
		pod.flash()
	await physics_frame
	Clips.headless = old_clips
	var driver = pod.find_child("EnemyClips", true, false)
	checks.check("skinned pod seats the authored clips", driver != null and not driver.is_procedural())
	checks.check("pod pulls visor and shoulders back on hit", mask.position.z < -0.1 and shoulders.pose(0).origin.z < socket.origin.z - 0.1)
	var tucked := false
	var recovered := false
	pod.prime_attack()
	for tick in 4 * Engine.physics_ticks_per_second:
		game.player.reset_to(ball)
		await physics_frame
		if plant:
			spring.transform = Transform3D.IDENTITY
		if spring.scale.y < 0.7 and mask.rotation.x < -0.08:
			tucked = true
		if tucked and spring.scale.y > 1.14 and mask.rotation.x > 0.08:
			recovered = true
		if pod.fuse_progress() >= 0.8:
			break
	checks.check("pod head counters the landing and rebound", recovered)
	_ink(pod.telegraph())
	var harness := pod.find_child("FuseHarness", true, false) as Node3D
	var body := pod.find_child("PodBody", true, false) as Node3D
	if plant:
		harness.position.y += 1.0
		shoulders.place(0, socket)
		plungers.place(0, idle)
	checks.check("fuse follows the wound body", pod.fuse_progress() >= 0.8 and harness.transform.is_equal_approx(body.transform * spring.transform), "burn %.2f" % pod.fuse_progress())
	checks.check("shoulder hinges spread on brace", shoulders.pose(0).origin.x > socket.origin.x + 0.15 and shoulders.pose(0).basis.x.y > 0.3)
	checks.check("twin plungers extend in opposite directions", plungers.pose(0).basis.y.x > 0.9 and plungers.pose(1).basis.y.x < -0.9)
	var tip := Vector3.UP * 1.02
	var raised: Vector3 = harness.transform * plungers.pose(0) * tip
	checks.check(label + "raises both wings and hammer heads", raised.y > 2.0 and shoulders.pose(0).origin.y > 0.45 and shoulders.pose(1).origin.y > 0.45)
	if T.plant_active("--plant-pod-eyes"):
		eyes.place(0, open_eye)
	var glow: Color = eyes.get_instance_shader_parameter(&"inst_emit_color")
	checks.check(label + "narrows amber eyes under opposing brows", eyes.pose(0).basis.y.length() < 0.65 and eyes.pose(0).basis.x.y > 0.35 and eyes.pose(1).basis.x.y < -0.35 and glow.r > glow.b)
	for index in 2:
		var collar: Vector3 = plungers.pose(index) * (Vector3.UP * 0.65)
		checks.check(label + "seats collar %d on shaft" % index, rings.pose(index + 4).origin.is_equal_approx(collar))
	for tick in Engine.physics_ticks_per_second:
		await physics_frame
		if pod.spent:
			break
	if plant:
		plungers.place(0, idle)
	var chin := Vector3(0.0, -0.15, 1.0)
	checks.check("plungers bottom out at detonation", pod.blasts == 1 and plungers.pose(0).basis.y.length() < 0.4)
	for index in 2:
		var contact: Vector3 = harness.transform * plungers.pose(index) * tip
		checks.check(label + "drives tip %d to the floor" % index, absf(contact.y + Pod.BODY_HALF) < 0.08)
	for tick in roundi(0.6 * Engine.physics_ticks_per_second):
		await physics_frame
		if plant:
			harness.position.y += 1.0
		if tick == roundi(0.16 * Engine.physics_ticks_per_second):
			if T.plant_active("--plant-pod-spring"):
				plungers.place(0, idle)
			var rebound: Vector3 = harness.transform * plungers.pose(0) * tip
			checks.check(label + "springs back above the planted chin", rebound.y > 0.7 and shoulders.pose(0).origin.y > 0.25)
			checks.check("spent pod holds its chin on the ground", absf((harness.transform * chin).y + Pod.BODY_HALF) < 0.06)
	checks.check("spent pod lifts before crumbling", absf((harness.transform * chin).y) < 0.32)
	pod.free()


# The pod's warning is light on the floor (ground_light.gd); these are the numbers it is drawn with.
func _ink(ring: Node3D) -> void:
	var light: GeometryInstance3D = ring.light()
	if plant:
		light.set_instance_shader_parameter("fill", Vector4(1.0, GroundLight.AREA, 0.0, 0.2))
	var extent: Vector4 = light.get_instance_shader_parameter("extent")
	var fill: Vector4 = light.get_instance_shader_parameter("fill")
	checks.check("warning lights the floor out to its blast", light.visible and is_equal_approx(extent.y, Pod.BLAST_RADIUS), str(extent))
	# A headless run compiles no shader, so the paint's alphas are read from its source.
	var source := FileAccess.get_file_as_string("res://assets/shaders/ground_paint.gdshaderinc")
	var paint := func(name: String) -> float:
		var found := RegEx.create_from_string("uniform float " + name + " = ([0-9.]+);").search(source)
		return found.get_string(1).to_float() if found != null else -1.0
	var wash: float = paint.call("wash_alpha")
	var gap: float = paint.call("gap_alpha")
	var wait: float = paint.call("danger_wait_alpha")
	checks.check("warning leaves the floor visible until it strikes", fill.x < 1.0 and wash > 0.0 and wash < 0.22 and gap < 0.11 and wait > 0.0 and wait < 0.5,
		"filled %.2f, wash %.3f, between the bars %.3f, dark %.2f" % [fill.x, wash, gap, wait])
	var edge: float = paint.call("edge_alpha")
	checks.check("warning keeps a bright contact edge, at a crew strike's lesser strength",
		edge > 0.7 and is_equal_approx(fill.w, Pod.STRIKE_LIGHT), "edge %.2f at strength %.2f" % [edge, fill.w])


func _crown() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var rig := Elite.attach_affix_rig(parent, "stamp")
	var crown := rig.get_node("AffixCrown") as Node3D
	Elite.step_affix_rig(rig, 0.1, 1.0, false)
	checks.check("bolted stamp attachment stays upright on warning", is_zero_approx(crown.rotation.x) and is_zero_approx(crown.rotation.y))
	Elite.step_affix_rig(rig, 0.1, 1.0, true)
	checks.check("calm bolted attachment stays upright", is_zero_approx(crown.rotation.x))
	var auger := Elite.attach_affix_rig(parent, "burrow_ambush")
	var auger_crown := auger.get_node("AffixCrown") as Node3D
	Elite.step_affix_rig(auger, 0.1, 1.0, plant)
	checks.check("auger turns when active", absf(auger_crown.rotation.y) > 0.05)
	var held := auger_crown.rotation.y
	Elite.step_affix_rig(auger, 0.1, 1.0, not plant)
	checks.check("calm auger stops turning", is_equal_approx(auger_crown.rotation.y, held))
	parent.free()
