# smoke: timeout=600s
# PLANT --plant-late-answer -> [the first sound comes within a second of the last blow], [the first light comes within a second of the last blow], [the machine gives way within a second of the last blow]
# PLANT --plant-still-fights -> [nothing in the hall looks like a target after the win]
# PLANT --plant-behind -> [the machine is seen picking up its bolt whenever a free place is in the picture]
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Finale := preload("res://src/boss/waking_finale.gd")
const Stage := preload("res://src/boss/waking_stage.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const T := preload("res://tests/support/t.gd")

# The quiet scene after the win as the player's own camera sees it, with nobody at the controls: the ball
# leaves the last bolt to six sides, and rolls along the bank from six places. The machine moves aside to
# free ground, clear of the bank all round, and does not move from there. The bolts hop when some of them
# are in the picture, or a second later. The view is never turned.
# --plant-behind puts it behind the view. --plant-old-place puts it where it used to stand: beyond the ball along the view, wall or no wall.
#
# Evidence limit: points on the screen, headless. Whether something stands before them is for the film.

const LEVEL := 0.6

var t := T.new("waking_ending_test")
var game
var boss
var waited_out := {"pick": 0, "knock": 0}
var seen_at := {"pick": 0, "knock": 0}
# Rides in which any free place would have shown the machine picking up its bolt.
var could_be_seen := 0
# Those of them in which it was not seen.
var unseen: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await _answers()
	for side in 6:
		await _roll_on(side, 26.0 if side % 2 == 0 else 14.0, false)
		await _roll_on(side, 24.0 if side % 2 == 1 else 12.0, true)
	# The ball rolls away over the whole hall and nobody turns the view after the machine. So some rides show it nowhere:
	# every place in the picture is one the ball rolls through. In all the others it has to be seen.
	t.check("the machine is seen picking up its bolt whenever a free place is in the picture", could_be_seen >= 3 and unseen.is_empty(),
		"%d could be, not seen in %s" % [could_be_seen, unseen])
	t.check("the hop of the bolts is seen, or comes after a second", seen_at.knock >= 8 and seen_at.knock + waited_out.knock == 12, "seen %d, waited out %d" % [seen_at.knock, waited_out.knock])
	t.check("every check was reached", t.checks == 55, "%d of 55" % t.checks)
	game.free()
	quit(t.verdict())


# What the hall says to the last blow, and what it still shows two seconds later. A slab is in the air when
# the blow falls: its mark must go with it.
func _answers() -> void:
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	boss.jump_to_phase(4)
	for i in 30:
		await physics_frame
	game.player.reset_to(boss.arena_center() + Vector3.UP * 1.2, Vector3.RIGHT * 12.0)
	var hits := [0]
	var hurt := func(_amount: float, _source: String): hits[0] += 1
	game.events.player_hit.connect(hurt)
	game.presentation.audio.reset_cue_log()
	var first := {"sound": INF, "light": INF, "gives": INF}
	var clock := 0.0
	var late := 1.2 if T.plant_active("--plant-late-answer") else 0.0
	while clock < 2.5:
		if boss.seating() == 0.0 and clock >= late:
			boss.floors.debris_left = 0.6
			boss.seat_bolt()
		if game.presentation.audio.cues_since(0).any(func(cue): return cue[1] == "slam_boom"):
			first.sound = minf(first.sound, clock)
		if boss.floor_light() > 0.0:
			first.light = minf(first.light, clock)
		if boss.machine_bows() > 0.12:
			first.gives = minf(first.gives, clock)
		await physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
	if T.plant_active("--plant-still-fights"):
		(boss.find_child("GoalRing", true, false) as Node3D).show()
	print("ANSWER after the last blow: sound %.2f s, light %.2f s, gives way %.2f s" % [first.sound, first.light, first.gives])
	t.check("the first sound comes within a second of the last blow", first.sound < 1.0, "%.2f s" % first.sound)
	t.check("the first light comes within a second of the last blow", first.light < 1.0, "%.2f s" % first.light)
	t.check("the machine gives way within a second of the last blow", first.gives < 1.0, "%.2f s" % first.gives)
	var marks: Vector2 = Vector2(boss.attack_motion().wind, boss.floor_warning_fraction())
	t.check("nothing in the hall looks like a target after the win", boss.active_hazards().is_empty() and marks == Vector2.ZERO and not boss.goal_lit() and not game.flow.boss_active,
		"marks %s, deck %s, goal %s, bar %s" % [boss.active_hazards().size(), marks, boss.goal_lit(), game.flow.boss_active])
	# The nuts that asked for a slam stand as high as they are wide. What is left lies flat and long.
	var left: Vector3 = (boss.find_child("LooseBolts", true, false) as MultiMeshInstance3D).multimesh.mesh.get_aabb().size
	t.check("what lies on the last floor has not the shape of a target, and nothing hurts after the win", left.z > 2.0 * maxf(left.x, left.y) and hits[0] == 0, "%s, %d hits" % [left, hits[0]])
	game.events.player_hit.disconnect(hurt)


func _roll_on(side: int, speed: float, along_bank: bool) -> void:
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	boss.jump_to_phase(4)
	for i in 30:
		await physics_frame
	var f: Floors = boss.floors
	var from := f.ramp_at(Floors.RAMP_ARC) + Vector3.UP
	var way := (from * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, TAU * side / 6.0)
	if along_bank:
		from = way * 31.0
		from.y = boss.ground_height_at(boss.arena_center() + from) - boss.arena_center().y + 1.0
		way = way.cross(Vector3.UP)
	game.player.reset_to(boss.arena_center() + from, way * speed)
	game.ctx.camera.snap(way)
	boss.seat_bolt()
	var eye := root.get_camera_3d()
	var yaw: float = game.ctx.camera.yaw
	var name := "side %d, %.0f m/s%s" % [side, speed, ", along the bank" if along_bank else ""]
	var passed := {}
	var clock := 0.0
	var stood := Vector3.INF
	var strayed := 0.0
	var held := 0.0
	var rock := 0.0
	var turned := 0.0
	var stirred := 0.0
	var hit_at: Vector3 = boss.machine_at()
	var middle: Vector3 = boss.arena_center()
	var ways: Array[Vector3] = []
	var eyes: Array[Transform3D] = []
	while boss.scene_running() and boss.seating() < Finale.KNOCK + 0.5 and clock < 25.0:
		var before: float = boss.seating()
		var ball: Vector3 = (game.player.shown_position() - middle) * Vector3(1, 0, 1)
		if T.plant_active("--plant-old-place"):
			boss.stage_at = ball + way * 20.0
		if T.plant_active("--plant-behind"):
			boss.stage_at = way * -Stage.FREE
		await physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
		turned = maxf(turned, absf(angle_difference(yaw, game.ctx.camera.yaw)))
		var now: float = boss.seating()
		if now == before and before < Finale.KNOCK:
			held += 1.0 / Engine.physics_ticks_per_second
		if now >= Finale.GO + Finale.GLIDE and now < Finale.PLACE:
			ways.append(ball)
			if now >= Finale.SPRING:
				eyes.append(Transform3D(Basis.IDENTITY, -middle) * eye.global_transform)
		if now >= Finale.SPRING and now < Finale.PLACE and not passed.has("pick") and _shown(eye, "pick"):
			passed["pick"] = true
			seen_at.pick += 1
		for beat: Array in [["knock", Finale.KNOCK]]:
			if before < beat[1] and now >= beat[1]:
				passed[beat[0]] = _shown(eye, beat[0])
				seen_at[beat[0]] += int(passed[beat[0]])
				waited_out[beat[0]] += int(not passed[beat[0]] and held >= Finale.HELD - 0.05)
		if now < Finale.GO:
			stirred = maxf(stirred, boss.machine_at().distance_to(hit_at))
		if now >= Finale.GO + Finale.GLIDE:
			var place: Vector3 = boss.machine_at()
			if not stood.is_finite():
				stood = place
				for i in 24:
					var out := place + Vector3.BACK.rotated(Vector3.UP, TAU * i / 24.0) * (Stage.BODY + Stage.CLEAR)
					rock = maxf(rock, boss.ground_height_at(out) - boss.ground_height_at(boss.arena_center()))
			strayed = maxf(strayed, Vector2(place.x - stood.x, place.z - stood.z).length())
	if _can_be_seen(ways, eyes, Stage.half_of(eye)):
		could_be_seen += 1
		if not passed.has("pick"):
			unseen.append(name)
	t.check("it stands clear of the bank: %s" % name, rock < LEVEL and stood.is_finite(), "the ground round it rises %.2f m" % rock)
	t.check("the blow finds it where it stood, and it does not stir: %s" % name, stirred < 0.05, "%.2f m" % stirred)
	t.check("once aside it stands still: %s" % name, strayed < 0.05, "%.2f m" % strayed)
	t.check("the view is left alone: %s" % name, turned < 0.02, "%.3f rad" % turned)
	print("RIDE %s: pick %s, knock %s after %.1f s, whole %.1f s, place %.0f m out" % [name, passed.get("pick"), passed.get("knock"), held, clock, Vector2(stood.x - boss.arena_center().x, stood.z - boss.arena_center().z).length()])


# Whether any place clear of the bank, and of the ball's way from when the machine stands there, was in the picture for half a second in all.
func _can_be_seen(ways: Array[Vector3], eyes: Array[Transform3D], half: Vector2) -> bool:
	for ring: float in Stage.RINGS:
		for i in Stage.SPOKES:
			var at := Vector3(sin(TAU * i / Stage.SPOKES), 0.0, cos(TAU * i / Stage.SPOKES)) * Stage.FREE * ring
			if ways.any(func(ball: Vector3) -> bool: return ball.distance_to(at) < Stage.NEAREST):
				continue
			var shown := eyes.filter(func(eye: Transform3D) -> bool: return Stage.in_picture(eye, half, at + Vector3.UP * Stage.FACE_UP))
			if shown.size() * 2 >= Engine.physics_ticks_per_second:
				return true
	return false


# Asked of the camera itself, not of the rule the scene goes by.
func _shown(eye: Camera3D, beat: String) -> bool:
	if beat == "pick":
		return eye.is_position_in_frustum(boss.machine_at()) and eye.is_position_in_frustum(boss.finale_props()[0])
	var there := 0
	for at: Vector3 in boss.loose_bolts():
		there += int(eye.is_position_in_frustum(at) and at.distance_to(eye.global_position) < 34.0)
	return there >= 4
