# smoke: timeout=600s
# PLANT --plant-bolt-first -> [the machine is seen picking up its bolt in a third of the rides, the small bolt springs out after the knock, at eight seconds at the latest, and the scene is little longer for it]
# PLANT --plant-late-answer -> [the first sound comes within a second of the last blow, the first light comes within a second of the last blow, the machine gives way within a second of the last blow]
# PLANT --plant-still-fights -> [nothing in the hall looks like a target after the win]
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
# are in the picture, or a second later. After that knock the machine picks up its small bolt: seen is a ride
# that has machine, hammer and bolt in the picture for half a second in all while the bolt moves. The view is
# never turned.
# --plant-bolt-first lets the bolt spring out before the knock, while the slow balls are still at the rim.
# --plant-old-place puts it where it used to stand: beyond the ball along the view, wall or no wall.
#
# Evidence limit: points on the screen, headless. Whether something stands before them is for the film.

const LEVEL := 0.6
const WATCHED := 0.5
# What the scene took before the bolt came last, and what it may be longer.
const WHOLE := 10.2 + 1.5

var t := T.new("waking_ending_test")
var game
var boss
var waited_out := {"knock": 0}
var by_speed := {}
var seen_at := {"pick": 0, "knock": 0}
var bolt_went := {"after_knock": INF, "latest": 0.0, "whole": 0.0}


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
	# The ball rolls away over the whole hall and nobody turns the view after the machine.
	t.check("the machine is seen picking up its bolt in a third of the rides", seen_at.pick >= 4, "%d of 12, by speed %s" % [seen_at.pick, by_speed])
	t.check("the hop of the bolts is seen, or comes after a second", seen_at.knock >= 8 and seen_at.knock + waited_out.knock == 12, "seen %d, waited out %d" % [seen_at.knock, waited_out.knock])
	t.check("the small bolt springs out after the knock, at eight seconds at the latest, and the scene is little longer for it",
		bolt_went.after_knock > 0.0 and bolt_went.latest < Finale.SPRING_BY + 0.05 and bolt_went.whole < WHOLE, str(bolt_went))
	t.check("every check was reached", t.checks == 56, "%d of 56" % t.checks)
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
	if T.plant_active("--plant-bolt-first"):
		boss.bolt_by = 2.6
	boss.seat_bolt()
	var eye := root.get_camera_3d()
	var yaw: float = game.ctx.camera.yaw
	var name := "side %d, %.0f m/s%s" % [side, speed, ", along the bank" if along_bank else ""]
	var passed := {}
	var clock := 0.0
	var stood := Vector3.INF
	var strayed := 0.0
	var held := 0.0
	var knocked := INF
	var sprung := INF
	var bolt_at := Vector3.INF
	var watched := 0.0
	var rolled := ""
	var rock := 0.0
	var turned := 0.0
	var stirred := 0.0
	var hit_at: Vector3 = boss.machine_at()
	while boss.scene_running() and clock < 25.0:
		var before: float = boss.seating()
		if T.plant_active("--plant-old-place"):
			boss.stage_at = (game.player.shown_position() - boss.arena_center()) * Vector3(1, 0, 1) + way * 20.0
		await physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
		turned = maxf(turned, absf(angle_difference(yaw, game.ctx.camera.yaw)))
		var now: float = boss.seating()
		if now == before and before < Finale.KNOCK:
			held += 1.0 / Engine.physics_ticks_per_second
		var props: Array[Vector3] = boss.finale_props()
		if props.size() > 1:
			sprung = minf(sprung, clock)
			var moves := bolt_at.is_finite() and bolt_at.distance_to(props[1]) > 0.001
			bolt_at = props[1]
			watched += float(moves and _shown(eye, "pick")) / Engine.physics_ticks_per_second
		if boss.bolts_up() > 0.0:
			knocked = minf(knocked, clock)
		for at: float in [2.6, 5.1, 8.0, 10.0]:
			if clock >= at and clock - 1.0 / Engine.physics_ticks_per_second < at:
				rolled += ", ball at %.1f s %s" % [at, _polar(game.player.shown_position())]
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
	t.check("it stands clear of the bank: %s" % name, rock < LEVEL and stood.is_finite(), "the ground round it rises %.2f m" % rock)
	t.check("the blow finds it where it stood, and it does not stir: %s" % name, stirred < 0.05, "%.2f m" % stirred)
	t.check("once aside it stands still: %s" % name, strayed < 0.05, "%.2f m" % strayed)
	t.check("the view is left alone: %s" % name, turned < 0.02, "%.3f rad" % turned)
	passed["pick"] = watched >= WATCHED
	seen_at.pick += int(watched >= WATCHED)
	by_speed[int(speed)] = by_speed.get(int(speed), 0) + int(watched >= WATCHED)
	bolt_went.after_knock = minf(bolt_went.after_knock, sprung - knocked)
	bolt_went.latest = maxf(bolt_went.latest, sprung)
	bolt_went.whole = maxf(bolt_went.whole, clock)
	print("RIDE %s: pick %s, %.2f s of it in the picture, bolt out at %.2f s, first hop at %.2f s, knock %s after %.1f s, whole %.1f s, place %s%s" % [name, passed.get("pick"), watched, sprung, knocked, passed.get("knock"), held, clock, _polar(stood), rolled])


# How far out and at which angle round the hall, to set two rides side by side.
func _polar(at: Vector3) -> String:
	var off: Vector3 = at - boss.arena_center()
	return "%.0f m out at %.0f deg" % [Vector2(off.x, off.z).length(), rad_to_deg(atan2(off.x, off.z))]


# Asked of the camera itself, not of the rule the scene goes by.
func _shown(eye: Camera3D, beat: String) -> bool:
	if beat == "pick":
		return eye.is_position_in_frustum(boss.machine_at()) and boss.finale_props().all(eye.is_position_in_frustum)
	var there := 0
	for at: Vector3 in boss.loose_bolts():
		there += int(eye.is_position_in_frustum(at) and at.distance_to(eye.global_position) < 34.0)
	return there >= 4
