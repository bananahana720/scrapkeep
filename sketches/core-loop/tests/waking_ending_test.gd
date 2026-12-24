# smoke: timeout=600s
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
# --plant-old-place puts it where it used to stand: beyond the ball along the view, wall or no wall.
#
# Evidence limit: points on the screen, headless. Whether something stands before them is for the film.

const LEVEL := 0.6

var t := T.new("waking_ending_test")
var game
var boss
var waited_out := {"pick": 0, "knock": 0}
var seen_at := {"pick": 0, "knock": 0}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	for side in 6:
		await _roll_on(side, 26.0 if side % 2 == 0 else 14.0, false)
		await _roll_on(side, 24.0 if side % 2 == 1 else 12.0, true)
	# The ball rolls away over the whole hall and nobody turns the view after the machine.
	t.check("the machine is seen picking up its bolt in a third of the rides", seen_at.pick >= 4, "%d of 12" % seen_at.pick)
	t.check("the hop of the bolts is seen, or comes after a second", seen_at.knock >= 8 and seen_at.knock + waited_out.knock == 12, "seen %d, waited out %d" % [seen_at.knock, waited_out.knock])
	t.check("every check was reached", t.checks == 50, "%d of 50" % t.checks)
	game.free()
	quit(t.verdict())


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
	while boss.scene_running() and boss.seating() < Finale.KNOCK + 0.5 and clock < 25.0:
		var before: float = boss.seating()
		if T.plant_active("--plant-old-place"):
			boss.stage_at = (game.player.shown_position() - boss.arena_center()) * Vector3(1, 0, 1) + way * 20.0
		await physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
		turned = maxf(turned, absf(angle_difference(yaw, game.ctx.camera.yaw)))
		var now: float = boss.seating()
		if now == before and before < Finale.KNOCK:
			held += 1.0 / Engine.physics_ticks_per_second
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
	t.check("it stands clear of the bank: %s" % name, rock < LEVEL and stood.is_finite(), "the ground round it rises %.2f m" % rock)
	t.check("the blow finds it where it stood, and it does not stir: %s" % name, stirred < 0.05, "%.2f m" % stirred)
	t.check("once aside it stands still: %s" % name, strayed < 0.05, "%.2f m" % strayed)
	t.check("the view is left alone: %s" % name, turned < 0.02, "%.3f rad" % turned)
	print("RIDE %s: pick %s, knock %s after %.1f s, whole %.1f s, place %.0f m out" % [name, passed.get("pick"), passed.get("knock"), held, clock, Vector2(stood.x - boss.arena_center().x, stood.z - boss.arena_center().z).length()])


# Asked of the camera itself, not of the rule the scene goes by.
func _shown(eye: Camera3D, beat: String) -> bool:
	if beat == "pick":
		return eye.is_position_in_frustum(boss.machine_at()) and eye.is_position_in_frustum(boss.finale_props()[0])
	var there := 0
	for at: Vector3 in boss.loose_bolts():
		there += int(eye.is_position_in_frustum(at) and at.distance_to(eye.global_position) < 34.0)
	return there >= 4
